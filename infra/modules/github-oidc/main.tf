# The GitHub identity provider already exists in the account, so we only read it.
# New account? Replace this data source with an aws_iam_openid_connect_provider resource.
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

resource "aws_iam_role" "deploy" {
  name                 = "${var.project}-gha-deploy"
  description          = "GitHub Actions deploys ${var.project} Blue/Green"
  max_session_duration = 3600

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = data.aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        StringLike   = { "token.actions.githubusercontent.com:sub" = local.subjects }
      }
    }]
  })

  tags = { Name = "${var.project}-gha-deploy" }
}

locals {
  # main branch jobs + jobs that ran through the "production" approval
  subjects = ["${var.github_repo}:ref:refs/heads/main", "${var.github_repo}:environment:production"]

  lt_arns  = [for id in var.launch_template_ids : "arn:aws:ec2:${var.region}:${var.account_id}:launch-template/${id}"]
  asg_arns = [for n in var.asg_names : "arn:aws:autoscaling:${var.region}:${var.account_id}:autoScalingGroup:*:autoScalingGroupName/${n}"]

  # listener ARN -> listener-rule ARN prefix
  rule_arns = "${replace(var.listener_arn, ":listener/", ":listener-rule/")}/*"
}

# Only what the deploy/rollback workflows call, on our resources only
resource "aws_iam_role_policy" "deploy" {
  name = "${var.project}-gha-deploy-policy"
  role = aws_iam_role.deploy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadOnly"
        Effect = "Allow"
        Action = [
          "autoscaling:DescribeAutoScalingGroups",
          "elasticloadbalancing:DescribeLoadBalancers",
          "elasticloadbalancing:DescribeListeners",
          "elasticloadbalancing:DescribeRules",
          "elasticloadbalancing:DescribeTargetGroups",
          "elasticloadbalancing:DescribeTargetHealth",
          "cloudfront:ListDistributions", # to find the distribution id by domain name
        ]
        Resource = "*"
      },
      {
        Sid      = "BackendArtifacts"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:GetObject"]
        Resource = "arn:aws:s3:::${var.artifacts_bucket}/backend/*"
      },
      {
        Sid       = "BackendArtifactsList"
        Effect    = "Allow"
        Action    = "s3:ListBucket"
        Resource  = "arn:aws:s3:::${var.artifacts_bucket}"
        Condition = { StringLike = { "s3:prefix" = "backend/*" } }
      },
      {
        Sid    = "FrontendFolders"
        Effect = "Allow"
        Action = ["s3:PutObject", "s3:GetObject", "s3:DeleteObject"]
        Resource = [
          "arn:aws:s3:::${var.frontend_bucket}/blue/*",
          "arn:aws:s3:::${var.frontend_bucket}/green/*",
        ]
      },
      {
        Sid      = "FrontendList"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = "arn:aws:s3:::${var.frontend_bucket}"
      },
      {
        Sid      = "LaunchTemplates"
        Effect   = "Allow"
        Action   = ["ec2:CreateLaunchTemplateVersion", "ec2:ModifyLaunchTemplate"]
        Resource = local.lt_arns
      },
      {
        Sid      = "LaunchFromOurTemplates"
        Effect   = "Allow"
        Action   = ["ec2:RunInstances", "ec2:CreateTags"]
        Resource = "*"
        Condition = {
          ArnLike = { "ec2:LaunchTemplate" = local.lt_arns }
          Bool    = { "ec2:IsLaunchTemplateResource" = "true" }
        }
      },
      {
        Sid       = "PassBackendRole"
        Effect    = "Allow"
        Action    = "iam:PassRole"
        Resource  = var.ec2_role_arn
        Condition = { StringEquals = { "iam:PassedToService" = "ec2.amazonaws.com" } }
      },
      {
        Sid      = "BlueGreenAsgs"
        Effect   = "Allow"
        Action   = ["autoscaling:UpdateAutoScalingGroup", "autoscaling:StartInstanceRefresh"]
        Resource = local.asg_arns
      },
      {
        Sid      = "AlbSwitch"
        Effect   = "Allow"
        Action   = ["elasticloadbalancing:ModifyListener", "elasticloadbalancing:ModifyRule"]
        Resource = [var.listener_arn, local.rule_arns]
      },
      {
        Sid    = "CloudFrontSwitch"
        Effect = "Allow"
        Action = [
          "cloudfront:GetDistribution",
          "cloudfront:GetDistributionConfig",
          "cloudfront:UpdateDistribution",
          "cloudfront:CreateInvalidation",
        ]
        Resource = var.distribution_arn
      },
    ]
  })
}
