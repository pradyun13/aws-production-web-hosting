# Production-Grade AWS Web Hosting & Infrastructure

Production-grade AWS web hosting architecture using **EC2, VPC, Application Load Balancer, Route 53, ACM (SSL/TLS), Nginx and PM2**.

> **Note:** This repository documents the architecture, configuration and operational runbooks for hosting a Node.js web application on AWS. Replace placeholders (`example.com`, account IDs, resource IDs) with your own values. Where a section says *"Adjust to your build"*, edit it so the repo reflects exactly what you deployed.

---

## Table of Contents

1. [Project Overview](#1-project-overview)
2. [Architecture](#2-architecture)
3. [AWS Services](#3-aws-services)
4. [Network Design](#4-network-design)
5. [Traffic Flow](#5-traffic-flow)
6. [Security](#6-security)
7. [Deployment](#7-deployment)
8. [Troubleshooting](#8-troubleshooting)
9. [Cost Considerations](#9-cost-considerations)
10. [Cleanup](#10-cleanup)
11. [Repository Structure](#repository-structure)

---

## 1. Project Overview

**Problem:** Running a web app on a single public EC2 instance means no TLS termination strategy, no high availability, a publicly exposed server, and downtime on every deploy or instance failure.

**Solution:** A layered AWS architecture that separates concerns:

| Concern | Solution |
|---|---|
| Name resolution | Route 53 alias record to the ALB |
| HTTPS / certificates | ACM certificate terminated at the ALB (auto-renewing) |
| Load balancing & health checks | Application Load Balancer across 2 Availability Zones |
| Network isolation | VPC with public subnets (ALB, NAT) and private subnets (app servers) |
| Reverse proxy | Nginx on each EC2 instance (gzip, headers, buffering, static caching) |
| Process management | PM2 keeps the Node.js app alive, restarts on crash, restarts on boot |
| Access control | Chained security groups, no public SSH (SSM Session Manager) |

**Skills demonstrated:** VPC design, routing, security groups, ALB target groups and health checks, DNS, TLS, Linux service management, reverse proxy configuration and production troubleshooting.

---

## 2. Architecture

![Architecture Diagram](architecture/architecture-diagram.png)

```
                         ┌──────────────┐
          User ────────▶ │   Route 53   │  application.example.com (A / Alias)
                         └──────┬───────┘
                                │
┌───────────────────────────────▼──────────────────────────────────┐
│ VPC 10.0.0.0/16                                                  │
│                                                                  │
│  ┌─ Public subnets (AZ-a, AZ-b) ───────────────────────────────┐ │
│  │   Internet Gateway ─▶ Application Load Balancer (:443/:80)  │ │
│  │                       ACM certificate (TLS termination)     │ │
│  │   NAT Gateway (outbound only for private subnets)           │ │
│  └───────────────────────────┬─────────────────────────────────┘ │
│                              │ HTTP :80 (alb-sg → app-sg)        │
│  ┌─ Private subnets (AZ-a, AZ-b) ──────────────────────────────┐ │
│  │   EC2 (Nginx :80 ─▶ PM2 ─▶ Node.js :3000)  × 2              │ │
│  └─────────────────────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────┘
```

> **Important:** If your EC2 instances are in **public** subnets, redraw the diagram and update the Network Design section accordingly. The diagram must match what you actually built. See [`architecture/`](architecture/) for the request-flow diagram.

---

## 3. AWS Services

| Service | Role in this project |
|---|---|
| **Amazon VPC** | Isolated network, 2 AZs, public + private subnets |
| **EC2** | Application servers running Nginx + PM2 + Node.js |
| **Application Load Balancer** | HTTPS termination, HTTP→HTTPS redirect, health-checked routing |
| **Route 53** | DNS hosted zone, alias A record to ALB |
| **AWS Certificate Manager (ACM)** | Free, auto-renewing public TLS certificate (DNS validation) |
| **NAT Gateway** | Outbound internet for private instances (package installs, updates) |
| **Internet Gateway** | Inbound/outbound path for public subnets |
| **IAM / SSM Session Manager** | Shell access without opening port 22 |
| **CloudWatch** | ALB metrics, instance metrics, log collection (optional agent) |

Details: [`infrastructure/`](infrastructure/)

---

## 4. Network Design

| Component | Value |
|---|---|
| VPC CIDR | `10.0.0.0/16` |
| Public subnet A | `10.0.1.0/24` (AZ-a) – ALB, NAT Gateway |
| Public subnet B | `10.0.2.0/24` (AZ-b) – ALB |
| Private subnet A | `10.0.11.0/24` (AZ-a) – EC2 |
| Private subnet B | `10.0.12.0/24` (AZ-b) – EC2 |

**Routing**

| Route table | Destination | Target |
|---|---|---|
| Public | `10.0.0.0/16` | local |
| Public | `0.0.0.0/0` | Internet Gateway |
| Private | `10.0.0.0/16` | local |
| Private | `0.0.0.0/0` | NAT Gateway |

Full walkthrough: [`infrastructure/vpc-configuration.md`](infrastructure/vpc-configuration.md)

---

## 5. Traffic Flow

![Request Flow](architecture/request-flow.png)

1. User requests `application.example.com`.
2. **Route 53** resolves the domain to the ALB (alias record).
3. The request reaches the **Application Load Balancer** on port 443; ACM certificate terminates TLS.
4. ALB forwards traffic to **healthy EC2 targets** (health check: `GET /health`).
5. **Nginx** reverse proxy on the instance forwards the request to `127.0.0.1:3000`.
6. **PM2** manages the Node.js application process that handles the request.
7. The application response returns through Nginx → ALB → user.

---

## 6. Security

- **Security group chaining:** Internet → `alb-sg` (443/80) → `app-sg` (80 from `alb-sg` only). App instances are not reachable directly from the internet.
- **HTTPS everywhere:** ALB listener on 443 with `ELBSecurityPolicy-TLS13-1-2-2021-06`; port 80 redirects to 443 (HTTP 301).
- **No public SSH:** Access via SSM Session Manager; port 22 is closed.
- **Private subnets:** App servers have no public IPs.
- **Least privilege IAM:** Instance role limited to `AmazonSSMManagedInstanceCore` (+ CloudWatch agent policy if used).
- **Hardening:** Nginx `server_tokens off`, security headers, IMDSv2 required, EBS encryption enabled, OS patching via SSM Patch Manager.

Details: [`infrastructure/security-groups.md`](infrastructure/security-groups.md), [`ssl/ssl-configuration.md`](ssl/ssl-configuration.md)

---

## 7. Deployment

| Layer | Tool | Docs / files |
|---|---|---|
| Reverse proxy | Nginx (Apache alternative documented) | [`nginx/reverse-proxy.conf`](nginx/reverse-proxy.conf), [`nginx/nginx-setup.sh`](nginx/nginx-setup.sh) |
| Process manager | PM2 | [`deployment/pm2-configuration.md`](deployment/pm2-configuration.md) |
| App rollout | Git pull + PM2 reload (zero downtime) | [`deployment/application-deployment.md`](deployment/application-deployment.md) |

Quick start on a fresh instance:

```bash
sudo bash nginx/nginx-setup.sh
# then deploy the app per deployment/application-deployment.md
```

---

## 8. Troubleshooting

Common failures and fixes are documented in [`troubleshooting/common-issues.md`](troubleshooting/common-issues.md):

| Symptom | Likely area |
|---|---|
| Domain doesn't resolve | Route 53 records, NS delegation, TTL |
| Certificate stuck in *Pending validation* | Missing CNAME validation record |
| `502 Bad Gateway` | Nginx → app port mismatch, PM2 process down |
| `503 Service Unavailable` | No healthy targets in target group |
| `504 Gateway Timeout` | Security group / app slow / idle timeout |
| Targets *unhealthy* | Health check path/port/matcher, SG rules |
| Instance can't reach internet | Missing NAT route |

---

## 9. Cost Considerations

Approximate **us-east-1 on-demand** prices (verify at the [AWS Pricing Calculator](https://calculator.aws/) – prices change by region and over time):

| Resource | Approx. monthly cost | Notes |
|---|---|---|
| EC2 `t3.micro` × 2 | ~$15 | Savings Plans / Reserved reduce cost |
| Application Load Balancer | ~$16–20 + LCU usage | Billed hourly + per LCU |
| NAT Gateway | ~$33 + $0.045/GB | **Often the biggest surprise.** One NAT per AZ doubles it |
| Route 53 hosted zone | $0.50 + queries | |
| ACM public certificate | Free | |
| EBS gp3 (2 × 20 GB) | ~$3 | |
| Public IPv4 addresses | ~$3.65 each | Charged since Feb 2024 (ALB, NAT use them) |

**Cost-saving options:** single NAT Gateway for non-prod, NAT instance or VPC endpoints (S3/SSM) for dev, stop non-prod instances out of hours, right-size with Compute Optimizer, set up AWS Budgets alerts.

---

## 10. Cleanup

Delete in this order to avoid dependency errors and lingering charges:

1. Route 53 records (alias A, ACM validation CNAME); delete hosted zone if no longer needed
2. ALB listeners → ALB → target group
3. EC2 instances (confirm EBS volumes are deleted on termination)
4. NAT Gateway, then **release the Elastic IP**
5. Internet Gateway (detach, then delete)
6. Route table associations and custom route tables
7. Subnets
8. Security groups (`app-sg` before `alb-sg`)
9. VPC
10. ACM certificate (only after the ALB listener no longer uses it)

Verify in **Billing → Cost Explorer** and **VPC → Elastic IPs** that nothing remains. CLI cleanup commands are in [`infrastructure/vpc-configuration.md`](infrastructure/vpc-configuration.md#cleanup-cli).

---

## Repository Structure

```
aws-production-web-hosting/
├── README.md
├── architecture/        # Architecture + request-flow diagrams
├── infrastructure/      # VPC, security groups, EC2, ALB
├── nginx/               # Reverse proxy config + setup script
├── ssl/                 # ACM / TLS configuration
├── dns/                 # Route 53 configuration
├── deployment/          # App deployment + PM2
├── troubleshooting/     # Common issues & fixes
└── screenshots/         # Evidence of the working deployment
```

## License

MIT
