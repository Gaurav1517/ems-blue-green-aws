variable "project" {
  type = string
}

variable "region" {
  type = string
}

variable "account_id" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "app_subnet_ids" {
  type = list(string)
}

variable "alb_sg_id" {
  type = string
}

variable "backend_sg_id" {
  type = string
}

variable "artifacts_bucket" {
  type = string
}

variable "app_domain" {
  type = string
}

variable "zone_id" {
  type = string
}

variable "db_ready" {
  type = bool
}
