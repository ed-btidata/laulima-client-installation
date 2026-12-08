locals {
  registry_host         = split("/", var.bti_container_image)[0]
  image_path            = join("/", slice(split("/", var.bti_container_image), 1, length(split("/", var.bti_container_image))))
  proxied_image         = var.registry_auth_mode == "basic_auth" ? "${var.gcp_region}-docker.pkg.dev/${var.gcp_project_id}/${google_artifact_registry_repository.bti_remote[0].repository_id}/${local.image_path}" : var.bti_container_image
  effective_image       = var.registry_auth_mode == "basic_auth" ? local.proxied_image : var.bti_container_image
  app_deterministic_url = var.custom_domain != "" ? "https://${var.custom_domain}" : "https://${local.name_prefix}-app-${data.google_project.current.number}.${var.gcp_region}.run.app"
}

# =============================================================================
# Optional Artifact Registry Remote Proxy (Only when registry_auth_mode = "basic_auth")
# In default "gcp_iam_keyless" mode, Cloud Run pulls directly from BTI's Artifact Registry
# using keyless IAM (roles/artifactregistry.reader on client's Cloud Run service agent).
# =============================================================================

resource "google_artifact_registry_repository" "bti_remote" {
  count = var.registry_auth_mode == "basic_auth" ? 1 : 0

  project       = var.gcp_project_id
  location      = var.gcp_region
  repository_id = "${local.name_prefix}-remote"
  description   = "Remote proxy repository pulling closed Laulima AI image from BTI private registry"
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"
  labels        = local.common_labels

  remote_repository_config {
    description = "Laulima AI Private Registry Proxy"

    docker_repository {
      custom_repository {
        uri = "https://${local.registry_host}"
      }
    }

    upstream_credentials {
      username_password_credentials {
        username                = var.bti_registry_username
        password_secret_version = google_secret_manager_secret_version.bti_registry_password[0].name
      }
    }
  }

  lifecycle {
    precondition {
      condition     = length(trimspace(var.bti_registry_username)) > 0 && length(trimspace(var.bti_registry_password)) > 0
      error_message = "bti_registry_username and bti_registry_password must be non-empty when registry_auth_mode = 'basic_auth'."
    }
  }

  depends_on = [
    google_project_service.apis["artifactregistry.googleapis.com"],
    google_secret_manager_secret_iam_member.ar_registry_password_accessor,
  ]
}

# =============================================================================
# Cloud Run v2 Service — Laulima AI Web App & Autonomous Agents
# =============================================================================

resource "google_cloud_run_v2_service" "app" {
  project             = var.gcp_project_id
  name                = "${local.name_prefix}-app"
  location            = var.gcp_region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = var.deletion_protection
  labels              = local.common_labels

  template {
    service_account = google_service_account.cloud_run_app.email

    scaling {
      min_instance_count = var.cloud_run_min_instances
      max_instance_count = var.cloud_run_max_instances
    }

    volumes {
      name = "cloudsql"

      cloud_sql_instance {
        instances = [google_sql_database_instance.postgres.connection_name]
      }
    }

    containers {
      image = local.effective_image

      ports {
        container_port = 3000
      }

      resources {
        limits = {
          cpu    = "2"
          memory = "2Gi"
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }

      startup_probe {
        tcp_socket {
          port = 3000
        }
        initial_delay_seconds = 5
        timeout_seconds       = 5
        period_seconds        = 10
        failure_threshold     = 6
      }

      liveness_probe {
        http_get {
          path = "/login"
          port = 3000
        }
        period_seconds    = 30
        timeout_seconds   = 5
        failure_threshold = 3
      }

      env {
        name  = "NODE_ENV"
        value = "production"
      }

      env {
        name  = "CLOUD_PROVIDER"
        value = "gcp"
      }

      env {
        name  = "LLM_PROVIDER"
        value = var.llm_provider
      }

      env {
        name  = "DEPLOY_RUNNER"
        value = "gcp"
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
        name  = "BTI_LICENSE_SERVER_URL"
        value = var.bti_license_server_url
      }

      env {
        name  = "GCP_PROJECT_ID"
        value = var.gcp_project_id
      }

      env {
        name  = "GCP_REGION"
        value = var.gcp_region
      }

      env {
        name  = "GCP_CLOUDBUILD_TRIGGER_ID"
        value = google_cloudbuild_trigger.prod_release.trigger_id
      }

      env {
        name  = "GCP_SELF_UPDATE_TRIGGER_ID"
        value = google_cloudbuild_trigger.app_self_update.trigger_id
      }

      env {
        name  = "ENABLE_SELF_UPDATE"
        value = "true"
      }

      env {
        name  = "ENABLE_ENTRA_ID_SSO"
        value = tostring(var.enable_entra_id_sso)
      }

      env {
        name  = "CRON_OIDC_SERVICE_ACCOUNT"
        value = google_service_account.scheduler.email
      }

      env {
        name  = "AUTH_URL"
        value = local.app_deterministic_url
      }

      env {
        name  = "CRON_OIDC_AUDIENCE"
        value = local.app_deterministic_url
      }

      env {
        name = "DATABASE_URL"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.database_url.secret_id
            version = "latest"
          }
        }
      }

      env {
        name = "AUTH_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.auth_secret.secret_id
            version = "latest"
          }
        }
      }

      env {
        name = "CRON_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.cron_secret.secret_id
            version = "latest"
          }
        }
      }

      env {
        name = "BTI_LICENSE_KEY"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.bti_license_key.secret_id
            version = "latest"
          }
        }
      }

      env {
        name = "INBOUND_EMAIL_WEBHOOK_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.inbound_email_webhook_secret.secret_id
            version = "latest"
          }
        }
      }

      env {
        name = "SF_INTAKE_WEBHOOK_SECRET"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.sf_intake_webhook_secret.secret_id
            version = "latest"
          }
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [
      template[0].containers[0].image,
    ]
  }

  depends_on = [
    google_project_service.apis["run.googleapis.com"],
    google_secret_manager_secret_version.database_url,
    google_secret_manager_secret_version.auth_secret,
    google_secret_manager_secret_version.cron_secret,
    google_secret_manager_secret_version.bti_license_key,
    google_secret_manager_secret_version.inbound_email_webhook_secret,
    google_secret_manager_secret_version.sf_intake_webhook_secret,
    google_secret_manager_secret_iam_member.app_platform_secrets,
    google_project_iam_member.app_cloudsql_client,
  ]
}

resource "google_cloud_run_v2_service_iam_member" "public_invoker" {
  project  = var.gcp_project_id
  location = var.gcp_region
  name     = google_cloud_run_v2_service.app.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "scheduler_invoker" {
  project  = var.gcp_project_id
  location = var.gcp_region
  name     = google_cloud_run_v2_service.app.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.scheduler.email}"
}

resource "google_cloud_run_domain_mapping" "custom_domain" {
  count = var.custom_domain != "" ? 1 : 0

  project  = var.gcp_project_id
  location = var.gcp_region
  name     = var.custom_domain

  metadata {
    namespace = var.gcp_project_id
  }

  spec {
    route_name = google_cloud_run_v2_service.app.name
  }
}
