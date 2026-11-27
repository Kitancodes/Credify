# Credify ECS Cluster
resource "aws_ecs_cluster" "credify" {
  name = "olakitan-credify-prod-cluster"

  setting {
    name  = "containerInsights"
    value = "disabled"
  }

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-cluster"
  })
}

# Configure Fargate as the default capacity provider
resource "aws_ecs_cluster_capacity_providers" "credify" {
  cluster_name = aws_ecs_cluster.credify.name

  capacity_providers = ["FARGATE"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}