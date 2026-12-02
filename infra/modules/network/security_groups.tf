# CloudFront -> ALB -> backend -> database. Each group only trusts the one before it.
# The ALB's inbound rule (from the CloudFront VPC origin) is added in the edge module.

resource "aws_security_group" "alb" {
  name        = "${var.project}-sg-alb"
  description = "Internal ALB, HTTPS from CloudFront only"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.project}-sg-alb" }
}

resource "aws_security_group" "backend" {
  name        = "${var.project}-sg-backend"
  description = "Backend EC2, port 5000 from the ALB"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.project}-sg-backend" }
}

resource "aws_security_group" "db" {
  name        = "${var.project}-sg-db"
  description = "RDS MySQL from the backend"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.project}-sg-db" }
}

resource "aws_security_group" "vpce" {
  name        = "${var.project}-sg-vpce"
  description = "Interface endpoints, from the backend"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.project}-sg-vpce" }
}

resource "aws_vpc_security_group_ingress_rule" "backend_from_alb" {
  security_group_id            = aws_security_group.backend.id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 5000
  to_port                      = 5000
}

resource "aws_vpc_security_group_ingress_rule" "db_from_backend" {
  security_group_id            = aws_security_group.db.id
  referenced_security_group_id = aws_security_group.backend.id
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
}

# 443 for AWS APIs, 587 for SES SMTP
resource "aws_vpc_security_group_ingress_rule" "vpce_from_backend" {
  for_each = toset(["443", "587"])

  security_group_id            = aws_security_group.vpce.id
  referenced_security_group_id = aws_security_group.backend.id
  ip_protocol                  = "tcp"
  from_port                    = tonumber(each.key)
  to_port                      = tonumber(each.key)
}

resource "aws_vpc_security_group_egress_rule" "all_out" {
  for_each = {
    alb     = aws_security_group.alb.id
    backend = aws_security_group.backend.id
    db      = aws_security_group.db.id
    vpce    = aws_security_group.vpce.id
  }

  security_group_id = each.value
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
