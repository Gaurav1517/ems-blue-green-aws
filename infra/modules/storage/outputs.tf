output "artifacts_bucket" {
  value = aws_s3_bucket.this["artifacts"].id
}

output "frontend_bucket" {
  value = aws_s3_bucket.this["frontend"].id
}

output "frontend_bucket_arn" {
  value = aws_s3_bucket.this["frontend"].arn
}

# regional name: the global one breaks OAC on new buckets (AuthorizationHeaderMalformed)
output "frontend_bucket_domain" {
  value = aws_s3_bucket.this["frontend"].bucket_regional_domain_name
}
