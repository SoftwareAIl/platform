# terraform/

| Folder | Lifetime | Cost | Contents |
|---|---|---|---|
| `foundation/` | Permanent (until project ends) | ~ $1/month | S3 state bucket, GitHub OIDC role, ECR, AWS Budgets, VPC |
| `eks/` | Per work session | ~ $0.20/hour | EKS cluster on Spot nodes, ALB controller |

Always run `terraform plan` and review it before `apply`.
