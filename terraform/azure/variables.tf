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
  description = "Per-tenant revocable pull token for BTI's private container registry (passed strictly as a write-only Container Apps registry secret)."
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
  description = "Customer tenant license key issued by BTI (stored in Azure Key Vault)."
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
  default     = "azure_openai"

  validation {
    condition     = contains(["vertex_ai", "aws_bedrock", "azure_openai", "gemini_api"], var.llm_provider)
    error_message = "llm_provider must be one of: vertex_ai, aws_bedrock, azure_openai, gemini_api."
  }
}

variable "custom_domain" {
  description = "Optional custom HTTPS domain mapped to the Laulima AI Container App (e.g., laulima.acme.com)."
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
  description = "List of Salesforce environment slugs for which isolated 4-secret Key Vault naming conventions are documented across App and Prod-Release vaults."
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
# Azure-Specific Placement & Operational Variables (SPEC.md Section 6)
# =============================================================================

variable "azure_subscription_id" {
  description = "Target customer Azure Subscription UUID where Laulima AI is deployed."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.azure_subscription_id))
    error_message = "azure_subscription_id must be a valid Azure Subscription UUID."
  }
}

variable "azure_location" {
  description = "Primary Azure region for Resource Group, Container Apps, PostgreSQL Flexible Server, and Key Vault."
  type        = string
  default     = "eastus2"
}

variable "resource_group_name" {
  description = "Target Azure Resource Group name created for Laulima AI."
  type        = string

  validation {
    condition     = length(trimspace(var.resource_group_name)) > 0
    error_message = "resource_group_name must be non-empty."
  }
}

variable "mailer_provider" {
  description = "Outbound email adapter for magic links, invitations, and guidance notifications."
  type        = string
  default     = "acs"

  validation {
    condition     = contains(["acs", "smtp"], var.mailer_provider)
    error_message = "mailer_provider on Azure must be one of: acs, smtp."
  }
}

variable "postgres_sku_name" {
  description = "Azure Database for PostgreSQL Flexible Server SKU."
  type        = string
  default     = "GP_Standard_D2s_v3"
}

variable "postgres_storage_mb" {
  description = "Azure Database for PostgreSQL Flexible Server storage size in MB."
  type        = number
  default     = 32768
}

variable "azure_openai_endpoint" {
  description = "Optional Azure OpenAI Service HTTPS endpoint when llm_provider = azure_openai."
  type        = string
  default     = ""
}

variable "azure_openai_deployment" {
  description = "Azure OpenAI model deployment name when llm_provider = azure_openai."
  type        = string
  default     = "gpt-4o"
}

variable "sf_prod_release_runner_image" {
  description = "Closed Salesforce CLI release runner image used exclusively by the isolated Production Release Container Apps Job."
  type        = string
  default     = "registry.btidata.com/laulima-ai/sf-cli-runner:v1.0.0"

  validation {
    condition     = can(regex("^[a-zA-Z0-9.-]+\\.[a-zA-Z0-9.-]+(:[0-9]+)?/.+", var.sf_prod_release_runner_image))
    error_message = "sf_prod_release_runner_image must include a registry hostname and image path (e.g., registry.btidata.com/laulima-ai/sf-cli-runner:v1.0.0)."
  }
}
