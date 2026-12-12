# terraform/foundation

Long-lived, near-free AWS base (~$0.10/month). Region: **us-east-2** (the only region
the account's guardrails allow).

| Resource | Purpose |
|---|---|
| S3 `softwareail-tfstate-<ACCOUNT_ID>` | Terraform state for all stacks (encrypted, versioned, TLS-only, private) |
| Budget `softwareail-monthly` | Email alerts at $10 / $25 / $50 / $75 actual spend + forecast > $100 (credits excluded) |
| OIDC provider + role `github-ci-ecr-push` | GitHub Actions on `main` of SoftwareAIl/platform can push to ECR, no keys |
| ECR `product-service` | Private image registry (immutable tags, scan on push, keep 10 images) |

## Usage

Run from your own laptop. First time on Windows or Mac:
[Set up your laptop](../../docs/beginners-guide.md#set-up-your-laptop-for-terraform-windows-or-mac).

```bash
aws login --profile softwareail
export AWS_PROFILE=softwareail                 # PowerShell: $env:AWS_PROFILE = "softwareail"
cp terraform.tfvars.example terraform.tfvars   # then set budget_alert_email: same address for everyone (git-ignored)

terraform init -backend-config="bucket=softwareail-tfstate-<ACCOUNT_ID>"
terraform plan -out=plan.tfplan
terraform apply plan.tfplan
```

The bucket name is passed at `init` so the account ID is not committed to this public repo.

## Bootstrap history

The state bucket cannot store state before it exists, so the first apply (2026-12-12)
used local state; it was then migrated with `terraform init -migrate-state` and the
local state file deleted.

## Teardown (project end only)

1. Set `prevent_destroy = false` on `aws_s3_bucket.tfstate` in `state.tf`.
2. `terraform destroy`
3. Delete remaining state object versions and the bucket if Terraform reports it non-empty.
