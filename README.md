# SoftwareAIl Platform

Monorepo for the SoftwareAIl learning project: a simulation of how a real software
company builds, ships and runs software on AWS — on a student budget (< $100).

## Repository layout

```
platform/
├── .devcontainer/        # Codespaces dev machine (Terraform, AWS CLI, kubectl, Helm, Docker)
├── .github/
│   ├── workflows/        # CI/CD pipelines (GitHub Actions)
│   ├── CODEOWNERS        # Who reviews which folders
│   └── pull_request_template.md
├── app/                  # Application microservices (Python)
├── terraform/
│   ├── foundation/       # Long-lived, near-free AWS base: state bucket, OIDC, ECR, budgets, VPC
│   └── eks/              # Short-lived Kubernetes cluster: created per session, destroyed nightly
├── gitops/               # Kubernetes manifests / Helm values watched by Argo CD
└── docs/                 # Architecture notes, runbooks, postmortems
```

## How we work

1. Create a Jira ticket (e.g. `SAI-12`).
2. Branch from `main`: `feat/SAI-12-short-name`, `fix/...`, `infra/...`, `docs/...`
3. Open a pull request — direct pushes to `main` are blocked.
4. CI must pass; PRs are squash-merged and the branch is auto-deleted.

## Getting started (no local installs needed)

1. On GitHub: **Code → Codespaces → Create codespace on main**.
2. Wait for the container to build; tool versions print in the terminal.
3. **Stop the Codespace when done** (free plan = ~60 hours/month on 2 cores).

## Cost rules

- Never leave the EKS cluster running — it is destroyed every night automatically.
- No NAT Gateways.
- AWS Budgets alerts at $10 / $25 / $50 / $75.
- Never commit secrets. AWS access from CI uses OIDC (no access keys).
