terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "azurerm" {
  subscription_id = var.azure_subscription_id

  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
  }
}

data "azurerm_client_config" "current" {}

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
  numeric = true
}

resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.azure_location
  tags     = local.common_tags
}

locals {
  common_tags = {
    application = "laulima-ai"
    managed_by  = "terraform"
    cloud       = "azure"
  }

  registry_server = split("/", var.bti_container_image)[0]
  app_name        = "ca-laulima-ai"
  env_slugs       = toset(var.sf_environment_slugs)

  # Uses Container Apps Environment default_domain to avoid dependency cycles on azurerm_container_app.app
  app_auth_url   = var.custom_domain != "" ? "https://${var.custom_domain}" : "https://${local.app_name}.${azurerm_container_app_environment.main.default_domain}"
  app_public_url = var.custom_domain != "" ? "https://${var.custom_domain}" : "https://${azurerm_container_app.app.ingress[0].fqdn}"
}
