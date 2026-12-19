# Terraform setup

Use Docker Desktop and the default local AWS credentials in ~/.aws. Confirm
the AWS account with `aws sts get-caller-identity`. This stack uses the default
VPC in us-east-1. It creates a GitHub OIDC provider, IAM roles and a billable
Ubuntu t3.small with an encrypted 20 GB disk and public IPv4 for outbound access.
No inbound SSH rule or key pair is needed.

The default trust prefix is `repo:lokzii3/8byte.ai`. Check the repository
owner and name. For GitHub immutable subjects or a different repository,
set `repository_subject` in terraform/terraform.tfvars to the exact OIDC
subject shown by the workflow before the final `:environment:staging`.
Keep the match exact. Reapply after a change.

Run in PowerShell from the project root.

```powershell
.\terraform\deploy.ps1 plan
.\terraform\deploy.ps1 apply
.\terraform\deploy.ps1 output
```

Review the plan and type apply only when ready. Keep Terraform state private,
backed up and outside shared folders. This script uses local state in terraform/.
If the AWS account already has a GitHub OIDC provider, reuse it before applying
instead of creating a duplicate. Do not remove a provider shared by other apps.

By default only staging is created. For a second billable host add
`enable_production = true` to terraform/terraform.tfvars and repeat plan and apply.
Refresh GitHub variables whenever an instance or role changes.

See [deployment instructions](../CI-CD.md) for permissions, approvals and access.
The database uses a local Docker volume. Back up before replacement or running
`.\terraform\deploy.ps1 destroy`, which removes the stack including the database.
