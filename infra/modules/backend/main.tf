locals {
  colors = toset(["blue", "green"])
}

data "aws_ssm_parameter" "al2023_arm64" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

resource "aws_cloudwatch_log_group" "this" {
  for_each = toset(["backend", "bootstrap"])

  name              = "/${var.project}/${each.key}"
  retention_in_days = 7
  tags              = { Name = "/${var.project}/${each.key}" }
}

# ---------- launch templates (one per color) ----------

resource "aws_launch_template" "backend" {
  for_each = local.colors

  name          = "${var.project}-lt-backend-${each.key}"
  image_id      = data.aws_ssm_parameter.al2023_arm64.value
  instance_type = "t4g.micro"

  vpc_security_group_ids = [var.backend_sg_id]

  iam_instance_profile {
    name = aws_iam_instance_profile.backend.name
  }

  credit_specification {
    cpu_credits = "standard" # no surprise "unlimited" CPU charges
  }

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2 only
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = 8
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${var.project}-backend-${each.key}", Project = var.project }
  }

  tag_specifications {
    resource_type = "volume"
    tags          = { Name = "${var.project}-backend-${each.key}", Project = var.project }
  }

  tags = { Name = "${var.project}-lt-backend-${each.key}" }

  # No user data here: every release (the first one too) adds a new version
  # with the app's user data from the GitHub pipeline. Terraform leaves those alone.
  lifecycle {
    ignore_changes = [image_id]
  }
}

# ---------- target groups + internal ALB ----------

resource "aws_lb_target_group" "backend" {
  for_each = local.colors

  name                 = "${var.project}-tg-${each.key}"
  port                 = 5000
  protocol             = "HTTP"
  vpc_id               = var.vpc_id
  deregistration_delay = 30

  health_check {
    path                = "/api/health" # also checks the DB connection
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = { Name = "${var.project}-tg-${each.key}" }
}

resource "aws_lb" "main" {
  name               = "${var.project}-alb"
  internal           = true # only CloudFront reaches it, through the VPC origin
  load_balancer_type = "application"
  subnets            = var.app_subnet_ids
  security_groups    = [var.alb_sg_id]

  drop_invalid_header_fields = true

  tags = { Name = "${var.project}-alb" }
}

resource "aws_acm_certificate" "alb" {
  domain_name       = var.app_domain
  validation_method = "DNS"
  tags              = { Name = var.app_domain }

  lifecycle {
    create_before_destroy = true
  }
}

# The edge module's us-east-1 certificate needs the same record, hence allow_overwrite
resource "aws_route53_record" "alb_cert_validation" {
  for_each = {
    for o in aws_acm_certificate.alb.domain_validation_options : o.domain_name => o
  }

  zone_id         = var.zone_id
  name            = each.value.resource_record_name
  type            = each.value.resource_record_type
  records         = [each.value.resource_record_value]
  ttl             = 300
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "alb" {
  certificate_arn         = aws_acm_certificate.alb.arn
  validation_record_fqdns = [for r in aws_route53_record.alb_cert_validation : r.fqdn]
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = aws_acm_certificate_validation.alb.certificate_arn

  default_action {
    type = "forward"
    forward {
      target_group {
        arn    = aws_lb_target_group.backend["blue"].arn
        weight = 100
      }
      target_group {
        arn    = aws_lb_target_group.backend["green"].arn
        weight = 0
      }
    }
  }

  tags = { Name = "${var.project}-https" }

  # the pipeline switches the weights
  lifecycle {
    ignore_changes = [default_action]
  }
}

# Private testing: requests with "X-Release: green" go to the idle color
resource "aws_lb_listener_rule" "release_header" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10

  condition {
    http_header {
      http_header_name = "X-Release"
      values           = ["green"]
    }
  }

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend["green"].arn
  }

  tags = { Name = "test-by-header" }

  lifecycle {
    ignore_changes = [condition, action]
  }
}

# ---------- auto scaling groups ----------

resource "aws_autoscaling_group" "backend" {
  for_each = local.colors

  name                = "${var.project}-asg-${each.key}"
  vpc_zone_identifier = var.app_subnet_ids
  target_group_arns   = [aws_lb_target_group.backend[each.key].arn]

  # empty at the start, the pipeline starts instances when it deploys
  min_size         = 0
  desired_capacity = 0
  max_size         = 0

  # EC2 checks until the DB user exists, then the real ALB health check
  health_check_type         = var.db_ready ? "ELB" : "EC2"
  health_check_grace_period = 300

  launch_template {
    id      = aws_launch_template.backend[each.key].id
    version = "$Default"
  }

  # launch the new instance before terminating the old one
  instance_maintenance_policy {
    min_healthy_percentage = 100
    max_healthy_percentage = 200
  }

  # instances are tagged by the launch template
  tag {
    key                 = "Name"
    value               = "${var.project}-asg-${each.key}"
    propagate_at_launch = false
  }

  # releases, rollbacks and parking change the sizes outside Terraform
  lifecycle {
    ignore_changes = [min_size, max_size, desired_capacity]
  }
}
