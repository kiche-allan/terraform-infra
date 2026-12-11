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

# --- Networking (use default VPC for simplicity) ---
data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# --- Random password ---
resource "random_password" "db" {
  length  = 16
  special = false
}

# --- Security Group ---
resource "aws_security_group" "rds" {
  name        = "day23-rds-sg"
  description = "RDS PostgreSQL security group"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/8"]
    description = "PostgreSQL from private network"
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "day23-rds-sg" }
}

# --- DB Subnet Group ---
resource "aws_db_subnet_group" "main" {
  name       = "day23-db-subnet-group"
  subnet_ids = data.aws_subnets.default.ids

  tags = { Name = "day23-db-subnet-group" }
}

# --- DB Parameter Group ---
resource "aws_db_parameter_group" "postgres" {
  name   = "day23-postgres-params"
  family = "postgres16"

  parameter {
    name  = "log_connections"
    value = "1"
  }

  parameter {
    name  = "log_disconnections"
    value = "1"
  }

  tags = { Name = "day23-postgres-params" }
}

# --- RDS Instance ---
resource "aws_db_instance" "main" {
  identifier        = "day23-postgres"
  engine            = "postgres"
  engine_version    = "16.3"
  instance_class    = "db.t3.micro"
  allocated_storage = 20
  storage_type      = "gp2"

  db_name  = "appdb"
  username = "dbadmin"
  password = random_password.db.result

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds.id]
  parameter_group_name   = aws_db_parameter_group.postgres.name

  # For the lab — never true in production
  publicly_accessible     = false
  skip_final_snapshot     = true
  deletion_protection     = false
  backup_retention_period = 0

  tags = { Name = "day23-postgres" }
}

# --- Outputs ---
output "db_endpoint" { value = aws_db_instance.main.endpoint }
output "db_name"     { value = aws_db_instance.main.db_name }
output "db_port"     { value = aws_db_instance.main.port }

output "db_password" {
  value     = random_password.db.result
  sensitive = true
}