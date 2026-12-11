run "rejects_governance_mode" {
  command = plan
  variables {
    lock_mode = "GOVERNANCE"
  }
  expect_failures = [var.lock_mode]
}

run "rejects_zero_retention" {
  command = plan
  variables {
    retention_days = 0
  }
  expect_failures = [var.retention_days]
}

run "evidence_controls_present" {
  command = plan

  assert {
    condition     = aws_s3_bucket.audit.object_lock_enabled == true
    error_message = "Audit bucket must have Object Lock enabled"
  }

  assert {
    condition     = aws_s3_bucket_versioning.audit.versioning_configuration[0].status == "Enabled"
    error_message = "Object Lock requires versioning"
  }

  assert {
    condition     = aws_kms_key.audit.enable_key_rotation == true
    error_message = "Audit key must rotate"
  }
}
