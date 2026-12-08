# =============================================================================
# Strict 4-Secret Separation of Duties — 3 User-Assigned Managed Identities
#
# HARD SECURITY INVARIANT:
#   - Vault-boundary physical isolation between App Key Vault (kv-ohana-app-*)
#     and Production Release Key Vault (kv-ohana-rel-*).
#   - id-laulima-ai-app has Key Vault Secrets User ONLY on azurerm_key_vault.main
#     and ZERO RBAC on azurerm_key_vault.prod_release (env-*-sf-prod-release-jwt).
#   - id-laulima-ai-prod-release is the SOLE identity granted Key Vault Secrets User
#     on azurerm_key_vault.prod_release (exists at apply time -> zero ARM 404).
#   - id-laulima-ai-cron has per-secret Key Vault Secrets User ONLY on cron-secret.
#   - id-laulima-ai-app holds ONLY a narrow custom role (start/read/executions/read)
#     on azurerm_container_app_job.prod_release (ZERO write/delete/listSecrets).
# =============================================================================

resource "azurerm_user_assigned_identity" "app" {
  name                = "id-laulima-ai-app"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags
}

resource "azurerm_user_assigned_identity" "prod_release" {
  name                = "id-laulima-ai-prod-release"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags
}

resource "azurerm_user_assigned_identity" "cron" {
  name                = "id-laulima-ai-cron"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags
}

# -----------------------------------------------------------------------------
# 1. Web App Identity (id-laulima-ai-app) — App Key Vault ONLY + Narrow Job Start
# -----------------------------------------------------------------------------

resource "azurerm_role_assignment" "app_key_vault_secrets" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}

# Least-privilege custom role scoped to the Resource Group and assigned strictly
# to azurerm_container_app_job.prod_release.id so app/src/lib/cloud/deploy-runner.ts
# can invoke /start and poll execution status without write/delete/listSecrets access.
# Note: Azure Container Apps /start accepts template overrides at the ARM API level;
# regulated tenants should pair this narrow RBAC role with Azure Policy / Defender monitoring.
resource "azurerm_role_definition" "prod_release_job_starter" {
  name        = "Laulima AI Prod Release Job Starter (${random_string.suffix.result})"
  scope       = azurerm_resource_group.main.id
  description = "Least-privilege role allowing Laulima AI Web App to start and read the isolated Production Release Container Apps Job without modifying job configuration or listing secrets."

  permissions {
    actions = [
      "Microsoft.App/jobs/start/action",
      "Microsoft.App/jobs/read",
      "Microsoft.App/jobs/executions/read",
    ]
    not_actions = []
  }

  assignable_scopes = [
    azurerm_resource_group.main.id,
  ]
}

resource "azurerm_role_assignment" "app_start_prod_release_job" {
  scope              = azurerm_container_app_job.prod_release.id
  role_definition_id = azurerm_role_definition.prod_release_job_starter.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.app.principal_id
}

# -----------------------------------------------------------------------------
# 2. Isolated Prod Release Identity (id-laulima-ai-prod-release)
#    SOLE identity granted Key Vault Secrets User on azurerm_key_vault.prod_release
# -----------------------------------------------------------------------------

resource "azurerm_role_assignment" "prod_release_key_vault_secrets" {
  scope                = azurerm_key_vault.prod_release.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.prod_release.principal_id
}

# -----------------------------------------------------------------------------
# 3. Scheduled Cron Identity (id-laulima-ai-cron) — cron-secret ONLY
# -----------------------------------------------------------------------------

resource "azurerm_role_assignment" "cron_secret_reader" {
  scope                = azurerm_key_vault_secret.cron_secret.resource_versionless_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.cron.principal_id
}
