# EC2 Configuration

## Instance specification

| Setting | Value |
|---|---|
| Count | 2 (one per AZ) |
| AMI | Ubuntu Server 22.04 LTS or Amazon Linux 2023 |
| Instance type | `t3.micro` (dev/test) / `t3.small`+ (production) |
| Subnets | `private-a`, `private-b` |
| Public IP | Disabled |
| Security group | `app-sg` |
| IAM instance profile | `ec2-ssm-role` (`AmazonSSMManagedInstanceCore`) |
| Storage | 20 GB gp3, encrypted |
| Metadata | IMDSv2 required (`HttpTokens=required`) |
| Detailed monitoring | Optional |

## Launch (CLI)

```bash
aws ec2 run-instances \
  --image-id ami-xxxxxxxxxxxxxxxxx \
  --instance-type t3.micro \
  --subnet-id $PRIV_A \
  --security-group-ids $APP_SG \
  --iam-instance-profile Name=ec2-ssm-role \
  --metadata-options HttpTokens=required,HttpEndpoint=enabled \
  --block-device-mappings 'DeviceName=/dev/sda1,Ebs={VolumeSize=20,VolumeType=gp3,Encrypted=true}' \
  --user-data file://../nginx/nginx-setup.sh \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=app-a}]'
```

Repeat with `--subnet-id $PRIV_B` and `Name=app-b`.

## Access

```bash
aws ssm start-session --target i-xxxxxxxxxxxxxxxxx
```

## Post-launch checklist

- [ ] SSM shows the instance as *Online* (requires NAT route or SSM VPC endpoints)
- [ ] Nginx installed and enabled (`systemctl status nginx`)
- [ ] Node.js LTS installed, PM2 installed globally
- [ ] App listening on `127.0.0.1:3000`
- [ ] `curl -I http://localhost/health` returns `200`
- [ ] Instance registered in ALB target group and *healthy*

## Operational notes

- Keep instances **identical and replaceable**: no manual snapshots of state on the box.
- For scaling, convert this configuration into a Launch Template + Auto Scaling Group.
- Patch with SSM Patch Manager; reboot one AZ at a time.
