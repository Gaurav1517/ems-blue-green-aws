variable "project" {
  type = string
}

variable "region" {
  type = string
}

variable "account_id" {
  type = string
}

variable "github_repo" {
  type = string
}

variable "artifacts_bucket" {
  type = string
}

variable "frontend_bucket" {
  type = string
}

variable "launch_template_ids" {
  type = list(string)
}

variable "asg_names" {
  type = list(string)
}

variable "listener_arn" {
  type = string
}

variable "distribution_arn" {
  type = string
}

variable "ec2_role_arn" {
  type = string
}
