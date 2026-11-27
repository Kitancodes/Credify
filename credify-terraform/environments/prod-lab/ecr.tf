# ECR repository for the Credify API
resource "aws_ecr_repository" "api" {
  name                 = "olakitan-credify-prod-api"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = false

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-api"
  })
}

# ECR repository for the Credify LMS
resource "aws_ecr_repository" "lms" {
  name                 = "olakitan-credify-prod-lms"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = false

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-lms"
  })
}