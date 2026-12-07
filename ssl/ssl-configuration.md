# SSL/TLS Configuration (AWS Certificate Manager)

TLS is **terminated at the Application Load Balancer** using a public ACM certificate. Traffic between the ALB and Nginx travels over HTTP inside private subnets. For end-to-end encryption/compliance, see [Optional: re-encrypt to the instance](#optional-re-encrypt-to-the-instance).

## 1. Request the certificate

Region must match the ALB (for CloudFront it must be `us-east-1`).

```bash
CERT_ARN=$(aws acm request-certificate \
  --domain-name application.example.com \
  --subject-alternative-names "*.example.com" \
  --validation-method DNS \
  --query CertificateArn --output text)
```

## 2. Validate via DNS

```bash
aws acm describe-certificate --certificate-arn $CERT_ARN \
  --query 'Certificate.DomainValidationOptions[].ResourceRecord'
```

Create the returned **CNAME** in Route 53 (console: *ACM → Create records in Route 53*). Status moves from `PENDING_VALIDATION` to `ISSUED` in a few minutes.

```bash
aws acm wait certificate-validated --certificate-arn $CERT_ARN
```

> Keep the validation CNAME in place; ACM uses it to **auto-renew** the certificate.

## 3. Attach to the ALB

Add the HTTPS :443 listener with the certificate and policy `ELBSecurityPolicy-TLS13-1-2-2021-06` (see [`alb-configuration.md`](../infrastructure/alb-configuration.md)).

## 4. HTTP → HTTPS redirect

Port 80 listener returns HTTP 301 to `https://#{host}:443/#{path}?#{query}`.

## 5. Verify

```bash
curl -vI https://application.example.com 2>&1 | grep -E "subject|issuer|expire|HTTP/"
openssl s_client -connect application.example.com:443 -servername application.example.com </dev/null 2>/dev/null | openssl x509 -noout -dates -subject -issuer
curl -I http://application.example.com   # expect 301
```

Optional external check: SSL Labs server test.

## Optional: re-encrypt to the instance

ACM certificates cannot be exported. For ALB → instance encryption, use a private/self-signed or Let's Encrypt certificate on Nginx (`listen 443 ssl`), set the target group protocol to HTTPS, and open 443 from `alb-sg` to `app-sg`. ALB does not validate backend certificates, so self-signed works.

## Common pitfalls

| Issue | Fix |
|---|---|
| Stuck `PENDING_VALIDATION` | CNAME missing/incorrect, or zone not delegated to Route 53 |
| Certificate not selectable in ALB | Region mismatch |
| Browser shows name mismatch | Certificate doesn't cover the hostname (add SAN) |
| Redirect loop | App redirects based on scheme; honour `X-Forwarded-Proto` |
