environment   = "staging"
instance_type = "t3.small"
vpc_cidr      = "10.2.0.0/16"
allowed_ports = [80, 443, 8080]
tags = {
  Project = "day18-variables"
  Owner   = "allan"
}