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
  description = "Closed Laulima AI container image URI published to BTI's private GCP Artifact Registry (or external registry when registry_auth_mode = 'basic_auth')."
  type        = string
  default     = "us-central1-docker.pkg.dev/bti-ai-consulting/laulima-ai/app:v1.0.0"

  validation {
    condition     = can(regex("^[a-zA-Z0-9.-]+\\.[a-zA-Z0-9.-]+(:[0-9]+)?/.+", var.bti_container_image))
    error_message = "bti_container_image must include a registry hostname and image path (e.g., us-central1-docker.pkg.dev/bti-ai-consulting/laulima-ai/app:v1.0.0)."
  }
}

variable "registry_auth_mode" {
  description = "Container registry authentication mode: 'gcp_iam_keyless' pulls directly from BTI's GCP Artifact Registry via client Cloud Run service agent IAM (zero static keys, Org Policy compliant); 'basic_auth' creates a local Artifact Registry remote proxy using bti_registry_username/bti_registry_password."
  type        = string
  default     = "gcp_iam_keyless"

  validation {
    condition     = contains(["gcp_iam_keyless", "basic_auth"], var.registry_auth_mode)
    error_message = "registry_auth_mode must be 'gcp_iam_keyless' or 'basic_auth'."
  }
}

variable "bti_registry_username" {
  description = "Optional per-tenant pull username (required only when registry_auth_mode = 'basic_auth'; leave empty for 'gcp_iam_keyless')."
  type        = string
  default     = ""
}

variable "bti_registry_password" {
  description = "Optional per-tenant revocable pull password/token (required only when registry_auth_mode = 'basic_auth'; leave empty for 'gcp_iam_keyless')."
  type        = string
  sensitive   = true
  default     = ""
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
  description = "Customer tenant license key issued by BTI (stored in GCP Secret Manager)."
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
  default     = "vertex_ai"

  validation {
    condition     = contains(["vertex_ai", "aws_bedrock", "azure_openai", "gemini_api"], var.llm_provider)
    error_message = "llm_provider must be one of: vertex_ai, aws_bedrock, azure_openai, gemini_api."
  }
}

variable "custom_domain" {
  description = "Optional custom HTTPS domain mapped to the Laulima AI Cloud Run service (e.g., laulima.acme.com)."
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
# GCP-Specific Placement & Operational Variables (SPEC.md Section 6)
# =============================================================================

variable "gcp_project_id" {
  description = "Target customer GCP project ID where Laulima AI is deployed."
  type        = string

  validation {
    condition     = length(trimspace(var.gcp_project_id)) > 0
    error_message = "gcp_project_id must be non-empty."
  }
}

variable "gcp_region" {
  description = "Primary GCP region for Cloud Run, Cloud SQL, Artifact Registry, Cloud Build, and Cloud Scheduler."
  type        = string
  default     = "us-central1"
}

variable "mailer_provider" {
  description = "Outbound email adapter for magic links, invitations, and guidance notifications."
  type        = string
  default     = "smtp"

  validation {
    condition     = contains(["smtp", "gmail"], var.mailer_provider)
    error_message = "mailer_provider on GCP must be one of: smtp, gmail."
  }
}

variable "cloud_sql_tier" {
  description = "Cloud SQL PostgreSQL 16 machine tier."
  type        = string
  default     = "db-custom-2-4096"
}

variable "cloud_run_min_instances" {
  description = "Minimum warm Cloud Run instances."
  type        = number
  default     = 1
}

variable "cloud_run_max_instances" {
  description = "Maximum auto-scaled Cloud Run instances."
  type        = number
  default     = 10
}

variable "github_repo_owner" {
  description = "GitHub organization or owner hosting the customer's Salesforce SFDX repository."
  type        = string
  default     = "example-org"
}

variable "github_repo_name" {
  description = "GitHub repository name hosting the customer's Salesforce SFDX metadata."
  type        = string
  default     = "salesforce-org"
}

variable "deletion_protection" {
  description = "Enable deletion protection on Cloud SQL and Cloud Run resources."
  type        = bool
  default     = true
}
