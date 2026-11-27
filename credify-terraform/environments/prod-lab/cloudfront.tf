# ============================================================
# CREDIFY CLOUDFRONT + FRONT END (manual 8.3 lab exception)
# - Browsers use HTTPS on the default cloudfront.net address
# - "/" serves the static dashboard from a private S3 bucket (OAC)
# - /api/*, /health, /web*, /websocket* go to the ALB on port 80
# ============================================================

data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_origin_request_policy" "all_viewer_except_host" {
  name = "Managed-AllViewerExceptHostHeader"
}

# Odoo builds redirects from the Host header, so /web* and /websocket* forward the viewer Host (CloudFront domain)
data "aws_cloudfront_origin_request_policy" "all_viewer" {
  name = "Managed-AllViewer"
}

# Private bucket for the static dashboard
resource "aws_s3_bucket" "frontend" {
  bucket        = "olakitan-credify-prod-frontend-${data.aws_caller_identity.current.account_id}-${var.aws_region}"
  force_destroy = true # lab: lets terraform destroy remove the two small files

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-frontend"
    Application = "frontend"
  })
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  bucket                  = aws_s3_bucket.frontend.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_cloudfront_origin_access_control" "frontend" {
  name                              = "olakitan-credify-frontend-oac"
  description                       = "CloudFront access to the Credify front-end bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "credify" {
  enabled             = true
  comment             = "olakitan-credify-prod (Group D, student 16)"
  default_root_object = "index.html"
  price_class         = "PriceClass_All"

  origin {
    origin_id                = "frontend-s3"
    domain_name              = aws_s3_bucket.frontend.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.frontend.id
  }

  origin {
    origin_id   = "alb"
    domain_name = aws_lb.credify.dns_name

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only" # lab exception: no domain/certificate
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Static dashboard
  default_cache_behavior {
    target_origin_id       = "frontend-s3"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = data.aws_cloudfront_cache_policy.optimized.id
  }

  # API and ERP paths go to the load balancer, never cached
  dynamic "ordered_cache_behavior" {
    for_each = ["/api/*", "/health", "/web*", "/websocket*"]

    content {
      path_pattern             = ordered_cache_behavior.value
      target_origin_id         = "alb"
      viewer_protocol_policy   = "redirect-to-https"
      allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
      cached_methods           = ["GET", "HEAD"]
      cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
      origin_request_policy_id = (
        startswith(ordered_cache_behavior.value, "/web")
        ? data.aws_cloudfront_origin_request_policy.all_viewer.id
        : data.aws_cloudfront_origin_request_policy.all_viewer_except_host.id
      )
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  # Attach the WAF created in waf.tf
  web_acl_id = aws_wafv2_web_acl.credify_cloudfront.arn

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-cdn"
  })
}

# Only this CloudFront distribution may read the front-end bucket
resource "aws_s3_bucket_policy" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowCloudFrontRead"
        Effect    = "Allow"
        Principal = { Service = "cloudfront.amazonaws.com" }
        Action    = "s3:GetObject"
        Resource  = "${aws_s3_bucket.frontend.arn}/*"
        Condition = {
          StringEquals = { "AWS:SourceArn" = aws_cloudfront_distribution.credify.arn }
        }
      },
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [aws_s3_bucket.frontend.arn, "${aws_s3_bucket.frontend.arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      }
    ]
  })

  depends_on = [aws_s3_bucket_public_access_block.frontend]
}

# Upload the dashboard. config.js is generated so CREDIFY_API points at CloudFront.
resource "aws_s3_object" "index" {
  bucket       = aws_s3_bucket.frontend.id
  key          = "index.html"
  source       = "${path.module}/../../../frontend/index.html"
  etag         = filemd5("${path.module}/../../../frontend/index.html")
  content_type = "text/html"
}

resource "aws_s3_object" "config" {
  bucket       = aws_s3_bucket.frontend.id
  key          = "config.js"
  content      = "window.CREDIFY_API = \"https://${aws_cloudfront_distribution.credify.domain_name}\";\n"
  content_type = "application/javascript"
}
