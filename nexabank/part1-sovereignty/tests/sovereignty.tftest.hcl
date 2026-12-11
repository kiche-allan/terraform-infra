run "rejects_unapproved_region" {
  command   = plan
  variables { aws_region = "eu-west-1" }
  expect_failures = [terraform_data.residency_gate]
}

run "rejects_unknown_data_class" {
  command = plan
  variables {
    data_classes = {
      topsecret = { description = "x", retention_days = 1, direct_decrypt = true }
    }
  }
  expect_failures = [var.data_classes]
}

run "restricted_keys_deny_direct_use" {
  command = plan

  assert {
    condition     = strcontains(data.aws_iam_policy_document.kms["restricted"].json, "DenyUseOutsideS3")
    error_message = "Restricted key must deny cryptographic use outside S3"
  }

  assert {
    condition     = !strcontains(data.aws_iam_policy_document.kms["internal"].json, "DenyUseOutsideS3")
    error_message = "Internal key should allow direct use"
  }

  assert {
    condition     = length(aws_s3_bucket.data) == length(var.data_classes)
    error_message = "Every data class must have exactly one bucket"
  }
}
