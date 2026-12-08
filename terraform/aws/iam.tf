# =============================================================================
# Strict 4-Secret Separation of Duties — AWS IAM Roles & Least-Privilege Policies
#
# HARD SECURITY INVARIANT:
#   - ecs_execution and ecs_task roles grant ONLY explicit non-release secret ARNs
#     AND attach an explicit Deny statement blocking *-sf-prod-release-jwt*.
#   - codebuild_prod_release is the SOLE IAM role granted GetSecretValue on
#     aws_secretsmanager_secret.sf_prod_release_jwt[*].arn.
# =============================================================================

locals {
  prod_release_secret_deny_arn = "arn:${data.aws_partition.current.partition}:secretsmanager:*:${data.aws_caller_identity.current.account_id}:secret:*sf-prod-release-jwt*"
}

# -----------------------------------------------------------------------------
# Trust Policies
# -----------------------------------------------------------------------------

data "aws_iam_policy_document" "ecs_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "codebuild_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["codebuild.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "events_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }
  }
}

# -----------------------------------------------------------------------------
# 1. ECS Task Execution Role (Image Pull + Boot-Time Secret Injection Only)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "ecs_execution" {
  name               = "${local.name_prefix}-ecs-execution-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

resource "aws_iam_role_policy_attachment" "ecs_execution_managed" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

data "aws_iam_policy_document" "ecs_execution_secrets" {
  statement {
    sid     = "AllowBootSecretsAndPrivateRegistryPull"
    effect  = "Allow"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [
      aws_secretsmanager_secret.bti_registry_auth.arn,
      aws_secretsmanager_secret.database_url.arn,
      aws_secretsmanager_secret.auth_secret.arn,
      aws_secretsmanager_secret.cron_secret.arn,
      aws_secretsmanager_secret.bti_license_key.arn,
      aws_secretsmanager_secret.inbound_email_webhook_secret.arn,
      aws_secretsmanager_secret.sf_intake_webhook_secret.arn,
    ]
  }

  statement {
    sid       = "ExplicitDenyProdReleaseJwt"
    effect    = "Deny"
    actions   = ["secretsmanager:*"]
    resources = [local.prod_release_secret_deny_arn]
  }
}

resource "aws_iam_role_policy" "ecs_execution_secrets" {
  name   = "${local.name_prefix}-ecs-execution-secrets"
  role   = aws_iam_role.ecs_execution.id
  policy = data.aws_iam_policy_document.ecs_execution_secrets.json
}

# -----------------------------------------------------------------------------
# 2. ECS Task Role (Web App & Autonomous Agents — Zero Prod Release JWT Access)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "ecs_task" {
  name               = "${local.name_prefix}-ecs-task-role"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

data "aws_iam_policy_document" "ecs_task_runtime" {
  statement {
    sid     = "AllowScopedNonReleaseRuntimeSecrets"
    effect  = "Allow"
    actions = ["secretsmanager:GetSecretValue"]
    resources = concat(
      [
        aws_secretsmanager_secret.google_oauth_secret.arn,
        aws_secretsmanager_secret.entra_id_secret.arn,
        aws_secretsmanager_secret.gemini_api_key.arn,
      ],
      values(aws_secretsmanager_secret.sf_non_prod_jwt)[*].arn,
      values(aws_secretsmanager_secret.sf_prod_ro_jwt)[*].arn,
      values(aws_secretsmanager_secret.sf_prod_support_jwt)[*].arn,
      values(aws_secretsmanager_secret.github_token)[*].arn,
    )
  }

  statement {
    sid       = "ExplicitDenyProdReleaseJwt"
    effect    = "Deny"
    actions   = ["secretsmanager:*"]
    resources = [local.prod_release_secret_deny_arn]
  }

  # Architectural note: app/src/lib/cloud/deploy-runner.ts invokes codebuild:StartBuild
  # directly on the isolated Prod Release project after Admin approval + SHA-256 checksum
  # verification. AWS CodeBuild StartBuild does not provide a native IAM condition key to
  # block buildspecOverride/imageOverride; regulated tenants should additionally restrict
  # CodeBuild egress or front StartBuild with a parameter-stripping Lambda/Step Function.
  statement {
    sid    = "AllowTriggerIsolatedProdReleaseCodeBuild"
    effect = "Allow"
    actions = [
      "codebuild:StartBuild",
      "codebuild:BatchGetBuilds",
    ]
    resources = [aws_codebuild_project.prod_release.arn]
  }
}

resource "aws_iam_role_policy" "ecs_task_runtime" {
  name   = "${local.name_prefix}-ecs-task-runtime"
  role   = aws_iam_role.ecs_task.id
  policy = data.aws_iam_policy_document.ecs_task_runtime.json
}

data "aws_iam_policy_document" "ecs_task_bedrock" {
  count = var.llm_provider == "aws_bedrock" ? 1 : 0

  statement {
    sid    = "AllowBedrockInvoke"
    effect = "Allow"
    actions = [
      "bedrock:InvokeModel",
      "bedrock:InvokeModelWithResponseStream",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:bedrock:${var.aws_region}::foundation-model/*",
      "arn:${data.aws_partition.current.partition}:bedrock:${var.aws_region}:${data.aws_caller_identity.current.account_id}:inference-profile/*",
    ]
  }
}

resource "aws_iam_role_policy" "ecs_task_bedrock" {
  count  = var.llm_provider == "aws_bedrock" ? 1 : 0
  name   = "${local.name_prefix}-ecs-task-bedrock"
  role   = aws_iam_role.ecs_task.id
  policy = data.aws_iam_policy_document.ecs_task_bedrock[0].json
}

data "aws_iam_policy_document" "ecs_task_ses" {
  count = var.mailer_provider == "ses" ? 1 : 0

  statement {
    sid    = "AllowSesOutboundMail"
    effect = "Allow"
    actions = [
      "ses:SendEmail",
      "ses:SendRawEmail",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:ses:${var.aws_region}:${data.aws_caller_identity.current.account_id}:identity/*",
    ]
  }
}

resource "aws_iam_role_policy" "ecs_task_ses" {
  count  = var.mailer_provider == "ses" ? 1 : 0
  name   = "${local.name_prefix}-ecs-task-ses"
  role   = aws_iam_role.ecs_task.id
  policy = data.aws_iam_policy_document.ecs_task_ses[0].json
}

# -----------------------------------------------------------------------------
# 3. CodeBuild Production Release Runner Role (SOLE Caller of Prod Release JWT)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "codebuild_prod_release" {
  name               = "${local.name_prefix}-codebuild-prod-release-role"
  assume_role_policy = data.aws_iam_policy_document.codebuild_assume_role.json
}

data "aws_iam_policy_document" "codebuild_prod_release" {
  statement {
    sid     = "AllowIsolatedProdReleaseSecrets"
    effect  = "Allow"
    actions = ["secretsmanager:GetSecretValue"]
    resources = concat(
      values(aws_secretsmanager_secret.sf_prod_release_jwt)[*].arn,
      values(aws_secretsmanager_secret.github_token)[*].arn,
    )
  }

  statement {
    sid    = "AllowScopedCodeBuildLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = [
      aws_cloudwatch_log_group.codebuild_prod_release.arn,
      "${aws_cloudwatch_log_group.codebuild_prod_release.arn}:*",
    ]
  }
}

resource "aws_iam_role_policy" "codebuild_prod_release" {
  name   = "${local.name_prefix}-codebuild-prod-release-policy"
  role   = aws_iam_role.codebuild_prod_release.id
  policy = data.aws_iam_policy_document.codebuild_prod_release.json
}

# -----------------------------------------------------------------------------
# 4. CodeBuild Non-Prod PR Verification Role (Non-Prod Sandbox JWT Only)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "codebuild_pr_verify" {
  name               = "${local.name_prefix}-codebuild-pr-verify-role"
  assume_role_policy = data.aws_iam_policy_document.codebuild_assume_role.json
}

data "aws_iam_policy_document" "codebuild_pr_verify" {
  statement {
    sid     = "AllowNonProdSandboxAndGitHubSecrets"
    effect  = "Allow"
    actions = ["secretsmanager:GetSecretValue"]
    resources = concat(
      values(aws_secretsmanager_secret.sf_non_prod_jwt)[*].arn,
      values(aws_secretsmanager_secret.github_token)[*].arn,
    )
  }

  statement {
    sid       = "ExplicitDenyProdReleaseJwt"
    effect    = "Deny"
    actions   = ["secretsmanager:*"]
    resources = [local.prod_release_secret_deny_arn]
  }

  statement {
    sid    = "AllowScopedCodeBuildLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = [
      aws_cloudwatch_log_group.codebuild_pr_verify.arn,
      "${aws_cloudwatch_log_group.codebuild_pr_verify.arn}:*",
    ]
  }
}

resource "aws_iam_role_policy" "codebuild_pr_verify" {
  name   = "${local.name_prefix}-codebuild-pr-verify-policy"
  role   = aws_iam_role.codebuild_pr_verify.id
  policy = data.aws_iam_policy_document.codebuild_pr_verify.json
}

# -----------------------------------------------------------------------------
# 5. EventBridge Cron Invoker Role (API Destinations Only)
# -----------------------------------------------------------------------------

resource "aws_iam_role" "eventbridge_cron" {
  name               = "${local.name_prefix}-eventbridge-cron-role"
  assume_role_policy = data.aws_iam_policy_document.events_assume_role.json
}

data "aws_iam_policy_document" "eventbridge_cron" {
  count = local.https_enabled ? 1 : 0

  statement {
    sid       = "AllowInvokeCronApiDestinations"
    effect    = "Allow"
    actions   = ["events:InvokeApiDestination"]
    resources = values(aws_cloudwatch_event_api_destination.cron)[*].arn
  }
}

resource "aws_iam_role_policy" "eventbridge_cron" {
  count  = local.https_enabled ? 1 : 0
  name   = "${local.name_prefix}-eventbridge-cron-policy"
  role   = aws_iam_role.eventbridge_cron.id
  policy = data.aws_iam_policy_document.eventbridge_cron[0].json
}
