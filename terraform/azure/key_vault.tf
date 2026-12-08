# =============================================================================
# Physically Isolated Dual Azure Key Vaults (Vault-Boundary 4-Secret Isolation)
#
# HARD SECURITY INVARIANT:
#   1. azurerm_key_vault.main (kv-ohana-app-*):
#      Stores platform secrets (database-url, auth-secret, cron-secret,
#      bti-license-key, webhook secrets) and customer-populated non-release
#      Salesforce/GitHub/LLM secrets (env-*-sf-jwt, env-*-sf-prod-ro-jwt,
#      env-*-sf-prod-support-jwt, env-*-github-token, gemini-api-key).
#      MUST NOT store env-*-sf-prod-release-jwt or bti-registry-password.
#   2. azurerm_key_vault.prod_release (kv-ohana-rel-*):
#      Dedicated isolated Key Vault EXCLUSIVELY for env-*-sf-prod-release-jwt
#      (accessible ONLY by id-laulima-ai-prod-release; ZERO RBAC for app/cron).
# =============================================================================

resource "azurerm_key_vault" "main" {
  name                          = "kv-ohana-app-${random_string.suffix.result}"
  location                      = azurerm_resource_group.main.location
  resource_group_name           = azurerm_resource_group.main.name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  soft_delete_retention_days    = 7
  purge_protection_enabled      = true
  public_network_access_enabled = true
  tags                          = local.common_tags
}

resource "azurerm_key_vault" "prod_release" {
  name                          = "kv-ohana-rel-${random_string.suffix.result}"
  location                      = azurerm_resource_group.main.location
  resource_group_name           = azurerm_resource_group.main.name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  soft_delete_retention_days    = 7
  purge_protection_enabled      = true
  public_network_access_enabled = true
  tags = merge(local.common_tags, {
    secret_boundary = "prod-release-isolated"
  })
}

# =============================================================================
# Generated Runtime Secrets (Zero Hardcoded Credentials)
# =============================================================================

resource "random_password" "db_password" {
  length  = 32
  special = false
}

resource "random_password" "auth_secret" {
  length  = 48
  special = false
}

resource "random_password" "cron_secret" {
  length  = 48
  special = false
}

resource "random_password" "inbound_email_webhook_secret" {
  length  = 48
  special = false
}

resource "random_password" "sf_intake_webhook_secret" {
  length  = 48
  special = false
}

# =============================================================================
# Terraform-Managed Platform Secrets (Zero Dummy Salesforce JWTs in State)
# Customer populates per-environment secrets post-apply via `az keyvault secret set`:
#   - Into kv-ohana-app-* (azurerm_key_vault.main):
#       env-{slug}-sf-jwt, env-{slug}-sf-prod-ro-jwt, env-{slug}-sf-prod-support-jwt,
#       env-{slug}-github-token, gemini-api-key (optional)
#   - Into kv-ohana-rel-* (azurerm_key_vault.prod_release — ISOLATED):
#       env-{slug}-sf-prod-release-jwt (and env-{slug}-github-token for release runner)
# Note: bti-registry-password is NOT stored in Key Vault; it is passed directly as a
# write-only Container Apps registry secret so id-laulima-ai-app cannot exfiltrate it.
# =============================================================================

resource "azurerm_key_vault_secret" "bti_license_key" {
  name         = "bti-license-key"
  value        = var.bti_license_key
  key_vault_id = azurerm_key_vault.main.id
}

resource "azurerm_key_vault_secret" "db_password" {
  name         = "db-password"
  value        = random_password.db_password.result
  key_vault_id = azurerm_key_vault.main.id
}

resource "azurerm_key_vault_secret" "database_url" {
  name         = "database-url"
  value        = "postgresql://${azurerm_postgresql_flexible_server.main.administrator_login}:${urlencode(random_password.db_password.result)}@${azurerm_postgresql_flexible_server.main.fqdn}:5432/${azurerm_postgresql_flexible_server_database.ohana.name}?sslmode=require"
  key_vault_id = azurerm_key_vault.main.id
}

resource "azurerm_key_vault_secret" "auth_secret" {
  name         = "auth-secret"
  value        = random_password.auth_secret.result
  key_vault_id = azurerm_key_vault.main.id
}

resource "azurerm_key_vault_secret" "cron_secret" {
  name         = "cron-secret"
  value        = random_password.cron_secret.result
  key_vault_id = azurerm_key_vault.main.id
}

resource "azurerm_key_vault_secret" "inbound_email_webhook_secret" {
  name         = "inbound-email-webhook-secret"
  value        = random_password.inbound_email_webhook_secret.result
  key_vault_id = azurerm_key_vault.main.id
}

resource "azurerm_key_vault_secret" "sf_intake_webhook_secret" {
  name         = "sf-intake-webhook-secret"
  value        = random_password.sf_intake_webhook_secret.result
  key_vault_id = azurerm_key_vault.main.id
}
