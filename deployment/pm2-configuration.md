# PM2 Configuration

PM2 supervises the Node.js process: restarts on crash, starts on boot, load-balances across CPU cores (cluster mode), and manages logs.

## Install

```bash
sudo npm install -g pm2
```

## `ecosystem.config.js`

```js
module.exports = {
  apps: [
    {
      name: "app",
      script: "./server.js",
      cwd: "/var/www/app/current",
      instances: "max",          // one worker per CPU core (use 1 on t3.micro if memory-bound)
      exec_mode: "cluster",
      max_memory_restart: "300M",
      watch: false,
      env: {
        NODE_ENV: "development",
        PORT: 3000
      },
      env_production: {
        NODE_ENV: "production",
        PORT: 3000,
        HOST: "127.0.0.1"
      },
      out_file: "/var/www/app/logs/out.log",
      error_file: "/var/www/app/logs/error.log",
      merge_logs: true,
      time: true,
      kill_timeout: 5000,
      listen_timeout: 8000
    }
  ]
};
```

## Start on boot

```bash
pm2 start ecosystem.config.js --env production
pm2 save
pm2 startup systemd -u ubuntu --hp /home/ubuntu   # run the command it prints, as root
```

Test: `sudo reboot`, then `pm2 status` should list `app` as `online`.

## Daily commands

| Task | Command |
|---|---|
| Status | `pm2 status` |
| Logs | `pm2 logs app --lines 100` |
| Monitor | `pm2 monit` |
| Zero-downtime reload | `pm2 reload app` |
| Restart | `pm2 restart app` |
| Stop / delete | `pm2 stop app` / `pm2 delete app` |

## Log rotation

```bash
pm2 install pm2-logrotate
pm2 set pm2-logrotate:max_size 10M
pm2 set pm2-logrotate:retain 14
pm2 set pm2-logrotate:compress true
```

## Troubleshooting

| Symptom | Check |
|---|---|
| App `errored` / restart loop | `pm2 logs app --err`, check `.env`, port conflicts (`ss -tlnp \| grep 3000`) |
| Not running after reboot | Re-run `pm2 startup` and `pm2 save` |
| Memory growth | Tune `max_memory_restart`, review leaks |
| Nginx returns 502 | `pm2 status`; confirm app binds to `127.0.0.1:3000` |
