# ============================================================
# CREDIFY APPLICATION LOAD BALANCER (public tier)
# Lab exception (manual 8.3): the ALB listens on port 80 only and
# accepts traffic only from CloudFront and from the test instance.
# CloudFront gives users HTTPS on its cloudfront.net address.
# ============================================================

resource "aws_lb" "credify" {
  name               = "olakitan-credify-prod-alb"
  load_balancer_type = "application"
  internal           = false
  security_groups    = [aws_security_group.alb.id]
  subnets            = [aws_subnet.this["public_a"].id, aws_subnet.this["public_b"].id]

  drop_invalid_header_fields = true

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-alb"
  })
}

# API target group (Fargate tasks register by IP)
resource "aws_lb_target_group" "api" {
  name        = "olakitan-credify-api-tg"
  port        = 3000
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = aws_vpc.credify.id

  deregistration_delay = 30

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-api-tg"
    Application = "core-api"
  })
}

# Odoo ERP target group
resource "aws_lb_target_group" "erp" {
  name        = "olakitan-credify-erp-tg"
  port        = 8069
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = aws_vpc.credify.id

  deregistration_delay = 30

  health_check {
    path                = "/web/health" # Odoo built-in health endpoint, works even if a database is broken
    matcher             = "200-399"
    interval            = 30
    timeout             = 10
    healthy_threshold   = 2
    unhealthy_threshold = 5
  }

  stickiness {
    type            = "lb_cookie"
    cookie_duration = 3600
    enabled         = true
  }

  tags = merge(local.common_tags, {
    Name        = "olakitan-credify-erp-tg"
    Application = "erp"
  })
}

# Listener on port 80: the ALB fronts the API (diagram + manual 7.4).
# The API calls Odoo privately on 8069 (http://erp:8069 via Service Connect).
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.credify.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-http-listener"
  })
}

resource "aws_lb_listener_rule" "api" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }

  condition {
    path_pattern {
      values = ["/api/*", "/health"]
    }
  }

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-api-rule"
  })
}

# Odoo login page ONLY (/web*, /websocket*). Kept because the manual's
# evidence stage 7 requires "the Odoo login page reached through the load
# balancer". All other ERP traffic is API -> Odoo inside the VPC.
resource "aws_lb_listener_rule" "erp_login" {
  listener_arn = aws_lb_listener.http.arn
  priority     = 20

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.erp.arn
  }

  condition {
    path_pattern {
      values = ["/web", "/web/*", "/websocket*"]
    }
  }

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-erp-login-rule"
  })
}
