resource "aws_networkfirewall_rule_group" "egress_allowlist" {
  name     = "${local.prefix}-egress-allowlist"
  type     = "STATEFUL"
  capacity = 100

  rule_group {
    stateful_rule_options {
      rule_order = "STRICT_ORDER"
    }
    rules_source {
      rules_source_list {
        generated_rules_type = "ALLOWLIST"
        target_types         = ["TLS_SNI", "HTTP_HOST"]
        targets              = var.approved_egress_domains
      }
    }
  }
}

resource "aws_networkfirewall_firewall_policy" "main" {
  name = "${local.prefix}-egress-policy"

  firewall_policy {
    stateless_default_actions          = ["aws:forward_to_sfe"]
    stateless_fragment_default_actions = ["aws:forward_to_sfe"]

    stateful_engine_options {
      rule_order = "STRICT_ORDER"
    }

    stateful_default_actions = ["aws:drop_established", "aws:alert_established"]

    stateful_rule_group_reference {
      priority     = 10
      resource_arn = aws_networkfirewall_rule_group.egress_allowlist.arn
    }
  }
}

resource "aws_networkfirewall_firewall" "main" {
  name                = "${local.prefix}-egress-firewall"
  firewall_policy_arn = aws_networkfirewall_firewall_policy.main.arn
  vpc_id              = aws_vpc.main.id
  delete_protection   = false

  subnet_mapping {
    subnet_id = aws_subnet.firewall.id
  }
}

locals {
  firewall_endpoint_id = one([
    for s in aws_networkfirewall_firewall.main.firewall_status[0].sync_states : s.attachment[0].endpoint_id
  ])
}

resource "aws_cloudwatch_log_group" "firewall_alert" {
  name              = "/nexabank/${var.environment}/firewall-alert"
  retention_in_days = 7
}

resource "aws_networkfirewall_logging_configuration" "main" {
  firewall_arn = aws_networkfirewall_firewall.main.arn

  logging_configuration {
    log_destination_config {
      log_destination      = { logGroup = aws_cloudwatch_log_group.firewall_alert.name }
      log_destination_type = "CloudWatchLogs"
      log_type             = "ALERT"
    }
  }
}
