resource "azurerm_log_analytics_workspace" "main" {
  name                = "law-laulima-ai-${random_string.suffix.result}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.common_tags
}

resource "azurerm_container_app_environment" "main" {
  name                       = "cae-laulima-ai"
  location                   = azurerm_resource_group.main.location
  resource_group_name        = azurerm_resource_group.main.name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  tags                       = local.common_tags
}

resource "azurerm_container_app" "app" {
  name                         = local.app_name
  container_app_environment_id = azurerm_container_app_environment.main.id
  resource_group_name          = azurerm_resource_group.main.name
  revision_mode                = "Single"
  tags                         = local.common_tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  registry {
    server               = local.registry_server
    username             = var.bti_registry_username
    password_secret_name = "bti-registry-password"
  }

  # Write-only registry pull secret (never stored in App Key Vault or exposed in container env)
  secret {
    name  = "bti-registry-password"
    value = var.bti_registry_password
  }

  secret {
    name                = "bti-license-key"
    key_vault_secret_id = azurerm_key_vault_secret.bti_license_key.versionless_id
    identity            = azurerm_user_assigned_identity.app.id
  }

  secret {
    name                = "database-url"
    key_vault_secret_id = azurerm_key_vault_secret.database_url.versionless_id
    identity            = azurerm_user_assigned_identity.app.id
  }

  secret {
    name                = "auth-secret"
    key_vault_secret_id = azurerm_key_vault_secret.auth_secret.versionless_id
    identity            = azurerm_user_assigned_identity.app.id
  }

  secret {
    name                = "cron-secret"
    key_vault_secret_id = azurerm_key_vault_secret.cron_secret.versionless_id
    identity            = azurerm_user_assigned_identity.app.id
  }

  secret {
    name                = "inbound-email-webhook-secret"
    key_vault_secret_id = azurerm_key_vault_secret.inbound_email_webhook_secret.versionless_id
    identity            = azurerm_user_assigned_identity.app.id
  }

  secret {
    name                = "sf-intake-webhook-secret"
    key_vault_secret_id = azurerm_key_vault_secret.sf_intake_webhook_secret.versionless_id
    identity            = azurerm_user_assigned_identity.app.id
  }

  ingress {
    external_enabled           = true
    allow_insecure_connections = false
    target_port                = 3000
    transport                  = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 1
    max_replicas = 5

    container {
      name   = "laulima-ai"
      image  = var.bti_container_image
      cpu    = 1.0
      memory = "2Gi"

      liveness_probe {
        transport               = "HTTP"
        port                    = 3000
        path                    = "/login"
        initial_delay           = 15
        interval_seconds        = 30
        timeout                 = 5
        failure_count_threshold = 3
      }

      readiness_probe {
        transport               = "HTTP"
        port                    = 3000
        path                    = "/login"
        interval_seconds        = 10
        timeout                 = 5
        failure_count_threshold = 6
      }

      env {
        name  = "NODE_ENV"
        value = "production"
      }

      env {
        name  = "CLOUD_PROVIDER"
        value = "azure"
      }

      env {
        name  = "DEPLOY_RUNNER"
        value = "azure"
      }

      env {
        name  = "LLM_PROVIDER"
        value = var.llm_provider
      }

      env {
        name  = "MAILER_PROVIDER"
        value = var.mailer_provider
      }

      env {
        name  = "BRAND_NAME"
        value = var.brand_name
      }

      env {
        name  = "INITIAL_ADMIN_EMAIL"
        value = var.initial_admin_email
      }

      env {
        name  = "AUTH_URL"
        value = local.app_auth_url
      }

      env {
        name  = "BTI_LICENSE_SERVER_URL"
        value = var.bti_license_server_url
      }

      env {
        name  = "AZURE_KEY_VAULT_URL"
        value = azurerm_key_vault.main.vault_uri
      }

      env {
        name  = "AZURE_SUBSCRIPTION_ID"
        value = var.azure_subscription_id
      }

      env {
        name  = "AZURE_RESOURCE_GROUP"
        value = azurerm_resource_group.main.name
      }

      env {
        name  = "AZURE_DEPLOY_JOB_NAME"
        value = azurerm_container_app_job.prod_release.name
      }

      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.app.client_id
      }

      env {
        name  = "AZURE_OPENAI_DEPLOYMENT"
        value = var.azure_openai_deployment
      }

      env {
        name  = "ENABLE_ENTRA_ID_SSO"
        value = tostring(var.enable_entra_id_sso)
      }

      dynamic "env" {
        for_each = var.azure_openai_endpoint != "" ? [1] : []
        content {
          name  = "AZURE_OPENAI_ENDPOINT"
          value = var.azure_openai_endpoint
        }
      }

      dynamic "env" {
        for_each = var.enable_entra_id_sso ? [1] : []
        content {
          name  = "AUTH_MICROSOFT_ENTRA_ID_ISSUER"
          value = "https://login.microsoftonline.com/${data.azurerm_client_config.current.tenant_id}/v2.0"
        }
      }

      env {
        name        = "DATABASE_URL"
        secret_name = "database-url"
      }

      env {
        name        = "AUTH_SECRET"
        secret_name = "auth-secret"
      }

      env {
        name        = "CRON_SECRET"
        secret_name = "cron-secret"
      }

      env {
        name        = "BTI_LICENSE_KEY"
        secret_name = "bti-license-key"
      }

      env {
        name        = "INBOUND_EMAIL_WEBHOOK_SECRET"
        secret_name = "inbound-email-webhook-secret"
      }

      env {
        name        = "SF_INTAKE_WEBHOOK_SECRET"
        secret_name = "sf-intake-webhook-secret"
      }
    }
  }

  depends_on = [
    azurerm_role_assignment.app_key_vault_secrets,
    azurerm_role_assignment.app_start_prod_release_job,
  ]
}

resource "azurerm_container_app_custom_domain" "app" {
  count            = var.custom_domain != "" ? 1 : 0
  name             = var.custom_domain
  container_app_id = azurerm_container_app.app.id

  lifecycle {
    ignore_changes = [
      container_app_environment_certificate_id,
      certificate_binding_type,
    ]
  }
}
