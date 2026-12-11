variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "environment" {
  type    = string
  default = "prod"
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "approved_egress_domains" {
  description = "The only external destinations the app tier may reach. Everything else is dropped."
  type        = list(string)
  default     = ["sandbox.safaricom.co.ke", "api.safaricom.co.ke"]

  validation {
    condition = alltrue([
      for d in var.approved_egress_domains :
      can(regex("^\\.?[a-z0-9-]+(\\.[a-z0-9-]+)+$", d)) && length(split(".", trimprefix(d, "."))) >= 3
    ])
    error_message = "Egress domains must be specific (at least three labels, e.g. api.example.co.ke). Broad entries such as .com or amazonaws.com are rejected."
  }
}
