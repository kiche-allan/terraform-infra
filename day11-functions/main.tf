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

locals {
  # String functions
  project     = "terraform-challenge"
  environment = "dev"
  region      = "us-east-1"

  # upper() / lower() — change case
  project_upper = upper(local.project)
  env_lower     = lower("PRODUCTION")

  # format() — like printf, formats a string
  bucket_name = format("%s-%s-%s", local.project, local.environment, local.region)

  # replace() — swap a substring
  bucket_safe = replace(local.bucket_name, "-", "_")

  # length() — count items in a string, list, or map
  project_length = length(local.project)

  # split() — string into list
  az_string = "us-east-1a,us-east-1b,us-east-1c"
  az_list   = split(",", local.az_string)

  # join() — list into string
  az_joined = join(" | ", local.az_list)

  # List functions
  numbers     = [3, 1, 4, 1, 5, 9, 2, 6]
  numbers_max = max(local.numbers...)   # ... spreads the list as arguments
  numbers_min = min(local.numbers...)
  numbers_sorted = sort(["banana", "apple", "cherry"])

  # Map functions
  tags = {
    Project     = local.project
    Environment = local.environment
    ManagedBy   = "Terraform"
  }
  tag_keys   = keys(local.tags)
  tag_values = values(local.tags)

  # merge() — combine two maps (second map wins on conflict)
  extra_tags    = { Owner = "allan", CostCentre = "engineering" }
  all_tags      = merge(local.tags, local.extra_tags)

  # lookup() — get a value from a map with a default fallback
  env_size = lookup({ dev = "t2.micro", prod = "t3.large" }, local.environment, "t2.micro")

  # Type conversion
  port_number = 8080
  port_string = tostring(local.port_number)
  back_to_num = tonumber("443")

  # contains() — check if item is in a list
  valid_envs    = ["dev", "staging", "prod"]
  is_valid_env  = contains(local.valid_envs, local.environment)

  # flatten() — collapse nested lists into one
  nested   = [["a", "b"], ["c", "d"], ["e"]]
  flat     = flatten(local.nested)

  # cidrsubnet() — calculate subnet CIDRs from a base VPC CIDR
  vpc_cidr     = "10.0.0.0/16"
  subnet_cidrs = [
    cidrsubnet(local.vpc_cidr, 8, 0),  # 10.0.0.0/24
    cidrsubnet(local.vpc_cidr, 8, 1),  # 10.0.1.0/24
    cidrsubnet(local.vpc_cidr, 8, 2),  # 10.0.2.0/24
  ]
}

# Output everything so we can see the results
output "string_functions" {
  value = {
    upper          = local.project_upper
    lower          = local.env_lower
    formatted      = local.bucket_name
    replaced       = local.bucket_safe
    length         = local.project_length
    split_result   = local.az_list
    joined         = local.az_joined
  }
}

output "list_functions" {
  value = {
    max    = local.numbers_max
    min    = local.numbers_min
    sorted = local.numbers_sorted
    flat   = local.flat
  }
}

output "map_functions" {
  value = {
    keys      = local.tag_keys
    values    = local.tag_values
    merged    = local.all_tags
    env_size  = local.env_size
  }
}

output "type_conversion" {
  value = {
    to_string = local.port_string
    to_number = local.back_to_num
    is_valid  = local.is_valid_env
  }
}

output "cidr_functions" {
  value = {
    vpc_cidr     = local.vpc_cidr
    subnet_cidrs = local.subnet_cidrs
  }
}