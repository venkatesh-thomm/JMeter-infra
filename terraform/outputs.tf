output "github_actions_role_arn" {
  description = "Set this as the AWS_ROLE_ARN Actions repository variable."
  value       = aws_iam_role.github_actions.arn
}

output "github_actions_oidc_provider_arn" {
  description = "ARN of the GitHub Actions OIDC provider created in IAM."
  value       = aws_iam_openid_connect_provider.github_actions.arn
}

output "github_actions_lambda_name" {
  description = "Set this as the LAMBDA_FUNCTION_NAME Actions repository variable."
  value       = aws_lambda_function.github_actions.function_name
}

output "ecs_cluster_arn" {
  description = "ARN of the ECS cluster created for JMeter."
  value       = aws_ecs_cluster.jmeter.arn
}

output "ecs_task_definition_arn" {
  description = "ARN of the JMeter Fargate task definition."
  value       = aws_ecs_task_definition.jmeter.arn
}

output "ecs_task_security_group_id" {
  description = "Security group attached to the JMeter Fargate task."
  value       = aws_security_group.ecs_task.id
}

output "jmeter_image_uri" {
  description = "ECR image URI used by the JMeter task."
  value       = "${data.aws_ecr_repository.jmeter.repository_url}:${var.ecr_image_tag}"
}

output "created_vpc_interface_endpoint_ids" {
  description = "Interface endpoint IDs created by this configuration."
  value       = { for name, endpoint in aws_vpc_endpoint.interface : name => endpoint.id }
}
