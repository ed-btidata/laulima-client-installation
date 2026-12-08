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
# Platform Runtime Secrets (AWS Secrets Manager — Prefix: laulima-ai/)
# =============================================================================

resource "aws_secretsmanager_secret" "bti_registry_auth" {
  name                    = "${local.secret_prefix}/registry-auth"
  description             = "Per-tenant revocable pull credentials for BTI private container registry (ECS repositoryCredentials JSON)"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "bti_registry_auth" {
  secret_id = aws_secretsmanager_secret.bti_registry_auth.id
  secret_string = jsonencode({
    username = var.bti_registry_username
    password = var.bti_registry_password
  })
}

resource "aws_secretsmanager_secret" "database_url" {
  name                    = "${local.secret_prefix}/database-url"
  description             = "PostgreSQL connection URI for Laulima AI RDS instance"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "database_url" {
  secret_id     = aws_secretsmanager_secret.database_url.id
  secret_string = "postgresql://${aws_db_instance.postgres.username}:${random_password.db_password.result}@${aws_db_instance.postgres.endpoint}/${aws_db_instance.postgres.db_name}?sslmode=require"
}

resource "aws_secretsmanager_secret" "auth_secret" {
  name                    = "${local.secret_prefix}/auth-secret"
  description             = "Auth.js session signing secret"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "auth_secret" {
  secret_id     = aws_secretsmanager_secret.auth_secret.id
  secret_string = random_password.auth_secret.result
}

resource "aws_secretsmanager_secret" "cron_secret" {
  name                    = "${local.secret_prefix}/cron-secret"
  description             = "Shared secret authenticating EventBridge scheduled cron requests"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "cron_secret" {
  secret_id     = aws_secretsmanager_secret.cron_secret.id
  secret_string = random_password.cron_secret.result
}

resource "aws_secretsmanager_secret" "bti_license_key" {
  name                    = "${local.secret_prefix}/bti-license-key"
  description             = "Customer Laulima AI tenant license key"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "bti_license_key" {
  secret_id     = aws_secretsmanager_secret.bti_license_key.id
  secret_string = var.bti_license_key
}

resource "aws_secretsmanager_secret" "inbound_email_webhook_secret" {
  name                    = "${local.secret_prefix}/inbound-email-webhook-secret"
  description             = "HMAC-SHA256 signing secret for provider-agnostic inbound email-to-case webhooks"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "inbound_email_webhook_secret" {
  secret_id     = aws_secretsmanager_secret.inbound_email_webhook_secret.id
  secret_string = random_password.inbound_email_webhook_secret.result
}

resource "aws_secretsmanager_secret" "sf_intake_webhook_secret" {
  name                    = "${local.secret_prefix}/sf-intake-webhook-secret"
  description             = "Webhook secret authenticating Salesforce outbound support intake notifications"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "sf_intake_webhook_secret" {
  secret_id     = aws_secretsmanager_secret.sf_intake_webhook_secret.id
  secret_string = random_password.sf_intake_webhook_secret.result
}

# =============================================================================
# Optional Customer-Populated Integration Secret Shells (No Values in Terraform)
# =============================================================================

resource "aws_secretsmanager_secret" "google_oauth_secret" {
  name                    = "${local.secret_prefix}/google-oauth-secret"
  description             = "Optional Google OAuth client secret populated by customer Admin"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret" "entra_id_secret" {
  name                    = "${local.secret_prefix}/entra-id-secret"
  description             = "Optional Microsoft Entra ID client secret populated by customer Admin"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret" "gemini_api_key" {
  name                    = "${local.secret_prefix}/gemini-api-key"
  description             = "Optional Gemini API key when llm_provider = gemini_api"
  recovery_window_in_days = 7
}

# =============================================================================
# Strict 4-Secret Salesforce Isolation + GitHub PAT Shells Per Environment
# (Secret containers only — customer adds values directly in Secrets Manager)
# =============================================================================

resource "aws_secretsmanager_secret" "sf_non_prod_jwt" {
  for_each = local.env_slugs

  name                    = "${local.secret_prefix}/env-${each.key}-sf-jwt"
  description             = "Non-prod Salesforce sandbox/scratch JWT credential for environment ${each.key}"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret" "sf_prod_ro_jwt" {
  for_each = local.env_slugs

  name                    = "${local.secret_prefix}/env-${each.key}-sf-prod-ro-jwt"
  description             = "Production read-only Salesforce metadata/limits JWT for environment ${each.key}"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret" "sf_prod_support_jwt" {
  for_each = local.env_slugs

  name                    = "${local.secret_prefix}/env-${each.key}-sf-prod-support-jwt"
  description             = "Optional Production scoped support object Salesforce JWT for environment ${each.key}"
  recovery_window_in_days = 7
}

# ISOLATED: Accessible ONLY to aws_iam_role.codebuild_prod_release
resource "aws_secretsmanager_secret" "sf_prod_release_jwt" {
  for_each = local.env_slugs

  name                    = "${local.secret_prefix}/env-${each.key}-sf-prod-release-jwt"
  description             = "ISOLATED Production Salesforce metadata deploy JWT for environment ${each.key} (Prod Release Runner ONLY)"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret" "github_token" {
  for_each = local.env_slugs

  name                    = "${local.secret_prefix}/env-${each.key}-github-token"
  description             = "Fine-grained GitHub PAT for environment ${each.key} Salesforce SFDX repository"
  recovery_window_in_days = 7
}
