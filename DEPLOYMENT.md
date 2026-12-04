# EMS on AWS: Three-Tier Blue/Green Deployment

An Employee Management System (React + Node.js/Express + MySQL) deployed on AWS with
**zero-downtime Blue/Green releases**, built twice:

1. **By hand in the AWS console**, to learn every service and setting.
2. **As code with Terraform** (7 custom modules, 101 resources), with GitHub Actions running both the infrastructure and the releases.

> Region `ap-south-1` (Mumbai). The live stack was torn down after the lab to stop costs.
> The screenshots below are from the running system, and everything can be rebuilt from this repo.

![Architecture](docs/architecture.png)

---

## Contents
- [What I built](#what-i-built)
- [Architecture](#architecture)
- [How a Blue/Green release works](#how-a-bluegreen-release-works)
- [Deployment 1: AWS console](#deployment-1-aws-console)
- [Deployment 2: Terraform + GitHub Actions](#deployment-2-terraform--github-actions)
- [CI/CD pipelines](#cicd-pipelines)
- [Security](#security)
- [Monitoring](#monitoring)
- [Results](#results)
- [Problems I hit and how I fixed them](#problems-i-hit-and-how-i-fixed-them)
- [Cost](#cost)
- [Screenshots](#screenshots)
- [Repository layout](#repository-layout)
- [What I would add next](#what-i-would-add-next)

---

## What I built

- **Three tiers, nothing public except CloudFront.**
  - React served from a private S3 bucket.
  - API on EC2 behind an **internal** ALB.
  - MySQL on RDS in private subnets.
  - No public IPs on servers, no NAT gateway, no SSH.
- **Blue/Green for both tiers.**
  - Backend: two Auto Scaling groups behind one ALB; a release changes the listener weights.
  - Frontend: two S3 folders; a release changes the CloudFront origin path.
- **One URL for everything.** `https://ems.gauravchauhan.site`: CloudFront serves the SPA and routes `/api/*` to the internal ALB through a **CloudFront VPC origin**.
- **Pipelines with an approval gate.** Lint, unit/API tests, coverage, dependency audit and ShellCheck run first. The deploy goes to the idle color, waits for a human approval, then switches traffic. One-click rollback.
- **No AWS keys in GitHub.** GitHub Actions logs in with **OIDC** and short-lived role credentials.
- **Same stack as code.** Terraform with remote state in S3 (S3-native locking) and a plan → approve → apply pipeline.

## Architecture

| Layer | Service | Notes |
|---|---|---|
| DNS / edge | Route 53, CloudFront, ACM, WAF, Shield Standard | TLS 1.2+, HTTP/2+3, SPA rewrite function, security headers, India-only geo restriction |
| Frontend | S3 (private, OAC) | `/blue` and `/green` folders, only CloudFront can read |
| API entry | CloudFront VPC origin → internal ALB (HTTPS 443) | ALB only accepts traffic from CloudFront's managed security group |
| Compute | EC2 t4g.micro (Graviton) in 2 Auto Scaling groups | Amazon Linux 2023, IMDSv2 only, encrypted gp3, app pulled from S3 at boot |
| Database | RDS MySQL 8.4 | Encrypted, private subnets, master password managed by RDS in Secrets Manager |
| Secrets | Secrets Manager | DB app user, JWT, SMTP, seed. Read at start, kept in memory only, never on disk |
| Private AWS access | S3 gateway endpoint + 6 interface endpoints | SSM, Secrets Manager, CloudWatch Logs and SES SMTP without internet access |
| Email | Amazon SES (SMTP) | Domain identity with DKIM, custom MAIL FROM (SPF) and DMARC |
| Operations | Systems Manager Session Manager, CloudWatch Logs | Shell access without SSH; app and boot logs shipped by the CloudWatch agent |

**Request flow**
```
Browser ──HTTPS──► CloudFront (+WAF) ──/*──────► S3 frontend /blue or /green   (OAC)
                                     └─/api/*──► VPC origin ──► internal ALB :443
                                                                  ├─ weight 100 ─► live color ASG ─► EC2 :5000 ─► RDS :3306
                                                                  └─ weight 0 ───► idle color ASG (next release)
```

**Diagram vs. what ran in the lab.** The diagram shows the production design. To keep the bill small, the lab ran a trimmed version:
- single-AZ RDS instead of Multi-AZ
- 1 instance per color instead of 2
- interface endpoints in one AZ
- CloudWatch Logs but no alarms, dashboard or SNS
- no access-log bucket

The simple version of the diagram is in [`docs/architecture-simple.png`](docs/architecture-simple.png).

## How a Blue/Green release works

```mermaid
sequenceDiagram
    participant Dev as Developer
    participant GH as GitHub Actions
    participant S3 as S3 artifacts
    participant ASG as Idle color ASG
    participant ALB as Internal ALB
    Dev->>GH: Run "Backend - Deploy" (v3)
    GH->>GH: lint, tests, coverage, audit
    GH->>S3: upload backend/v3 (never overwritten)
    GH->>ASG: new launch template version, start instance
    ASG-->>ALB: target healthy (/api/health, DB up)
    GH->>ALB: X-Release header rule → idle color (private test)
    Dev->>GH: Approve (production environment)
    GH->>ALB: weights idle 100 / live 0
    Note over ALB: switch in ~2 s, old color kept for rollback
```

- **Backend.** The ALB listener forwards to two target groups with weights 100/0. A release fills the idle group, tests it privately with an `X-Release: green` header, then flips the weights. Rollback flips them back, in seconds.
- **Frontend.** Each release goes into the idle S3 folder. The switch changes the CloudFront origin path and invalidates `/*`. Rollback is the same switch back.
- **Immutable artifacts.** Every backend version gets its own `backend/vN/` folder in S3. A version number is never reused.

## Deployment 1: AWS console

Built step by step in the console, one service at a time. Every setting and the reason for it is in the runbook (`steps.md`, 32 steps).

| Phase | What |
|---|---|
| Network | VPC `10.0.0.0/16`, 6 subnets over 2 AZs (public / app / db), route tables, chained security groups, S3 gateway endpoint |
| Data | RDS MySQL 8.4, DB subnet group, Secrets Manager, least-privilege app DB user |
| Backend (Blue) | Artifact in S3, launch template with user data, interface endpoints, ASG |
| Edge | Target groups, ACM certificates, internal ALB (HTTPS), CloudFront + VPC origin + OAC, SPA function, Route 53 alias |
| Hardening | Short cache TTLs, security headers, geo restriction, SES email, WAF |
| Green release | Second launch template + ASG, header test rule, weight switch, origin path switch |
| Rollback drill | Weights and origin path back, watched with a live monitor |
| CI/CD | GitHub Actions + OIDC role, first pipeline release (v3) |
| Monitoring | CloudWatch agent: app and boot logs (release v4) |

## Deployment 2: Terraform + GitHub Actions

Same names and settings as the console build, so the release pipelines work unchanged on either one.

```
infra/
├── main.tf, variables.tf, outputs.tf, versions.tf
├── terraform.tfvars          stack settings (no secrets)
└── modules/
    ├── network      VPC, subnets, route tables, security groups, VPC endpoints
    ├── storage      artifacts + frontend buckets
    ├── database     RDS + generated app secrets
    ├── email        SES domain, DKIM / MAIL FROM / DMARC records, SMTP user
    ├── backend      EC2 role, launch templates, target groups, internal ALB, ASGs, log groups
    ├── edge         ACM, CloudFront, VPC origin, OAC, function, policies, Route 53, WAF
    └── github-oidc  least-privilege deploy role for the release pipelines
```

**Design decisions**
- **Terraform owns the infrastructure; the pipelines own releases.** Terraform deliberately ignores ALB weights, the test-header rule, the CloudFront origin path, launch template versions and ASG sizes. Otherwise every `apply` would undo the last release.
- **Remote state.** State lives in a versioned, private S3 bucket with `use_lockfile`, so the laptop and the pipeline share it and two applies can never run at once.
- **No copied IDs.** Workflows find the ALB listener and the distribution by name, so a rebuilt stack needs no new GitHub variables.
- **Optional costly parts.** `enable_interface_endpoints` and `enable_waf` turn the paid extras on and off.

**Rebuild order**
1. Create the state bucket and the Terraform role (once).
2. Push. **Infra - Terraform** runs plan, waits for approval, then applies (101 resources, about 25 minutes).
3. Run **Backend - Deploy** `v1` and create the DB user once through Session Manager.
4. Set `db_ready = true`. This switches the ASG health checks from EC2 to ELB.
5. Run **Frontend - Deploy** `v1`.

Details: [`infra/README.md`](infra/README.md).

## CI/CD pipelines

| Workflow | Trigger | What it does |
|---|---|---|
| Backend - CI | push / PR on `backend/**` | ESLint, 20 unit + 9 API tests against a real MySQL service container, coverage gate (50% lines), `npm audit` (critical), ShellCheck |
| Frontend - CI | push / PR on `frontend/**` | ESLint, 17 Vitest + Testing Library tests, coverage summary, production build, `npm audit` |
| Backend - Deploy | manual, version input | CI → artifact to S3 → new launch template version in the idle color → wait healthy → header test → **approval** → weight switch |
| Frontend - Deploy | manual, version input | CI → build with version/color badge → sync to idle folder → **approval** → origin path switch + invalidation |
| Backend / Frontend - Rollback | manual, type `ROLLBACK` | Start the previous color if needed, switch back |
| Infra - Terraform | push / PR on `infra/**` | fmt + validate → plan → **approval** → apply |

## Security

- **Nothing reachable from the internet except CloudFront.** The ALB is internal, instances have no public IPs, and there's no SSH (Session Manager only).
- **Security groups chained by reference.** CloudFront → ALB:443 → backend:5000 → RDS:3306. No CIDR-wide rules.
- **Least privilege everywhere.**
  - The EC2 role reads only `ems-lab/*` secrets and the artifacts bucket.
  - The deploy role can touch only these launch templates, ASGs, listener, buckets and distribution.
  - The DB app user has no `DROP` and only one schema.
- **Secrets never stored on disk or in Git.** No access keys anywhere: OIDC for GitHub, instance roles for EC2.
- **Encrypted by default.** TLS everywhere (TLS 1.3 policy on the ALB), encrypted EBS / RDS / S3, IMDSv2 required.
- **WAF on CloudFront.**
  - AWS managed rules: IP reputation, known bad inputs, core rule set, SQLi.
  - A rate limit on `/api/auth/*`.
  - Shield Standard is on automatically.
- **Response headers.** HSTS, `X-Content-Type-Options`, frame options and referrer policy, set by a CloudFront response headers policy.

## Monitoring

- **Shipped by the CloudWatch agent** (through the Logs VPC endpoint, retention 7 days):
  - **`/ems-lab/backend`**: JSON access logs (route, status, latency) plus app logs. Successful health checks are left out.
  - **`/ems-lab/bootstrap`**: cloud-init / user-data output, so a failed boot can be debugged without logging in.
- **ALB target health** is the release gate: a deploy only continues once the new instance passes `/api/health`, which also checks the DB connection.

## Results

| Check | Result |
|---|---|
| Release v1 → v3 through the pipeline | Live monitor every 2 s: **no errors**, switch took about **2 seconds** |
| Rollback drill | API switched back in seconds, frontend after the CloudFront deploy (3–5 min) |
| Private pre-release test | `X-Release: green` reached the new version while users stayed on the old one |
| WAF | SQL-injection query blocked with 403, normal traffic allowed |
| Terraform | 101 resources created by the pipeline on the first apply; `terraform destroy` removed all 101 |
| Teardown | Checked per service afterwards: 0 instances, volumes, endpoints, ALBs, RDS, distributions, secrets |

## Problems I hit and how I fixed them

| Problem | Cause | Fix |
|---|---|---|
| CloudFront → S3 returned `AuthorizationHeaderMalformed` | A new bucket's global endpoint still routes to us-east-1 | Use the **regional** bucket domain for the S3 origin |
| OIDC: `Not authorized to perform sts:AssumeRoleWithWebIdentity` | GitHub now sends an ID-based `sub` claim (`repo:owner@id/repo@id:...`) | Read the real claim in CloudTrail and fix the trust policy |
| Build failed: missing `UploadsPage` | `.gitignore` rule `uploads/` also ignored a source folder | Anchor the rule: `/backend/uploads/` |
| Instances kept being replaced on a new stack | ALB health check needs the DB user, which didn't exist yet | EC2 health checks until the DB user exists (`db_ready`), then ELB |
| Frontend CI blocked one morning | A new **critical** npm advisory published that day | `npm audit fix` (lock file only), tests and build re-run |
| Forgot-password returned 500 | SES sandbox: only verified recipients | Requested SES production access; DKIM/SPF/DMARC already in place |
| `terraform destroy` waiting on the VPC | CloudFront VPC origin and ALB ENIs release slowly | Expected; wait (or re-run on `IllegalDelete`) |

## Cost

| | Approx. |
|---|---|
| Running (one color, endpoints on) | about $0.12–0.15 per hour |
| WAF | about $10 per month while enabled |
| GitHub Actions | free (public repository) |
| After teardown | Route 53 hosted zone only, $0.50 per month |

Cost controls: Graviton `t4g.micro` with standard credits, no NAT gateway (VPC endpoints instead), endpoints and WAF as on/off switches, and a full teardown after each session.

## Screenshots

### Application
| | |
|---|---|
| <img src="docs/screenshots/application/03-admin-dashboard.png" width="420"><br>Admin dashboard at the custom domain | <img src="docs/screenshots/application/05-login-https-v2-green.png" width="420"><br>Login over HTTPS, badge shows `v2 · green` |
| <img src="docs/screenshots/application/01-employees-admin-actions.png" width="420"><br>Employee list with role-based actions | <img src="docs/screenshots/application/02-employees-list.png" width="420"><br>Employee list (continued) |
| <img src="docs/screenshots/application/04-employee-dashboard-v2-green.png" width="420"><br>Employee role dashboard on the new release | <img src="docs/screenshots/application/06-admin-dashboard-v2.png" width="420"><br>Admin dashboard on `v2` |
| <img src="docs/screenshots/application/07-api-health-v2-db-up.png" width="420"><br>Public `/api/health`: `v2`, DB up | <img src="docs/screenshots/application/08-traffic-shift-v1-to-v2.png" width="420"><br>Traffic shift: v1 → v2 with no errors |
| <img src="docs/screenshots/application/09-dashboard-responsive.png" width="420"><br>Responsive layout | |

### VPC
| | | |
|---|---|---|
| <img src="docs/screenshots/vpc/01-resource-map.png" width="280"><br>Resource map: 6 subnets, route tables, IGW, S3 endpoint | <img src="docs/screenshots/vpc/02-security-groups.png" width="280"><br>Security groups chained by reference | <img src="docs/screenshots/vpc/03-vpc-endpoints.png" width="280"><br>VPC endpoints instead of a NAT gateway |

### EC2 and Auto Scaling
| | |
|---|---|
| <img src="docs/screenshots/ec2/01-launch-templates.png" width="420"><br>Blue and Green launch templates | <img src="docs/screenshots/ec2/02-instances-no-public-ip.png" width="420"><br>Backend instances, no public IPs |
| <img src="docs/screenshots/ec2/03-ssm-session-health.png" width="420"><br>Session Manager (no SSH): local health check | <img src="docs/screenshots/autoscaling/01-blue-green-asgs.png" width="420"><br>Blue and Green Auto Scaling groups |

### Load balancer
| | | |
|---|---|---|
| <img src="docs/screenshots/alb/02-internal-alb.png" width="280"><br>Internal ALB across two AZs | <img src="docs/screenshots/alb/01-target-groups.png" width="280"><br>Blue and Green target groups | <img src="docs/screenshots/alb/03-listener-weights.png" width="280"><br>Listener weights: green 100 / blue 0 |

### RDS and Secrets Manager
| | |
|---|---|
| <img src="docs/screenshots/rds/01-mysql-encrypted.png" width="420"><br>RDS MySQL 8.4, encrypted, private | <img src="docs/screenshots/secrets/01-secrets.png" width="420"><br>App, JWT, SMTP, seed and RDS master secrets |

### S3
| | |
|---|---|
| <img src="docs/screenshots/s3/01-artifacts-versions.png" width="420"><br>Immutable backend artifacts per version | <img src="docs/screenshots/s3/02-frontend-blue-green.png" width="420"><br>Frontend `blue/` and `green/` folders |

### CloudFront
| | |
|---|---|
| <img src="docs/screenshots/cloudfront/01-behaviors.png" width="420"><br>`/api/*` → VPC origin, everything else → S3 | <img src="docs/screenshots/cloudfront/02-origins-oac-vpc-origin.png" width="420"><br>S3 origin (OAC, `/green`) and ALB VPC origin |
| <img src="docs/screenshots/cloudfront/03-domain-tls.png" width="420"><br>Custom domain, ACM certificate, TLSv1.2_2021 | <img src="docs/screenshots/cloudfront/04-invalidation.png" width="420"><br>Invalidation after the switch |

### WAF
| | | |
|---|---|---|
| <img src="docs/screenshots/waf/01-web-acl-rules.png" width="280"><br>Web ACL rules | <img src="docs/screenshots/waf/02-sampled-requests.png" width="280"><br>Sampled requests | <img src="docs/screenshots/waf/03-sqli-blocked.png" width="280"><br>SQL injection blocked (403) |

### Email (SES), IAM, CloudWatch
| | |
|---|---|
| <img src="docs/screenshots/ses/01-reset-email.png" width="420"><br>Password-reset email from `no-reply@` | <img src="docs/screenshots/ses/02-identities.png" width="420"><br>Verified SES identities |
| <img src="docs/screenshots/iam/01-roles.png" width="420"><br>EC2 role and GitHub OIDC deploy role | <img src="docs/screenshots/cloudwatch/01-bootstrap-logs.png" width="420"><br>Boot logs in CloudWatch |
| <img src="docs/screenshots/cloudwatch/02-backend-logs.png" width="420"><br>JSON access logs in CloudWatch | |

## Repository layout

```
ems-app/
├── backend/            Node.js / Express API (+ unit and API tests)
├── frontend/           React (Vite) SPA (+ Vitest tests)
├── deploy/             EC2 user-data template, one-time DB user script
├── infra/              Terraform (7 modules)
├── .github/workflows/  CI, deploy, rollback and Terraform pipelines
├── docs/               architecture diagrams and screenshots
└── DEPLOYMENT.md       this file
```

## What I would add next

- **Make it production-sized.** Multi-AZ RDS, 2 instances per color, interface endpoints in both AZs.
- **Alarms.** CloudWatch alarms on 5xx, p95 latency and unhealthy hosts, wired to SNS and used as an automatic stop for the switch.
- **No manual DB step.** A one-time Lambda in the VPC that creates the DB user, so a new stack needs no manual step.
- **Canary releases.** Weights 90/10 before 0/100.
