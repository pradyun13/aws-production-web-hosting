# Application Load Balancer Configuration

## Load balancer

| Setting | Value |
|---|---|
| Name | `prod-alb` |
| Scheme | Internet-facing |
| IP type | IPv4 |
| VPC | `prod-vpc` |
| Subnets | `public-a`, `public-b` |
| Security group | `alb-sg` |
| Idle timeout | 60 s (raise for long-running requests/WebSockets) |

## Target group

| Setting | Value |
|---|---|
| Name | `app-tg` |
| Target type | Instance |
| Protocol / Port | HTTP : 80 (Nginx) |
| Health check protocol | HTTP |
| Health check path | `/health` |
| Success codes | `200` |
| Interval / timeout | 15 s / 5 s |
| Healthy / unhealthy threshold | 2 / 3 |
| Deregistration delay | 30 s |

## Listeners

| Listener | Action |
|---|---|
| HTTP :80 | Redirect to HTTPS :443 (301) |
| HTTPS :443 | Forward to `app-tg`; ACM certificate; policy `ELBSecurityPolicy-TLS13-1-2-2021-06` |

## CLI

```bash
ALB_ARN=$(aws elbv2 create-load-balancer --name prod-alb --subnets $PUB_A $PUB_B \
  --security-groups $ALB_SG --scheme internet-facing --type application \
  --query 'LoadBalancers[0].LoadBalancerArn' --output text)

TG_ARN=$(aws elbv2 create-target-group --name app-tg --protocol HTTP --port 80 --vpc-id $VPC_ID \
  --health-check-path /health --health-check-interval-seconds 15 \
  --healthy-threshold-count 2 --unhealthy-threshold-count 3 \
  --query 'TargetGroups[0].TargetGroupArn' --output text)

aws elbv2 register-targets --target-group-arn $TG_ARN --targets Id=i-aaaa Id=i-bbbb

# HTTPS listener
aws elbv2 create-listener --load-balancer-arn $ALB_ARN --protocol HTTPS --port 443 \
  --certificates CertificateArn=$CERT_ARN \
  --ssl-policy ELBSecurityPolicy-TLS13-1-2-2021-06 \
  --default-actions Type=forward,TargetGroupArn=$TG_ARN

# HTTP -> HTTPS redirect
aws elbv2 create-listener --load-balancer-arn $ALB_ARN --protocol HTTP --port 80 \
  --default-actions 'Type=redirect,RedirectConfig={Protocol=HTTPS,Port=443,StatusCode=HTTP_301}'
```

## Verify

```bash
aws elbv2 describe-target-health --target-group-arn $TG_ARN
curl -I http://application.example.com    # 301 -> https
curl -I https://application.example.com   # 200
```

## Notes

- Nginx trusts `X-Forwarded-Proto` / `X-Forwarded-For` set by the ALB (see `nginx/reverse-proxy.conf`).
- Enable **access logs** to S3 for auditing and troubleshooting 5xx errors.
- Enable **deletion protection** in production.
