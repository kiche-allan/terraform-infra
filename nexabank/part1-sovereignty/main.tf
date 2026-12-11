terraform {
  required_version = ">= 1.6.0"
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
  region = var.aws_region
  default_tags {
    tags = {
      Bank        = "nexabank"
      Environment = var.environment
      ManagedBy   = "Terraform"
      Series      = "precision-infra"
      Part        = "1-sovereignty"
    }
  }
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  account_id    = data.aws_caller_identity.current.account_id
  partition     = data.aws_partition.current.partition
  prefix        = "nexabank-${var.environment}"
  s3_service    = "s3.${var.aws_region}.amazonaws.com"
  boundary_name = "nexabank-${var.environment}-residency-boundary"
  deployer_name = "nexabank-${var.environment}-deployer"
}

# ── 1. Residency gate: plan fails before any API call in an unapproved region ──
resource "terraform_data" "residency_gate" {
  input = var.aws_region

  lifecycle {
    precondition {
      condition     = contains(var.approved_regions, var.aws_region)
      error_message = "RESIDENCY VIOLATION: ${var.aws_region} is not an approved region. Approved: ${join(", ", var.approved_regions)}."
    }
  }
}

# ── 2. Key hierarchy: one customer-managed key per data class ──────────────────
data "aws_iam_policy_document" "kms" {
  for_each = var.data_classes

  statement {
    sid       = "AccountAdministration"
    actions   = ["kms:*"]
    resources = ["*"]
    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
  }

  # Restricted/confidential: cryptographic use only when S3 is the caller.
  # A human with CLI access cannot generate data keys or decrypt directly.
  dynamic "statement" {
    for_each = each.value.direct_decrypt ? [] : [1]
    content {
      sid       = "DenyUseOutsideS3"
      effect    = "Deny"
      actions   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey*", "kms:ReEncrypt*"]
      resources = ["*"]
      principals {
        type        = "AWS"
        identifiers = ["*"]
      }
      condition {
        test     = "StringNotEquals"
        variable = "kms:ViaService"
        values   = [local.s3_service]
      }
    }
  }
}

resource "aws_kms_key" "data" {
  for_each                = var.data_classes
  description             = "NexaBank ${each.key}: ${each.value.description}"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy                  = data.aws_iam_policy_document.kms[each.key].json
  tags                    = { DataClass = each.key }

  depends_on = [terraform_data.residency_gate]
}

resource "aws_kms_alias" "data" {
  for_each      = var.data_classes
  name          = "alias/${local.prefix}-${each.key}"
  target_key_id = aws_kms_key.data[each.key].key_id
}

# ── 3. Classified storage: one bucket per class, bound to its own key ──────────
resource "random_id" "suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "data" {
  #checkov:skip=CKV_AWS_144:Cross-region replication conflicts with data residency obligations (DPA 2019 s48)
  for_each      = var.data_classes
  bucket        = "${local.prefix}-${each.key}-${random_id.suffix.hex}"
  force_destroy = true # lab only

  tags = {
    DataClass     = each.key
    RetentionDays = tostring(each.value.retention_days)
  }

  depends_on = [terraform_data.residency_gate]
}

resource "aws_s3_bucket_versioning" "data" {
  for_each = var.data_classes
  bucket   = aws_s3_bucket.data[each.key].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "data" {
  for_each = var.data_classes
  bucket   = aws_s3_bucket.data[each.key].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.data[each.key].arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "data" {
  for_each                = var.data_classes
  bucket                  = aws_s3_bucket.data[each.key].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

data "aws_iam_policy_document" "bucket" {
  for_each = var.data_classes

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.data[each.key].arn,
      "${aws_s3_bucket.data[each.key].arn}/*",
    ]
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  # If a client specifies an algorithm, it must be aws:kms (blocks AES256 downgrade)
  statement {
    sid       = "DenyNonKmsEncryption"
    effect    = "Deny"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.data[each.key].arn}/*"]
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    condition {
      test     = "StringNotEquals"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["aws:kms"]
    }
    condition {
      test     = "Null"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["false"]
    }
  }

  # If a client specifies a key, it must be THIS class's key (blocks cross-class leakage)
  statement {
    sid       = "DenyWrongClassKey"
    effect    = "Deny"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.data[each.key].arn}/*"]
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    condition {
      test     = "StringNotEquals"
      variable = "s3:x-amz-server-side-encryption-aws-kms-key-id"
      values   = [aws_kms_key.data[each.key].arn]
    }
    condition {
      test     = "Null"
      variable = "s3:x-amz-server-side-encryption-aws-kms-key-id"
      values   = ["false"]
    }
  }

  # No silent offshore copies. Replication requires a reviewed change that removes this.
  statement {
    sid       = "DenyReplicationConfiguration"
    effect    = "Deny"
    actions   = ["s3:PutReplicationConfiguration"]
    resources = [aws_s3_bucket.data[each.key].arn]
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
  }
}

resource "aws_s3_bucket_policy" "data" {
  for_each   = var.data_classes
  bucket     = aws_s3_bucket.data[each.key].id
  policy     = data.aws_iam_policy_document.bucket[each.key].json
  depends_on = [aws_s3_bucket_public_access_block.data]
}

# ── 4. Region guardrail: even AdministratorAccess cannot leave approved regions ─
data "aws_iam_policy_document" "boundary" {
  statement {
    sid       = "AllowWithinBoundary"
    actions   = ["*"]
    resources = ["*"]
  }

  statement {
    sid    = "DenyUnapprovedRegions"
    effect = "Deny"
    not_actions = [
      "iam:*", "sts:*", "organizations:*", "account:*", "support:*",
      "cloudfront:*", "route53:*", "budgets:*", "health:*", "trustedadvisor:*",
    ]
    resources = ["*"]
    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestedRegion"
      values   = var.approved_regions
    }
  }

  # Prevent privilege escalation: the role cannot remove or rewrite its own boundary
  statement {
    sid    = "ProtectBoundary"
    effect = "Deny"
    actions = [
      "iam:DeleteRolePermissionsBoundary", "iam:PutRolePermissionsBoundary",
      "iam:CreatePolicyVersion", "iam:DeletePolicy", "iam:DeletePolicyVersion",
      "iam:SetDefaultPolicyVersion",
    ]
    resources = [
      "arn:${local.partition}:iam::${local.account_id}:role/${local.deployer_name}",
      "arn:${local.partition}:iam::${local.account_id}:policy/${local.boundary_name}",
    ]
  }
}

resource "aws_iam_policy" "boundary" {
  name   = local.boundary_name
  policy = data.aws_iam_policy_document.boundary.json
}

data "aws_iam_policy_document" "deployer_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
  }
}

resource "aws_iam_role" "deployer" {
  name                 = local.deployer_name
  assume_role_policy   = data.aws_iam_policy_document.deployer_trust.json
  permissions_boundary = aws_iam_policy.boundary.arn
}

# Deliberately over-privileged — the boundary is what holds the line
resource "aws_iam_role_policy_attachment" "deployer_admin" {
  role       = aws_iam_role.deployer.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AdministratorAccess"
}

# ── Outputs ────────────────────────────────────────────────────────────────────
output "bucket_names"       { value = { for k, b in aws_s3_bucket.data : k => b.bucket } }
output "key_aliases"        { value = { for k, a in aws_kms_alias.data : k => a.name } }
output "restricted_bucket"  { value = aws_s3_bucket.data["restricted"].bucket }
output "restricted_key_arn" { value = aws_kms_key.data["restricted"].arn }
output "internal_key_arn"   { value = aws_kms_key.data["internal"].arn }
output "deployer_role_arn"  { value = aws_iam_role.deployer.arn }
