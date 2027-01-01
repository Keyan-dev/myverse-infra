# myverse-infra

AWS Terraform definitions for MyVerse targeting a **≤ $5/month** pre-tax envelope:

- **AWS Lightsail Nano** (`ubuntu_24_04`, 2 vCPU, 512 MB RAM, 20 GB SSD, 1 GB swap)
  - `network_mode = "ipv4"` (`nano_3_0`): **$5.00/mo flat** (static IPv4 included)
  - `network_mode = "ipv6_only"` (`nano_ipv6_3_0`): **$3.50/mo flat** (stays under $5 even after 18% GST in India when fronted by Cloudflare Free proxy)
- **Private Encrypted S3 Bucket** (`BlockPublicAccess` enabled, `AES256`, 30-day expiry on `backups/`)
- **Least-Privilege IAM User** (`myverse-vault-app`) scoped strictly to `vault/*` and `backups/*`
- **Avoided costs:** No RDS, no EC2 public IPv4 surcharge, no separate EBS, no ALB, no NAT Gateway, no Route 53 hosted zone.

## 1. Local Setup & Apply

```bash
export AWS_PROFILE=my_verse_deployer
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars locally (NEVER commit it) with your bucket name and your IP /32 for SSH

terraform init
terraform fmt -check
terraform validate
terraform plan
terraform apply
```

After `terraform apply`:
1. In **AWS Console -> IAM -> Users -> `myverse-vault-app` -> Security credentials**, create an access key and place `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` into your local `.env.local` (and `/opt/myverse/.env` on the server). **Never commit or paste keys into chat.**
2. Copy `scripts/backup.sh` to `/opt/myverse/scripts/backup.sh` (`chmod +x`), create `/opt/myverse/.backup_passphrase` (`chmod 600`), and copy `Caddyfile` to `/etc/caddy/Caddyfile` with `MYVERSE_DOMAIN` set to your hostname.

## 2. Cloudflare Free DNS ($0/mo — avoids Route 53)

1. Add your domain (or use a free DuckDNS subdomain) on **Cloudflare Free**.
2. **Plan A (`ipv4`):** Add an `A` record pointing `api.yourdomain.com` -> `lightsail_static_ip` output.
3. **Plan B (`ipv6_only`):** Add an `AAAA` record pointing `api.yourdomain.com` -> `lightsail_ipv6_addresses[0]`, and keep Cloudflare **Proxy (orange cloud)** ON so IPv4-only mobile networks can still reach your server.
4. Set SSL/TLS mode to **Full (strict)** once Caddy issues the Let's Encrypt certificate.

## 3. AWS $6/mo Billing Budget Alarm

In **AWS Console -> Billing and Cost Management -> Budgets -> Create budget**:
1. Choose **Cost budget** (Monthly, Recurring, **$6.00** USD).
2. Add alert thresholds at **80% ($4.80)** forecasted and **100% ($6.00)** actual to notify your email immediately if anything ever trends above budget.

## 4. Nightly Backup Restore Check

Decrypt and inspect a downloaded backup dump locally:

```bash
openssl enc -d -aes-256-cbc -pbkdf2 -pass file:/opt/myverse/.backup_passphrase \
  -in myverse-YYYYMMDDTHHMMSSZ.sql.gz.enc | gunzip > restore.sql
```
