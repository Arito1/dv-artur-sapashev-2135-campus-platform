resource "aws_s3_bucket" "this" {
  for_each      = toset(["backups", "uploads"])
  bucket        = "${var.prefix}-${each.key}-${local.account_id}"
  force_destroy = true # course project: terraform destroy must leave nothing behind
}

resource "aws_s3_bucket_public_access_block" "this" {
  for_each                = aws_s3_bucket.this
  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id
  versioning_configuration {
    status = "Enabled"
  }
}

# Variant backup_retention_days = 30
resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  bucket     = aws_s3_bucket.this["backups"].id
  depends_on = [aws_s3_bucket_versioning.this]

  rule {
    id     = "${var.prefix}-expire-backups"
    status = "Enabled"
    filter {
      prefix = "mysql/"
    }
    expiration {
      days = var.backup_retention_days
    }
    noncurrent_version_expiration {
      noncurrent_days = 1
    }
  }
}

resource "aws_ecr_repository" "app" {
  name                 = "${var.prefix}-app"
  image_tag_mutability = "IMMUTABLE" # a tag always means the same image
  force_delete         = true
  image_scanning_configuration {
    scan_on_push = true
  }
}

# Pod logs, shipped by Fluent Bit.
resource "aws_cloudwatch_log_group" "pods" {
  name              = "/${var.prefix}/pods"
  retention_in_days = var.log_retention_days
}
