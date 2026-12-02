output "alb_arn" {
  value = aws_lb.main.arn
}

output "alb_dns_name" {
  value = aws_lb.main.dns_name
}

output "listener_arn" {
  value = aws_lb_listener.https.arn
}

output "launch_template_ids" {
  value = [for lt in aws_launch_template.backend : lt.id]
}

output "asg_names" {
  value = [for asg in aws_autoscaling_group.backend : asg.name]
}

output "ec2_role_arn" {
  value = aws_iam_role.backend.arn
}
