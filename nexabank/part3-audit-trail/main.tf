terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# LocalStack: an AWS emulator running in Docker. Dummy credentials; nothing reaches real AWS.
provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
    s3  = var.localstack_endpoint
    kms = var.localstack_endpoint
    sts = var.localstack_endpoint
    iam = var.localstack_endpoint
  }

  default_tags {
    tags = {
      Bank        = "nexabank"
      Environment = var.environment
      ManagedBy   = "Terraform"
      Series      = "precision-infra"
      Part        = "3-audit-trail"
    }
  }
}

locals {
  prefix = "nexabank-${var.environment}"
}

# ── Key for the audit data class ─────────────────────────────────────────────
resource "aws_kms_key" "audit" {
  description             = "NexaBank audit evidence"
  enable_key_rotation     = true
  deletion_window_in_days = 7

  lifecycle {
    prevent_destroy = true
  }
  tags                    = { DataClass = "audit" }
}

resource "aws_kms_alias" "audit" {
  name          = "alias/${local.prefix}-audit"
  target_key_id = aws_kms_key.audit.key_id
}

# ── Write-once evidence store ────────────────────────────────────────────────
resource "aws_s3_bucket" "audit" {
  bucket              = "${local.prefix}-audit-trail"
  object_lock_enabled = true

  lifecycle {
    prevent_destroy = true
  }
  tags                = { DataClass = "audit" }
}

resource "aws_s3_bucket_versioning" "audit" {
  bucket = aws_s3_bucket.audit.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_object_lock_configuration" "audit" {
  bucket = aws_s3_bucket.audit.id

  rule {
    default_retention {
      mode = var.lock_mode
      days = var.retention_days
    }
  }

  depends_on = [aws_s3_bucket_versioning.audit]
}

resource "aws_s3_bucket_server_side_encryption_configuration" "audit" {
  bucket = aws_s3_bucket.audit.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.audit.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "audit" {
  bucket                  = aws_s3_bucket.audit.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "audit_bucket" {
  value = aws_s3_bucket.audit.bucket
}

output "audit_key_arn" {
  value = aws_kms_key.audit.arn
}
