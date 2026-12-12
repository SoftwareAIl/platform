provider "aws" {
  region = var.aws_region

  # Every resource gets these tags -> easy to find and to track cost.
  default_tags {
    tags = {
      Project     = "softwareail"
      Environment = "shared"
      ManagedBy   = "terraform"
      Stack       = "foundation"
      Repository  = "${var.github_org}/${var.github_repo}"
    }
  }
}

data "aws_caller_identity" "current" {}
