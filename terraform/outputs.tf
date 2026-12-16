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

output "created_vpc_interface_endpoint_ids" {
  description = "Interface endpoint IDs created by this configuration; empty when endpoint creation is disabled."
  value       = { for name, endpoint in aws_vpc_endpoint.interface : name => endpoint.id }
}
