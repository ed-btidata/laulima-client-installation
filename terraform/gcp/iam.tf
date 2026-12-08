# =============================================================================
# Strict 4-Secret Separation of Duties — GCP Service Accounts & Per-Secret IAM
#
# HARD SECURITY INVARIANT:
#   - ZERO project-level roles/secretmanager.secretAccessor bindings.
#   - cloud_run_app SA has ZERO access to env-*-sf-prod-release-jwt and ZERO
#     access to laulima-ai-registry-password.
#   - prod_release_runner SA is the SOLE identity granted access to
#     env-*-sf-prod-release-jwt.
# =============================================================================

resource "google_service_account" "cloud_run_app" {
  project      = var.gcp_project_id
  account_id   = "laulima-ai-app"
  display_name = "Laulima AI Web App & Autonomous Agents (No Prod Release JWT)"
  depends_on   = [google_project_service.apis["iam.googleapis.com"]]
}

resource "google_service_account" "prod_release_runner" {
  project      = var.gcp_project_id
  account_id   = "laulima-ai-prod-release"
  display_name = "Laulima AI Isolated Production Release Runner"
  depends_on   = [google_project_service.apis["iam.googleapis.com"]]
}

resource "google_service_account" "pr_verify_runner" {
  project      = var.gcp_project_id
  account_id   = "laulima-ai-pr-verify"
  display_name = "Laulima AI Non-Prod PR Verification Runner"
  depends_on   = [google_project_service.apis["iam.googleapis.com"]]
}

resource "google_service_account" "scheduler" {
  project      = var.gcp_project_id
  account_id   = "laulima-ai-scheduler"
  display_name = "Laulima AI Cloud Scheduler OIDC Invoker"
  depends_on   = [google_project_service.apis["iam.googleapis.com"]]
}

# -----------------------------------------------------------------------------
# 1. Web App Service Account — Platform Roles & Strictly Scoped Secret Access
# -----------------------------------------------------------------------------

resource "google_project_iam_member" "app_cloudsql_client" {
  project = var.gcp_project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.cloud_run_app.email}"
}

resource "google_project_iam_custom_role" "cloudbuild_trigger_runner" {
  project     = var.gcp_project_id
  role_id     = "laulimaAiTriggerRunner"
  title       = "Laulima AI Cloud Build Trigger Runner"
  description = "Least-privilege custom role allowing Cloud Run Web App to run and inspect existing Cloud Build triggers without creating/modifying builds or triggers."
  permissions = [
    "cloudbuild.builds.create",
    "cloudbuild.triggers.get",
    "cloudbuild.builds.get",
  ]

  depends_on = [google_project_service.apis["iam.googleapis.com"]]
}

resource "google_project_iam_member" "app_cloudbuild_trigger" {
  project = var.gcp_project_id
  role    = google_project_iam_custom_role.cloudbuild_trigger_runner.name
  member  = "serviceAccount:${google_service_account.cloud_run_app.email}"
}

resource "google_project_iam_member" "app_vertex_ai" {
  count   = var.llm_provider == "vertex_ai" ? 1 : 0
  project = var.gcp_project_id
  role    = "roles/aiplatform.user"
  member  = "serviceAccount:${google_service_account.cloud_run_app.email}"
}

resource "google_project_iam_member" "app_log_writer" {
  project = var.gcp_project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.cloud_run_app.email}"
}

locals {
  app_platform_secrets = {
    database_url                 = google_secret_manager_secret.database_url.id
    auth_secret                  = google_secret_manager_secret.auth_secret.id
    cron_secret                  = google_secret_manager_secret.cron_secret.id
    bti_license_key              = google_secret_manager_secret.bti_license_key.id
    inbound_email_webhook_secret = google_secret_manager_secret.inbound_email_webhook_secret.id
    sf_intake_webhook_secret     = google_secret_manager_secret.sf_intake_webhook_secret.id
    google_oauth_secret          = google_secret_manager_secret.google_oauth_secret.id
    entra_id_secret              = google_secret_manager_secret.entra_id_secret.id
    smtp_pass                    = google_secret_manager_secret.smtp_pass.id
    gemini_api_key               = google_secret_manager_secret.gemini_api_key.id
  }
}

resource "google_secret_manager_secret_iam_member" "app_platform_secrets" {
  for_each = local.app_platform_secrets

  project   = var.gcp_project_id
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.cloud_run_app.email}"
}

resource "google_secret_manager_secret_iam_member" "app_sf_non_prod_jwt" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.sf_non_prod_jwt[each.key].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.cloud_run_app.email}"
}

resource "google_secret_manager_secret_iam_member" "app_sf_prod_ro_jwt" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.sf_prod_ro_jwt[each.key].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.cloud_run_app.email}"
}

resource "google_secret_manager_secret_iam_member" "app_sf_prod_support_jwt" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.sf_prod_support_jwt[each.key].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.cloud_run_app.email}"
}

resource "google_secret_manager_secret_iam_member" "app_github_token" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.github_token[each.key].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.cloud_run_app.email}"
}

resource "google_secret_manager_secret_iam_member" "app_jira_token" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.jira_token[each.key].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.cloud_run_app.email}"
}

# -----------------------------------------------------------------------------
# 2. Isolated Production Release Runner SA — SOLE Caller of sf_prod_release_jwt
# -----------------------------------------------------------------------------

resource "google_secret_manager_secret_iam_member" "prod_release_sf_jwt" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.sf_prod_release_jwt[each.key].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.prod_release_runner.email}"
}

resource "google_secret_manager_secret_iam_member" "prod_release_github_token" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.github_token[each.key].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.prod_release_runner.email}"
}

resource "google_project_iam_member" "prod_release_log_writer" {
  project = var.gcp_project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.prod_release_runner.email}"
}

# -----------------------------------------------------------------------------
# 3. Non-Prod PR Verification Runner SA — Non-Prod Sandbox JWT + GitHub Only
# -----------------------------------------------------------------------------

resource "google_secret_manager_secret_iam_member" "pr_verify_sf_non_prod_jwt" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.sf_non_prod_jwt[each.key].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.pr_verify_runner.email}"
}

resource "google_secret_manager_secret_iam_member" "pr_verify_github_token" {
  for_each = local.env_slugs

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.github_token[each.key].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.pr_verify_runner.email}"
}

resource "google_project_iam_member" "pr_verify_log_writer" {
  project = var.gcp_project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.pr_verify_runner.email}"
}

# -----------------------------------------------------------------------------
# 4. Artifact Registry Service Agent — Pull Credentials Only
# -----------------------------------------------------------------------------

resource "google_secret_manager_secret_iam_member" "ar_registry_password_accessor" {
  count = var.registry_auth_mode == "basic_auth" ? 1 : 0

  project   = var.gcp_project_id
  secret_id = google_secret_manager_secret.bti_registry_password[0].id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-artifactregistry.iam.gserviceaccount.com"

  depends_on = [google_project_service.apis["artifactregistry.googleapis.com"]]
}

# -----------------------------------------------------------------------------
# 5. Isolated Application Self-Updater Runner SA (Zero Secret Manager Access)
#    May ONLY update the container image of laulima-ai-app using allowlisted BTI
#    registry images verified by Ed25519 signature.
# -----------------------------------------------------------------------------

resource "google_service_account" "app_updater" {
  project      = var.gcp_project_id
  account_id   = "laulima-ai-updater"
  display_name = "Laulima AI Isolated Self-Updater Runner (Zero Secret Access)"
  depends_on   = [google_project_service.apis["iam.googleapis.com"]]
}

resource "google_project_iam_member" "app_updater_log_writer" {
  project = var.gcp_project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.app_updater.email}"
}

resource "google_cloud_run_v2_service_iam_member" "app_updater_run_developer" {
  project  = var.gcp_project_id
  location = var.gcp_region
  name     = google_cloud_run_v2_service.app.name
  role     = "roles/run.developer"
  member   = "serviceAccount:${google_service_account.app_updater.email}"
}

resource "google_service_account_iam_member" "app_updater_act_as_app_sa" {
  service_account_id = google_service_account.cloud_run_app.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${google_service_account.app_updater.email}"
}
