#!/usr/bin/env bash
set -euo pipefail

# Idempotent Ubuntu 24.04 bootstrap for AWS Lightsail Nano (512 MB RAM, 20 GB SSD).

# 1. Configure 1 GB swap file so Node.js + Prisma + Caddy run comfortably under 512 MB RAM.
if [ ! -f /swapfile ]; then
  fallocate -l 1G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  if ! grep -q '^/swapfile ' /etc/fstab; then
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
  fi
  sysctl -w vm.swappiness=20
  echo 'vm.swappiness=20' > /etc/sysctl.d/99-myverse-swap.conf
fi

# 2. Core packages, unattended security upgrades, PostgreSQL client, and AWS CLI.
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y ca-certificates curl gnupg unattended-upgrades postgresql-client awscli debian-keyring debian-archive-keyring apt-transport-https

dpkg-reconfigure -f noninteractive unattended-upgrades

# 3. Node.js 22 LTS (run compiled dist/ JS directly — never tsx/ts-node in prod).
if ! command -v node >/dev/null 2>&1; then
  curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
  apt-get install -y nodejs
fi

# 4. Caddy reverse proxy (automatic Let's Encrypt TLS on :80/:443).
if ! command -v caddy >/dev/null 2>&1; then
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | tee /etc/apt/sources.list.d/caddy-stable.list >/dev/null
  apt-get update -y
  apt-get install -y caddy
fi

# 5. App directories & dedicated non-root user.
if ! id -u myverse >/dev/null 2>&1; then
  useradd --system --create-home --shell /usr/sbin/nologin myverse
fi
mkdir -p /opt/myverse/backend /opt/myverse/mcp /opt/myverse/scripts
chown -R myverse:myverse /opt/myverse

# 6. Systemd unit files with explicit heap limit for 512 MB RAM safety.
cat <<'EOF' > /etc/systemd/system/myverse-backend.service
[Unit]
Description=MyVerse Express Backend
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=myverse
WorkingDirectory=/opt/myverse/backend
EnvironmentFile=/opt/myverse/.env
Environment=NODE_ENV=production
Environment=PORT=3000
Environment=NODE_OPTIONS=--max-old-space-size=256
ExecStart=/usr/bin/node dist/server.js
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

cat <<'EOF' > /etc/systemd/system/myverse-mcp.service
[Unit]
Description=MyVerse MCP HTTP Server
After=network-online.target myverse-backend.service
Wants=network-online.target

[Service]
Type=simple
User=myverse
WorkingDirectory=/opt/myverse/mcp
EnvironmentFile=/opt/myverse/.env
Environment=NODE_ENV=production
Environment=MCP_PORT=3001
Environment=MYVERSE_API_BASE_URL=http://127.0.0.1:3000
Environment=NODE_OPTIONS=--max-old-space-size=160
ExecStart=/usr/bin/node dist/http.js
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload

# 7. Schedule nightly encrypted pg_dump to S3 backups/ at 02:00 UTC (07:30 IST).
if [ ! -f /etc/cron.d/myverse-backup ]; then
  cat <<'EOF' > /etc/cron.d/myverse-backup
0 2 * * * myverse /opt/myverse/scripts/backup.sh >> /var/log/myverse-backup.log 2>&1
EOF
  chmod 644 /etc/cron.d/myverse-backup
fi

echo "MyVerse Lightsail bootstrap complete."
