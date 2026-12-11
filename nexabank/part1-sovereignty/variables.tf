variable "aws_region" {
  type    = string
  default = "us-east-1"
}

# Single source of truth for residency. Lab stand-in: us-east-1.
# Production would use the approved in-country/regional footprint + external key store.
variable "approved_regions" {
  type    = list(string)
  default = ["us-east-1"]
}

variable "environment" {
  type    = string
  default = "prod"
}

variable "data_classes" {
  description = "Data classification scheme. Every bucket and key belongs to exactly one class."
  type = map(object({
    description    = string
    retention_days = number
    direct_decrypt = bool # false = key usable only through S3, never via raw KMS calls
  }))

  default = {
    restricted = {
      description    = "Customer PII and KYC documents"
      retention_days = 2555
      direct_decrypt = false
    }
    confidential = {
      description    = "Transaction records and statements"
      retention_days = 2555
      direct_decrypt = false
    }
    internal = {
      description    = "Operational, non-customer data"
      retention_days = 365
      direct_decrypt = true
    }
  }

  validation {
    condition = alltrue([
      for k in keys(var.data_classes) : contains(["restricted", "confidential", "internal"], k)
    ])
    error_message = "Unknown data class. Allowed: restricted, confidential, internal."
  }
}
