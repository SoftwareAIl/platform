output "aws_account_id" {
  value = data.aws_caller_identity.current.account_id
}

output "tfstate_bucket" {
  description = "Use this bucket in the backend config of every Terraform stack."
  value       = aws_s3_bucket.tfstate.bucket
}

output "github_ci_role_arn" {
  description = "Set as AWS_ROLE_ARN repository variable in GitHub."
  value       = aws_iam_role.github_ci_ecr_push.arn
}

output "ecr_repository_urls" {
  value = { for name, r in aws_ecr_repository.this : name => r.repository_url }
}
