# ============================================================
# CREDIFY SECURITY GROUPS
# ============================================================

# 1. Application Load Balancer
resource "aws_security_group" "alb" {
  name        = "credify-prod-alb-sg"
  description = "Security group for Credify application load balancer"
  vpc_id      = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-alb-sg"
  })
}

# 2. API service
resource "aws_security_group" "api" {
  name        = "credify-prod-api-sg"
  description = "Security group for Credify Node.js API"
  vpc_id      = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-api-sg"
  })
}

# 3. LMS service
resource "aws_security_group" "lms" {
  name        = "credify-prod-lms-sg"
  description = "Security group for Credify loan management service"
  vpc_id      = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-lms-sg"
  })
}

# 4. ERP service
resource "aws_security_group" "erp" {
  name        = "credify-prod-erp-sg"
  description = "Security group for Credify Odoo ERP"
  vpc_id      = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-erp-sg"
  })
}

# 5. Core PostgreSQL database
resource "aws_security_group" "postgres" {
  name        = "credify-prod-postgres-sg"
  description = "Security group for Credify core PostgreSQL database"
  vpc_id      = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-postgres-sg"
  })
}

# 6. LMS MariaDB database
resource "aws_security_group" "mariadb" {
  name        = "credify-prod-mariadb-sg"
  description = "Security group for Credify LMS MariaDB database"
  vpc_id      = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-mariadb-sg"
  })
}

# 7. Management test instance
resource "aws_security_group" "management" {
  name        = "credify-prod-management-sg"
  description = "Security group for Credify management test instance"
  vpc_id      = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-management-sg"
  })
}

# ============================================================
# INBOUND RULES
# ============================================================

# API receives traffic from the ALB on port 3000
resource "aws_vpc_security_group_ingress_rule" "api_from_alb" {
  security_group_id            = aws_security_group.api.id
  referenced_security_group_id = aws_security_group.alb.id

  ip_protocol = "tcp"
  from_port   = 3000
  to_port     = 3000

  description = "Allow API traffic from ALB"
}

# LMS receives traffic from API on port 4000
resource "aws_vpc_security_group_ingress_rule" "lms_from_api" {
  security_group_id            = aws_security_group.lms.id
  referenced_security_group_id = aws_security_group.api.id

  ip_protocol = "tcp"
  from_port   = 4000
  to_port     = 4000

  description = "Allow LMS traffic from API"
}

# ERP receives traffic from API on port 8069
resource "aws_vpc_security_group_ingress_rule" "erp_from_api" {
  security_group_id            = aws_security_group.erp.id
  referenced_security_group_id = aws_security_group.api.id

  ip_protocol = "tcp"
  from_port   = 8069
  to_port     = 8069

  description = "Allow Odoo traffic from API"
}

# PostgreSQL receives traffic from API on port 5432
resource "aws_vpc_security_group_ingress_rule" "postgres_from_api" {
  security_group_id            = aws_security_group.postgres.id
  referenced_security_group_id = aws_security_group.api.id

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432

  description = "Allow PostgreSQL traffic from API"
}

# PostgreSQL also receives traffic from ERP
resource "aws_vpc_security_group_ingress_rule" "postgres_from_erp" {
  security_group_id            = aws_security_group.postgres.id
  referenced_security_group_id = aws_security_group.erp.id

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432

  description = "Allow PostgreSQL traffic from ERP"
}

# MariaDB receives traffic from LMS on port 3306
resource "aws_vpc_security_group_ingress_rule" "mariadb_from_lms" {
  security_group_id            = aws_security_group.mariadb.id
  referenced_security_group_id = aws_security_group.lms.id

  ip_protocol = "tcp"
  from_port   = 3306
  to_port     = 3306

  description = "Allow MariaDB traffic from LMS"
}

# ============================================================
# EGRESS RULES
# ============================================================

# ALB can forward traffic to the API
resource "aws_vpc_security_group_egress_rule" "alb_to_api" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.api.id

  ip_protocol = "tcp"
  from_port   = 3000
  to_port     = 3000

  description = "Forward ALB traffic to API"
}

# API can call LMS
resource "aws_vpc_security_group_egress_rule" "api_to_lms" {
  security_group_id            = aws_security_group.api.id
  referenced_security_group_id = aws_security_group.lms.id

  ip_protocol = "tcp"
  from_port   = 4000
  to_port     = 4000

  description = "Allow API to call LMS"
}

# API can call ERP
resource "aws_vpc_security_group_egress_rule" "api_to_erp" {
  security_group_id            = aws_security_group.api.id
  referenced_security_group_id = aws_security_group.erp.id

  ip_protocol = "tcp"
  from_port   = 8069
  to_port     = 8069

  description = "Allow API to call ERP"
}

# API can connect to PostgreSQL
resource "aws_vpc_security_group_egress_rule" "api_to_postgres" {
  security_group_id            = aws_security_group.api.id
  referenced_security_group_id = aws_security_group.postgres.id

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432

  description = "Allow API to connect to PostgreSQL"
}

# ERP can connect to PostgreSQL
resource "aws_vpc_security_group_egress_rule" "erp_to_postgres" {
  security_group_id            = aws_security_group.erp.id
  referenced_security_group_id = aws_security_group.postgres.id

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432

  description = "Allow ERP to connect to PostgreSQL"
}

# LMS can connect to MariaDB
resource "aws_vpc_security_group_egress_rule" "lms_to_mariadb" {
  security_group_id            = aws_security_group.lms.id
  referenced_security_group_id = aws_security_group.mariadb.id

  ip_protocol = "tcp"
  from_port   = 3306
  to_port     = 3306

  description = "Allow LMS to connect to MariaDB"
}
# ============================================================
# ADDED RULES (gap fixes) - all new rules, nothing existing changed
# ============================================================

# CloudFront origin-facing IP ranges (AWS managed prefix list)
data "aws_ec2_managed_prefix_list" "cloudfront" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

# --- ALB inbound: port 80 only from CloudFront and the test instance (manual 8.3) ---
resource "aws_vpc_security_group_ingress_rule" "alb_from_cloudfront" {
  security_group_id = aws_security_group.alb.id
  prefix_list_id    = data.aws_ec2_managed_prefix_list.cloudfront.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  description       = "HTTP from CloudFront only"
}

resource "aws_vpc_security_group_ingress_rule" "alb_from_management" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.management.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  description                  = "HTTP from the test instance security group"
}

# The ALB is internet-facing, so the test instance reaches it through the NAT
# gateway and arrives from the NAT's public IP. This /32 is that path.
resource "aws_vpc_security_group_ingress_rule" "alb_from_nat" {
  count = var.enable_nat_gateway ? 1 : 0

  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "${aws_eip.nat[0].public_ip}/32"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  description       = "HTTP from the test instance via the NAT gateway IP"
}

# --- ALB can reach Odoo; Odoo accepts the ALB ---
resource "aws_vpc_security_group_egress_rule" "alb_to_erp" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.erp.id
  ip_protocol                  = "tcp"
  from_port                    = 8069
  to_port                      = 8069
  description                  = "ALB to Odoo login page only (manual evidence stage 7)"
}

resource "aws_vpc_security_group_ingress_rule" "erp_from_alb" {
  security_group_id            = aws_security_group.erp.id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 8069
  to_port                      = 8069
  description                  = "Odoo login page from ALB only (manual evidence stage 7)"
}

# --- Containers need HTTPS out (via NAT/S3 endpoint) to pull images,
#     read Secrets Manager and write CloudWatch logs ---
resource "aws_vpc_security_group_egress_rule" "https_out" {
  for_each = {
    api = aws_security_group.api.id
    lms = aws_security_group.lms.id
    erp = aws_security_group.erp.id
  }

  security_group_id = each.value
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "HTTPS to ECR, Secrets Manager, CloudWatch and S3"
}

# --- Test instance: Session Manager, package installs, data load, load test ---
resource "aws_vpc_security_group_egress_rule" "management_https" {
  security_group_id = aws_security_group.management.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "HTTPS for Session Manager, dnf and S3"

  tags = merge(local.common_tags, {
    Name = "credify-management-https-egress"
  })
}

resource "aws_vpc_security_group_egress_rule" "management_http" {
  security_group_id = aws_security_group.management.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  description       = "HTTP to the ALB (load test) and package mirrors"
}

resource "aws_vpc_security_group_egress_rule" "management_to_postgres" {
  security_group_id            = aws_security_group.management.id
  referenced_security_group_id = aws_security_group.postgres.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "Load schema and seed data into PostgreSQL"
}

resource "aws_vpc_security_group_egress_rule" "management_to_mariadb" {
  security_group_id            = aws_security_group.management.id
  referenced_security_group_id = aws_security_group.mariadb.id
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  description                  = "Load schema and seed data into MariaDB"
}

resource "aws_vpc_security_group_egress_rule" "management_to_lms" {
  security_group_id            = aws_security_group.management.id
  referenced_security_group_id = aws_security_group.lms.id
  ip_protocol                  = "tcp"
  from_port                    = 4000
  to_port                      = 4000
  description                  = "curl the LMS /health for evidence"
}

resource "aws_vpc_security_group_ingress_rule" "postgres_from_management" {
  security_group_id            = aws_security_group.postgres.id
  referenced_security_group_id = aws_security_group.management.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  description                  = "Allow data load from the test instance"
}

resource "aws_vpc_security_group_ingress_rule" "mariadb_from_management" {
  security_group_id            = aws_security_group.mariadb.id
  referenced_security_group_id = aws_security_group.management.id
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  description                  = "Allow data load from the test instance"
}

resource "aws_vpc_security_group_ingress_rule" "lms_from_management" {
  security_group_id            = aws_security_group.lms.id
  referenced_security_group_id = aws_security_group.management.id
  ip_protocol                  = "tcp"
  from_port                    = 4000
  to_port                      = 4000
  description                  = "Allow LMS /health check from the test instance"
}
