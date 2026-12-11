terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
        random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# --- 1. create_before_destroy ---
# Default behavior: destroy old → create new (causes downtime)
# With this: create new → destroy old (zero downtime replacement)
resource "aws_security_group" "web" {
  name_prefix = "day12-web-"
  description = "Day 12 lifecycle demo"

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  lifecycle {
    create_before_destroy = true
  }

  tags = {
    Name      = "day12-web-sg"
    ManagedBy = "Terraform"
  }
}

# --- 2. prevent_destroy ---
# Terraform will refuse to destroy this resource even with terraform destroy
# Uncomment to test — it will block the destroy command
resource "aws_s3_bucket" "critical" {
  bucket = "day12-critical-data-${random_id.suffix.hex}"

  lifecycle {
    prevent_destroy = false # protects production buckets from accidental deletion
  }

  tags = {
    Name      = "day12-critical"
    ManagedBy = "Terraform"
  }
}

resource "random_id" "suffix" {
  byte_length = 4
}

# --- 3. ignore_changes ---
# Terraform will stop tracking changes to specified attributes
# Useful when something outside Terraform modifies a resource
resource "aws_instance" "web" {
  ami                    = data.aws_ami.amazon_linux.id
  instance_type          = "t2.micro"
  vpc_security_group_ids = [aws_security_group.web.id]

  tags = {
    Name        = "day12-web"
    ManagedBy   = "Terraform"
    LastUpdated = "2026-11-10"  # someone might update this manually in AWS console
  }

  lifecycle {
    ignore_changes = [
      tags["LastUpdated"],  # ignore manual tag changes
      ami,                  # don't replace instance when a newer AMI is released
    ]
  }
}

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

output "security_group_id" {
  value = aws_security_group.web.id
}

output "instance_id" {
  value = aws_instance.web.id
}

output "bucket_name" {
  value = aws_s3_bucket.critical.bucket
}