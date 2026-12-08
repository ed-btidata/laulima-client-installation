# =============================================================================
# Unified Core Variables (SPEC.md Section 6 — Identical Across GCP, AWS, Azure)
# =============================================================================

variable "brand_name" {
  description = "Customer-facing brand name displayed across the Laulima AI Portal and Admin UI."
  type        = string
  default     = "Laulima AI"

  validation {
    condition     = length(trimspace(var.brand_name)) > 0
    error_message = "brand_name must be a non-empty string."
  }
}

variable "initial_admin_email" {
  description = "Email address of the initial Laulima AI Admin user bootstrapped on first sign-in."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.initial_admin_email))
    error_message = "initial_admin_email must be a valid email address."
  }
}

variable "bti_container_image" {
  description = "Closed Laulima AI container image URI published to BTI's private registry."
  type        = string
  default     = "registry.btidata.com/laulima-ai/app:v1.0.0"

  validation {
    condition     = can(regex("^[a-zA-Z0-9.-]+\\.[a-zA-Z0-9.-]+(:[0-9]+)?/.+", var.bti_container_image))
    error_message = "bti_container_image must include a registry hostname and image path (e.g., registry.btidata.com/laulima-ai/app:v1.0.0)."
  }
}

variable "bti_registry_username" {
  description = "Per-tenant revocable pull username for BTI's private container registry."
  type        = string

  validation {
    condition     = length(trimspace(var.bti_registry_username)) > 0
    error_message = "bti_registry_username must be non-empty."
  }
}

variable "bti_registry_password" {
  description = "Per-tenant revocable pull token for BTI's private container registry (stored in AWS Secrets Manager)."
  type        = string
  sensitive   = true

  validation {
    condition     = length(trimspace(var.bti_registry_password)) > 0
    error_message = "bti_registry_password must be non-empty."
  }
}

variable "bti_license_server_url" {
  description = "Base HTTPS URL of the BTI License Control Plane for Ed25519 entitlement heartbeats and usage reporting."
  type        = string
  default     = "https://license.btidata.com"

  validation {
    condition     = startswith(var.bti_license_server_url, "https://")
    error_message = "bti_license_server_url must begin with https://."
  }
}

variable "bti_license_key" {
  description = "Customer tenant license key issued by BTI (stored in AWS Secrets Manager)."
  type        = string
  sensitive   = true

  validation {
    condition     = length(trimspace(var.bti_license_key)) > 0
    error_message = "bti_license_key must be non-empty."
  }
}

variable "llm_provider" {
  description = "Active LLM backend provider (vertex_ai, aws_bedrock, azure_openai, or gemini_api)."
  type        = string
  default     = "aws_bedrock"

  validation {
    condition     = contains(["vertex_ai", "aws_bedrock", "azure_openai", "gemini_api"], var.llm_provider)
    error_message = "llm_provider must be one of: vertex_ai, aws_bedrock, azure_openai, gemini_api."
  }
}

variable "custom_domain" {
  description = "Optional custom HTTPS domain routed to the Laulima AI ALB (e.g., laulima.acme.com)."
  type        = string
  default     = ""

  validation {
    condition     = var.custom_domain == "" || can(regex("^[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}$", var.custom_domain))
    error_message = "custom_domain must be empty or a valid domain name."
  }
}

variable "enable_entra_id_sso" {
  description = "Enable optional Microsoft Entra ID SSO alongside Google SSO and Passwordless Email Link."
  type        = bool
  default     = false
}

variable "sf_environment_slugs" {
  description = "List of Salesforce environment slugs for which isolated 4-secret containers and GitHub PAT shells are provisioned."
  type        = list(string)
  default     = ["prod"]

  validation {
    condition = length(var.sf_environment_slugs) > 0 && alltrue([
      for s in var.sf_environment_slugs : can(regex("^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$", s))
    ])
    error_message = "sf_environment_slugs must be non-empty and each slug must be 3-40 lowercase alphanumeric/hyphen characters."
  }
}

# =============================================================================
# AWS-Specific Placement & Operational Variables (SPEC.md Section 6)
# =============================================================================

variable "aws_region" {
  description = "Primary AWS region for ECS Fargate, RDS PostgreSQL, Secrets Manager, CodeBuild, and EventBridge."
  type        = string
  default     = "us-east-1"
}

variable "vpc_id" {
  description = "Optional existing AWS VPC ID. When omitted (empty string), Terraform creates a dedicated private VPC."
  type        = string
  default     = ""
}

variable "private_subnet_ids" {
  description = "Existing private subnet IDs when vpc_id is supplied (ignored when Terraform creates the VPC)."
  type        = list(string)
  default     = []
}

variable "public_subnet_ids" {
  description = "Existing public subnet IDs for the ALB when vpc_id is supplied (ignored when Terraform creates the VPC)."
  type        = list(string)
  default     = []
}

variable "acm_certificate_arn" {
  description = "Optional ACM TLS certificate ARN to attach an HTTPS (443) listener to the Application Load Balancer."
  type        = string
  default     = ""
}

variable "mailer_provider" {
  description = "Outbound email adapter for magic links, invitations, and guidance notifications."
  type        = string
  default     = "ses"

  validation {
    condition     = contains(["ses", "smtp"], var.mailer_provider)
    error_message = "mailer_provider on AWS must be one of: ses, smtp."
  }
}

variable "rds_instance_class" {
  description = "Amazon RDS PostgreSQL 16 instance class."
  type        = string
  default     = "db.t4g.medium"
}

variable "ecs_desired_count" {
  description = "Desired number of ECS Fargate tasks."
  type        = number
  default     = 2
}

variable "ecs_cpu" {
  description = "Fargate task CPU units."
  type        = number
  default     = 1024
}

variable "ecs_memory" {
  description = "Fargate task memory in MiB."
  type        = number
  default     = 2048
}

variable "github_repo_url" {
  description = "HTTPS URL of the customer's Salesforce SFDX GitHub repository for CodeBuild triggers."
  type        = string
  default     = "https://github.com/example-org/salesforce-org"
}

variable "deletion_protection" {
  description = "Enable deletion protection and final snapshot on RDS PostgreSQL."
  type        = bool
  default     = true
}
