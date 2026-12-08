# =============================================================================
# Cross-Cloud Standard Outputs (Zero Secret Values Exposed)
# =============================================================================

output "app_url" {
  description = "Public URL of the deployed Laulima AI application."
  value       = local.app_base_url
}

output "database_host" {
  description = "Amazon RDS PostgreSQL 16 endpoint hostname."
  value       = aws_db_instance.postgres.address
}

output "database_name" {
  description = "PostgreSQL database name."
  value       = aws_db_instance.postgres.db_name
}

output "secret_store_id" {
  description = "AWS Secrets Manager logical prefix storing Laulima AI secrets."
  value       = local.secret_prefix
}

output "release_runner_id" {
  description = "Isolated AWS CodeBuild Production Release Runner project name."
  value       = aws_codebuild_project.prod_release.name
}

output "app_identity_id" {
  description = "ECS Task IAM Role ARN (explicitly denied access to env-*-sf-prod-release-jwt)."
  value       = aws_iam_role.ecs_task.arn
}

output "release_runner_identity_id" {
  description = "Isolated CodeBuild Production Release IAM Role ARN (sole identity with env-*-sf-prod-release-jwt)."
  value       = aws_iam_role.codebuild_prod_release.arn
}

output "cron_job_names" {
  description = "Map of all 5 EventBridge cron rule names (provisioned when acm_certificate_arn enables HTTPS)."
  value       = { for k, r in aws_cloudwatch_event_rule.cron : k => r.name }
}

# =============================================================================
# AWS-Specific Operational Outputs (Identifiers/ARNs Only — Zero Secret Values)
# =============================================================================

output "alb_dns_name" {
  description = "Application Load Balancer DNS name."
  value       = aws_lb.app.dns_name
}

output "vpc_id" {
  description = "VPC ID hosting Laulima AI ECS Fargate and RDS resources."
  value       = local.vpc_id
}

output "ecs_cluster_name" {
  description = "ECS Fargate cluster name."
  value       = aws_ecs_cluster.main.name
}

output "ecs_service_name" {
  description = "ECS Fargate service name."
  value       = aws_ecs_service.app.name
}

output "codebuild_pr_verify_project_name" {
  description = "Non-prod CodeBuild PR verification project name."
  value       = aws_codebuild_project.pr_verify.name
}

output "rds_endpoint" {
  description = "Amazon RDS PostgreSQL host:port endpoint."
  value       = aws_db_instance.postgres.endpoint
}

output "environment_secret_arns" {
  description = "Per-environment Salesforce 4-secret & GitHub PAT Secrets Manager ARNs (ARNs only, no secret values)."
  value = {
    for slug in local.env_slugs : slug => {
      sf_non_prod_jwt     = aws_secretsmanager_secret.sf_non_prod_jwt[slug].arn
      sf_prod_ro_jwt      = aws_secretsmanager_secret.sf_prod_ro_jwt[slug].arn
      sf_prod_support_jwt = aws_secretsmanager_secret.sf_prod_support_jwt[slug].arn
      sf_prod_release_jwt = aws_secretsmanager_secret.sf_prod_release_jwt[slug].arn
      github_token        = aws_secretsmanager_secret.github_token[slug].arn
    }
  }
}
