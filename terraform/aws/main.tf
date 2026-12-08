terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Application = "laulima-ai"
      ManagedBy   = "terraform"
      Cloud       = "aws"
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name_prefix      = "laulima-ai"
  secret_prefix    = "laulima-ai"
  env_slugs        = toset(var.sf_environment_slugs)
  default_env_slug = var.sf_environment_slugs[0]
  create_vpc       = var.vpc_id == ""
}
