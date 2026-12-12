# Remote state in the S3 bucket created by this stack (bootstrapped from local state).
# The bucket name contains the AWS account ID, so it is passed at init time instead of
# being committed to this public repo:
#
#   terraform init -backend-config="bucket=softwareail-tfstate-<ACCOUNT_ID>"
#
terraform {
  backend "s3" {
    key          = "foundation/terraform.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true # S3 native locking (Terraform >= 1.10), no DynamoDB table needed
  }
}
