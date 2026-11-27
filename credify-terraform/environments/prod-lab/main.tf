terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }

    # Added: generates the core PostgreSQL password (see rds.tf)
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region  = var.aws_region
  profile = var.aws_profile

  # Added: apply the mandatory tags (manual 7.5) to EVERY taggable resource,
  # including security group rules and S3 objects that have no tags block.
  default_tags {
    tags = local.common_tags
  }
}

# Discover available Availability Zones
data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(
    data.aws_availability_zones.available.names,
    0,
    2
  )

  common_tags = {
    Project       = "Credify"
    Environment   = "Production-Lab"
    StudentNumber = "16"
    Group         = "D"
    ManagedBy     = "Terraform"
    CostCentre    = "Credify-Capstone"

    # Added: remaining mandatory tag keys from manual section 7.5
    Application        = "shared" # overridden per service: core-api, lms, erp, frontend
    BusinessUnit       = "Lending"
    Owner              = "Olakitan"
    DataClassification = "Confidential"
  }

  subnets = {
    public_a = {
      cidr_block = "10.116.0.0/24"
      az_index   = 0
      tier       = "public"
      name       = "public-a"
    }

    public_b = {
      cidr_block = "10.116.1.0/24"
      az_index   = 1
      tier       = "public"
      name       = "public-b"
    }

    app_a = {
      cidr_block = "10.116.10.0/24"
      az_index   = 0
      tier       = "application"
      name       = "app-a"
    }

    app_b = {
      cidr_block = "10.116.11.0/24"
      az_index   = 1
      tier       = "application"
      name       = "app-b"
    }

    data_a = {
      cidr_block = "10.116.20.0/24"
      az_index   = 0
      tier       = "database"
      name       = "data-a"
    }

    data_b = {
      cidr_block = "10.116.21.0/24"
      az_index   = 1
      tier       = "database"
      name       = "data-b"
    }

    management = {
      cidr_block = "10.116.30.0/24"
      az_index   = 0
      tier       = "management"
      name       = "management"
    }
  }
}

# ------------------------------------------------
# 1. VPC
# ------------------------------------------------

resource "aws_vpc" "credify" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, {
    Name = "credify-prod-vpc"
  })
}

# ------------------------------------------------
# 2. Subnets
# ------------------------------------------------

resource "aws_subnet" "this" {
  for_each = local.subnets

  vpc_id                  = aws_vpc.credify.id
  cidr_block              = each.value.cidr_block
  availability_zone       = local.azs[each.value.az_index]
  map_public_ip_on_launch = false

  tags = merge(local.common_tags, {
    Name = "credify-${each.value.name}"
    Tier = each.value.tier
  })
}

# ------------------------------------------------
# 3. Internet Gateway
# ------------------------------------------------

resource "aws_internet_gateway" "credify" {
  vpc_id = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-igw"
  })
}

# ------------------------------------------------
# 4. Elastic IP and NAT Gateway
# ------------------------------------------------

resource "aws_eip" "nat" {
  count  = var.enable_nat_gateway ? 1 : 0
  domain = "vpc"

  tags = merge(local.common_tags, {
    Name = "credify-prod-nat-eip"
  })
}

resource "aws_nat_gateway" "credify" {
  count = var.enable_nat_gateway ? 1 : 0

  allocation_id = aws_eip.nat[0].id
  subnet_id     = aws_subnet.this["public_a"].id

  depends_on = [
    aws_internet_gateway.credify
  ]

  tags = merge(local.common_tags, {
    Name = "credify-prod-nat"
  })
}

# ------------------------------------------------
# 5. Route Tables
# ------------------------------------------------

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-public-rt"
  })
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.credify.id
}

resource "aws_route_table" "application" {
  vpc_id = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-app-rt"
  })
}

resource "aws_route" "application_nat" {
  count = var.enable_nat_gateway ? 1 : 0

  route_table_id         = aws_route_table.application.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.credify[0].id
}

resource "aws_route_table" "database" {
  vpc_id = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-data-rt"
  })
}

resource "aws_route_table" "management" {
  vpc_id = aws_vpc.credify.id

  tags = merge(local.common_tags, {
    Name = "credify-prod-management-rt"
  })
}

resource "aws_route" "management_nat" {
  count = var.enable_nat_gateway ? 1 : 0

  route_table_id         = aws_route_table.management.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.credify[0].id
}

# ------------------------------------------------
# 6. Route Table Associations
# ------------------------------------------------

resource "aws_route_table_association" "public" {
  for_each = toset(["public_a", "public_b"])

  subnet_id      = aws_subnet.this[each.value].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "application" {
  for_each = toset(["app_a", "app_b"])

  subnet_id      = aws_subnet.this[each.value].id
  route_table_id = aws_route_table.application.id
}

resource "aws_route_table_association" "database" {
  for_each = toset(["data_a", "data_b"])

  subnet_id      = aws_subnet.this[each.value].id
  route_table_id = aws_route_table.database.id
}

resource "aws_route_table_association" "management" {
  subnet_id      = aws_subnet.this["management"].id
  route_table_id = aws_route_table.management.id
}

# ------------------------------------------------
# 7. S3 Gateway VPC Endpoint
# ------------------------------------------------

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.credify.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"

  route_table_ids = [
    aws_route_table.application.id,
    aws_route_table.management.id
  ]

  tags = merge(local.common_tags, {
    Name = "credify-prod-s3-endpoint"
  })
}