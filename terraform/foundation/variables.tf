variable "aws_region" {
  description = "Only us-east-2 is allowed by the account's guardrails (SCP)."
  type        = string
  default     = "us-east-2"
}

variable "github_org" {
  description = "GitHub organization that is allowed to assume the CI role."
  type        = string
  default     = "SoftwareAIl"
}

variable "github_repo" {
  description = "GitHub repository that is allowed to assume the CI role."
  type        = string
  default     = "platform"
}

variable "budget_alert_email" {
  description = "Where budget alerts are sent. Set in terraform.tfvars (git-ignored), never commit it."
  type        = string
  sensitive   = true
}

variable "monthly_budget_usd" {
  description = "Monthly budget limit in USD."
  type        = number
  default     = 100
}

variable "budget_alert_thresholds_usd" {
  description = "Send an email when actual spend crosses each of these amounts."
  type        = list(number)
  default     = [10, 25, 50, 75]
}

variable "ecr_repositories" {
  description = "Container image repositories to create."
  type        = list(string)
  default     = ["product-service"]
}
