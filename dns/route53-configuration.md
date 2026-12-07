# Route 53 Configuration

## Hosted zone

| Item | Value |
|---|---|
| Domain | `example.com` |
| Type | Public hosted zone |

If the domain is registered elsewhere, copy the four NS values from the hosted zone into the registrar's nameserver settings. Propagation can take up to 48 h (usually much less).

## Records

| Name | Type | Value | Notes |
|---|---|---|---|
| `application.example.com` | A | Alias → `prod-alb-xxxx.us-east-1.elb.amazonaws.com` | Alias to ALB, no extra charge for queries |
| `application.example.com` | AAAA | Alias → ALB | Only if the ALB is dual-stack |
| `_xxxx.application.example.com` | CNAME | `_yyyy.acm-validations.aws.` | ACM DNS validation, keep permanently |

Use an **Alias** record (not a CNAME) for the zone apex and for ALB targets. Enable *Evaluate target health* for failover setups.

## CLI

```bash
ZONE_ID=$(aws route53 list-hosted-zones-by-name --dns-name example.com --query 'HostedZones[0].Id' --output text)

ALB_DNS=$(aws elbv2 describe-load-balancers --names prod-alb --query 'LoadBalancers[0].DNSName' --output text)
ALB_ZONE=$(aws elbv2 describe-load-balancers --names prod-alb --query 'LoadBalancers[0].CanonicalHostedZoneId' --output text)

cat > change.json <<EOF
{
  "Changes": [{
    "Action": "UPSERT",
    "ResourceRecordSet": {
      "Name": "application.example.com",
      "Type": "A",
      "AliasTarget": {
        "HostedZoneId": "$ALB_ZONE",
        "DNSName": "$ALB_DNS",
        "EvaluateTargetHealth": true
      }
    }
  }]
}
EOF
aws route53 change-resource-record-sets --hosted-zone-id $ZONE_ID --change-batch file://change.json
```

## Verify

```bash
dig +short application.example.com
dig NS example.com +short
nslookup application.example.com 8.8.8.8
```

Expect the ALB's public IPs (they change; never hard-code them).

## Notes

- Lower TTLs (60 s) before migrations; raise afterwards.
- For multi-region, use latency or failover routing with health checks.
- Enable query logging and DNSSEC for production zones if required.
