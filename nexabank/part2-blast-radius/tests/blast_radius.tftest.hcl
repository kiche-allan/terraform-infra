run "rejects_tld_wide_allowlist" {
  command = plan
  variables {
    approved_egress_domains = [".com"]
  }
  expect_failures = [var.approved_egress_domains]
}

run "rejects_cloud_wide_allowlist" {
  command = plan
  variables {
    approved_egress_domains = ["amazonaws.com"]
  }
  expect_failures = [var.approved_egress_domains]
}

run "controls_are_present" {
  command = plan

  assert {
    condition     = aws_instance.probe.metadata_options[0].http_tokens == "required"
    error_message = "IMDSv2 must be enforced"
  }

  assert {
    condition     = contains(aws_networkfirewall_firewall_policy.main.firewall_policy[0].stateful_default_actions, "aws:drop_established")
    error_message = "Firewall must drop traffic not explicitly allowed"
  }

  assert {
    condition     = strcontains(aws_vpc_endpoint.s3.policy, "aws:ResourceAccount")
    error_message = "S3 endpoint must restrict access to this account's buckets"
  }
}
