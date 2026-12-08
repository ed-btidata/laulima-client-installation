resource "aws_cloudwatch_log_group" "ecs" {
  name              = "/ecs/${local.name_prefix}-app"
  retention_in_days = 30
}

resource "aws_ecs_cluster" "main" {
  name = "${local.name_prefix}-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

# =============================================================================
# Application Load Balancer & Listeners
# =============================================================================

resource "aws_lb" "app" {
  name                       = "${local.name_prefix}-alb"
  internal                   = false
  load_balancer_type         = "application"
  drop_invalid_header_fields = true
  security_groups            = [aws_security_group.alb.id]
  subnets                    = local.public_subnet_ids

  lifecycle {
    precondition {
      condition     = length(local.public_subnet_ids) >= 2
      error_message = "Application Load Balancer requires at least 2 public subnets across availability zones (provide public_subnet_ids or ensure the existing VPC has at least 2 subnets)."
    }

    precondition {
      condition     = var.custom_domain == "" || var.acm_certificate_arn != ""
      error_message = "acm_certificate_arn must be provided whenever custom_domain is set so the ALB attaches a port 443 HTTPS listener."
    }
  }
}

resource "aws_lb_target_group" "app" {
  name        = "${local.name_prefix}-tg"
  port        = 3000
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = local.vpc_id

  health_check {
    enabled             = true
    path                = "/login"
    matcher             = "200-399"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http_forward" {
  count = var.acm_certificate_arn == "" ? 1 : 0

  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

resource "aws_lb_listener" "http_redirect" {
  count = var.acm_certificate_arn != "" ? 1 : 0

  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener" "https" {
  count = var.acm_certificate_arn != "" ? 1 : 0

  load_balancer_arn = aws_lb.app.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.acm_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }
}

locals {
  https_enabled       = var.acm_certificate_arn != ""
  cron_https_base_url = var.custom_domain != "" ? "https://${var.custom_domain}" : "https://${aws_lb.app.dns_name}"
  app_base_url        = var.custom_domain != "" ? "https://${var.custom_domain}" : (local.https_enabled ? "https://${aws_lb.app.dns_name}" : "http://${aws_lb.app.dns_name}")
}

# =============================================================================
# ECS Fargate Task Definition & Service
# =============================================================================

resource "aws_ecs_task_definition" "app" {
  family                   = "${local.name_prefix}-app"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = tostring(var.ecs_cpu)
  memory                   = tostring(var.ecs_memory)
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.ecs_task.arn

  container_definitions = jsonencode([
    {
      name      = "laulima-ai"
      image     = var.bti_container_image
      essential = true

      repositoryCredentials = {
        credentialsParameter = aws_secretsmanager_secret.bti_registry_auth.arn
      }

      portMappings = [
        {
          containerPort = 3000
          hostPort      = 3000
          protocol      = "tcp"
        }
      ]

      environment = [
        { name = "NODE_ENV", value = "production" },
        { name = "CLOUD_PROVIDER", value = "aws" },
        { name = "LLM_PROVIDER", value = var.llm_provider },
        { name = "DEPLOY_RUNNER", value = "aws" },
        { name = "MAILER_PROVIDER", value = var.mailer_provider },
        { name = "BRAND_NAME", value = var.brand_name },
        { name = "INITIAL_ADMIN_EMAIL", value = var.initial_admin_email },
        { name = "BTI_LICENSE_SERVER_URL", value = var.bti_license_server_url },
        { name = "AWS_REGION", value = var.aws_region },
        { name = "AWS_SECRET_PREFIX", value = local.secret_prefix },
        { name = "AWS_CODEBUILD_PROJECT", value = aws_codebuild_project.prod_release.name },
        { name = "AUTH_URL", value = local.app_base_url },
        { name = "ENABLE_ENTRA_ID_SSO", value = tostring(var.enable_entra_id_sso) },
      ]

      secrets = [
        { name = "DATABASE_URL", valueFrom = aws_secretsmanager_secret.database_url.arn },
        { name = "AUTH_SECRET", valueFrom = aws_secretsmanager_secret.auth_secret.arn },
        { name = "CRON_SECRET", valueFrom = aws_secretsmanager_secret.cron_secret.arn },
        { name = "BTI_LICENSE_KEY", valueFrom = aws_secretsmanager_secret.bti_license_key.arn },
        { name = "INBOUND_EMAIL_WEBHOOK_SECRET", valueFrom = aws_secretsmanager_secret.inbound_email_webhook_secret.arn },
        { name = "SF_INTAKE_WEBHOOK_SECRET", valueFrom = aws_secretsmanager_secret.sf_intake_webhook_secret.arn },
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.ecs.name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "app"
        }
      }
    }
  ])

  depends_on = [
    aws_secretsmanager_secret_version.bti_registry_auth,
    aws_secretsmanager_secret_version.database_url,
    aws_secretsmanager_secret_version.auth_secret,
    aws_secretsmanager_secret_version.cron_secret,
    aws_secretsmanager_secret_version.bti_license_key,
    aws_secretsmanager_secret_version.inbound_email_webhook_secret,
    aws_secretsmanager_secret_version.sf_intake_webhook_secret,
    aws_iam_role_policy.ecs_execution_secrets,
  ]
}

resource "aws_ecs_service" "app" {
  name            = "${local.name_prefix}-app"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = var.ecs_desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = local.private_subnet_ids
    security_groups  = [aws_security_group.ecs.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "laulima-ai"
    container_port   = 3000
  }

  depends_on = [
    aws_lb_listener.http_forward,
    aws_lb_listener.https,
  ]
}
