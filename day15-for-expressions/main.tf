terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

locals {
  # --- for expressions ---

  # Transform a list into a new list
  environments = ["dev", "staging", "prod"]
  upper_envs   = [for env in local.environments : upper(env)]
  # Result: ["DEV", "STAGING", "PROD"]

  # Transform a list into a map
  env_map = { for env in local.environments : env => "${env}-bucket" }
  # Result: { dev = "dev-bucket", staging = "staging-bucket", prod = "prod-bucket" }

  # Filter with a condition (if clause)
  long_envs = [for env in local.environments : env if length(env) > 3]
  # Result: ["staging"]

  # Transform a map
  instance_types = {
    dev     = "t2.micro"
    staging = "t3.small"
    prod    = "t3.large"
  }
  # Flip keys and values
  flipped = { for k, v in local.instance_types : v => k }
  # Result: { t2.micro = "dev", t3.small = "staging", t3.large = "prod" }

  # --- dynamic blocks ---
  # Define ingress rules as a list of maps
  ingress_rules = [
    { port = 80,  protocol = "tcp", description = "HTTP"  },
    { port = 443, protocol = "tcp", description = "HTTPS" },
    { port = 22,  protocol = "tcp", description = "SSH"   },
    { port = 8080,protocol = "tcp", description = "Alt HTTP" },
  ]
}

# Output for expressions so we can see results
output "for_expressions" {
  value = {
    upper_envs = local.upper_envs
    env_map    = local.env_map
    long_envs  = local.long_envs
    flipped    = local.flipped
  }
}

# Security group using dynamic block
# Without dynamic: you'd write 4 separate ingress blocks
# With dynamic: one block generates all 4 from the list
resource "aws_security_group" "web" {
  name        = "day15-dynamic-sg"
  description = "Security group with dynamic ingress rules"

  dynamic "ingress" {
    for_each = local.ingress_rules
    content {
      from_port   = ingress.value.port
      to_port     = ingress.value.port
      protocol    = ingress.value.protocol
      cidr_blocks = ["0.0.0.0/0"]
      description = ingress.value.description
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "day15-web-sg" }
}

# Multiple S3 buckets using for_each with for expression
resource "aws_s3_bucket" "envs" {
  for_each = toset(local.environments)

  bucket = "day15-${each.key}-${random_id.suffix.hex}"

  tags = {
    Name        = "day15-${each.key}"
    Environment = each.key
  }
}

resource "random_id" "suffix" {
  byte_length = 4
}

output "security_group_id" {
  value = aws_security_group.web.id
}

output "bucket_names" {
  value = { for k, v in aws_s3_bucket.envs : k => v.bucket }
}