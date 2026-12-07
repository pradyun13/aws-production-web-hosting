# Troubleshooting Guide

Work **outside-in** following the request path: DNS → ALB → target group → security groups → Nginx → PM2/app.

## Quick triage

```bash
dig +short application.example.com                       # DNS
curl -Iv https://application.example.com                 # TLS + status
aws elbv2 describe-target-health --target-group-arn $TG_ARN
# On the instance (via SSM):
systemctl status nginx
pm2 status
curl -I http://127.0.0.1:3000/health                     # app directly
curl -I http://localhost/health                          # via Nginx
sudo tail -n 50 /var/log/nginx/error.log
```

---

## 1. DNS issues

| Symptom | Cause | Fix |
|---|---|---|
| `NXDOMAIN` / not resolving | Record missing, wrong zone, registrar NS not pointing to Route 53 | Compare `dig NS example.com` to hosted zone NS; create record |
| Old IP returned | Cached / high TTL | Wait for TTL, flush local cache, test with `dig @8.8.8.8` |
| Works on some networks only | Propagation in progress | Wait; verify at multiple resolvers |
| Alias record not accepted | Wrong ALB hosted zone ID | Use `CanonicalHostedZoneId` from `describe-load-balancers` |

## 2. SSL/TLS issues

| Symptom | Cause | Fix |
|---|---|---|
| ACM `PENDING_VALIDATION` | Validation CNAME missing or in wrong zone | Create the exact CNAME in the public hosted zone |
| `NET::ERR_CERT_COMMON_NAME_INVALID` | Hostname not in cert SAN | Request a cert covering the hostname; update listener |
| Certificate not listed in ALB | Different region | Request in the ALB's region |
| `ERR_TOO_MANY_REDIRECTS` | App redirects to HTTPS because it sees HTTP from Nginx | Honour `X-Forwarded-Proto`; in Express: `app.set('trust proxy', 1)` |
| Mixed-content warnings | Hard-coded `http://` assets | Use relative/HTTPS URLs |

## 3. Load balancer & target group

| Symptom | Cause | Fix |
|---|---|---|
| **503** | No registered/healthy targets | Register instances; fix health check |
| Targets `unhealthy` – *Request timed out* | `app-sg` doesn't allow `alb-sg` on port 80; Nginx down | Fix SG source; `systemctl start nginx` |
| Targets `unhealthy` – *HTTP 404/301/302* | Health path wrong or app redirects | Set correct path; matcher `200` or `200-399` |
| **504** | App slower than ALB idle timeout; blocked SG/NACL path | Optimise app; raise idle timeout & Nginx `proxy_read_timeout` |
| **502 from ALB** | Instance closed connection abruptly | Nginx `keepalive_timeout` must exceed ALB idle timeout (60 s) |
| Uneven traffic | Sticky sessions / one target unhealthy | Review stickiness and health |

## 4. Reverse proxy (Nginx)

| Symptom | Cause | Fix |
|---|---|---|
| **502 Bad Gateway** from Nginx | Upstream not running or wrong port | `pm2 status`; match `upstream` port to app `PORT` |
| `connect() failed (111: Connection refused)` | App bound to different interface/port | Bind to `127.0.0.1:3000` |
| `nginx -t` fails | Syntax error / duplicate `default_server` | Fix config; remove `sites-enabled/default` |
| Client IP is the ALB's | Real-IP not configured | `set_real_ip_from 10.0.0.0/16; real_ip_header X-Forwarded-For;` |
| WebSockets drop | Missing Upgrade headers | Add `Upgrade`/`Connection` headers (see `reverse-proxy.conf`) |
| `413 Request Entity Too Large` | Upload exceeds limit | Increase `client_max_body_size` |
| SELinux denial (RHEL/AL) | `httpd_can_network_connect` off | `setsebool -P httpd_can_network_connect 1` |

## 5. Connectivity

| Symptom | Cause | Fix |
|---|---|---|
| Private instance can't `apt`/`yum` | No route to NAT, NAT in wrong subnet | `private-rt` 0.0.0.0/0 → NAT; NAT must sit in a **public** subnet |
| SSM instance not *Online* | No outbound 443, missing IAM role | Fix NAT/VPC endpoints (`ssm`, `ssmmessages`, `ec2messages`); attach role |
| ALB unreachable | Subnets not public, no IGW route, SG blocks 443 | Check `public-rt`, `alb-sg` |
| Intermittent timeouts | NACL blocking ephemeral ports (1024-65535) | Allow return traffic in NACLs |

Tools: **VPC Reachability Analyzer**, **VPC Flow Logs**, ALB access logs, CloudWatch metrics (`HTTPCode_ELB_5XX_Count`, `HTTPCode_Target_5XX_Count`, `UnHealthyHostCount`, `TargetResponseTime`).

## 6. Application / PM2

| Symptom | Fix |
|---|---|
| App down after reboot | `pm2 startup` + `pm2 save` |
| Crash loop | `pm2 logs app --err`; check env vars, DB connectivity, Node version |
| High memory | `max_memory_restart`, investigate leaks |
| Port already in use (`EADDRINUSE`) | `ss -tlnp \| grep 3000`; kill stray process |

## Incident write-up template

```
Symptom:
Impact / start time:
Layer isolated (DNS/ALB/SG/Nginx/PM2/App):
Root cause:
Fix:
Prevention:
```
