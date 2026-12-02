# EMS lab infrastructure (Terraform)

Same stack we built in the console (`steps.md`), same resource names.
Terraform builds the **infrastructure**; GitHub Actions does **every release**, including the first one.

```
infra/
├── main.tf, variables.tf, outputs.tf, versions.tf
├── terraform.tfvars  stack settings (in Git, no secrets)
└── modules/
    ├── network      VPC, 6 subnets, route tables, security groups, VPC endpoints
    ├── storage      artifacts + frontend buckets
    ├── database     RDS MySQL 8.4 + app secrets (app-db, jwt, seed)
    ├── email        SES domain, DKIM/MAIL FROM/DMARC records, SMTP user + secret
    ├── backend      EC2 role, launch templates, target groups, internal ALB, ASGs, log groups
    ├── edge         ACM, CloudFront + VPC origin + OAC, function, policies, Route 53, WAF
    └── github-oidc  deploy role for the release pipelines
```

| Workflow | Does | Trigger |
|---|---|---|
| Infra - Terraform | fmt/validate → plan → **approve** → apply | push to `infra/**`, or Run workflow |
| Backend - Deploy / Rollback | Blue/Green release of the API | Run workflow |
| Frontend - Deploy / Rollback | Blue/Green release of the React app | Run workflow |

Who owns what, so they never fight:
- **Terraform:** everything that exists.
- **Pipelines:** ALB weights, the `X-Release` rule, the CloudFront origin path, launch template versions and ASG sizes. Terraform ignores these on purpose.

Not managed here (they already exist): the Route 53 hosted zone and the GitHub OIDC provider.

## Pre-apply setup (once, Git Bash)

```bash
export AWS_PROFILE=ec2-3tier
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)

# 1. state bucket: private + versioned (S3 encrypts by default)
aws s3api create-bucket --bucket ems-lab-tfstate-$ACCOUNT --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1
aws s3api put-public-access-block --bucket ems-lab-tfstate-$ACCOUNT --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-versioning --bucket ems-lab-tfstate-$ACCOUNT --versioning-configuration Status=Enabled

# 2. role for the Terraform pipeline (same trust as the deploy role)
cat > trust.json <<JSON
{"Version":"2012-10-17","Statement":[{"Effect":"Allow",
 "Principal":{"Federated":"arn:aws:iam::$ACCOUNT:oidc-provider/token.actions.githubusercontent.com"},
 "Action":"sts:AssumeRoleWithWebIdentity",
 "Condition":{"StringEquals":{"token.actions.githubusercontent.com:aud":"sts.amazonaws.com"},
  "StringLike":{"token.actions.githubusercontent.com:sub":[
   "repo:Gaurav1517@145908403/ems-blue-green-aws@1476720429:ref:refs/heads/main",
   "repo:Gaurav1517@145908403/ems-blue-green-aws@1476720429:environment:production"]}}}]}
JSON
aws iam create-role --role-name ems-lab-gha-terraform --assume-role-policy-document file://trust.json \
  --tags Key=Name,Value=ems-lab-gha-terraform Key=Project,Value=ems-lab
aws iam attach-role-policy --role-name ems-lab-gha-terraform \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess   # Terraform creates IAM/VPC/RDS..., so admin in a lab
rm trust.json

# 3. optional dry run from the laptop (read-only)
cd infra
terraform init -backend-config="bucket=ems-lab-tfstate-$ACCOUNT"
terraform plan
```

## GitHub settings (once)

- Variable `AWS_ACCOUNT_ID`. This is the only one needed: the workflows build the role ARNs from it and find the ALB listener and the CloudFront distribution by name.
- Optional variable `SES_TEST_RECIPIENTS`: emails separated by commas, like `a@gmail.com,b@gmail.com` (no quotes, no brackets). While SES is in the sandbox, only these addresses get mail (each owner clicks AWS's verification link once). Not needed after SES production access.
- Environment `production`, with you as the required reviewer. It's the approval gate for apply and for the switches.
- You can delete the old variables `AWS_ROLE_ARN`, `ALB_LISTENER_ARN` and `CLOUDFRONT_DISTRIBUTION_ID`, which nothing uses any more.

## First build of a new stack

**1. Before the first apply (laptop, once)**: create the state bucket and the role for the
Terraform pipeline by hand (commands below in "Pre-apply setup").

**2. Infrastructure (pipeline).** Push to `main`. This runs **Infra - Terraform**: read the plan in the log, then approve.
The first apply takes 20–30 minutes; CloudFront and RDS are slow.
Both ASGs start at 0 and the site isn't serving yet. That's expected.

**3. First backend release + one-time DB setup.** Actions → **Backend - Deploy** → `v1`.
It deploys to **green**: blue is live by weight, but it has no instance.
Step 6 waits for a healthy target, and it can't become healthy until the DB user exists. So while step 6 waits:

EC2 → `ems-lab-backend-green` → Connect → Session Manager.
Paste `deploy/create-app-user.js` into `/tmp/create-app-user.js` (`nano`), then:
```bash
NODE=$(command -v node-22 || command -v node)
read -s -p "RDS master password: " MP; echo          # Secrets Manager -> rds!db-... ; run this line on its own
cd /opt/ems/backend && sudo -u ems env MASTER_PW="$MP" $NODE /tmp/create-app-user.js; unset MP

# seed password from ems-lab/seed (never printed)
SP=$(aws secretsmanager get-secret-value --secret-id ems-lab/seed --region ap-south-1 \
  --query SecretString --output text | python3 -c 'import json,sys; print(json.load(sys.stdin)["SEED_PASSWORD"])')
sudo -u ems env SEED_PASSWORD="$SP" $NODE /opt/ems/launch.js seed.js; unset SP
```
Step 6 turns green within about a minute. Then test with the `X-Release: green` header and approve the switch.

**4. Turn on the real health check.** In `infra/terraform.tfvars` set `db_ready = true`, then push and approve.
This switches the ASGs from EC2 to ALB health checks.

**5. First frontend release.** Actions → **Frontend - Deploy** → `v1` → approve.

**6. Check:** `curl https://ems.gauravchauhan.site/api/health` should return `{"status":"ok",...,"db":"up"}`.

## Day to day

| Task | How |
|---|---|
| Release / rollback | Backend/Frontend - Deploy or Rollback workflows. Rollback needs a previous release in the other color. |
| Change infrastructure | Edit `infra/`, open a PR (fmt/validate), merge, then approve the apply |
| Park | `enable_interface_endpoints = false` and push; ASGs to 0 in the console; stop RDS |
| WAF on/off | `enable_waf = true/false` and push (about $10/month while on) |
| Something changed by hand | Run **Infra - Terraform** manually: the plan shows the drift and apply puts it back |
| Tear down | From your laptop, see below |

## Tear down (laptop)
```bash
cd infra
export AWS_PROFILE=ec2-3tier
terraform init -backend-config="bucket=ems-lab-tfstate-<account-id>"
terraform destroy
```
- Set `db_skip_final_snapshot = false` first if you want to keep the data.
- If destroy stops at the VPC origin with `IllegalDelete`, wait a few minutes and run it again.
- The state bucket and the `ems-lab-gha-terraform` role were made by hand, so they stay (about $0).

## Things to know

- **Secrets are in the state.** Secret values (DB, JWT, SMTP) live in the S3 state bucket, which is private and versioned. Plan files are never uploaded as artifacts, because this repo is public.
- **Don't `terraform apply` from your laptop.** Use the pipeline, so there's one way in. The S3 lock stops two applies from running at once anyway.
- **One validation record for both certificates.** That's why the records have `allow_overwrite = true`.
- **The VPC origin makes its own security group.** It creates `CloudFront-VPCOrigins-Service-SG`; we only read it to open 443 on the ALB.
- **The launch templates start empty.** Each release adds a version with the user data from `deploy/backend-user-data.tpl.sh`.
