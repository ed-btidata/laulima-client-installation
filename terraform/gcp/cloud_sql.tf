resource "random_id" "db_suffix" {
  byte_length = 4
}

resource "google_sql_database_instance" "postgres" {
  project             = var.gcp_project_id
  name                = "${local.name_prefix}-pg-${random_id.db_suffix.hex}"
  region              = var.gcp_region
  database_version    = "POSTGRES_16"
  deletion_protection = var.deletion_protection

  settings {
    edition           = "ENTERPRISE"
    tier              = var.cloud_sql_tier
    availability_type = "REGIONAL"
    disk_type         = "PD_SSD"
    disk_size         = 20
    disk_autoresize   = true
    user_labels       = local.common_labels

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
      start_time                     = "03:00"
      transaction_log_retention_days = 7

      backup_retention_settings {
        retained_backups = 14
        retention_unit   = "COUNT"
      }
    }

    ip_configuration {
      ipv4_enabled = true
      ssl_mode     = "ENCRYPTED_ONLY"
    }

    insights_config {
      query_insights_enabled = true
    }
  }

  depends_on = [google_project_service.apis["sqladmin.googleapis.com"]]
}

resource "google_sql_database" "ohana" {
  project  = var.gcp_project_id
  instance = google_sql_database_instance.postgres.name
  name     = "laulima_ai"
}

resource "google_sql_user" "ohana" {
  project  = var.gcp_project_id
  instance = google_sql_database_instance.postgres.name
  name     = "ohana_app"
  password = random_password.db_password.result
}
