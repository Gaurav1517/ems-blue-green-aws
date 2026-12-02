terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # State lives in S3 so your laptop and the pipeline share it.
  # The bucket name has the account id in it, so it's passed at init time:
  #   terraform init -backend-config="bucket=ems-lab-tfstate-<account-id>"
  # (you create the bucket once by hand, see README "Pre-apply setup")
  backend "s3" {
    key          = "ems-lab/terraform.tfstate"
    region       = "ap-south-1"
    use_lockfile = true # a .tflock file in the bucket stops two applies at once
  }
}

# No profile here. On your laptop: export AWS_PROFILE=ec2-3tier
# In GitHub Actions the OIDC role provides the credentials.
provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project = var.project
    }
  }
}

# CloudFront certificates and the WAF must live in us-east-1
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = {
      Project = var.project
    }
  }
}
