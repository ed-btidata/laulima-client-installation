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
# Platform Runtime Secrets (Populated from Random Generators or Sensitive Vars)
# =============================================================================

resource "google_secret_manager_secret" "database_url" {
  project   = var.gcp_project_id
  secret_id = "laulima-ai-database-url"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "database_url" {
  secret      = google_secret_manager_secret.database_url.id
  secret_data = "postgresql://${google_sql_user.ohana.name}:${random_password.db_password.result}@localhost/${google_sql_database.ohana.name}?host=/cloudsql/${google_sql_database_instance.postgres.connection_name}"
}

resource "google_secret_manager_secret" "auth_secret" {
  project   = var.gcp_project_id
  secret_id = "laulima-ai-auth-secret"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "auth_secret" {
  secret      = google_secret_manager_secret.auth_secret.id
  secret_data = random_password.auth_secret.result
}

resource "google_secret_manager_secret" "cron_secret" {
  project   = var.gcp_project_id
  secret_id = "laulima-ai-cron-secret"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "cron_secret" {
  secret      = google_secret_manager_secret.cron_secret.id
  secret_data = random_password.cron_secret.result
}

resource "google_secret_manager_secret" "bti_license_key" {
  project   = var.gcp_project_id
  secret_id = "laulima-ai-license-key"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "bti_license_key" {
  secret      = google_secret_manager_secret.bti_license_key.id
  secret_data = var.bti_license_key
}

resource "google_secret_manager_secret" "bti_registry_password" {
  count = var.registry_auth_mode == "basic_auth" ? 1 : 0

  project   = var.gcp_project_id
  secret_id = "laulima-ai-registry-password"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "bti_registry_password" {
  count = var.registry_auth_mode == "basic_auth" ? 1 : 0

  secret      = google_secret_manager_secret.bti_registry_password[0].id
  secret_data = var.bti_registry_password
}

resource "google_secret_manager_secret" "inbound_email_webhook_secret" {
  project   = var.gcp_project_id
  secret_id = "laulima-ai-inbound-email-webhook-secret"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "inbound_email_webhook_secret" {
  secret      = google_secret_manager_secret.inbound_email_webhook_secret.id
  secret_data = random_password.inbound_email_webhook_secret.result
}

resource "google_secret_manager_secret" "sf_intake_webhook_secret" {
  project   = var.gcp_project_id
  secret_id = "laulima-ai-sf-intake-webhook-secret"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_version" "sf_intake_webhook_secret" {
  secret      = google_secret_manager_secret.sf_intake_webhook_secret.id
  secret_data = random_password.sf_intake_webhook_secret.result
}

# =============================================================================
# Optional Customer-Populated Integration Secret Shells (No Values in Terraform)
# =============================================================================

resource "google_secret_manager_secret" "google_oauth_secret" {
  project   = var.gcp_project_id
  secret_id = "laulima-ai-google-oauth-secret"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret" "entra_id_secret" {
  project   = var.gcp_project_id
  secret_id = "laulima-ai-entra-id-secret"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret" "smtp_pass" {
  project   = var.gcp_project_id
  secret_id = "laulima-ai-smtp-pass"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

# Unprefixed secret_id matches app/src/lib/cloud/llm.ts -> getSecretProvider().getSecret("gemini-api-key")
resource "google_secret_manager_secret" "gemini_api_key" {
  project   = var.gcp_project_id
  secret_id = "gemini-api-key"
  labels    = local.common_labels

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

# =============================================================================
# Strict 4-Secret Salesforce Isolation + GitHub PAT Shells Per Environment
# (Secret containers only — customer adds versions directly in Secret Manager)
# =============================================================================

resource "google_secret_manager_secret" "sf_non_prod_jwt" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = "env-${each.key}-sf-jwt"
  labels = merge(local.common_labels, {
    env_slug = each.key
    sf_scope = "non-prod"
  })

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret" "sf_prod_ro_jwt" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = "env-${each.key}-sf-prod-ro-jwt"
  labels = merge(local.common_labels, {
    env_slug = each.key
    sf_scope = "prod-ro"
  })

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret" "sf_prod_support_jwt" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = "env-${each.key}-sf-prod-support-jwt"
  labels = merge(local.common_labels, {
    env_slug = each.key
    sf_scope = "prod-support"
  })

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

# ISOLATED: Accessible ONLY to google_service_account.prod_release_runner
resource "google_secret_manager_secret" "sf_prod_release_jwt" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = "env-${each.key}-sf-prod-release-jwt"
  labels = merge(local.common_labels, {
    env_slug = each.key
    sf_scope = "prod-release-isolated"
  })

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret" "github_token" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = "env-${each.key}-github-token"
  labels = merge(local.common_labels, {
    env_slug = each.key
    sf_scope = "github-pat"
  })

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret" "jira_token" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = "env-${each.key}-jira-token"
  labels = merge(local.common_labels, {
    env_slug = each.key
    sf_scope = "jira-sync"
  })

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis["secretmanager.googleapis.com"]]
}
