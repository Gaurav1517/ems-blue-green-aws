data "aws_caller_identity" "current" {}

data "aws_route53_zone" "main" {
  name = var.domain_name
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  app_domain = "${var.app_subdomain}.${var.domain_name}"
}

module "network" {
  source = "./modules/network"

  project                    = var.project
  region                     = var.region
  vpc_cidr                   = var.vpc_cidr
  enable_interface_endpoints = var.enable_interface_endpoints
}

module "storage" {
  source = "./modules/storage"

  project    = var.project
  account_id = local.account_id
}

module "database" {
  source = "./modules/database"

  project             = var.project
  region              = var.region
  subnet_ids          = module.network.db_subnet_ids
  db_sg_id            = module.network.db_sg_id
  skip_final_snapshot = var.db_skip_final_snapshot
}

module "email" {
  source = "./modules/email"

  project         = var.project
  region          = var.region
  account_id      = local.account_id
  domain_name     = var.domain_name
  zone_id         = data.aws_route53_zone.main.zone_id
  test_recipients = var.ses_test_recipients
}

module "backend" {
  source = "./modules/backend"

  project          = var.project
  region           = var.region
  account_id       = local.account_id
  vpc_id           = module.network.vpc_id
  app_subnet_ids   = module.network.app_subnet_ids
  alb_sg_id        = module.network.alb_sg_id
  backend_sg_id    = module.network.backend_sg_id
  artifacts_bucket = module.storage.artifacts_bucket
  app_domain       = local.app_domain
  zone_id          = data.aws_route53_zone.main.zone_id
  db_ready         = var.db_ready
}

module "edge" {
  source = "./modules/edge"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  project                = var.project
  vpc_id                 = module.network.vpc_id
  alb_arn                = module.backend.alb_arn
  alb_dns_name           = module.backend.alb_dns_name
  alb_sg_id              = module.network.alb_sg_id
  frontend_bucket        = module.storage.frontend_bucket
  frontend_bucket_arn    = module.storage.frontend_bucket_arn
  frontend_bucket_domain = module.storage.frontend_bucket_domain
  app_domain             = local.app_domain
  zone_id                = data.aws_route53_zone.main.zone_id
  allowed_countries      = var.allowed_countries
  enable_waf             = var.enable_waf
}

module "github_oidc" {
  source = "./modules/github-oidc"

  project             = var.project
  region              = var.region
  account_id          = local.account_id
  github_repo         = var.github_repo
  artifacts_bucket    = module.storage.artifacts_bucket
  frontend_bucket     = module.storage.frontend_bucket
  launch_template_ids = module.backend.launch_template_ids
  asg_names           = module.backend.asg_names
  listener_arn        = module.backend.listener_arn
  distribution_arn    = module.edge.distribution_arn
  ec2_role_arn        = module.backend.ec2_role_arn
}
