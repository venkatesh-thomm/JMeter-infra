



data "aws_vpc" "selected" {
  default = true
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.selected.id]
  }

  filter {
    name   = "tag:${var.private_subnet_tag_key}"
    values = [var.private_subnet_tag_value]
  }
}

data "aws_route_tables" "private_subnets" {
  count = length(data.aws_subnets.private.ids) > 0 ? 1 : 0

  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.selected.id]
  }

  filter {
    name   = "association.subnet-id"
    values = data.aws_subnets.private.ids
  }
}

data "aws_ecr_repository" "jmeter" {
  name = var.ecr_repository_name
}

resource "aws_iam_openid_connect_provider" "github_actions" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

locals {
  private_subnet_ids = data.aws_subnets.private.ids

  private_route_table_ids = length(data.aws_route_tables.private_subnets) > 0 ? data.aws_route_tables.private_subnets[0].ids : []

  github_oidc_subject = "repo:${replace(var.github_repository, "/", "@${var.github_owner_id}/")}@${var.github_repository_id}:ref:refs/heads/${var.github_branch}"

  endpoint_services = {
    ecr_api = "ecr.api"
    ecr_dkr = "ecr.dkr"
    ecs     = "ecs"
    logs    = "logs"
  }

  endpoint_source_security_group_ids = {
    github_lambda = aws_security_group.github_lambda.id
    ecs_task      = aws_security_group.ecs_task.id
  }
}

resource "aws_security_group" "github_lambda" {
  name        = "${var.name_prefix}-github-lambda"
  description = "Outbound access for the GitHub Actions ECS launcher"
  vpc_id      = data.aws_vpc.selected.id

  egress {
    description     = "HTTPS to interface VPC endpoints"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.vpc_endpoints.id]
  }
}

resource "aws_security_group" "ecs_task" {
  name        = "${var.name_prefix}-ecs-task"
  description = "Fargate task; egress is limited to AWS VPC endpoints"
  vpc_id      = data.aws_vpc.selected.id

  egress {
    description     = "HTTPS to interface VPC endpoints"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.vpc_endpoints.id]
  }

  egress {
    description     = "HTTPS to ECR image layers in S3"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    prefix_list_ids = [aws_vpc_endpoint.s3.prefix_list_id]
  }

  tags = {
    Name = "${var.name_prefix}-ecs-task"
  }
}

resource "aws_security_group" "vpc_endpoints" {
  name        = "${var.name_prefix}-vpc-endpoints"
  description = "HTTPS ingress to AWS interface endpoints"
  vpc_id      = data.aws_vpc.selected.id
}

resource "aws_vpc_security_group_ingress_rule" "endpoint_https" {
  for_each = local.endpoint_source_security_group_ids

  security_group_id            = aws_security_group.vpc_endpoints.id
  referenced_security_group_id = each.value
  description                  = "HTTPS from Lambda and Fargate tasks"
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_endpoint" "interface" {
  for_each = local.endpoint_services

  vpc_id              = data.aws_vpc.selected.id
  service_name        = "com.amazonaws.${var.aws_region}.${each.value}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = local.private_subnet_ids
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true

  depends_on = [aws_vpc_security_group_ingress_rule.endpoint_https]
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = data.aws_vpc.selected.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = local.private_route_table_ids

  lifecycle {
    precondition {
      condition     = length(local.private_route_table_ids) > 0
      error_message = "No explicit route tables are associated with the selected private subnets."
    }
  }
}

data "archive_file" "github_actions" {
  type        = "zip"
  source_file = "${path.module}/lambda/handler.py"
  output_path = "${path.module}/.terraform/lambda.zip"
}

resource "aws_iam_role" "github_lambda" {
  name = "${var.name_prefix}-github-lambda"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_vpc_access" {
  role       = aws_iam_role.github_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_ecs_cluster" "jmeter" {
  name = var.ecs_cluster_name
}

resource "aws_iam_role" "ecs_task_execution" {
  name = "${var.name_prefix}-ecs-task-execution"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_cloudwatch_log_group" "jmeter_task" {
  name              = "/ecs/${var.name_prefix}-jmeter"
  retention_in_days = var.lambda_log_retention_days
}

resource "aws_ecs_task_definition" "jmeter" {
  family                   = var.ecs_task_definition_family
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = var.jmeter_cpu
  memory                   = var.jmeter_memory
  execution_role_arn       = aws_iam_role.ecs_task_execution.arn

  container_definitions = jsonencode([
    merge(
      {
        name      = "jmeter"
        image     = "${data.aws_ecr_repository.jmeter.repository_url}:${var.ecr_image_tag}"
        essential = true
        logConfiguration = {
          logDriver = "awslogs"
          options = {
            "awslogs-group"         = aws_cloudwatch_log_group.jmeter_task.name
            "awslogs-region"        = var.aws_region
            "awslogs-stream-prefix" = "jmeter"
          }
        }
      },
      length(var.jmeter_command) > 0 ? { command = var.jmeter_command } : {}
    )
  ])

  depends_on = [aws_iam_role_policy_attachment.ecs_task_execution]
}

resource "aws_iam_role_policy" "github_lambda" {
  name = "${var.name_prefix}-run-ecs"
  role = aws_iam_role.github_lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Effect   = "Allow"
        Action   = ["ecs:RunTask"]
        Resource = [aws_ecs_task_definition.jmeter.arn]
        Condition = {
          ArnEquals = {
            "ecs:cluster" = aws_ecs_cluster.jmeter.arn
          }
        }
      }],
      [{
        Effect   = "Allow"
        Action   = ["iam:PassRole"]
        Resource = [aws_iam_role.ecs_task_execution.arn]
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "ecs-tasks.amazonaws.com"
          }
        }
      }]
    )
  })
}

resource "aws_cloudwatch_log_group" "github_actions" {
  name              = "/aws/lambda/${var.name_prefix}-github-actions"
  retention_in_days = var.lambda_log_retention_days
}

resource "aws_lambda_function" "github_actions" {
  function_name    = "${var.name_prefix}-github-actions"
  role             = aws_iam_role.github_lambda.arn
  runtime          = "python3.12"
  handler          = "handler.handler"
  filename         = data.archive_file.github_actions.output_path
  source_code_hash = data.archive_file.github_actions.output_base64sha256
  timeout          = 30
  memory_size      = 128

  lifecycle {
    precondition {
      condition     = length(local.private_subnet_ids) > 0
      error_message = "No subnets matched the configured private subnet tag in the AWS default VPC."
    }
  }

  vpc_config {
    subnet_ids         = local.private_subnet_ids
    security_group_ids = [aws_security_group.github_lambda.id]
  }

  environment {
    variables = {
      ECS_CLUSTER_ARN         = aws_ecs_cluster.jmeter.arn
      ECS_TASK_DEFINITION_ARN = aws_ecs_task_definition.jmeter.arn
      ECS_SUBNET_IDS          = join(",", local.private_subnet_ids)
      ECS_SECURITY_GROUP_ID   = aws_security_group.ecs_task.id
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.github_actions,
    aws_iam_role_policy_attachment.lambda_vpc_access,
    aws_iam_role_policy.github_lambda
  ]
}

resource "aws_iam_role" "github_actions" {
  name = "${var.name_prefix}-github-actions"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.github_actions.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = local.github_oidc_subject
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "github_actions_invoke" {
  name = "${var.name_prefix}-invoke-lambda"
  role = aws_iam_role.github_actions.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["lambda:InvokeFunction"]
      Resource = [aws_lambda_function.github_actions.arn]
    }]
  })
}
