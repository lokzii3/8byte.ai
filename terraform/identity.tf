variable "repository_subject" {
  description = "Exact GitHub OIDC subject before :environment:<name>"
  type        = string
  default     = "repo:lokzii3@83756853/8byte.ai@1499284214"
}

variable "enable_production" {
  type    = bool
  default = false
}

locals {
  targets = toset(var.enable_production ? ["staging", "production"] : ["staging"])
  issuer  = "token.actions.githubusercontent.com"
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://${local.issuer}"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "server" {
  name_prefix = "task-ssm-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.server.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "server" {
  role = aws_iam_role.server.name
}

resource "aws_iam_role" "deploy" {
  for_each    = local.targets
  name_prefix = "task-${each.key}-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.issuer}:aud" = "sts.amazonaws.com"
          "${local.issuer}:sub" = "${var.repository_subject}:environment:${each.key}"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "deploy" {
  for_each = local.targets
  role     = aws_iam_role.deploy[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "ssm:SendCommand"
        Resource = [
          "arn:aws:ssm:us-east-1::document/AWS-RunShellScript",
          aws_instance.app[each.key].arn
        ]
      },
      {
        Effect   = "Allow"
        Action   = "ssm:GetCommandInvocation"
        Resource = "*"
      }
    ]
  })
}

output "github_variables" {
  value = { for name in local.targets : name => {
    AWS_ROLE_ARN = aws_iam_role.deploy[name].arn
    INSTANCE_ID  = aws_instance.app[name].id
  } }
}
