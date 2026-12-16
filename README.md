# Run JMeter on private ECS Fargate from GitHub Actions

GitHub Actions assumes a narrowly scoped AWS role using OIDC and invokes a
Lambda function. The Lambda calls `ecs:RunTask` for an existing Fargate task
definition. The Lambda and Fargate task use private subnets; the task definition
must reference the JMeter image in ECR.

## Repository layout

```text
.github/workflows/trigger-jmeter.yml
terraform/
  lambda/handler.py
  main.tf
  outputs.tf
  provider.tf
  variables.tf
  terraform.tfvars.example
```

Terraform creates the Lambda, IAM roles, and networking endpoints. It does not
create the VPC, ECS cluster/task definition, ECR repository, or JMeter image.
Terraform discovers the AWS default VPC, then finds tagged private subnets
inside it and uses the same subnet set for Lambda and Fargate. You do not need
to provide a VPC ID.

## AWS prerequisites

Terraform creates the AWS IAM OIDC provider for
`https://token.actions.githubusercontent.com` with the `sts.amazonaws.com`
audience, along with a role that trusts only the configured repository and
branch. AWS supports one provider per issuer per account. If this provider
already exists, run `terraform init` first, then import it from the `terraform`
directory before applying rather than trying to create a duplicate:

```powershell
terraform import aws_iam_openid_connect_provider.github_actions arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com
```

Ensure the existing Fargate task definition uses `awsvpc`, has Fargate
compatibility, references the ECR JMeter image, and sets the JMeter command,
CPU, memory, and task execution role. Terraform reads the execution/task role
ARNs from the task definition and grants the Lambda `iam:PassRole` only for
those roles.

The GitHub Actions IAM trust policy is restricted to the configured repository
and branch. Its permissions allow it to invoke only the Lambda created here.
The Lambda can run only the configured ECS task definition on the configured
cluster.

## Configure Terraform

Copy the example variables file and update the region and selectors to match
your AWS account:

```powershell
Copy-Item terraform\terraform.tfvars.example terraform\terraform.tfvars
Set-Location terraform
terraform init
terraform plan
terraform apply
```

Terraform uses the AWS default VPC in the configured region. Make sure every
intended private subnet in that VPC has the configured `private_subnet_tag_key`
and `private_subnet_tag_value` (the current AWS account uses `Name` values
containing `private`, selected by `*private*`).
Terraform selects all matching subnets and discovers their associated route
tables. It also includes the VPC's main route table to cover subnets without an
explicit route-table association. AWS default VPCs commonly contain public
subnets only, so create/tag private subnets there if needed.

Set `ecs_cluster_name` and `ecs_task_definition_family` to identify the existing
resources (the example uses `jmeter_ecs` and `jmeter_task`). Terraform looks up
the cluster and latest active task-definition revision (or use `family:revision`
to pin one). Tag the task security group with the configured
`ecs_task_security_group_tag_key` and `ecs_task_security_group_tag_value`
(the example uses `jmeter_ecs_sg=jmeter`); the matching tag must identify
exactly one security group in the VPC.

For private subnets without NAT, keep `create_vpc_endpoints = true`. This
configuration creates:

- `ecr.api` for ECR authorization and API requests.
- `ecr.dkr` for image manifest and layer download requests.
- An S3 gateway endpoint for ECR image layers, associated with the discovered
  route tables.
- The ECS endpoint for the Lambda's `RunTask` API call.
- The CloudWatch Logs endpoint for Fargate task logs.

The Lambda security group and Fargate task security group must be able to reach
the interface endpoints on TCP 443. The task security group also needs whatever
outbound connectivity the JMeter target requires. If these endpoints already
exist, set `create_vpc_endpoints = false` and confirm equivalent endpoint,
private-DNS, security-group, and route-table configuration is in place.

## Configure GitHub Actions

After applying Terraform, get the output values:

```powershell
terraform output -raw github_actions_role_arn
terraform output -raw github_actions_lambda_name
```

The OIDC provider is configured in AWS by Terraform; GitHub needs the
`github_actions_role_arn` output, not the provider ARN.

In the repository's **Settings → Secrets and variables → Actions → Variables**,
create:

| Variable | Value |
| --- | --- |
| `AWS_ROLE_ARN` | `github_actions_role_arn` Terraform output |
| `AWS_REGION` | The same AWS region configured in Terraform |
| `LAMBDA_FUNCTION_NAME` | `github_actions_lambda_name` Terraform output |

The workflow runs on pushes to `dev` and can also be started with
**Actions → Trigger JMeter on Fargate → Run workflow**. The workflow branch and
Terraform `github_branch` must match; the IAM trust policy intentionally rejects
other branches.

Do not store AWS access keys in GitHub. The workflow uses GitHub's short-lived
OIDC credentials.
