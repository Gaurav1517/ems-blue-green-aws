output "vpc_id" {
  value = aws_vpc.main.id
}

output "app_subnet_ids" {
  value = [aws_subnet.this["app-a"].id, aws_subnet.this["app-b"].id]
}

output "db_subnet_ids" {
  value = [aws_subnet.this["db-a"].id, aws_subnet.this["db-b"].id]
}

output "alb_sg_id" {
  value = aws_security_group.alb.id
}

output "backend_sg_id" {
  value = aws_security_group.backend.id
}

output "db_sg_id" {
  value = aws_security_group.db.id
}
