resource "aws_iam_role" "backend" {
  name = "${var.project}-ec2-backend-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = { Name = "${var.project}-ec2-backend-role" }
}

resource "aws_iam_role_policy_attachment" "managed" {
  for_each = toset([
    "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore", # Session Manager
    "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy",  # ship logs
  ])

  role       = aws_iam_role.backend.name
  policy_arn = each.value
}

# Only the app secrets (not the RDS master secret) and only reading artifacts
resource "aws_iam_role_policy" "app_access" {
  name = "${var.project}-backend-app-access"
  role = aws_iam_role.backend.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadAppSecrets"
        Effect   = "Allow"
        Action   = "secretsmanager:GetSecretValue"
        Resource = "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:${var.project}/*"
      },
      {
        Sid      = "ReadAppArtifacts"
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "arn:aws:s3:::${var.artifacts_bucket}/*"
      },
    ]
  })
}

resource "aws_iam_instance_profile" "backend" {
  name = aws_iam_role.backend.name
  role = aws_iam_role.backend.name
}
