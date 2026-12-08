locals {
  cron_jobs = {
    devops-releases = {
      path                = "/api/cron/devops-releases"
      schedule_expression = "rate(5 minutes)"
      description         = "Execute scheduled Admin-approved Salesforce production releases"
    }
    sf-intake-sync = {
      path                = "/api/cron/sf-intake-sync"
      schedule_expression = "rate(5 minutes)"
      description         = "Poll Salesforce Support SObject (Case / Custom Object) filtered by allowed Record Types"
    }
    sf-release-impact = {
      path                = "/api/cron/sf-release-impact"
      schedule_expression = "cron(0 7 ? * MON *)"
      description         = "Weekly Salesforce Release Notes & Security Advisory impact scan"
    }
    org-optimization = {
      path                = "/api/cron/org-optimization"
      schedule_expression = "cron(0 6 * * ? *)"
      description         = "Daily Production Org /limits storage & aggregate license savings Watchdog (zero User PII)"
    }
    billing-heartbeat = {
      path                = "/api/cron/billing-heartbeat"
      schedule_expression = "rate(1 hour)"
      description         = "Hourly Ed25519 entitlement JWT refresh and usage batch sync with BTI License Control Plane"
    }
  }
}

check "eventbridge_cron_requires_https" {
  assert {
    condition     = local.https_enabled
    error_message = "acm_certificate_arn is empty: EventBridge API Destination cron schedules are disabled to prevent cleartext HTTP transmission of x-cron-secret. Provide acm_certificate_arn to enable HTTPS ALB termination and all 5 scheduled cron jobs."
  }
}

resource "aws_cloudwatch_event_connection" "cron" {
  count = local.https_enabled ? 1 : 0

  name               = "${local.name_prefix}-cron-connection"
  description        = "Authenticated EventBridge API Destination connection for Laulima AI cron endpoints (HTTPS-only)"
  authorization_type = "API_KEY"

  auth_parameters {
    api_key {
      key   = "x-cron-secret"
      value = random_password.cron_secret.result
    }
  }
}

resource "aws_cloudwatch_event_api_destination" "cron" {
  for_each = local.https_enabled ? local.cron_jobs : {}

  name                             = "${local.name_prefix}-${each.key}"
  description                      = each.value.description
  invocation_endpoint              = "${local.cron_https_base_url}${each.value.path}"
  http_method                      = "POST"
  invocation_rate_limit_per_second = 5
  connection_arn                   = aws_cloudwatch_event_connection.cron[0].arn
}

resource "aws_cloudwatch_event_rule" "cron" {
  for_each = local.https_enabled ? local.cron_jobs : {}

  name                = "${local.name_prefix}-${each.key}"
  description         = each.value.description
  schedule_expression = each.value.schedule_expression
}

resource "aws_cloudwatch_event_target" "cron" {
  for_each = local.https_enabled ? local.cron_jobs : {}

  rule      = aws_cloudwatch_event_rule.cron[each.key].name
  target_id = "ohana-${each.key}"
  arn       = aws_cloudwatch_event_api_destination.cron[each.key].arn
  role_arn  = aws_iam_role.eventbridge_cron.arn
  input     = jsonencode({ source = "aws-eventbridge", job = each.key })

  http_target {
    header_parameters = {
      "Content-Type" = "application/json"
    }
  }
}
