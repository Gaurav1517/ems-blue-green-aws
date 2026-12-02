output "app_url" {
  value = "https://${local.app_domain}"
}

output "rds_endpoint" {
  value = module.database.address
}

output "rds_master_secret_arn" {
  value = module.database.master_secret_arn
}

output "artifacts_bucket" {
  value = module.storage.artifacts_bucket
}

output "frontend_bucket" {
  value = module.storage.frontend_bucket
}

# The workflows build this from the AWS_ACCOUNT_ID variable and find the
# listener / distribution by name, so nothing here has to be copied into GitHub.
output "deploy_role_arn" {
  value = module.github_oidc.role_arn
}
