# Trust policy for ECS tasks
data "aws_iam_policy_document" "ecs_tasks_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values = [
        "arn:aws:ecs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:*"
      ]
    }
  }
}

# ECS Task Execution Role
resource "aws_iam_role" "ecs_task_execution" {
  name               = "olakitan-credify-prod-ecs-execution-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume_role.json

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-ecs-execution-role"
  })
}

# Standard ECS task execution permissions:
# ECR image pulls and CloudWatch Logs delivery
resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
  role = aws_iam_role.ecs_task_execution.name

  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# ECS Application Task Role
resource "aws_iam_role" "ecs_task" {
  name               = "olakitan-credify-prod-ecs-task-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume_role.json

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-ecs-task-role"
  })
}

# Application access to the documents bucket only
resource "aws_iam_role_policy" "ecs_s3_documents" {
  name = "olakitan-credify-prod-s3-documents-access"
  role = aws_iam_role.ecs_task.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ListDocumentsBucket"
        Effect = "Allow"

        Action = [
          "s3:ListBucket"
        ]

        Resource = aws_s3_bucket.credify["documents"].arn
      },
      {
        Sid    = "ReadAndUploadDocuments"
        Effect = "Allow"

        Action = [
          "s3:GetObject",
          "s3:PutObject"
        ]

        Resource = "${aws_s3_bucket.credify["documents"].arn}/*"
      }
    ]
  })
}
# Added: let ECS read the three database passwords from Secrets Manager at start-up
resource "aws_iam_role_policy" "ecs_execution_db_secrets" {
  name = "olakitan-credify-prod-read-db-secrets"
  role = aws_iam_role.ecs_task_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "ReadDatabaseSecrets"
      Effect = "Allow"
      Action = ["secretsmanager:GetSecretValue"]
      Resource = [
        aws_secretsmanager_secret.postgres.arn,
        aws_db_instance.mariadb.master_user_secret[0].secret_arn,
        aws_db_instance.erp.master_user_secret[0].secret_arn
      ]
    }]
  })
}
