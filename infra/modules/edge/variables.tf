variable "project" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "alb_arn" {
  type = string
}

variable "alb_dns_name" {
  type = string
}

variable "alb_sg_id" {
  type = string
}

variable "frontend_bucket" {
  type = string
}

variable "frontend_bucket_arn" {
  type = string
}

variable "frontend_bucket_domain" {
  type = string
}

variable "app_domain" {
  type = string
}

variable "zone_id" {
  type = string
}

variable "allowed_countries" {
  type = list(string)
}

variable "enable_waf" {
  type = bool
}
