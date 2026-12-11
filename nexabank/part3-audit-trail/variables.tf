variable "environment" {
  type    = string
  default = "prod"
}

variable "localstack_endpoint" {
  type    = string
  default = "http://localhost:4566"
}

variable "lock_mode" {
  description = "Object Lock mode for audit evidence. Only COMPLIANCE is accepted: GOVERNANCE can be bypassed by privileged users."
  type        = string
  default     = "COMPLIANCE"

  validation {
    condition     = var.lock_mode == "COMPLIANCE"
    error_message = "Audit evidence must use COMPLIANCE mode. GOVERNANCE mode can be bypassed with s3:BypassGovernanceRetention."
  }
}

variable "retention_days" {
  description = "Default retention. Lab: 1 day. Production: aligned with AML record-keeping, typically 7 years (2555 days)."
  type        = number
  default     = 1

  validation {
    condition     = var.retention_days >= 1
    error_message = "Retention must be at least 1 day."
  }
}
