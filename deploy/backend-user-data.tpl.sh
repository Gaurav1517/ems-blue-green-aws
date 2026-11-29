#!/bin/bash
# ems-lab backend bootstrap, template used by .github/workflows/backend-deploy.yml.
# The pipeline replaces __APP_VERSION__ and __ARTIFACT__ and saves it as a new launch template version.
# EC2 runs it once, as root, on first boot.
# Boot log: /var/log/cloud-init-output.log    App log: /var/log/ems/backend.log (also in CloudWatch Logs /ems-lab/backend)
# No secrets in this file: user data is readable by anyone with ec2:DescribeInstanceAttribute.
set -euo pipefail

APP_VERSION=__APP_VERSION__
ARTIFACT=__ARTIFACT__
REGION=ap-south-1

echo "== 1/6 Node.js 22 (Amazon Linux repo, reached through the S3 gateway endpoint)"
dnf install -y nodejs22 || dnf install -y nodejs20
NODE_BIN=$(command -v node-22 || command -v node-20 || command -v node)
"$NODE_BIN" --version

echo "== 2/6 app user + artifact $ARTIFACT"
useradd --system --home-dir /opt/ems --shell /sbin/nologin ems || true
mkdir -p /opt/ems/backend/uploads
aws s3 cp "$ARTIFACT" /tmp/backend.tar.gz --region "$REGION" --only-show-errors
tar -xzf /tmp/backend.tar.gz -C /opt/ems/backend
rm -f /tmp/backend.tar.gz

echo "== 3/6 launcher: secrets go into process memory only, never to disk"
cat > /opt/ems/launch.js <<'EOF'
// Loads the ems-lab/* secrets from Secrets Manager into process.env, then runs the app.
// Usage (from /opt/ems/backend): node /opt/ems/launch.js [script]   default: server.js
const { execFileSync } = require('child_process');
for (const id of ['ems-lab/app-db', 'ems-lab/jwt', 'ems-lab/smtp']) {
    const out = execFileSync('aws', ['secretsmanager', 'get-secret-value', '--secret-id', id,
        '--region', 'ap-south-1', '--query', 'SecretString', '--output', 'text']);
    Object.assign(process.env, JSON.parse(out));
}
require(require('path').resolve(process.argv[2] || 'server.js'));
EOF
chown -R ems:ems /opt/ems

echo "== 4/6 CloudWatch agent: app log + boot log -> CloudWatch Logs (through the logs interface endpoint)"
# Logs only, no agent metrics: those would need the paid "monitoring" endpoint. EC2/ALB/RDS metrics are free anyway.
dnf install -y amazon-cloudwatch-agent
mkdir -p /var/log/ems
chown ems:ems /var/log/ems
cat > /opt/aws/amazon-cloudwatch-agent/etc/ems-agent.json <<'EOF'
{
  "agent": { "run_as_user": "root" },
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          { "file_path": "/var/log/ems/backend.log", "log_group_name": "/ems-lab/backend",
            "log_stream_name": "{instance_id}", "retention_in_days": 7 },
          { "file_path": "/var/log/cloud-init-output.log", "log_group_name": "/ems-lab/bootstrap",
            "log_stream_name": "{instance_id}", "retention_in_days": 7 }
        ]
      }
    }
  }
}
EOF
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a fetch-config -m ec2 -s \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/ems-agent.json
# keep the local copy small; CloudWatch holds 7 days
cat > /etc/logrotate.d/ems-backend <<'EOF'
/var/log/ems/*.log {
    daily
    rotate 3
    compress
    missingok
    notifempty
    copytruncate
}
EOF

echo "== 5/6 systemd service"
cat > /etc/systemd/system/ems-backend.service <<EOF
[Unit]
Description=EMS backend API ($APP_VERSION)
After=network-online.target
Wants=network-online.target
StartLimitIntervalSec=0

[Service]
User=ems
WorkingDirectory=/opt/ems/backend
Environment=NODE_ENV=production PORT=5000 APP_VERSION=$APP_VERSION JWT_EXPIRES_IN=1d HOME=/opt/ems
Environment=TRUST_PROXY=2 DB_SSL=true FRONTEND_URL=https://ems.gauravchauhan.site CLIENT_URL=https://ems.gauravchauhan.site
ExecStart=$NODE_BIN /opt/ems/launch.js server.js
# app output goes to a file that the CloudWatch agent ships (read locally: tail -f /var/log/ems/backend.log)
StandardOutput=append:/var/log/ems/backend.log
StandardError=append:/var/log/ems/backend.log
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

echo "== 6/6 start"
systemctl daemon-reload
systemctl enable --now ems-backend
echo "== bootstrap done ($APP_VERSION)"
