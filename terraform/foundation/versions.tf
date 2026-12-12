terraform {
  required_version = ">= 1.10.0" # 1.10+ supports S3 native state locking (no DynamoDB needed)

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}
