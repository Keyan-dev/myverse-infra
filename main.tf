locals {
  az = var.availability_zone != "" ? var.availability_zone : "${var.aws_region}a"

  default_bundle_id = var.network_mode == "ipv4" ? "nano_3_0" : "nano_ipv6_3_0"
  bundle_id         = var.lightsail_bundle_id_override != "" ? var.lightsail_bundle_id_override : local.default_bundle_id

  ip_address_type = var.network_mode == "ipv4" ? "dualstack" : "ipv6"
}

# ---------------------------------------------------------------------------
# Compute: AWS Lightsail Nano (no EC2 IPv4 surcharge, no EBS, no ALB, no NAT)
# ---------------------------------------------------------------------------

resource "aws_lightsail_instance" "app" {
  name              = "${var.project_name}-app"
  availability_zone = local.az
  blueprint_id      = var.lightsail_blueprint_id
  bundle_id         = local.bundle_id
  ip_address_type   = local.ip_address_type
  user_data         = file("${path.module}/scripts/bootstrap.sh")
}

resource "aws_lightsail_static_ip" "app" {
  count = var.network_mode == "ipv4" ? 1 : 0
  name  = "${var.project_name}-app-ip"
}

resource "aws_lightsail_static_ip_attachment" "app" {
  count          = var.network_mode == "ipv4" ? 1 : 0
  static_ip_name = aws_lightsail_static_ip.app[0].name
  instance_name  = aws_lightsail_instance.app.name
}

resource "aws_lightsail_instance_public_ports" "app" {
  instance_name = aws_lightsail_instance.app.name

  port_info {
    protocol  = "tcp"
    from_port = 80
    to_port   = 80
  }

  port_info {
    protocol  = "tcp"
    from_port = 443
    to_port   = 443
  }

  port_info {
    protocol  = "tcp"
    from_port = 22
    to_port   = 22
    cidrs     = var.ssh_allowed_cidrs
  }
}

# ---------------------------------------------------------------------------
# Private Encrypted Document Vault & Backup Bucket (Amazon S3)
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "vault" {
  bucket = var.vault_bucket_name
}

resource "aws_s3_bucket_ownership_controls" "vault" {
  bucket = aws_s3_bucket.vault.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "vault" {
  bucket = aws_s3_bucket.vault.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "vault" {
  bucket = aws_s3_bucket.vault.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "vault" {
  bucket = aws_s3_bucket.vault.id

  rule {
    id     = "abort-incomplete-multipart-uploads"
    status = "Enabled"

    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }

  rule {
    id     = "expire-old-backups"
    status = "Enabled"

    filter {
      prefix = "backups/"
    }

    expiration {
      days = var.backup_retention_days
    }
  }
}

# ---------------------------------------------------------------------------
# Least-Privilege IAM User (scoped strictly to the vault bucket)
# Note: Create access keys locally via AWS Console/CLI; NEVER store in git/state.
# ---------------------------------------------------------------------------

resource "aws_iam_user" "vault_app" {
  name = "${var.project_name}-vault-app"
}

resource "aws_iam_user_policy" "vault_app" {
  name = "${var.project_name}-vault-access"
  user = aws_iam_user.vault_app.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "VaultBucketList"
        Effect = "Allow"
        Action = [
          "s3:ListBucket"
        ]
        Resource = aws_s3_bucket.vault.arn
        Condition = {
          StringLike = {
            "s3:prefix" = ["vault/*", "backups/*"]
          }
        }
      },
      {
        Sid    = "VaultObjectReadWrite"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject"
        ]
        Resource = [
          "${aws_s3_bucket.vault.arn}/vault/*",
          "${aws_s3_bucket.vault.arn}/backups/*"
        ]
      }
    ]
  })
}
