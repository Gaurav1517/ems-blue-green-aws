# Running EMS locally

Source: https://github.com/jamesafful25/Employee-Managment-System-App (cloned for learning; the repo has no license file, so keep it private).

## Secrets and configuration

| File | Committed? | Purpose |
|---|---|---|
| `.env.example` | Yes | Template listing every variable, with placeholder values only |
| `.env` | **No** (git-ignored) | Your real local values |
| `docker-compose.yml` | Yes | References `${VARIABLES}` only, with no secret values |

First-time setup: `cp .env.example .env`, then replace every `change-me` value.
Compose refuses to start if a required value is missing.

On AWS, `.env` is not used. The backend gets its DB credentials and JWT secret from **AWS Secrets Manager** through the EC2 instance's IAM role (covered in the Secrets Manager phase).

## Option A: Docker (recommended, mirrors the AWS three tiers)

```bash
cd ems-app
cp .env.example .env                # first time only, then edit the values
docker compose up -d --build
docker compose logs -f backend      # wait for "Seed complete" and "Server running on port 5000"
```

| Tier | Local | AWS equivalent |
|---|---|---|
| Frontend | http://localhost:8080 (nginx) | CloudFront + S3 |
| Backend | http://localhost:5000/api/health | ALB + EC2 ASG |
| Database | localhost:3307 (MySQL 8) | RDS MySQL |

Stop with `docker compose down` (add `-v` to wipe the database).

## Option B: backend and frontend without Docker

Uses the same root `.env` (DB_HOST=localhost, DB_PORT=3307 points at the compose MySQL; start only that with `docker compose up -d db`).

```bash
cd backend && npm install
node --env-file=../.env seed.js
node --env-file=../.env server.js   # http://localhost:5000
# frontend (new terminal): /api is proxied to localhost:5000
cd frontend && npm install && npm run dev       # http://localhost:5173
```

## Seeded logins (password: `Password@123`)

| Role | Email |
|---|---|
| admin | admin@ems.local |
| hr | hr@ems.local |
| manager | manager@ems.local |
| employee | employee@ems.local |

## Changes made to the upstream code

- `backend/seed.js` (new): admin user, departments, leave types, sample employees.
- `backend/app.js`: `GET /api/health` endpoint (returns version and DB status; the ALB will use it).
- `backend/config/passport.js`: Google login only enabled when `GOOGLE_CLIENT_ID` is set (it crashed on startup without it).
- `frontend/src/api/axiosInstance.js`: relative `/api` instead of hard-coded `http://localhost:3000/api`.
- `frontend/vite.config.js`, `frontend/nginx.conf`: `/api` proxy, so the browser sees one origin, just as with CloudFront.
- `docker-compose.yml`, Dockerfiles: added MySQL, Node 22, and an nginx static build. All values come from `.env`, and ports are bound to 127.0.0.1 only.
- `backend/config/db.js`: added `DB_PORT` support.
- `backend/config/email.js`: when `EMAIL_USER`/`EMAIL_APP_PASSWORD` are empty, emails (welcome, temporary passwords, reset links) are printed to `docker compose logs backend` instead of failing with `Missing credentials for "PLAIN"`. In production (`NODE_ENV=production`) only the recipient and subject are logged, never the body.
- `frontend/src/pages/uploads/UploadsPage.jsx` (new): the original repo imported this page but never committed it, so the build failed.
- `.gitignore`: ignores `.env` and `.env.*`, but keeps `.env.example`.

## v2 changes (released through the Green environment)

- `backend/config/email.js`: generic SMTP (`SMTP_HOST/PORT/USER/PASSWORD`, `EMAIL_FROM`), e.g. Amazon SES; Gmail and the log fallback still work locally. `emailService.js` sends from `EMAIL_FROM`.
- `backend/app.js`: `trust proxy` from `TRUST_PROXY` (1 locally behind nginx, 2 on AWS behind CloudFront + ALB) so rate limiting and logs see the real client IP;
  one JSON access-log line per request (`method, path, status, latency_ms, ip, version`); `/api/health` registered before the rate limiter.
- `backend/config/db.js`: `DB_SSL=true` encrypts the MySQL connection and verifies the Amazon RDS certificate.
- `backend/seed.js`: no default password; refuses an empty or short `SEED_PASSWORD` and never prints it.
- `frontend`: version badge (bottom-right) from build variables `VITE_APP_VERSION` / `VITE_APP_COLOR`, e.g. `v2 · green`.
- `deploy/backend-user-data-green.sh`: Green boot script (artifact `backend/v2`, also loads `ems-lab/smtp`, sets `TRUST_PROXY=2 DB_SSL=true FRONTEND_URL/CLIENT_URL`).
