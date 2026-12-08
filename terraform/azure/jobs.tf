# =============================================================================
# 1. Isolated Production Release Runner Job (Manual Trigger ONLY)
#    - Uses id-laulima-ai-prod-release (SOLE identity with env-*-sf-prod-release-jwt)
#    - Container MUST be named "sf-prod-release" (matches deploy-runner.ts)
# =============================================================================

resource "azurerm_container_app_job" "prod_release" {
  name                         = "job-ohana-prod-release"
  location                     = azurerm_resource_group.main.location
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  replica_timeout_in_seconds   = 1800
  replica_retry_limit          = 0
  tags                         = local.common_tags

  manual_trigger_config {
    parallelism              = 1
    replica_completion_count = 1
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.prod_release.id]
  }

  # Write-only registry pull secret (never exposed in container env)
  secret {
    name  = "bti-registry-password"
    value = var.bti_registry_password
  }

  registry {
    server               = split("/", var.sf_prod_release_runner_image)[0]
    username             = var.bti_registry_username
    password_secret_name = "bti-registry-password"
  }

  template {
    container {
      name    = "sf-prod-release"
      image   = var.sf_prod_release_runner_image
      cpu     = 1.0
      memory  = "2Gi"
      command = ["/bin/bash", "/workspace/ci/sf-prod-release.sh"]

      env {
        name  = "CLOUD_PROVIDER"
        value = "azure"
      }

      env {
        name  = "AZURE_KEY_VAULT_URL"
        value = azurerm_key_vault.prod_release.vault_uri
      }

      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.prod_release.client_id
      }
    }
  }

  depends_on = [
    azurerm_role_assignment.prod_release_key_vault_secrets,
  ]
}

# =============================================================================
# 2. All 5 Scheduled Cron Jobs (Schedule Trigger ONLY, Uses id-laulima-ai-cron)
# =============================================================================

locals {
  cron_jobs = {
    devops-releases = {
      path     = "/api/cron/devops-releases"
      schedule = "*/5 * * * *"
    }
    sf-intake-sync = {
      path     = "/api/cron/sf-intake-sync"
      schedule = "*/5 * * * *"
    }
    sf-release-impact = {
      path     = "/api/cron/sf-release-impact"
      schedule = "0 7 * * 1"
    }
    org-optimization = {
      path     = "/api/cron/org-optimization"
      schedule = "0 6 * * *"
    }
    billing-heartbeat = {
      path     = "/api/cron/billing-heartbeat"
      schedule = "0 * * * *"
    }
  }
}

resource "azurerm_container_app_job" "cron" {
  for_each = local.cron_jobs

  name                         = "job-ohana-${each.key}"
  location                     = azurerm_resource_group.main.location
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  replica_timeout_in_seconds   = 300
  replica_retry_limit          = 1
  tags                         = local.common_tags

  schedule_trigger_config {
    cron_expression          = each.value.schedule
    parallelism              = 1
    replica_completion_count = 1
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.cron.id]
  }

  secret {
    name                = "cron-secret"
    key_vault_secret_id = azurerm_key_vault_secret.cron_secret.versionless_id
    identity            = azurerm_user_assigned_identity.cron.id
  }

  template {
    container {
      name    = "cron-trigger"
      image   = "curlimages/curl:8.11.1"
      cpu     = 0.25
      memory  = "0.5Gi"
      command = ["/bin/sh", "-c"]
      args = [
        "curl -fsS --max-time 240 -X POST \"${local.app_public_url}${each.value.path}\" -H \"Authorization: Bearer $${CRON_SECRET}\" -H \"Content-Type: application/json\" -d '{\"source\":\"azure-container-apps-job\",\"job\":\"${each.key}\"}'"
      ]

      env {
        name        = "CRON_SECRET"
        secret_name = "cron-secret"
      }

      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.cron.client_id
      }
    }
  }

  depends_on = [azurerm_role_assignment.cron_secret_reader]
}
