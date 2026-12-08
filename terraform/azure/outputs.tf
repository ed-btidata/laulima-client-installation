# =============================================================================
# Cross-Cloud Standard Outputs (Zero Secret Values Exposed)
# =============================================================================

output "app_url" {
  description = "Public HTTPS URL of the deployed Laulima AI application."
  value       = local.app_public_url
}

output "database_host" {
  description = "Azure PostgreSQL 16 Flexible Server FQDN."
  value       = azurerm_postgresql_flexible_server.main.fqdn
}

output "database_name" {
  description = "PostgreSQL database name."
  value       = azurerm_postgresql_flexible_server_database.ohana.name
}

output "secret_store_id" {
  description = "Azure Key Vault URI storing Laulima AI secrets."
  value       = azurerm_key_vault.main.vault_uri
}

output "release_runner_id" {
  description = "Isolated Azure Container Apps Job name for Production Releases."
  value       = azurerm_container_app_job.prod_release.name
}

output "app_identity_id" {
  description = "Web App User-Assigned Managed Identity resource ID (zero Key Vault access to env-*-sf-prod-release-jwt)."
  value       = azurerm_user_assigned_identity.app.id
}

output "release_runner_identity_id" {
  description = "Isolated Production Release Runner User-Assigned Managed Identity resource ID (sole identity with env-*-sf-prod-release-jwt)."
  value       = azurerm_user_assigned_identity.prod_release.id
}

output "cron_job_names" {
  description = "Map of all 5 scheduled Azure Container Apps Job names."
  value       = { for k, job in azurerm_container_app_job.cron : k => job.name }
}

# =============================================================================
# Azure-Specific Operational Outputs (Identifiers Only — Zero Secret Values)
# =============================================================================

output "resource_group_name" {
  description = "Azure Resource Group hosting Laulima AI resources."
  value       = azurerm_resource_group.main.name
}

output "key_vault_name" {
  description = "App Azure Key Vault name where customer populates non-release Salesforce & GitHub secrets (never env-*-sf-prod-release-jwt)."
  value       = azurerm_key_vault.main.name
}

output "prod_release_key_vault_id" {
  description = "Isolated Production Release Azure Key Vault resource ID (exclusively stores env-*-sf-prod-release-jwt)."
  value       = azurerm_key_vault.prod_release.id
}

output "prod_release_key_vault_uri" {
  description = "Isolated Production Release Azure Key Vault URI (exclusively stores env-*-sf-prod-release-jwt)."
  value       = azurerm_key_vault.prod_release.vault_uri
}

output "container_app_fqdn" {
  description = "Default Azure Container Apps managed HTTPS FQDN."
  value       = azurerm_container_app.app.ingress[0].fqdn
}

output "environment_secret_names" {
  description = "Expected per-environment Key Vault secret names populated post-apply via az keyvault secret set (non-release in App KV; sf_prod_release_jwt strictly in Prod-Release KV; names only, no secret values)."
  value = {
    for slug in local.env_slugs : slug => {
      sf_non_prod_jwt     = "env-${slug}-sf-jwt"
      sf_prod_ro_jwt      = "env-${slug}-sf-prod-ro-jwt"
      sf_prod_support_jwt = "env-${slug}-sf-prod-support-jwt"
      sf_prod_release_jwt = "env-${slug}-sf-prod-release-jwt"
      github_token        = "env-${slug}-github-token"
    }
  }
}
