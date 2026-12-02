variable "project" {
  type    = string
  default = "ems-lab"
}

variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "domain_name" {
  description = "Existing Route 53 hosted zone"
  type        = string
  default     = "gauravchauhan.site"
}

variable "app_subdomain" {
  type    = string
  default = "ems"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

# The interface endpoints cost money per hour. Set to false to "park" the stack.
variable "enable_interface_endpoints" {
  type    = bool
  default = true
}

variable "enable_waf" {
  description = "WAF costs about $10/month, so it's off unless you need it"
  type        = bool
  default     = false
}

# Keep false until the ems_app DB user exists (README step 3), otherwise the ALB
# health check fails and the ASG keeps replacing the first instance.
variable "db_ready" {
  type    = bool
  default = false
}

variable "allowed_countries" {
  type    = list(string)
  default = ["IN"]
}

variable "ses_test_recipients" {
  description = "Emails to verify while SES is in the sandbox. Comes from the GitHub variable SES_TEST_RECIPIENTS, not from Git."
  type        = list(string)
  default     = []
}

variable "github_repo" {
  description = "Start of GitHub's OIDC 'sub' claim, e.g. repo:owner@123/repo@456 (see CloudTrail)"
  type        = string
}

variable "db_skip_final_snapshot" {
  description = "true = no snapshot on destroy (data is lost)"
  type        = bool
  default     = true
}
