# Get the AWS account ID for globally unique bucket names
data "aws_caller_identity" "current" {}

# Define the S3 buckets
locals {
  s3_buckets = {
    documents = {
      name    = "olakitan-credify-prod-documents"
      purpose = "Customer documents and application uploads"
    }

    logs = {
      name    = "olakitan-credify-prod-logs"
      purpose = "Application logs and audit records"
    }

    backup_exports = {
      name    = "olakitan-credify-prod-backup-exports"
      purpose = "Exported backup files and archived data"
    }
  }

  s3_bucket_names = {
    for key, bucket in local.s3_buckets :
    key => "${bucket.name}-${data.aws_caller_identity.current.account_id}-${var.aws_region}"
  }
}

# Create the S3 buckets
resource "aws_s3_bucket" "credify" {
  for_each = local.s3_bucket_names

  bucket        = each.value
  force_destroy = false

  tags = merge(local.common_tags, {
    Name    = each.value
    Purpose = local.s3_buckets[each.key].purpose
  })
}

# Block all public access
resource "aws_s3_bucket_public_access_block" "credify" {
  for_each = aws_s3_bucket.credify

  bucket = each.value.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Enforce bucket-owner control of uploaded objects
resource "aws_s3_bucket_ownership_controls" "credify" {
  for_each = aws_s3_bucket.credify

  bucket = each.value.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Enable versioning for recovery of previous object versions
resource "aws_s3_bucket_versioning" "credify" {
  for_each = aws_s3_bucket.credify

  bucket = each.value.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Enable server-side encryption using AES-256
resource "aws_s3_bucket_server_side_encryption_configuration" "credify" {
  for_each = aws_s3_bucket.credify

  bucket = each.value.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Deny requests that do not use HTTPS
resource "aws_s3_bucket_policy" "credify" {
  for_each = aws_s3_bucket.credify

  bucket = each.value.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"

        Resource = [
          each.value.arn,
          "${each.value.arn}/*"
        ]

        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      }
    ]
  })
}