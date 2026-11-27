resource "aws_cloudwatch_log_group" "api" {
  name              = "olakitan/ecs/credify/api"
  retention_in_days = 30

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-api-logs"
  })
}

resource "aws_cloudwatch_log_group" "lms" {
  name              = "olakitan/ecs/credify/lms"
  retention_in_days = 30

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-lms-logs"
  })
}
# Added: log group for the Odoo ERP service
resource "aws_cloudwatch_log_group" "erp" {
  name              = "olakitan/ecs/credify/erp"
  retention_in_days = 30

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-erp-logs"
    Application = "erp"
  })
}

# ============================================================
# Added: MONITORING (manual step 11 / evidence stage 11)
# Dashboard for the databases and the three services, plus alarms
# for database CPU, free storage and API 5xx. All IDs come from
# your own resources, nothing is hardcoded.
# ============================================================

locals {
  pg_id      = aws_db_instance.postgres.identifier
  mdb_id     = aws_db_instance.mariadb.identifier
  alb_suffix = aws_lb.credify.arn_suffix
  api_tg     = aws_lb_target_group.api.arn_suffix
  cluster    = aws_ecs_cluster.credify.name
}

resource "aws_cloudwatch_dashboard" "credify" {
  dashboard_name = "olakitan-credify-prod-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          title   = "PostgreSQL CPU Utilization", region = var.aws_region, period = 300, stat = "Average"
          metrics = [["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", local.pg_id]]
        }
      },
      {
        type = "metric", x = 12, y = 0, width = 12, height = 6
        properties = {
          title   = "MariaDB CPU Utilization", region = var.aws_region, period = 300, stat = "Average"
          metrics = [["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", local.mdb_id]]
        }
      },
      {
        type = "metric", x = 0, y = 6, width = 12, height = 6
        properties = {
          title   = "PostgreSQL Free Storage", region = var.aws_region, period = 300, stat = "Minimum"
          metrics = [["AWS/RDS", "FreeStorageSpace", "DBInstanceIdentifier", local.pg_id]]
        }
      },
      {
        type = "metric", x = 12, y = 6, width = 12, height = 6
        properties = {
          title   = "MariaDB Free Storage", region = var.aws_region, period = 300, stat = "Minimum"
          metrics = [["AWS/RDS", "FreeStorageSpace", "DBInstanceIdentifier", local.mdb_id]]
        }
      },
      {
        type = "metric", x = 0, y = 12, width = 12, height = 6
        properties = {
          title   = "API HTTP 5xx Errors", region = var.aws_region, period = 60, stat = "Sum"
          metrics = [["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", local.alb_suffix, "TargetGroup", local.api_tg]]
        }
      },
      {
        type = "metric", x = 12, y = 12, width = 12, height = 6
        properties = {
          title   = "API Response Time (p95)", region = var.aws_region, period = 60, stat = "p95"
          metrics = [["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", local.alb_suffix, "TargetGroup", local.api_tg]]
        }
      },
      {
        type = "metric", x = 0, y = 18, width = 24, height = 6
        properties = {
          title = "ECS Service CPU (API, LMS, ERP)", region = var.aws_region, period = 300, stat = "Average"
          metrics = [
            ["AWS/ECS", "CPUUtilization", "ClusterName", local.cluster, "ServiceName", aws_ecs_service.api.name],
            ["AWS/ECS", "CPUUtilization", "ClusterName", local.cluster, "ServiceName", aws_ecs_service.lms.name],
            ["AWS/ECS", "CPUUtilization", "ClusterName", local.cluster, "ServiceName", aws_ecs_service.erp.name]
          ]
        }
      }
    ]
  })
}

resource "aws_cloudwatch_metric_alarm" "postgres_cpu" {
  alarm_name          = "olakitan-credify-postgres-high-cpu"
  alarm_description   = "PostgreSQL CPU utilization exceeds 80 percent"
  namespace           = "AWS/RDS"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  dimensions          = { DBInstanceIdentifier = local.pg_id }
  treat_missing_data  = "notBreaching"
  tags                = merge(local.common_tags, { Name = "olakitan-credify-postgres-high-cpu" })
}

resource "aws_cloudwatch_metric_alarm" "mariadb_cpu" {
  alarm_name          = "olakitan-credify-mariadb-high-cpu"
  alarm_description   = "MariaDB CPU utilization exceeds 80 percent"
  namespace           = "AWS/RDS"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  dimensions          = { DBInstanceIdentifier = local.mdb_id }
  treat_missing_data  = "notBreaching"
  tags                = merge(local.common_tags, { Name = "olakitan-credify-mariadb-high-cpu" })
}

resource "aws_cloudwatch_metric_alarm" "postgres_storage" {
  alarm_name          = "olakitan-credify-postgres-low-storage"
  alarm_description   = "PostgreSQL free storage is below 5 GiB"
  namespace           = "AWS/RDS"
  metric_name         = "FreeStorageSpace"
  statistic           = "Minimum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 5368709120
  comparison_operator = "LessThanThreshold"
  dimensions          = { DBInstanceIdentifier = local.pg_id }
  treat_missing_data  = "notBreaching"
  tags                = merge(local.common_tags, { Name = "olakitan-credify-postgres-low-storage" })
}

resource "aws_cloudwatch_metric_alarm" "mariadb_storage" {
  alarm_name          = "olakitan-credify-mariadb-low-storage"
  alarm_description   = "MariaDB free storage is below 2 GiB"
  namespace           = "AWS/RDS"
  metric_name         = "FreeStorageSpace"
  statistic           = "Minimum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 2147483648
  comparison_operator = "LessThanThreshold"
  dimensions          = { DBInstanceIdentifier = local.mdb_id }
  treat_missing_data  = "notBreaching"
  tags                = merge(local.common_tags, { Name = "olakitan-credify-mariadb-low-storage" })
}

resource "aws_cloudwatch_metric_alarm" "api_5xx" {
  alarm_name          = "olakitan-credify-api-high-5xx"
  alarm_description   = "API target group is returning HTTP 5xx errors"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_Target_5XX_Count"
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 5
  comparison_operator = "GreaterThanOrEqualToThreshold"
  dimensions = {
    LoadBalancer = local.alb_suffix
    TargetGroup  = local.api_tg
  }
  treat_missing_data = "notBreaching"
  tags               = merge(local.common_tags, { Name = "olakitan-credify-api-high-5xx" })
}
