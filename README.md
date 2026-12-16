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

Terraform creates the Lambda, ECS cluster/task definition, IAM roles, security
groups, log groups, and VPC endpoints. It uses the existing default VPC and ECR
repository/image; it does not create them.
Terraform discovers the AWS default VPC, then finds tagged private subnets
inside it and uses the same subnet set for Lambda and Fargate. You do not need
to provide a VPC ID.

## AWS prerequisites

Terraform creates the AWS IAM OIDC provider for
`https://token.actions.githubusercontent.com` with the `sts.amazonaws.com`
audience, along with a role that trusts only the configured repository and
branch using GitHub's immutable owner and repository IDs. The default IDs
belong to `venkatesh-thomm/JMeter-infra`; update `github_owner_id` and
`github_repository_id` when deploying from a different repository. AWS supports
one provider per issuer per account. If this provider
already exists, run `terraform init` first, then import it from the `terraform`
directory before applying rather than trying to create a duplicate:

```powershell
terraform import aws_iam_openid_connect_provider.github_actions arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com
```

The existing ECR repository must contain the JMeter image tag configured by
`ecr_repository_name` and `ecr_image_tag` (defaults: `nginx-test:latest`).
Terraform creates a Fargate-compatible task definition and its execution role.
It uses the image's built-in command by default; set `jmeter_command` only if
the image requires an explicit command or JMX test path. The default task size
is 512 CPU units and 1024 MiB memory.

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
tables. The selected private subnets must have explicit route-table
associations. AWS default VPCs commonly contain public subnets only, so
create/tag private subnets there if needed.

`ecs_cluster_name` and `ecs_task_definition_family` name the new resources
(defaults: `jmeter_ecs` and `jmeter_task`). Terraform creates the task security
group and execution role, so you do not need to supply their IDs or role ARNs.

This configuration creates:

- `ecr.api` for ECR authorization and API requests.
- `ecr.dkr` for image manifest and layer download requests.
- An S3 gateway endpoint for ECR image layers, associated with the discovered
  route tables.
- The ECS endpoint for the Lambda's `RunTask` API call.
- The CloudWatch Logs endpoint for Fargate task logs.

The Lambda and Fargate task security groups can reach the interface endpoints
on TCP 443. Task egress is limited to these AWS endpoints and HTTPS to S3 image
layers. Per your selection, the task cannot reach JMeter test targets until you
add a narrowly scoped egress rule for an authorized target.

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
| `LAMBDA_FUNCTION_NAME` | `github_actions_lambda_name` Terraform output (plain name only; no quotes) |

The workflow is manually started with
**Actions → Trigger JMeter on Fargate → Run workflow**. The workflow branch and
Terraform `github_branch` must match; the IAM trust policy intentionally rejects
other branches.

Do not store AWS access keys in GitHub. The workflow uses GitHub's short-lived
OIDC credentials.
