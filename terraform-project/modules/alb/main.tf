###############################################################################
# Module: alb
# Purpose: Internal Application Load Balancer with target groups and rules
#          Supports both Option A (forward to S3/APIGW) and Option B (OIDC auth action)
###############################################################################

# ---------------------------------------------------------------------------
# Internal ALB
# ---------------------------------------------------------------------------
resource "aws_lb" "main" {
  name               = "${var.project_name}-internal-alb"
  internal           = true
  load_balancer_type = "application"
  security_groups    = [var.alb_sg_id]
  subnets            = var.private_subnet_ids

  tags = merge(var.tags, { Name = "${var.project_name}-internal-alb" })
}

# ---------------------------------------------------------------------------
# HTTPS Listener
# ---------------------------------------------------------------------------
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.s3.arn
  }
}

# ---------------------------------------------------------------------------
# S3 Target Group (IP-based, pointing to S3 VPCE ENI IPs)
# ---------------------------------------------------------------------------
resource "aws_lb_target_group" "s3" {
  name        = "${var.project_name}-tg-s3"
  port        = 443
  protocol    = "HTTPS"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    protocol            = "HTTPS"
    path                = "/"
    matcher             = "200-499"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = var.tags
}

resource "aws_lb_target_group_attachment" "s3" {
  count            = length(var.s3_vpce_eni_ips)
  target_group_arn = aws_lb_target_group.s3.arn
  target_id        = var.s3_vpce_eni_ips[count.index]
  port             = 443
}

# ---------------------------------------------------------------------------
# Redirect / → /index.html
# ---------------------------------------------------------------------------
resource "aws_lb_listener_rule" "redirect_root" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 1

  condition {
    path_pattern { values = ["/"] }
  }

  action {
    type = "redirect"
    redirect {
      path        = "/index.html"
      status_code = "HTTP_301"
    }
  }
}

# ---------------------------------------------------------------------------
# Redirect /callback → /index.html (so React can handle OAuth callback)
# ---------------------------------------------------------------------------
resource "aws_lb_listener_rule" "redirect_callback" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 2

  condition {
    path_pattern { values = ["/callback"] }
  }

  action {
    type = "redirect"
    redirect {
      path        = "/index.html"
      status_code = "HTTP_301"
    }
  }
}

# ===========================================================================
# OPTION A RESOURCES: API Gateway target group + /api/* rule (no OIDC on ALB)
# ===========================================================================
resource "aws_lb_target_group" "apigw" {
  count       = var.enable_option_a ? 1 : 0
  name        = "${var.project_name}-tg-apigw"
  port        = 443
  protocol    = "HTTPS"
  vpc_id      = var.vpc_id
  target_type = "ip"

  health_check {
    protocol            = "HTTPS"
    path                = "/"
    matcher             = "200-499"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = var.tags
}

resource "aws_lb_target_group_attachment" "apigw" {
  count            = var.enable_option_a ? length(var.private_subnet_ids) : 0
  target_group_arn = aws_lb_target_group.apigw[0].arn
  target_id        = var.apigw_vpce_eni_ips[count.index]
  port             = 443
}

resource "aws_lb_listener_rule" "api_forward" {
  count        = var.enable_option_a ? 1 : 0
  listener_arn = aws_lb_listener.https.arn
  priority     = 5

  condition {
    path_pattern { values = ["/api/*"] }
  }

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.apigw[0].arn
  }
}

# ===========================================================================
# OPTION B RESOURCES: Lambda target group + ALB OIDC authenticate-oidc action
# ===========================================================================

# Lambda Target Group
resource "aws_lb_target_group" "lambda" {
  count       = var.enable_option_b ? 1 : 0
  name        = "${var.project_name}-tg-lambda"
  target_type = "lambda"
  vpc_id      = var.vpc_id
  tags        = var.tags
}

resource "aws_lb_target_group_attachment" "lambda" {
  count            = var.enable_option_b ? 1 : 0
  target_group_arn = aws_lb_target_group.lambda[0].arn
  target_id        = var.lambda_function_arn
}

resource "aws_lambda_permission" "alb" {
  count         = var.enable_option_b ? 1 : 0
  statement_id  = "AllowALBInvoke"
  action        = "lambda:InvokeFunction"
  function_name = var.lambda_function_arn
  principal     = "elasticloadbalancing.amazonaws.com"
  source_arn    = aws_lb_target_group.lambda[0].arn
}

# /api/* → authenticate-oidc + forward to Lambda
resource "aws_lb_listener_rule" "api_oidc_lambda" {
  count        = var.enable_option_b ? 1 : 0
  listener_arn = aws_lb_listener.https.arn
  priority     = 5

  condition {
    path_pattern { values = ["/api/*"] }
  }

  action {
    type = "authenticate-oidc"
    order = 1
    authenticate_oidc {
      issuer                 = "https://login.microsoftonline.com/${var.entra_tenant_id}/v2.0"
      authorization_endpoint = "https://login.microsoftonline.com/${var.entra_tenant_id}/oauth2/v2.0/authorize"
      token_endpoint         = "https://login.microsoftonline.com/${var.entra_tenant_id}/oauth2/v2.0/token"
      user_info_endpoint     = "https://graph.microsoft.com/oidc/userinfo"
      client_id              = var.entra_client_id
      client_secret          = var.entra_client_secret
      scope                  = "openid profile email"
      session_cookie_name    = "AWSELBAuthSessionCookie"
      session_timeout        = 3600
      on_unauthenticated_request = "authenticate"
    }
  }

  action {
    type             = "forward"
    order            = 2
    target_group_arn = aws_lb_target_group.lambda[0].arn
  }
}

# Static content with OIDC auth (protect all pages)
resource "aws_lb_listener_rule" "static_oidc" {
  count        = var.enable_option_b ? 1 : 0
  listener_arn = aws_lb_listener.https.arn
  priority     = 50

  condition {
    path_pattern { values = ["/*"] }
  }

  action {
    type = "authenticate-oidc"
    order = 1
    authenticate_oidc {
      issuer                 = "https://login.microsoftonline.com/${var.entra_tenant_id}/v2.0"
      authorization_endpoint = "https://login.microsoftonline.com/${var.entra_tenant_id}/oauth2/v2.0/authorize"
      token_endpoint         = "https://login.microsoftonline.com/${var.entra_tenant_id}/oauth2/v2.0/token"
      user_info_endpoint     = "https://graph.microsoft.com/oidc/userinfo"
      client_id              = var.entra_client_id
      client_secret          = var.entra_client_secret
      scope                  = "openid profile email"
      session_cookie_name    = "AWSELBAuthSessionCookie"
      session_timeout        = 3600
      on_unauthenticated_request = "authenticate"
    }
  }

  action {
    type             = "forward"
    order            = 2
    target_group_arn = aws_lb_target_group.s3.arn
  }
}
