# ============================================================
# CREDIFY DATABASES (RDS) - data tier, no public access
# Settings aligned with the Group D databases.tf (Multi-AZ,
# deletion protection, final snapshots, 7-day backups).
# Passwords are generated and stored by RDS in Secrets Manager.
# ============================================================

# ------------------------------------------------
# 1. RDS DB Subnet Groups
# ------------------------------------------------

resource "aws_db_subnet_group" "postgres" {
  name        = "olakitan-credify-prod-postgres-subnets"
  description = "Private database subnets for Credify PostgreSQL"

  subnet_ids = [
    aws_subnet.this["data_a"].id,
    aws_subnet.this["data_b"].id
  ]

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-postgres-subnets"
    Tier = "database"
  })
}

resource "aws_db_subnet_group" "mariadb" {
  name        = "olakitan-credify-prod-mariadb-subnets"
  description = "Private database subnets for Credify MariaDB"

  subnet_ids = [
    aws_subnet.this["data_a"].id,
    aws_subnet.this["data_b"].id
  ]

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-mariadb-subnets"
    Tier = "database"
  })
}

# ------------------------------------------------
# 2. Core PostgreSQL Database
# ------------------------------------------------

# AWS does not allow a read replica of a PostgreSQL instance whose password is
# managed by RDS (ManageMasterUserPassword). So the core PostgreSQL password is
# generated here and stored in our own Secrets Manager secret instead.
resource "random_password" "postgres" {
  length  = 24
  special = false
}

resource "aws_secretsmanager_secret" "postgres" {
  name                    = "olakitan-credify-prod-postgres-credentials"
  description             = "Credify core PostgreSQL credentials (used by the API and for data loads)"
  recovery_window_in_days = 0 # lab: lets teardown delete it immediately

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-postgres-credentials"
    Application = "core-api"
  })
}

resource "aws_secretsmanager_secret_version" "postgres" {
  secret_id = aws_secretsmanager_secret.postgres.id
  secret_string = jsonencode({
    username = var.db_username
    password = random_password.postgres.result
    engine   = "postgres"
    host     = aws_db_instance.postgres.address
    port     = 5432
    dbname   = "credify_core"
  })
}

resource "aws_db_instance" "postgres" {
  identifier = "olakitan-credify-prod-postgres"

  engine         = "postgres"
  engine_version = "16.15"
  instance_class = var.postgres_instance_class

  allocated_storage = var.postgres_storage_gb
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = "credify_core"
  username = var.db_username

  # Password set from random_password (not RDS-managed) so a read replica is allowed.
  # manage_master_user_password is left out on purpose: it cannot be set together
  # with password, and leaving it out switches RDS management off.
  password = random_password.postgres.result

  multi_az               = var.db_multi_az
  publicly_accessible    = false
  db_subnet_group_name   = aws_db_subnet_group.postgres.name
  vpc_security_group_ids = [aws_security_group.postgres.id]

  backup_retention_period    = 7
  copy_tags_to_snapshot      = true
  auto_minor_version_upgrade = true

  deletion_protection       = true
  skip_final_snapshot       = false
  final_snapshot_identifier = "olakitan-credify-prod-postgres-final"

  apply_immediately = true # needed so the password change happens now, not in the maintenance window

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-postgres"
    Tier        = "database"
    Application = "core-api"
  })
}

# ------------------------------------------------
# 3. Core PostgreSQL Read Replica - TUNING STEP ONLY
#    Created when enable_read_replica = true (after the baseline).
#    Read replicas cannot take a final snapshot, so it is skipped.
# ------------------------------------------------

resource "aws_db_instance" "postgres_replica" {
  count = var.enable_read_replica ? 1 : 0

  identifier          = "olakitan-credify-prod-postgres-replica"
  replicate_source_db = aws_db_instance.postgres.identifier
  instance_class      = var.postgres_instance_class
  storage_type        = "gp3"
  storage_encrypted   = true

  vpc_security_group_ids = [aws_security_group.postgres.id]
  publicly_accessible    = false
  multi_az               = false

  copy_tags_to_snapshot      = true
  auto_minor_version_upgrade = true
  skip_final_snapshot        = true
  apply_immediately          = true # new replica: no existing workload to disturb

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-postgres-replica"
    Tier        = "database"
    Application = "core-api"
  })
}

# ------------------------------------------------
# 4. LMS MariaDB Database
# ------------------------------------------------

resource "aws_db_instance" "mariadb" {
  identifier = "olakitan-credify-prod-mariadb"

  engine         = "mariadb"
  engine_version = "11.8.9"
  instance_class = var.mariadb_instance_class

  allocated_storage = var.mariadb_storage_gb
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = "credify_lms"
  username = var.db_username

  manage_master_user_password = true

  multi_az               = var.db_multi_az
  publicly_accessible    = false
  db_subnet_group_name   = aws_db_subnet_group.mariadb.name
  vpc_security_group_ids = [aws_security_group.mariadb.id]

  backup_retention_period    = 7
  copy_tags_to_snapshot      = true
  auto_minor_version_upgrade = true

  deletion_protection       = true
  skip_final_snapshot       = false
  final_snapshot_identifier = "olakitan-credify-prod-mariadb-final"

  apply_immediately = false

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-mariadb"
    Tier        = "database"
    Application = "lms"
  })
}

# ------------------------------------------------
# 5. Small PostgreSQL for Odoo ERP (same protection settings)
#    Odoo creates its own database on first start.
# ------------------------------------------------

resource "aws_db_instance" "erp" {
  identifier = "olakitan-credify-prod-erp-postgres"

  engine         = "postgres"
  engine_version = "16.15"
  instance_class = var.erp_db_instance_class

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  username = var.db_username

  manage_master_user_password = true

  multi_az               = var.db_multi_az
  publicly_accessible    = false
  db_subnet_group_name   = aws_db_subnet_group.postgres.name
  vpc_security_group_ids = [aws_security_group.postgres.id]

  backup_retention_period    = 7
  copy_tags_to_snapshot      = true
  auto_minor_version_upgrade = true

  deletion_protection       = true
  skip_final_snapshot       = false
  final_snapshot_identifier = "olakitan-credify-prod-erp-postgres-final"

  apply_immediately = false

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-erp-postgres"
    Tier        = "database"
    Application = "erp"
  })
}
