# SoftwareAIl Platform

Monorepo for the SoftwareAIl learning project: a simulation of how a real software
company builds, ships and runs software on AWS — on a student budget (< $100).

## Repository layout

```
platform/
├── .devcontainer/        # Codespaces dev machine (Docker, kubectl, Helm; also Terraform, AWS CLI)
├── .github/
│   ├── CODEOWNERS        # Who reviews which folders
│   ├── dependabot.yml    # Automatic update PRs for GitHub Actions
│   └── pull_request_template.md
└── docs/                 # Setup guide and ShopSense project plan
```

Code folders (`terraform/`, `app/`, `gitops/`, `.github/workflows/`) are added as we write them.

## How we work

1. Branch from `main`: `feat/short-name`, `fix/...`, `infra/...`, `docs/...`
2. Open a pull request — direct pushes to `main` are blocked.
3. CI must pass; PRs are squash-merged and the branch is auto-deleted.

## Getting started

**Terraform, AWS CLI and GitHub CLI run on your laptop** (Windows or Mac). Follow
[Set up your laptop](docs/beginners-guide.md#set-up-your-laptop-for-terraform-windows-or-mac).

**Docker, kubectl and Helm run in Codespaces**, which needs no local installs:

1. On GitHub: **Code → Codespaces → Create codespace on main**.
2. Wait for the container to build; tool versions print in the terminal.
3. **Stop the Codespace when done** (free plan = ~60 hours/month on 2 cores).

## Cost rules

- Never leave the EKS cluster running — it is destroyed every night automatically.
- No NAT Gateways.
- AWS Budgets alerts at $10 / $25 / $50 / $75.
- Never commit secrets. AWS access from CI uses OIDC (no access keys).
