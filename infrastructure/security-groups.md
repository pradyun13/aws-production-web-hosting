# Security Groups

Security groups are **stateful**; return traffic is automatically allowed. Rules are chained by referencing security group IDs rather than CIDR ranges, so only the ALB can talk to the app tier.

## `alb-sg` (Application Load Balancer)

| Direction | Protocol | Port | Source / Destination | Purpose |
|---|---|---|---|---|
| Inbound | TCP | 443 | 0.0.0.0/0 (and ::/0) | HTTPS from users |
| Inbound | TCP | 80 | 0.0.0.0/0 (and ::/0) | HTTP, redirected to HTTPS |
| Outbound | TCP | 80 | `app-sg` | Forward to app instances |

## `app-sg` (EC2 application servers)

| Direction | Protocol | Port | Source / Destination | Purpose |
|---|---|---|---|---|
| Inbound | TCP | 80 | `alb-sg` | Traffic from ALB only (Nginx) |
| Outbound | TCP | 443 | 0.0.0.0/0 | Package repos, SSM endpoints, APIs (via NAT) |
| Outbound | TCP | 80 | 0.0.0.0/0 | OS package mirrors (via NAT) |

**No inbound port 22.** Use SSM Session Manager. Port 3000 (Node.js) is **not** exposed. Nginx proxies to `127.0.0.1:3000` on the same host.

## CLI

```bash
ALB_SG=$(aws ec2 create-security-group --group-name alb-sg --description "ALB" --vpc-id $VPC_ID --query GroupId --output text)
APP_SG=$(aws ec2 create-security-group --group-name app-sg --description "App servers" --vpc-id $VPC_ID --query GroupId --output text)

aws ec2 authorize-security-group-ingress --group-id $ALB_SG --protocol tcp --port 443 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $ALB_SG --protocol tcp --port 80  --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $APP_SG --protocol tcp --port 80 --source-group $ALB_SG
```

## Hardening notes

- Never use `0.0.0.0/0` on app or database tiers.
- If SSH is ever required temporarily, restrict to your `/32` and remove it afterwards.
- Review with **VPC Reachability Analyzer** (ALB → instance on port 80).
- Consider adding AWS WAF to the ALB for rate limiting and managed rule sets.
