locals {
  default_env_slug = var.sf_environment_slugs[0]
  github_repo_uri  = "https://github.com/${var.github_repo_owner}/${var.github_repo_name}"
}

# =============================================================================
# Isolated Production Release Runner Trigger
# Uses google_service_account.prod_release_runner (SOLE SA with Prod Release JWT)
# =============================================================================

resource "google_cloudbuild_trigger" "prod_release" {
  project         = var.gcp_project_id
  location        = var.gcp_region
  name            = "${local.name_prefix}-prod-release"
  description     = "Isolated Production Salesforce Metadata Release Runner (requires Admin approval + SHA-256 checksum)"
  service_account = google_service_account.prod_release_runner.id

  source_to_build {
    uri       = local.github_repo_uri
    ref       = "refs/heads/main"
    repo_type = "GITHUB"
  }

  git_file_source {
    path      = "ci/cloudbuild-prod-release.yaml"
    uri       = local.github_repo_uri
    revision  = "refs/heads/main"
    repo_type = "GITHUB"
  }

  substitutions = {
    _ENV_SLUG                     = local.default_env_slug
    _RELEASE_ID                   = ""
    _RELEASE_NUMBER               = ""
    _RELEASE_TAG                  = ""
    _CONFIRMATION_CHECKSUM_SHA256 = ""
    _SF_PROD_URL                  = ""
    _PROD_RELEASE_SECRET_NAME     = "env-${local.default_env_slug}-sf-prod-release-jwt"
    _APPROVED_BY                  = ""
  }

  depends_on = [
    google_project_service.apis["cloudbuild.googleapis.com"],
    google_project_iam_member.prod_release_log_writer,
    google_secret_manager_secret_iam_member.prod_release_sf_jwt,
  ]
}

# =============================================================================
# Non-Prod PR Verification Trigger
# Uses google_service_account.pr_verify_runner (Non-Prod Sandbox JWT only)
# =============================================================================

resource "google_cloudbuild_trigger" "pr_verify" {
  project         = var.gcp_project_id
  location        = var.gcp_region
  name            = "${local.name_prefix}-pr-verify"
  description     = "Non-Prod Salesforce PR Verification (SCA + >=90% Apex Coverage, ZERO Prod access)"
  service_account = google_service_account.pr_verify_runner.id

  source_to_build {
    uri       = local.github_repo_uri
    ref       = "refs/heads/main"
    repo_type = "GITHUB"
  }

  git_file_source {
    path      = "ci/cloudbuild-pr.yaml"
    uri       = local.github_repo_uri
    revision  = "refs/heads/main"
    repo_type = "GITHUB"
  }

  substitutions = {
    _ENV_SLUG                = local.default_env_slug
    _SF_NON_PROD_SECRET_NAME = "env-${local.default_env_slug}-sf-jwt"
    _MIN_APEX_COVERAGE       = "90"
  }

  depends_on = [
    google_project_service.apis["cloudbuild.googleapis.com"],
    google_project_iam_member.pr_verify_log_writer,
    google_secret_manager_secret_iam_member.pr_verify_sf_non_prod_jwt,
  ]
}

# =============================================================================
# Isolated Application Self-Updater Trigger (In-App 1-Click Updates)
# Uses google_service_account.app_updater (Zero Secret Manager access) and
# strictly allowlists container images from BTI's official Artifact Registry.
# =============================================================================

resource "google_cloudbuild_trigger" "app_self_update" {
  project         = var.gcp_project_id
  location        = var.gcp_region
  name            = "${local.name_prefix}-self-update"
  description     = "Isolated Laulima AI self-updater (allowlisted BTI container images only)"
  service_account = google_service_account.app_updater.id

  source_to_build {
    uri       = local.github_repo_uri
    ref       = "refs/heads/main"
    repo_type = "GITHUB"
  }

  substitutions = {
    _TARGET_VERSION       = "1.0.0"
    _TARGET_IMAGE         = var.bti_container_image
    _TRIGGERED_BY         = "manual"
    _ALLOWED_IMAGE_PREFIX = "us-central1-docker.pkg.dev/bti-ai-consulting/laulima-ai/app"
  }

  build {
    step {
      name       = "gcr.io/google.com/cloudsdktool/cloud-sdk:slim"
      entrypoint = "bash"
      args = [
        "-euo",
        "pipefail",
        "-c",
        <<-EOT
          case "$_TARGET_IMAGE" in
            "$_ALLOWED_IMAGE_PREFIX"*) ;;
            *)
              echo "ERROR: Refusing unauthorized image URI: $_TARGET_IMAGE" >&2
              exit 1
              ;;
          esac
          SAFE_VER="$(echo "$_TARGET_VERSION" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9_-]/-/g')"
          gcloud run services update "${local.name_prefix}-app" \
            --project="${var.gcp_project_id}" \
            --region="${var.gcp_region}" \
            --image="$_TARGET_IMAGE" \
            --update-labels="laulima-version=$${SAFE_VER}"
        EOT
      ]
    }
    options {
      logging = "CLOUD_LOGGING_ONLY"
    }
  }

  depends_on = [
    google_project_service.apis["cloudbuild.googleapis.com"],
    google_project_iam_member.app_updater_log_writer,
  ]
}
