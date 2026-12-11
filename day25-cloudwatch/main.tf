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

resource "aws_sns_topic" "alerts" {
  name = "day25-alerts"
  tags = { Name = "day25-alerts" }
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = "allankiche18@gmail.com"
}

resource "aws_cloudwatch_log_group" "app" {
  name              = "/app/day25"
  retention_in_days = 7
  tags              = { Name = "day25-log-group" }
}

resource "aws_cloudwatch_log_metric_filter" "errors" {
  name           = "day25-error-count"
  log_group_name = aws_cloudwatch_log_group.app.name
  pattern        = "ERROR"

  metric_transformation {
    name      = "ErrorCount"
    namespace = "Day25/App"
    value     = "1"
  }
}

resource "aws_cloudwatch_metric_alarm" "high_errors" {
  alarm_name          = "day25-high-errors"
  alarm_description   = "Fires when error count exceeds threshold"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "ErrorCount"
  namespace           = "Day25/App"
  period              = 300
  statistic           = "Sum"
  threshold           = 5
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
  tags                = { Name = "day25-high-errors" }
}

resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "day25-cpu-high"
  alarm_description   = "EC2 CPU utilization above 80%"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 120
  statistic           = "Average"
  threshold           = 80
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  tags                = { Name = "day25-cpu-high" }
}

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "day25-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          title   = "App Error Count"
          region  = "us-east-1"
          period  = 300
          stat    = "Sum"
          view    = "timeSeries"
          stacked = false
          metrics = [["Day25/App", "ErrorCount"]]
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          title   = "EC2 CPU Utilization"
          region  = "us-east-1"
          period  = 120
          stat    = "Average"
          view    = "timeSeries"
          stacked = false
          metrics = [["AWS/EC2", "CPUUtilization"]]
        }
      },
      {
        type   = "log"
        x      = 0
        y      = 6
        width  = 24
        height = 6
        properties = {
          title  = "Recent App Logs"
          region = "us-east-1"
          query  = "SOURCE '/app/day25' | fields @timestamp, @message | sort @timestamp desc | limit 20"
          view   = "table"
        }
      }
    ]
  })
}

output "sns_topic_arn"     { value = aws_sns_topic.alerts.arn }
output "log_group_name"    { value = aws_cloudwatch_log_group.app.name }
output "dashboard_name"    { value = aws_cloudwatch_dashboard.main.dashboard_name }
output "alarm_high_errors" { value = aws_cloudwatch_metric_alarm.high_errors.alarm_name }
