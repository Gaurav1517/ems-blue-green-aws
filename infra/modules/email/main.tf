locals {
  from_address = "no-reply@${var.domain_name}"
}

resource "aws_sesv2_email_identity" "domain" {
  email_identity = var.domain_name

  dkim_signing_attributes {
    next_signing_key_length = "RSA_2048_BIT"
  }

  tags = { Name = var.domain_name }
}

# Easy DKIM always gives 3 tokens
resource "aws_route53_record" "dkim" {
  count = 3

  zone_id = var.zone_id
  name    = "${aws_sesv2_email_identity.domain.dkim_signing_attributes[0].tokens[count.index]}._domainkey.${var.domain_name}"
  type    = "CNAME"
  ttl     = 600
  records = ["${aws_sesv2_email_identity.domain.dkim_signing_attributes[0].tokens[count.index]}.dkim.amazonses.com"]
}

resource "aws_sesv2_email_identity_mail_from_attributes" "domain" {
  email_identity         = aws_sesv2_email_identity.domain.email_identity
  mail_from_domain       = "mail.${var.domain_name}"
  behavior_on_mx_failure = "USE_DEFAULT_VALUE"
}

resource "aws_route53_record" "mail_from_mx" {
  zone_id = var.zone_id
  name    = "mail.${var.domain_name}"
  type    = "MX"
  ttl     = 600
  records = ["10 feedback-smtp.${var.region}.amazonses.com"]
}

resource "aws_route53_record" "mail_from_spf" {
  zone_id = var.zone_id
  name    = "mail.${var.domain_name}"
  type    = "TXT"
  ttl     = 600
  records = ["v=spf1 include:amazonses.com ~all"]
}

resource "aws_route53_record" "dmarc" {
  zone_id = var.zone_id
  name    = "_dmarc.${var.domain_name}"
  type    = "TXT"
  ttl     = 600
  records = ["v=DMARC1; p=none;"]
}

# In the sandbox SES only delivers to verified addresses.
# AWS mails each address a link; the owner must click it once.
resource "aws_sesv2_email_identity" "recipient" {
  for_each       = toset(var.test_recipients)
  email_identity = each.value
}

# SMTP credentials = an IAM user that may only send as no-reply@
resource "aws_iam_user" "smtp" {
  name = "${var.project}-ses-smtp"
  tags = { Name = "${var.project}-ses-smtp" }
}

resource "aws_iam_user_policy" "smtp" {
  name = "AmazonSesSendingAccess"
  user = aws_iam_user.smtp.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "SendOnlyAsNoReply"
      Effect   = "Allow"
      Action   = "ses:SendRawEmail"
      Resource = "arn:aws:ses:${var.region}:${var.account_id}:identity/*"
      Condition = {
        StringEquals = { "ses:FromAddress" = local.from_address }
      }
    }]
  })
}

resource "aws_iam_access_key" "smtp" {
  user = aws_iam_user.smtp.name
}

resource "aws_secretsmanager_secret" "smtp" {
  name                    = "${var.project}/smtp"
  recovery_window_in_days = 0
  tags                    = { Name = "${var.project}/smtp" }
}

resource "aws_secretsmanager_secret_version" "smtp" {
  secret_id = aws_secretsmanager_secret.smtp.id
  secret_string = jsonencode({
    SMTP_HOST     = "email-smtp.${var.region}.amazonaws.com"
    SMTP_PORT     = "587"
    SMTP_USER     = aws_iam_access_key.smtp.id
    SMTP_PASSWORD = aws_iam_access_key.smtp.ses_smtp_password_v4
    EMAIL_FROM    = local.from_address
  })
}
