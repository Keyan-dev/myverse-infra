variable "aws_region" {
  description = "AWS region for Lightsail and S3 vault."
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Prefix used for naming AWS resources."
  type        = string
  default     = "myverse"
}

variable "network_mode" {
  description = "Lightsail network mode: 'ipv4' ($5/mo bundle with static IPv4) or 'ipv6_only' ($3.50/mo bundle, stays under $5 even with 18% GST)."
  type        = string
  default     = "ipv4"

  validation {
    condition     = contains(["ipv4", "ipv6_only"], var.network_mode)
    error_message = "network_mode must be either 'ipv4' or 'ipv6_only'."
  }
}

variable "lightsail_blueprint_id" {
  description = "Lightsail OS blueprint ID."
  type        = string
  default     = "ubuntu_24_04"
}

variable "lightsail_bundle_id_override" {
  description = "Optional override for the Lightsail bundle ID."
  type        = string
  default     = ""
}

variable "availability_zone" {
  description = "Optional Lightsail availability zone override (defaults to <aws_region>a)."
  type        = string
  default     = ""
}

variable "ssh_allowed_cidrs" {
  description = "CIDR blocks allowed to SSH into Lightsail (restrict to your own IP /32)."
  type        = list(string)
  default     = ["127.0.0.1/32"]
}

variable "vault_bucket_name" {
  description = "Globally unique private S3 bucket name for MyVerse documents and encrypted backups."
  type        = string
}

variable "backup_retention_days" {
  description = "Days to keep nightly encrypted database backups in S3 backups/ prefix."
  type        = number
  default     = 30
}
