#!/usr/bin/env bash
# nginx-setup.sh - Install Nginx, Node.js LTS and PM2, and configure the reverse proxy.
# Tested on Ubuntu 22.04. Run as root: sudo bash nginx-setup.sh
set -euo pipefail

APP_USER="${APP_USER:-ubuntu}"
NODE_MAJOR="${NODE_MAJOR:-20}"
CONF_SRC="${CONF_SRC:-$(dirname "$0")/reverse-proxy.conf}"

echo "==> Updating packages"
apt-get update -y
apt-get upgrade -y

echo "==> Installing Nginx"
apt-get install -y nginx curl ca-certificates gnupg
systemctl enable --now nginx

echo "==> Installing Node.js ${NODE_MAJOR}.x"
mkdir -p /etc/apt/keyrings
curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
  | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg
echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main" \
  > /etc/apt/sources.list.d/nodesource.list
apt-get update -y
apt-get install -y nodejs

echo "==> Installing PM2"
npm install -g pm2
sudo -u "$APP_USER" pm2 startup systemd -u "$APP_USER" --hp "/home/${APP_USER}" | tail -n 1 | bash || true

echo "==> Configuring Nginx reverse proxy"
if [[ -f "$CONF_SRC" ]]; then
  # Split the WebSocket map into the http context
  awk '/^map \$http_upgrade/,/^}/' "$CONF_SRC" > /etc/nginx/conf.d/00-map.conf
  awk 'BEGIN{skip=0} /^map \$http_upgrade/{skip=1} skip==0{print} /^}/{if(skip){skip=0}}' "$CONF_SRC" > /etc/nginx/conf.d/app.conf
else
  echo "Config $CONF_SRC not found" >&2; exit 1
fi
rm -f /etc/nginx/sites-enabled/default

echo "==> Validating and reloading Nginx"
nginx -t
systemctl reload nginx

mkdir -p /var/www/app/public
chown -R "${APP_USER}:${APP_USER}" /var/www/app

echo "==> Done. Verify: curl -I http://localhost/health"
