locals {
  cron_base_url = var.custom_domain != "" ? "https://${var.custom_domain}" : google_cloud_run_v2_service.app.uri

  cron_jobs = {
    devops-releases = {
      path        = "/api/cron/devops-releases"
      schedule    = "*/5 * * * *"
      description = "Execute scheduled Admin-approved Salesforce production releases"
    }
    sf-intake-sync = {
      path        = "/api/cron/sf-intake-sync"
      schedule    = "*/5 * * * *"
      description = "Poll Salesforce Support SObject (Case / Custom Object) filtered by allowed Record Types"
    }
    sf-release-impact = {
      path        = "/api/cron/sf-release-impact"
      schedule    = "0 7 * * 1"
      description = "Weekly Salesforce Release Notes & Security Advisory impact scan"
    }
    org-optimization = {
      path        = "/api/cron/org-optimization"
      schedule    = "0 6 * * *"
      description = "Daily Production Org /limits storage & aggregate license savings Watchdog (zero User PII)"
    }
    billing-heartbeat = {
      path        = "/api/cron/billing-heartbeat"
      schedule    = "0 * * * *"
      description = "Hourly Ed25519 entitlement JWT refresh and usage batch sync with BTI License Control Plane"
    }
  }
}

resource "google_cloud_scheduler_job" "cron" {
  for_each = local.cron_jobs

  project          = var.gcp_project_id
  region           = var.gcp_region
  name             = "${local.name_prefix}-${each.key}"
  description      = each.value.description
  schedule         = each.value.schedule
  time_zone        = "Etc/UTC"
  attempt_deadline = "320s"

  retry_config {
    retry_count = 3
  }

  http_target {
    http_method = "POST"
    uri         = "${local.cron_base_url}${each.value.path}"
    body        = base64encode(jsonencode({ source = "gcp-cloud-scheduler", job = each.key }))

    headers = {
      "Content-Type" = "application/json"
    }

    oidc_token {
      service_account_email = google_service_account.scheduler.email
      audience              = local.app_deterministic_url
    }
  }

  depends_on = [
    google_project_service.apis["cloudscheduler.googleapis.com"],
    google_cloud_run_v2_service_iam_member.scheduler_invoker,
  ]
}
