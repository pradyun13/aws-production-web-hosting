# Screenshots

Add real screenshots from **your** deployment. They prove the architecture was actually built.

| File | What to capture |
|---|---|
| `ec2-instances.png` | EC2 console: both instances *running*, in different AZs, no public IPv4 (if private) |
| `alb-target-groups.png` | Target group → Targets tab showing **healthy** status |
| `route53-records.png` | Hosted zone with the alias A record and ACM validation CNAME |
| `ssl-validation.png` | ACM certificate status **Issued**, plus browser padlock / `curl -vI` output |

Tips: blur account IDs and public IPs; use PNG; keep each under ~500 KB.
