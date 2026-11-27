
output "vpc_id" {
  description = "Credify VPC ID"
  value       = aws_vpc.credify.id
}

output "vpc_cidr" {
  description = "Credify VPC CIDR"
  value       = aws_vpc.credify.cidr_block
}

output "availability_zones" {
  description = "Selected Availability Zones"
  value       = local.azs
}

output "subnet_ids" {
  description = "Created subnet IDs"
  value = {
    for name, subnet in aws_subnet.this :
    name => subnet.id
  }
}

output "internet_gateway_id" {
  description = "Internet Gateway ID"
  value       = aws_internet_gateway.credify.id
}

output "nat_gateway_id" {
  description = "NAT Gateway ID"
  value       = var.enable_nat_gateway ? aws_nat_gateway.credify[0].id : null
}

output "route_table_ids" {
  description = "Route table IDs"
  value = {
    public      = aws_route_table.public.id
    application = aws_route_table.application.id
    database    = aws_route_table.database.id
    management  = aws_route_table.management.id
  }
}

output "s3_endpoint_id" {
  description = "S3 Gateway Endpoint ID"
  value       = aws_vpc_endpoint.s3.id
}
output "s3_bucket_names" {
  description = "Credify S3 bucket names"

  value = {
    for name, bucket in aws_s3_bucket.credify :
    name => bucket.bucket
  }
}

output "s3_bucket_arns" {
  description = "Credify S3 bucket ARNs"

  value = {
    for name, bucket in aws_s3_bucket.credify :
    name => bucket.arn
  }
}
output "ecs_task_execution_role_arn" {
  description = "ECS task execution role ARN"
  value       = aws_iam_role.ecs_task_execution.arn
}

output "ecs_task_role_arn" {
  description = "ECS application task role ARN"
  value       = aws_iam_role.ecs_task.arn
}
output "api_ecr_repository_url" {
  description = "Private ECR repository URL for the API"
  value       = aws_ecr_repository.api.repository_url
}

output "lms_ecr_repository_url" {
  description = "Private ECR repository URL for the LMS"
  value       = aws_ecr_repository.lms.repository_url
}
output "ecs_cluster_name" {
  description = "Credify ECS cluster name"
  value       = aws_ecs_cluster.credify.name
}

output "ecs_cluster_arn" {
  description = "Credify ECS cluster ARN"
  value       = aws_ecs_cluster.credify.arn
}
# ---------------- Added outputs ----------------
output "alb_dns_name" {
  description = "Load balancer DNS name (use for the load test)"
  value       = aws_lb.credify.dns_name
}

output "cloudfront_url" {
  description = "Dashboard URL (HTTPS)"
  value       = "https://${aws_cloudfront_distribution.credify.domain_name}"
}

output "postgres_endpoint" {
  value = aws_db_instance.postgres.address
}

output "postgres_replica_endpoint" {
  value = var.enable_read_replica ? aws_db_instance.postgres_replica[0].address : null
}

output "mariadb_endpoint" {
  value = aws_db_instance.mariadb.address
}

output "erp_db_endpoint" {
  value = aws_db_instance.erp.address
}

output "db_secret_arns" {
  description = "Secrets Manager ARNs holding the database passwords (names only, no values)"
  value = {
    postgres = aws_secretsmanager_secret.postgres.arn
    mariadb  = aws_db_instance.mariadb.master_user_secret[0].secret_arn
    erp      = aws_db_instance.erp.master_user_secret[0].secret_arn
  }
}

output "test_instance_id" {
  description = "Connect with: aws ssm start-session --target <id>"
  value       = aws_instance.test.id
}

output "toolkit_s3_path" {
  value = "s3://${aws_s3_bucket.credify["backup_exports"].id}/toolkit/"
}

output "management_instance_private_ip" {
  description = "Private IP of management EC2 instance"
  value       = aws_instance.test.private_ip
}

output "cloudfront_waf_arn" {
  description = "ARN of the Credify CloudFront WAF"
  value       = aws_wafv2_web_acl.credify_cloudfront.arn
}

output "cloudfront_distribution_id" {
  description = "Credify CloudFront distribution ID"
  value       = aws_cloudfront_distribution.credify.id
}

output "cloudwatch_dashboard_url" {
  value = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards:name=${aws_cloudwatch_dashboard.credify.dashboard_name}"
}

output "cloudwatch_alarm_names" {
  value = [
    aws_cloudwatch_metric_alarm.postgres_cpu.alarm_name,
    aws_cloudwatch_metric_alarm.mariadb_cpu.alarm_name,
    aws_cloudwatch_metric_alarm.postgres_storage.alarm_name,
    aws_cloudwatch_metric_alarm.mariadb_storage.alarm_name,
    aws_cloudwatch_metric_alarm.api_5xx.alarm_name
  ]
}
