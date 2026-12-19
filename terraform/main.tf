terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.100"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

data "aws_vpc" "default" {
  default = true
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_security_group" "app" {
  name_prefix = "task-ssm-"
  vpc_id      = data.aws_vpc.default.id
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "app" {
  for_each                    = local.targets
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.small"
  iam_instance_profile        = aws_iam_instance_profile.server.name
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.app.id]
  user_data                   = file("bootstrap.sh")
  tags                        = { Name = "task-manager-${each.key}" }

  metadata_options {
    http_tokens = "required"
  }
  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }
  lifecycle {
    ignore_changes = [ami]
  }
}

