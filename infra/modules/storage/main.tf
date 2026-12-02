resource "aws_s3_bucket" "this" {
  for_each = toset(["artifacts", "frontend"])

  bucket        = "${var.project}-${each.key}-${var.account_id}"
  force_destroy = true # lab only: lets destroy remove a non-empty bucket

  tags = { Name = "${var.project}-${each.key}-${var.account_id}" }
}

resource "aws_s3_bucket_public_access_block" "this" {
  for_each = aws_s3_bucket.this

  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "this" {
  for_each = aws_s3_bucket.this

  bucket = each.value.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
