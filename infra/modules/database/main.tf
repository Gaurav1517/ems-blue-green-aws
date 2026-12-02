resource "aws_db_subnet_group" "main" {
  name       = "${var.project}-db-subnet-group"
  subnet_ids = var.subnet_ids
  tags       = { Name = "${var.project}-db-subnet-group" }
}

resource "aws_db_instance" "main" {
  identifier     = "${var.project}-db"
  engine         = "mysql"
  engine_version = "8.4" # 8.0 is in paid Extended Support
  instance_class = "db.t4g.micro"

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = "employee_db"
  username = "emsadmin"
  # RDS creates and stores the master password in Secrets Manager (rds!db-...)
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [var.db_sg_id]
  availability_zone      = "${var.region}a"
  publicly_accessible    = false
  multi_az               = false

  backup_retention_period  = 1
  monitoring_interval      = 0
  engine_lifecycle_support = "open-source-rds-extended-support-disabled"
  apply_immediately        = true

  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = "${var.project}-db-final"

  tags = { Name = "${var.project}-db" }
}

# App secrets. The backend's launch.js loads ems-lab/* into the process at start.
# Note: these values are stored in the Terraform state, so keep the state private.

resource "random_password" "app_db" {
  length  = 24
  special = false
}

resource "random_password" "jwt" {
  length  = 64
  special = false
}

resource "random_password" "seed" {
  length  = 16
  special = false
}

locals {
  secrets = {
    "app-db" = {
      DB_HOST     = aws_db_instance.main.address
      DB_PORT     = "3306"
      DB_NAME     = "employee_db"
      DB_USER     = "ems_app"
      DB_PASSWORD = random_password.app_db.result
    }
    "jwt"  = { JWT_SECRET = random_password.jwt.result }
    "seed" = { SEED_PASSWORD = random_password.seed.result }
  }
}

resource "aws_secretsmanager_secret" "app" {
  for_each = local.secrets

  name                    = "${var.project}/${each.key}"
  recovery_window_in_days = 0 # lab: delete right away so the name can be reused
  tags                    = { Name = "${var.project}/${each.key}" }
}

resource "aws_secretsmanager_secret_version" "app" {
  for_each = local.secrets

  secret_id     = aws_secretsmanager_secret.app[each.key].id
  secret_string = jsonencode(each.value)
}
