# Application Deployment

## Assumptions

- Node.js application in a Git repository, entry point `server.js` (or `npm start`)
- Listens on `127.0.0.1:3000` (set via `PORT`)
- Exposes `GET /health` (Nginx also answers `/health` itself, but an app-level health route is recommended for deeper checks)

## Directory layout on the instance

```
/var/www/app/
├── current/          # checked-out code
├── ecosystem.config.js
└── logs/
```

## First-time deployment

```bash
# via SSM Session Manager
sudo -iu ubuntu
cd /var/www/app
git clone https://github.com/<you>/<app-repo>.git current
cd current
npm ci --omit=dev
cp .env.example .env     # set NODE_ENV=production, PORT=3000, secrets

pm2 start ecosystem.config.js --env production
pm2 save                 # persist process list across reboots
```

Verify:

```bash
curl -I http://127.0.0.1:3000/health
curl -I http://localhost/health        # through Nginx
```

## Rolling updates (zero downtime)

Deploy to one instance at a time. The ALB's health check and deregistration delay keep traffic flowing.

```bash
cd /var/www/app/current
git fetch --all && git checkout <tag-or-commit>
npm ci --omit=dev
pm2 reload app --update-env    # graceful, cluster-mode reload
curl -fsS http://localhost/health
```

Then repeat on the second instance after confirming the first is *healthy* in the target group.

## Rollback

```bash
git checkout <previous-tag>
npm ci --omit=dev
pm2 reload app --update-env
```

## Secrets

Do **not** commit `.env`. Use SSM Parameter Store or Secrets Manager and fetch at start-up, with the instance role granted read access only to the required parameters.

## Apache alternative

If you prefer Apache as the reverse proxy:

```apache
# /etc/apache2/sites-available/app.conf   (a2enmod proxy proxy_http proxy_wstunnel headers)
<VirtualHost *:80>
    ServerName application.example.com
    ProxyPreserveHost On
    ProxyPass        / http://127.0.0.1:3000/
    ProxyPassReverse / http://127.0.0.1:3000/
    RequestHeader set X-Forwarded-Proto expr=%{HTTP:X-Forwarded-Proto}
</VirtualHost>
```

```bash
sudo a2ensite app && sudo systemctl reload apache2
```

## Future improvements

CI/CD with GitHub Actions + SSM Run Command or CodeDeploy; AMI baking with Packer; Auto Scaling Group with Launch Template.
