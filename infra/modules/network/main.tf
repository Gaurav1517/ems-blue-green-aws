locals {
  subnets = {
    public-a = { cidr = "10.0.1.0/24", az = "a", tier = "public" }
    public-b = { cidr = "10.0.2.0/24", az = "b", tier = "public" }
    app-a    = { cidr = "10.0.11.0/24", az = "a", tier = "app" }
    app-b    = { cidr = "10.0.12.0/24", az = "b", tier = "app" }
    db-a     = { cidr = "10.0.21.0/24", az = "a", tier = "db" }
    db-b     = { cidr = "10.0.22.0/24", az = "b", tier = "db" }
  }

  # services the private instances reach through interface endpoints
  endpoint_services = ["ssm", "ssmmessages", "ec2messages", "secretsmanager", "logs", "email-smtp"]
}

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${var.project}-vpc" }
}

resource "aws_subnet" "this" {
  for_each = local.subnets

  vpc_id            = aws_vpc.main.id
  cidr_block        = each.value.cidr
  availability_zone = "${var.region}${each.value.az}"

  tags = { Name = "${var.project}-${each.key}" }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.project}-igw" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = { Name = "${var.project}-rt-public" }
}

# app and db subnets have no route to the internet on purpose
resource "aws_route_table" "app" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.project}-rt-app" }
}

resource "aws_route_table" "db" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.project}-rt-db" }
}

locals {
  route_tables = {
    public = aws_route_table.public.id
    app    = aws_route_table.app.id
    db     = aws_route_table.db.id
  }
}

resource "aws_route_table_association" "this" {
  for_each = local.subnets

  subnet_id      = aws_subnet.this[each.key].id
  route_table_id = local.route_tables[each.value.tier]
}

# Free. Instances download the artifact and dnf packages from S3 through this.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.app.id]

  tags = { Name = "${var.project}-vpce-s3" }
}

# Paid per hour. One AZ is enough for the lab.
resource "aws_vpc_endpoint" "interface" {
  for_each = var.enable_interface_endpoints ? toset(local.endpoint_services) : toset([])

  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.${var.region}.${each.key}"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.this["app-a"].id]
  security_group_ids  = [aws_security_group.vpce.id]
  private_dns_enabled = true

  tags = { Name = "${var.project}-vpce-${each.key}" }
}
