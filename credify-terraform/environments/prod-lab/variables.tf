
variable "aws_region" {
  description = "AWS deployment region"
  type        = string
  default     = "af-south-1"
}

variable "aws_profile" {
  description = "AWS CLI authentication profile"
  type        = string
  default     = "credify-lab"
}

variable "vpc_cidr" {
  description = "Credify production lab VPC CIDR"
  type        = string
  default     = "10.116.0.0/16"
}

variable "enable_nat_gateway" {
  description = "Whether to provision the NAT Gateway"
  type        = bool
  default     = true
}

# ------------------------------------------------
# Added: databases (sizes from manual section 8.1 / 8.2)
# ------------------------------------------------
variable "db_username" {
  description = "Master username for the RDS databases (same as the group's databases.tf)"
  type        = string
  default     = "credify_admin"
}

variable "postgres_instance_class" {
  description = "Core PostgreSQL class. db.t4g.medium is denied by the account SCP (p-ew241utt); micro is the smallest class the account permits (manual 8.1)"
  type        = string
  default     = "db.t4g.micro"
}

variable "postgres_storage_gb" {
  description = "Core PostgreSQL gp3 storage (lab guide: 50-100 GB)"
  type        = number
  default     = 50
}

variable "mariadb_instance_class" {
  description = "LMS MariaDB class. db.t4g.small is denied by the account SCP (p-ew241utt); micro is the smallest class the account permits (manual 8.1)"
  type        = string
  default     = "db.t4g.micro"
}

variable "mariadb_storage_gb" {
  description = "LMS MariaDB gp3 storage (lab guide: 20 GB)"
  type        = number
  default     = 20
}

variable "erp_db_instance_class" {
  description = "Small PostgreSQL instance for Odoo ERP"
  type        = string
  default     = "db.t4g.micro"
}

variable "db_multi_az" {
  description = "Multi-AZ databases (group decision; manual 8.1 says confirm with the instructor)"
  type        = bool
  default     = true
}

# ------------------------------------------------
# Added: tuning switches. Keep BOTH false until the baseline load test is saved.
# ------------------------------------------------
variable "enable_read_replica" {
  description = "Create the core PostgreSQL read replica and set READ_DB_HOST on the API (tuning step)"
  type        = bool
  default     = true
}

variable "portfolio_matview" {
  description = "Set PORTFOLIO_MATVIEW=true on the API after creating the materialised view (tuning step)"
  type        = bool
  default     = true
}

# ------------------------------------------------
# Added: containers (lab guide: 1-2 small tasks per tier)
# ------------------------------------------------
variable "api_image_tag" {
  description = "Tag of the API image pushed to your ECR repository"
  type        = string
  default     = "v1"
}

variable "lms_image_tag" {
  description = "Tag of the LMS image pushed to your ECR repository (v2 = TLS to MariaDB)"
  type        = string
  default     = "v2"
}

variable "odoo_image" {
  description = "Odoo image from Docker Hub (no custom code)"
  type        = string
  default     = "odoo:17.0"
}

variable "api_desired_count" {
  type    = number
  default = 2
}

variable "lms_desired_count" {
  type    = number
  default = 1
}

variable "erp_desired_count" {
  type    = number
  default = 1
}

variable "test_instance_type" {
  description = "Management/load-test instance in the management subnet (lab ceiling: t3.medium)"
  type        = string
  default     = "t3.micro"
}
