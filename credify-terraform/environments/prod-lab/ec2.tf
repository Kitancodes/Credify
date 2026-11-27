# ============================================================
# CREDIFY TEST INSTANCE (management subnet, Session Manager only)
# Used to load the schema/seed data and run the load test from
# inside the VPC (manual 8.3). No SSH key, no public IP.
# ============================================================

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

resource "aws_iam_role" "test_instance" {
  name = "olakitan-credify-prod-management-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-management-ec2-role"
  })
}

resource "aws_iam_role_policy_attachment" "test_instance_ssm" {
  role       = aws_iam_role.test_instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Read the starter-kit files we upload below, and the DB passwords (to load data)
resource "aws_iam_role_policy" "test_instance_access" {
  name = "olakitan-credify-prod-test-instance-access"
  role = aws_iam_role.test_instance.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadToolkit"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:ListBucket"]
        Resource = [aws_s3_bucket.credify["backup_exports"].arn, "${aws_s3_bucket.credify["backup_exports"].arn}/toolkit/*"]
      },
      {
        Sid    = "ReadDbSecrets"
        Effect = "Allow"
        Action = ["secretsmanager:GetSecretValue"]
        Resource = [
          aws_secretsmanager_secret.postgres.arn,
          aws_db_instance.mariadb.master_user_secret[0].secret_arn,
          aws_db_instance.erp.master_user_secret[0].secret_arn
        ]
      }
    ]
  })
}

resource "aws_iam_instance_profile" "test_instance" {
  name = "olakitan-credify-prod-management-profile"
  role = aws_iam_role.test_instance.name

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-management-profile"
  })
}

resource "aws_instance" "test" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.test_instance_type
  subnet_id                   = aws_subnet.this["management"].id
  vpc_security_group_ids      = [aws_security_group.management.id]
  iam_instance_profile        = aws_iam_instance_profile.test_instance.name
  associate_public_ip_address = false
  monitoring                  = true

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2 only
  }

  root_block_device {
    volume_size           = 10
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  user_data = <<-USERDATA
    #!/bin/bash
    dnf install -y postgresql15 mariadb105 nodejs jq
  USERDATA

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-management-instance"
    Role = "Management"
  })

  depends_on = [
    aws_nat_gateway.credify,
    aws_iam_role_policy_attachment.test_instance_ssm,
    aws_vpc_security_group_egress_rule.management_https
  ]
}

# Copy the SQL scripts and the load test into S3 so the instance can fetch them:
#   aws s3 cp s3://<backup_exports bucket>/toolkit/ ~/kit --recursive
locals {
  kit_root  = "${path.module}/../../.."
  kit_files = setunion(fileset(local.kit_root, "db/**/*.sql"), toset(["tools/loadtest.js"]))
}

resource "aws_s3_object" "toolkit" {
  for_each = local.kit_files

  bucket = aws_s3_bucket.credify["backup_exports"].id
  key    = "toolkit/${each.value}"
  source = "${local.kit_root}/${each.value}"
  etag   = filemd5("${local.kit_root}/${each.value}")
}
