# =============================================================================
# Cross-Cloud Standard Outputs (Zero Secret Values Exposed)
# =============================================================================

output "app_url" {
  description = "Public HTTPS URL of the deployed Laulima AI application."
  value       = var.custom_domain != "" ? "https://${var.custom_domain}" : google_cloud_run_v2_service.app.uri
}

output "database_host" {
  description = "Cloud SQL PostgreSQL 16 instance connection name."
  value       = google_sql_database_instance.postgres.connection_name
}

output "database_name" {
  description = "PostgreSQL database name."
  value       = google_sql_database.ohana.name
}

output "secret_store_id" {
  description = "GCP Secret Manager project prefix storing Laulima AI secrets."
  value       = "projects/${var.gcp_project_id}/secrets"
}

output "release_runner_id" {
  description = "Isolated Cloud Build Production Release Runner trigger ID."
  value       = google_cloudbuild_trigger.prod_release.trigger_id
}

output "app_identity_id" {
  description = "Web App Cloud Run service account email (zero access to env-*-sf-prod-release-jwt)."
  value       = google_service_account.cloud_run_app.email
}

output "release_runner_identity_id" {
  description = "Isolated Production Release Runner service account email (sole identity with env-*-sf-prod-release-jwt)."
  value       = google_service_account.prod_release_runner.email
}

output "cron_job_names" {
  description = "Map of all 5 Cloud Scheduler job names."
  value       = { for k, job in google_cloud_scheduler_job.cron : k => job.name }
}

# =============================================================================
# GCP-Specific Operational Outputs (Identifiers Only — Zero Secret Material)
# =============================================================================

output "cloud_run_service_uri" {
  description = "Default Cloud Run managed HTTPS URI."
  value       = google_cloud_run_v2_service.app.uri
}

output "pr_verify_trigger_id" {
  description = "Non-prod Cloud Build PR verification trigger ID."
  value       = google_cloudbuild_trigger.pr_verify.trigger_id
}

output "scheduler_service_account_email" {
  description = "Cloud Scheduler OIDC invoker service account email."
  value       = google_service_account.scheduler.email
}

output "artifact_registry_remote_repo" {
  description = "Artifact Registry remote repository proxy URI (when registry_auth_mode = 'basic_auth') or 'direct-gcp-iam-keyless'."
  value       = var.registry_auth_mode == "basic_auth" ? "${var.gcp_region}-docker.pkg.dev/${var.gcp_project_id}/${google_artifact_registry_repository.bti_remote[0].repository_id}" : "direct-gcp-iam-keyless"
}

output "cloud_run_service_agent_email" {
  description = "Client Cloud Run Service Agent email to grant roles/artifactregistry.reader on BTI's Artifact Registry repo in gcp_iam_keyless mode."
  value       = "service-${data.google_project.current.number}@serverless-robot-prod.iam.gserviceaccount.com"
}

output "environment_secret_ids" {
  description = "Per-environment Salesforce 4-secret & GitHub PAT Secret Manager resource IDs (IDs only, no secret values)."
  value = {
    for slug in local.env_slugs : slug => {
      sf_non_prod_jwt     = google_secret_manager_secret.sf_non_prod_jwt[slug].secret_id
      sf_prod_ro_jwt      = google_secret_manager_secret.sf_prod_ro_jwt[slug].secret_id
      sf_prod_support_jwt = google_secret_manager_secret.sf_prod_support_jwt[slug].secret_id
      sf_prod_release_jwt = google_secret_manager_secret.sf_prod_release_jwt[slug].secret_id
      github_token        = google_secret_manager_secret.github_token[slug].secret_id
    }
  }
}
