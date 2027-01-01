output "network_mode" {
  description = "Active Lightsail network mode."
  value       = var.network_mode
}

output "lightsail_instance_name" {
  description = "Lightsail instance name."
  value       = aws_lightsail_instance.app.name
}

output "lightsail_bundle_id" {
  description = "Active Lightsail bundle ID."
  value       = local.bundle_id
}

output "lightsail_static_ip" {
  description = "Static IPv4 address (present only when network_mode = 'ipv4')."
  value       = var.network_mode == "ipv4" ? aws_lightsail_static_ip.app[0].ip_address : null
}

output "lightsail_ipv6_addresses" {
  description = "Assigned IPv6 addresses."
  value       = aws_lightsail_instance.app.ipv6_addresses
}

output "vault_bucket_name" {
  description = "Private encrypted S3 vault bucket name."
  value       = aws_s3_bucket.vault.bucket
}

output "vault_iam_user_name" {
  description = "Least-privilege IAM user name for presigned URLs and nightly backups."
  value       = aws_iam_user.vault_app.name
}
