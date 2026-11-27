# ============================================================
# CREDIFY ECS TASKS AND SERVICES (Fargate, application subnets)
# Passwords come from Secrets Manager at start-up (never in code).
# ============================================================

locals {
  pg_secret_arn  = aws_secretsmanager_secret.postgres.arn
  mdb_secret_arn = aws_db_instance.mariadb.master_user_secret[0].secret_arn
  erp_secret_arn = aws_db_instance.erp.master_user_secret[0].secret_arn

  read_db_host = var.enable_read_replica ? aws_db_instance.postgres_replica[0].address : ""
  app_subnets  = [aws_subnet.this["app_a"].id, aws_subnet.this["app_b"].id]
}

# ECS Service Connect namespace (Cloud Map HTTP namespace).
# Uses no Route 53 hosted zone, which the lab account does not allow.
# The API reaches the LMS at http://lms:4000 and Odoo at http://erp:8069.
resource "aws_service_discovery_http_namespace" "credify" {
  name        = "olakitan-credify-prod"
  description = "Service Connect namespace for Credify services"

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-namespace"
  })
}

# ---------------- API ----------------
resource "aws_ecs_task_definition" "api" {
  family                   = "olakitan-credify-prod-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name         = "api"
    image        = "${aws_ecr_repository.api.repository_url}:${var.api_image_tag}"
    essential    = true
    portMappings = [{ name = "api", containerPort = 3000, protocol = "tcp", appProtocol = "http" }]

    environment = [
      { name = "PORT", value = "3000" },
      { name = "DB_HOST", value = aws_db_instance.postgres.address },
      { name = "DB_PORT", value = "5432" },
      { name = "DB_NAME", value = "credify_core" },
      { name = "DB_USER", value = var.db_username },
      { name = "DB_SSL", value = "true" },
      { name = "READ_DB_HOST", value = local.read_db_host },
      { name = "LMS_URL", value = "http://lms:4000" },
      { name = "CORS_ORIGIN", value = "https://${aws_cloudfront_distribution.credify.domain_name}" },
      { name = "PORTFOLIO_MATVIEW", value = tostring(var.portfolio_matview) }
    ]

    secrets = [
      { name = "DB_PASSWORD", valueFrom = "${local.pg_secret_arn}:password::" }
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.api.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "api"
      }
    }
  }])

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-api-task"
    Application = "core-api"
  })
}

resource "aws_ecs_service" "api" {
  name            = "olakitan-credify-prod-api"
  cluster         = aws_ecs_cluster.credify.id
  task_definition = aws_ecs_task_definition.api.arn
  desired_count   = var.api_desired_count
  launch_type     = "FARGATE"

  health_check_grace_period_seconds = 60

  network_configuration {
    subnets          = local.app_subnets
    security_groups  = [aws_security_group.api.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.api.arn
    container_name   = "api"
    container_port   = 3000
  }

  # Service Connect client: lets the API call http://lms:4000 and http://erp:8069
  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.credify.arn
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-api-service"
    Application = "core-api"
  })

  depends_on = [aws_lb_listener_rule.api, aws_secretsmanager_secret_version.postgres]
}

# ---------------- LMS ----------------
resource "aws_ecs_task_definition" "lms" {
  family                   = "olakitan-credify-prod-lms"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name         = "lms"
    image        = "${aws_ecr_repository.lms.repository_url}:${var.lms_image_tag}"
    essential    = true
    portMappings = [{ name = "lms", containerPort = 4000, protocol = "tcp", appProtocol = "http" }]

    environment = [
      { name = "PORT", value = "4000" },
      { name = "MDB_HOST", value = aws_db_instance.mariadb.address },
      { name = "MDB_PORT", value = "3306" },
      { name = "MDB_NAME", value = "credify_lms" },
      { name = "MDB_USER", value = var.db_username },
      { name = "MDB_SSL", value = "true" }
    ]

    secrets = [
      { name = "MDB_PASSWORD", valueFrom = "${local.mdb_secret_arn}:password::" }
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.lms.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "lms"
      }
    }
  }])

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-lms-task"
    Application = "lms"
  })
}

resource "aws_ecs_service" "lms" {
  name            = "olakitan-credify-prod-lms"
  cluster         = aws_ecs_cluster.credify.id
  task_definition = aws_ecs_task_definition.lms.arn
  desired_count   = var.lms_desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = local.app_subnets
    security_groups  = [aws_security_group.lms.id]
    assign_public_ip = false
  }

  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.credify.arn

    service {
      port_name      = "lms"
      discovery_name = "lms"

      client_alias {
        port     = 4000
        dns_name = "lms"
      }
    }
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-lms-service"
    Application = "lms"
  })
}

# ---------------- ODOO ERP ----------------
resource "aws_ecs_task_definition" "erp" {
  family                   = "olakitan-credify-prod-erp"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "1024"
  memory                   = "2048"
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name         = "odoo"
    image        = var.odoo_image
    essential    = true
    command      = ["odoo", "--proxy-mode"]
    portMappings = [{ name = "erp", containerPort = 8069, protocol = "tcp", appProtocol = "http" }]

    environment = [
      { name = "HOST", value = aws_db_instance.erp.address },
      { name = "PORT", value = "5432" },
      { name = "USER", value = var.db_username }
    ]

    secrets = [
      { name = "PASSWORD", valueFrom = "${local.erp_secret_arn}:password::" }
    ]

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.erp.name
        "awslogs-region"        = var.aws_region
        "awslogs-stream-prefix" = "erp"
      }
    }
  }])

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-erp-task"
    Application = "erp"
  })
}

resource "aws_ecs_service" "erp" {
  name            = "olakitan-credify-prod-erp"
  cluster         = aws_ecs_cluster.credify.id
  task_definition = aws_ecs_task_definition.erp.arn
  desired_count   = var.erp_desired_count
  launch_type     = "FARGATE"

  health_check_grace_period_seconds = 300 # Odoo is slow on first start

  network_configuration {
    subnets          = local.app_subnets
    security_groups  = [aws_security_group.erp.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.erp.arn
    container_name   = "odoo"
    container_port   = 8069
  }

  service_connect_configuration {
    enabled   = true
    namespace = aws_service_discovery_http_namespace.credify.arn

    service {
      port_name      = "erp"
      discovery_name = "erp"

      client_alias {
        port     = 8069
        dns_name = "erp"
      }
    }
  }

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-prod-erp-service"
    Application = "erp"
  })

  depends_on = [aws_lb_listener_rule.erp_login]
}
