resource "aws_cloudwatch_log_group" "codebuild_prod_release" {
  name              = "/aws/codebuild/${local.name_prefix}-prod-release"
  retention_in_days = 90
}

resource "aws_cloudwatch_log_group" "codebuild_pr_verify" {
  name              = "/aws/codebuild/${local.name_prefix}-pr-verify"
  retention_in_days = 30
}

# =============================================================================
# Isolated Production Release Runner — SOLE Project Using Prod Release IAM Role
# =============================================================================

resource "aws_codebuild_project" "prod_release" {
  name          = "${local.name_prefix}-prod-release"
  description   = "Isolated Production Salesforce Metadata Release Runner (Admin approval + SHA-256 checksum)"
  service_role  = aws_iam_role.codebuild_prod_release.arn
  build_timeout = 45

  artifacts {
    type = "NO_ARTIFACTS"
  }

  environment {
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = "aws/codebuild/standard:7.0"
    type                        = "LINUX_CONTAINER"
    image_pull_credentials_type = "CODEBUILD"

    environment_variable {
      name  = "CLOUD_PROVIDER"
      value = "aws"
    }

    environment_variable {
      name  = "ENV_SLUG"
      value = local.default_env_slug
    }

    environment_variable {
      name  = "AWS_SECRET_PREFIX"
      value = local.secret_prefix
    }

    environment_variable {
      name  = "PROD_RELEASE_SECRET_NAME"
      value = "env-${local.default_env_slug}-sf-prod-release-jwt"
    }
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.codebuild_prod_release.name
    }
  }

  source {
    type      = "GITHUB"
    location  = var.github_repo_url
    buildspec = "ci/codebuild-prod-release.yml"
  }
}

# =============================================================================
# Non-Prod PR Verification Runner (Non-Prod Sandbox JWT Only)
# =============================================================================

resource "aws_codebuild_project" "pr_verify" {
  name          = "${local.name_prefix}-pr-verify"
  description   = "Non-Prod Salesforce PR Verification (SCA + >=90% Apex Coverage, ZERO Prod access)"
  service_role  = aws_iam_role.codebuild_pr_verify.arn
  build_timeout = 30

  artifacts {
    type = "NO_ARTIFACTS"
  }

  environment {
    compute_type                = "BUILD_GENERAL1_SMALL"
    image                       = "aws/codebuild/standard:7.0"
    type                        = "LINUX_CONTAINER"
    image_pull_credentials_type = "CODEBUILD"

    environment_variable {
      name  = "CLOUD_PROVIDER"
      value = "aws"
    }

    environment_variable {
      name  = "ENV_SLUG"
      value = local.default_env_slug
    }

    environment_variable {
      name  = "AWS_SECRET_PREFIX"
      value = local.secret_prefix
    }

    environment_variable {
      name  = "SF_NON_PROD_SECRET_NAME"
      value = "env-${local.default_env_slug}-sf-jwt"
    }

    environment_variable {
      name  = "MIN_APEX_COVERAGE"
      value = "90"
    }
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.codebuild_pr_verify.name
    }
  }

  source {
    type      = "GITHUB"
    location  = var.github_repo_url
    buildspec = <<-EOT
      version: 0.2
      phases:
        build:
          commands:
            - bash ci/sf-pr-verify.sh
    EOT
  }
}
