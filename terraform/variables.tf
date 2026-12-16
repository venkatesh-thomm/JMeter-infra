variable "aws_region" {
  description = "AWS region containing the VPC, ECS cluster, and ECR image."
  type        = string
}

variable "github_repository" {
  description = "GitHub repository allowed to assume the Actions role, in owner/repository format."
  type        = string
  default     = "venkatesh-thomm/JMeter-infra"
}

variable "github_owner_id" {
  description = "Immutable numeric ID of the GitHub user or organization that owns the repository."
  type        = string
  default     = "46835167"
}

variable "github_repository_id" {
  description = "Immutable numeric ID of the GitHub repository."
  type        = string
  default     = "1498765022"
}

variable "name_prefix" {
  description = "Prefix used for names of resources created by this configuration."
  type        = string
  default     = "jmeter"
}

variable "private_subnet_tag_key" {
  description = "Tag key used to discover private subnets inside the AWS default VPC."
  type        = string
  default     = "Name"
}

variable "private_subnet_tag_value" {
  description = "Tag value or wildcard pattern used to discover private subnets inside the AWS default VPC."
  type        = string
  default     = "*private*"
}

variable "ecs_cluster_name" {
  description = "Name for the ECS cluster Terraform creates."
  type        = string
  default     = "jmeter_ecs"
}

variable "ecs_task_definition_family" {
  description = "Family name for the Fargate task definition Terraform creates."
  type        = string
  default     = "jmeter_task"
}

variable "ecr_repository_name" {
  description = "Existing ECR repository containing the JMeter image."
  type        = string
  default     = "jmeter"
}

variable "ecr_image_tag" {
  description = "Tag of the JMeter image in the ECR repository."
  type        = string
  default     = "dummy-smoke"
}

variable "jmeter_command" {
  description = "JMeter CLI arguments passed to the container image."
  type        = list(string)
  default     = ["-n", "-t", "/tests/dummy-smoke.jmx"]
}

variable "jmeter_cpu" {
  description = "Fargate task CPU units."
  type        = string
  default     = "512"
}

variable "jmeter_memory" {
  description = "Fargate task memory in MiB."
  type        = string
  default     = "1024"
}

variable "github_branch" {
  description = "Only GitHub Actions workflows running from this branch can assume the trigger role."
  type        = string
  default     = "dev"
}

variable "lambda_log_retention_days" {
  description = "CloudWatch Logs retention period for Lambda and JMeter task logs."
  type        = number
  default     = 7
}
