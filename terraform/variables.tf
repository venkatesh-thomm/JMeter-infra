variable "aws_region" {
  description = "AWS region containing the VPC, ECS cluster, and ECR image."
  type        = string
}

variable "github_repository" {
  description = "GitHub repository allowed to assume the Actions role, in owner/repository format."
  type        = string
  default     = "venkatesh-thomm/JMeter-infra"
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

variable "create_vpc_endpoints" {
  description = "Create ECR API/Docker, ECS, CloudWatch Logs, and S3 endpoints."
  type        = bool
  default     = true
}

variable "ecs_cluster_name" {
  description = "Name of the existing ECS cluster to look up."
  type        = string
  default     = "jmeter"
}

variable "ecs_task_definition_family" {
  description = "Task definition family or family:revision; the latest active revision is used when omitted."
  type        = string
  default     = "jmeter"
}

variable "ecs_task_security_group_tag_key" {
  description = "Tag key used to look up the Fargate task security group in the AWS default VPC."
  type        = string
  default     = "jmeter"
}

variable "ecs_task_security_group_tag_value" {
  description = "Tag value used to look up the Fargate task security group in the AWS default VPC."
  type        = string
  default     = "jmeter"
}

variable "github_branch" {
  description = "Only GitHub Actions workflows running from this branch can assume the trigger role."
  type        = string
  default     = "dev"
}

variable "lambda_log_retention_days" {
  description = "CloudWatch Logs retention period for the Lambda."
  type        = number
  default     = 7
}
