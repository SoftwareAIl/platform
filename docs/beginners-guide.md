# SoftwareAIl platform: beginner's guide to building a company software setup

Last updated: 11 December 2026 · Author: krishna1899prasad

> **Note (12 December 2026):** the code this guide describes was removed from `main`, and the AWS resources it created (state bucket, budget alerts, ECR, GitHub login role) were destroyed, so that we can write everything again ourselves. Use the guide for concepts and for the GitHub, AWS and tool setup. The old code is still readable at [commit ea6d494](https://github.com/SoftwareAIl/platform/tree/ea6d494).

## Introduction

This guide records, step by step, how we built the software setup of a simulated company called SoftwareAIl: GitHub for code, GitHub Actions for automated testing and security scanning, and AWS for the cloud. Steps 1 to 4 are complete: the AWS foundation was created with Terraform on 12 December 2026. Expected AWS cost so far: about $0.10 per month.

### The big picture

```mermaid
flowchart LR
    laptop["Developer laptop<br/>VS Code, git, gh<br/>terraform, aws login"]
    github["GitHub repo<br/>SoftwareAIl/platform<br/>PRs + branch protection"]
    ci["GitHub Actions CI<br/>lint, test, build<br/>smoke test, Trivy gate"]
    cs["Codespaces<br/>cloud Linux VM, 2 CPU<br/>Docker, kubectl, Helm"]
    subgraph aws["AWS account, us-east-2 only"]
        s3["S3: Terraform state<br/>encrypted, versioned"]
        ecr["ECR: product-service<br/>private image registry"]
        budgets["Budgets<br/>alerts at $10/25/50/75"]
        eks["EKS cluster (Step 5)<br/>created per session"]
    end
    laptop -- "git push" --> github
    github -- "on PR" --> ci
    laptop -- "open" --> cs
    laptop -- "terraform" --> aws
    ci -- "OIDC push (Step 4)" --> ecr
    style ci stroke-width:2px
    style eks stroke-dasharray: 5 5
```

Code moves left to right: written on the laptop or in Codespaces, pushed to GitHub, checked by CI. Terraform, run from the laptop, creates the AWS side; the dashed EKS box arrives in Step 5.

### Who this guide is for

A beginner who knows basic programming but has never set up company infrastructure. Every concept is explained before it is used, and every step lists the exact clicks or commands we ran.

### How to read it

1. Read the three **Basics** sections first. They explain the vocabulary: Git, cloud, IAM, containers, CI/CD, Terraform.
2. Then follow **Step 1** to **Step 4** in order. Each step has: what we built, why companies do it, the exact procedure, and how to verify it.
3. Use the **Troubleshooting log** when something breaks, and the **Glossary** when a word is unfamiliar.

### Project facts

| Item | Value |
| --- | --- |
| Company (GitHub organization) | SoftwareAIl |
| Main repository | SoftwareAIl/platform (public) |
| Team | Owner: krishna1899prasad. Member: aashu-27R (team engineering) |
| Cloud | AWS, region us-east-2 (Ohio), Free plan with $100 credit, valid until 12 June 2027 |
| First application | product-service, a Python FastAPI REST API |
| Budget rule | Total cloud spend must stay under the $100 credit; everything is destroyed at the end |
| Laptop limits | 8 GB RAM and little disk, so heavy tools (Docker, Kubernetes) run in the cloud (Codespaces, GitHub Actions); Terraform and the AWS CLI are small and run on the laptop |

### Project rules

- Every change goes through a pull request. Nobody pushes directly to the main branch.
- No secrets (passwords, keys, tokens) are ever committed to the repository.
- Infrastructure is created only with Terraform, never by clicking in the AWS console, so it can be destroyed with one command.
- Prefer temporary credentials over permanent keys everywhere.

## Basics 1: Git and GitHub

Git records every version of your code; GitHub stores that history online and adds teamwork features such as pull requests, permissions and automation.

### Git: version control

Git is a program that tracks changes to files in a folder. That folder is called a **repository** (repo). Every saved snapshot is a **commit**, identified by a unique hash such as `9e260ca`.

```bash
git clone https://github.com/SoftwareAIl/platform.git   # download a repo and its full history
git status                                              # see what changed
git add app/product-service/main.py                     # stage a file for the next commit
git commit -m "Add product endpoint"                     # save a snapshot
git log --oneline -3                                    # show the last 3 commits
```

| Term | Meaning | Example from this project |
| --- | --- | --- |
| Repository | A folder tracked by Git | `platform` |
| Commit | One saved snapshot with a message | `9e260ca Add product-service API, Dockerfile and CI pipeline (#4)` |
| Branch | A separate line of work | `feat/product-service-and-ci` |
| main | The official branch; what is deployed | `main` |
| Remote | The copy on GitHub | `origin` = github.com/SoftwareAIl/platform |
| Push / pull | Upload / download commits to and from the remote | `git push -u origin infra/aws-foundation` |

### Branches

A branch lets you change code without touching `main`. When the work is finished and checked, it is merged back.

```bash
git checkout main && git pull            # start from the latest main
git checkout -b feat/add-search          # create and switch to a new branch
# ...edit files, commit...
git push -u origin feat/add-search       # publish the branch to GitHub
```

Naming convention used here: `feat/...` for features, `fix/...` for bug fixes, `infra/...` for infrastructure, `docs/...` for documentation.

### Pull requests (PRs)

A pull request asks to merge one branch into another. It shows the exact lines changed (the diff), runs automated checks, and lets teammates comment and approve. We open them with the GitHub CLI:

```bash
gh pr create --base main --title "Add search endpoint" --body "What and why..."
gh pr checks 5 --watch                   # wait for CI results
gh pr merge 5 --squash --delete-branch   # merge as one commit, delete the branch
```

**Squash merge** combines all commits of a PR into one commit on `main`, so history reads as one line per feature.

### GitHub organization, teams and roles

An **organization** is a shared account owned by a company rather than a person. Repos belong to the organization, so code stays when people leave.

| Concept | Meaning | In this project |
| --- | --- | --- |
| Owner | Full control of the organization, settings and billing | krishna1899prasad |
| Member | Belongs to the organization, limited rights | aashu-27R |
| Base permission | Default access every member gets to every repo | Read |
| Team | Group of members; access is granted to the team | `engineering` |
| Repo role | Read, Triage, Write, Maintain, Admin | `engineering` has Write on `platform` |

**Least privilege** means giving each person only the access they need. A member who can only read cannot delete a repo by mistake, and a stolen member password does less damage.

### Two-factor authentication (2FA)

2FA requires a second proof besides the password: a 6-digit code from an authenticator app that changes every 30 seconds (called TOTP, time-based one-time password). An attacker with your password still cannot log in without your phone. **Recovery codes** are one-time backup codes for when the phone is lost; store them offline.

### Branch protection

Branch protection is a set of rules GitHub enforces on a branch. On `main` we require: changes only through PRs, required CI checks passing, branch up to date, resolved conversations, linear history, and no force-push or deletion. Example of what happens without it: `git push --force origin main` could erase other people's commits.

### The GitHub CLI (gh)

`gh` is GitHub on the command line. It can do almost anything the website does, which makes setups repeatable:

```bash
gh auth login --scopes "admin:org,repo,workflow"    # log in once in the browser
gh api orgs/SoftwareAIl --jq .plan.name             # call any GitHub REST API endpoint
```

A **scope** is a permission granted to the CLI's token: `admin:org` manages organization settings, `repo` manages repositories, `workflow` edits Actions workflow files, `codespace` manages Codespaces.

## Basics 2: cloud, AWS and IAM

The cloud is renting computers, storage and networks by the second instead of buying hardware; in AWS, every request is checked against who you are (identity) and what you are allowed to do (policy).

### Cloud and pay-as-you-go

AWS bills each resource for the time it exists. Example prices used in our planning (us-east-2, approximate):

| Resource | Price | Cost if left on for 30 days |
| --- | --- | --- |
| EKS control plane | $0.10 per hour | about $73 |
| t3.medium virtual machine (Spot) | about $0.013 per hour | about $9 |
| NAT Gateway | $0.045 per hour + data | about $32+ |
| S3 storage | $0.023 per GB-month | a few cents for small files |

The lesson: create expensive things only while you use them, and destroy them after.

### Account, region, availability zone

| Term | Meaning | Example |
| --- | --- | --- |
| Account | Isolated container for resources and one bill, identified by a 12-digit ID | our project account |
| Region | A geographic group of data centers | `us-east-2` (Ohio) |
| Availability zone (AZ) | One or more data centers inside a region | `us-east-2a`, `us-east-2b` |
| ARN | Amazon Resource Name, the unique address of a resource | `arn:aws:iam::<account-id>:role/github-ci-ecr-push` |

Companies use several accounts (for example dev, prod, security) so a mistake in one cannot break another.

### IAM: identities and permissions

IAM (Identity and Access Management) decides who can do what. Every API call, for example `s3:CreateBucket`, is allowed only if a policy allows it and nothing denies it. An explicit deny always wins.

| Identity type | What it is | Credentials | Our account |
| --- | --- | --- | --- |
| Root user | Owner of the account, unlimited power | Email + password | Has no password and no keys, so nobody can log in as root |
| IAM user | A permanent identity inside one account | Password and/or access keys (long-lived) | None (we deleted the unused one) |
| IAM role | An identity anyone trusted can temporarily assume | Temporary credentials, minutes to hours | `AccountFullAccessRole` (our login), `github-ci-ecr-push` (CI) |
| Federated login | Logging in through another system (Builder ID, Identity Center, GitHub OIDC) | Exchanged for temporary role credentials | Our console and CLI login |

### Policies

A policy is a JSON document listing allowed or denied actions on resources. Example, the permission we give CI to push images:

```json
{
  "Effect": "Allow",
  "Action": ["ecr:PutImage", "ecr:UploadLayerPart", "ecr:InitiateLayerUpload", "ecr:CompleteLayerUpload"],
  "Resource": "arn:aws:ecr:us-east-2:<account-id>:repository/product-service"
}
```

`AdministratorAccess` is an AWS-managed policy that allows everything (`"Action": "*"`); give it to as few identities as possible.

### Service control policies (SCPs) and guardrails

An SCP is a policy set by an AWS Organization above the account. It limits what anyone in the account can do, even administrators. Our account sits in an AWS-managed organization whose SCP allows S3, ECR, EC2 and EKS only in `us-east-2`. That is why the project uses Ohio.

### Long-lived keys vs temporary credentials

- **Access key** (`AKIA...` + secret): a permanent password for the API. If it leaks, for example committed to GitHub, an attacker can use it until someone deletes it. Bots scan GitHub for leaked keys within minutes.
- **Temporary credentials** (`ASIA...` + secret + session token): issued by AWS STS (Security Token Service) when a role is assumed. They expire automatically, usually after 1 to 12 hours.

We use only temporary credentials: `aws login` for people, OIDC for GitHub Actions.

### MFA on AWS

MFA is AWS's name for 2FA. Your login (AWS Builder ID or Identity Center) has MFA from an authenticator app. With MFA, a stolen password alone cannot open the account.

### CLI profiles

A profile is a named block in `~/.aws/config` on your laptop that tells the AWS CLI which identity and region to use. It exists only on your computer, not in AWS.

```ini
[profile softwareail]
login_session = arn:aws:sts::<account-id>:assumed-role/AccountFullAccessRole/<session-id>
region = us-east-2
output = json
```

```bash
aws login --profile softwareail                    # get temporary credentials via the browser
aws sts get-caller-identity --profile softwareail  # "who am I?" - prints account and ARN
$env:AWS_PROFILE = "softwareail"                    # PowerShell: use this profile for the whole terminal
```

In short: the **account** is the building, the **identity** is the badge, the **policy** lists the doors the badge opens, and the **profile** is the saved badge in your laptop's wallet.

## Basics 3: containers, CI/CD, Terraform and OIDC

A container packages an app with everything it needs to run; CI/CD tests and ships it automatically; Terraform creates the cloud it runs on from code; OIDC lets the pipeline log in to the cloud without stored keys.

### Containers and Docker

A **container** runs an application isolated from other processes, with its own files and libraries, but sharing the host's operating system kernel. It starts in seconds and behaves the same on a laptop, a CI runner or a Kubernetes cluster.

| Term | Meaning | Example |
| --- | --- | --- |
| Dockerfile | Recipe of instructions to build an image | `app/product-service/Dockerfile` |
| Image | The built, read-only package (layers of files) | `product-service:9e260ca` |
| Tag | A label on an image, often the git commit SHA | `9e260ca` |
| Container | A running instance of an image | `docker run -p 8000:8000 product-service` |
| Registry | A server that stores images | Amazon ECR, Docker Hub |
| Base image | The image you start FROM | `python:3.12-slim` |

```bash
docker build -t product-service .                   # build an image from the Dockerfile in this folder
docker run --rm -p 8000:8000 product-service        # run it; port 8000 on the host -> 8000 in the container
curl http://127.0.0.1:8000/health/live              # {"status":"ok"}
```

**Multi-stage build**: the first stage installs build tools and dependencies; the final stage copies only the results. The final image is smaller and has fewer packages that could contain vulnerabilities.

### CVEs and image scanning

A **CVE** (Common Vulnerabilities and Exposures) is a public ID for a known security bug, for example `CVE-2026-107494` in OpenSSL. Severity levels are LOW, MEDIUM, HIGH, CRITICAL. **Trivy** is an open-source scanner that lists every package inside an image and matches it against CVE databases. "Fixable" means a patched package version already exists.

### CI/CD

- **CI (Continuous Integration)**: every push or PR is automatically built and tested, so problems are found minutes after they are written.
- **CD (Continuous Delivery/Deployment)**: every change that passes CI is automatically packaged and released to an environment.
- **Shift-left security**: running security checks early in this pipeline (on the PR) rather than after release.

### GitHub Actions

GitHub's built-in CI/CD. A **workflow** is a YAML file in `.github/workflows/`. It is started by **events** (`pull_request`, `push`, `schedule`), contains **jobs** that run on **runners** (fresh Ubuntu virtual machines), and each job runs **steps**: shell commands or reusable **actions**.

```yaml
on:
  pull_request:
    branches: [main]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - run: pytest
```

**Pinning by SHA**: `@v7` is a tag that the action's owner can move to different code; a 40-character commit SHA can never change. If an action's repository is hacked and its tags are moved to malicious code, SHA-pinned workflows are not affected. This is a supply-chain attack defense.

**Required status check**: a branch protection rule naming CI jobs that must pass before a PR can merge. Ours: `Lint & test` and `Build & scan image`.

### Infrastructure as Code (IaC) and Terraform

IaC means describing infrastructure in text files that are versioned and reviewed like application code. **Terraform** reads `.tf` files written in HCL and calls cloud APIs to make reality match them.

```hcl
resource "aws_ecr_repository" "this" {
  name                 = "product-service"
  image_tag_mutability = "IMMUTABLE"
}
```

| Command | What it does | Changes AWS? |
| --- | --- | --- |
| `terraform init` | Downloads providers (plugins such as `hashicorp/aws`) and configures state storage | No |
| `terraform fmt` | Formats the code | No |
| `terraform validate` | Checks syntax and references | No |
| `terraform plan` | Compares code with reality and prints what would be created, changed or destroyed | No |
| `terraform apply` | Executes the plan | Yes |
| `terraform destroy` | Deletes everything this configuration created | Yes |

**Provider**: plugin that knows one platform's API (we use `hashicorp/aws` 6.75). **Resource**: one thing to create. **Data source**: something to read, not create. **Variable**: an input. **Output**: a value printed after apply.

**State**: Terraform's record of which real resources belong to which code block (a JSON file, `terraform.tfstate`). Without it Terraform cannot update or destroy what it made. Teams store state remotely, here in an S3 bucket, so everyone shares one copy. **Locking** stops two people running apply at the same time; Terraform 1.10+ can lock with a small file in S3 (`use_lockfile = true`).

### OIDC: logging in to AWS from GitHub without keys

OpenID Connect (OIDC) is a standard for one system to prove identity to another with signed tokens.

1. A GitHub Actions job requests a token from GitHub. The token is signed by GitHub and contains claims such as `repo:SoftwareAIl/platform:ref:refs/heads/main`.
2. The job sends the token to AWS STS with `AssumeRoleWithWebIdentity`.
3. AWS checks the signature against the registered OIDC provider (`token.actions.githubusercontent.com`) and checks the role's trust policy conditions.
4. If they match, AWS returns temporary credentials valid for up to one hour.

No secret is stored anywhere, so there is nothing to leak or rotate.

### App pipelines and infrastructure pipelines

Companies normally run these as separate pipelines. A bad app release can be rolled back in minutes; a bad infrastructure change can delete a database or a network.

| | App pipeline | Infrastructure pipeline |
| --- | --- | --- |
| Triggered by | Changes in `app/` | Changes in `terraform/` |
| On a pull request | Lint, test, build the image, scan it | `terraform fmt`, `validate`, security scan, and `terraform plan` shown on the PR for review |
| After merge | Push the image and deploy it, often automatically | A person approves, then `terraform apply` runs |
| How often | Often many times a day | Less often |
| AWS permissions | Small: push images | Large: create and delete resources |
| Rollback | Deploy the previous image | Revert the code, then plan and apply again |

Common company practices around the infrastructure pipeline:

- **Apply runs only in the pipeline**, not on laptops. This records who changed what, and everyone uses the same Terraform version.
- **Two AWS roles**: a read-only role for `plan` on PRs, and a powerful role for `apply` that works only from `main` after approval.
- **Separate stacks** (network, cluster, database), each with its own state, so a mistake in one has less effect on the others.
- **Drift check**: a scheduled `plan` that alerts when someone changed infrastructure by hand. The difference between the code and the real infrastructure is called **drift**.

**Our setup today:**

| Pipeline | Status |
| --- | --- |
| App | Exists: `product-service-ci.yml` tests, builds and scans. It does not push the image to ECR yet |
| Infrastructure | Not built. We run `plan` and `apply` from a laptop |

Starting from a laptop was necessary: the state bucket and the OIDC provider had to exist before a pipeline could use them. The recommended next stage is an infrastructure pipeline before EKS is built. Two points to handle then: this repo is public, so plan output in PRs and logs must not reveal the account ID or the budget email; and the existing role `github-ci-ecr-push` can only push images, so the pipeline needs its own two roles.

## Step 1: GitHub organization setup

Result: organization SoftwareAIl with least-privilege settings, an `engineering` team, both members on 2FA, and a protected `main` branch in the `platform` repo.

### 1.1 Turn on 2FA for your account (browser)

1. Install an authenticator app on your phone (Google Authenticator or Microsoft Authenticator).
2. github.com, profile picture, **Settings**, **Password and authentication**, **Enable two-factor authentication**.
3. Scan the QR code with the app, type the 6-digit code, **Continue**.
4. **Download** the recovery codes and store them somewhere safe. Click **I have saved my recovery codes**.

Verify: the page shows "Two-factor authentication: Enabled".

### 1.2 Create the organization (browser only)

GitHub does not allow creating organizations through its API for normal accounts, so this is manual.

1. Go to `github.com/organizations/plan`, choose **Free**, **Create a free organization**.
2. Organization name `SoftwareAIl`, contact email, "belongs to": **My personal account**. This option only says the owner is a person instead of a registered business; it does not limit the number of members.
3. Skip inviting members.

### 1.3 Install and log in to the GitHub CLI

```powershell
winget install --id GitHub.cli -e      # Windows; approve the admin (UAC) prompt. Mac: brew install gh
gh auth login --scopes "admin:org,repo,workflow"   # browser login; run in your own terminal
gh auth status                          # verify: logged in, scopes listed
```

The login was done by the account owner in their own terminal. Passwords and tokens are never pasted into chats or files.

### 1.4 Organization security settings (CLI)

```bash
# Members get Read by default and cannot create repositories
gh api -X PATCH orgs/SoftwareAIl \
  -f default_repository_permission=read \
  -F members_can_create_repositories=false \
  -F members_can_create_public_repositories=false \
  -F members_can_create_private_repositories=false

# The automatic GITHUB_TOKEN in workflows is read-only and cannot approve PRs
gh api -X PUT orgs/SoftwareAIl/actions/permissions/workflow \
  -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false
```

| Setting | Value | Why |
| --- | --- | --- |
| Base repository permission | Read | Least privilege |
| Members can create repos | No | Only owners create repos; no sprawl |
| Workflow token permissions | Read | A compromised workflow cannot change code |
| Actions can approve PRs | No | A bot cannot approve its own changes |
| Require 2FA for everyone | On (browser: Settings, Authentication security) | Enabled only after every member had 2FA, because enabling it removes members without 2FA |
| Members can delete or transfer repos | Off (browser: Settings, Member privileges) | Prevents accidental deletion |

### 1.5 Create the repository

```bash
gh api orgs/SoftwareAIl/repos -f name=platform -f visibility=public \
  -f description="Company platform: infrastructure, CI/CD, GitOps" \
  -F auto_init=true -f gitignore_template=Python -f license_template=mit \
  -F delete_branch_on_merge=true \
  -F allow_merge_commit=false -F allow_rebase_merge=false -F allow_squash_merge=true
```

Public was chosen because GitHub Actions minutes are unlimited for public repos and SonarCloud is free for them. The trade-off is that nothing secret may ever be committed.

### 1.6 Team and teammate

```bash
gh api orgs/SoftwareAIl/teams -f name=engineering -f privacy=closed \
  -f description="Developers and DevOps engineers"
gh api -X PUT orgs/SoftwareAIl/teams/engineering/repos/SoftwareAIl/platform -f permission=push   # push = Write
UID=$(gh api users/aashu-27R --jq .id)
gh api orgs/SoftwareAIl/invitations -F invitee_id=$UID -f role=direct_member -F "team_ids[]=<team id>"
```

The teammate turned on 2FA, then accepted the email invitation. Verification:

```bash
gh api orgs/SoftwareAIl/members --jq '.[].login'                 # both logins listed
gh api "orgs/SoftwareAIl/members?filter=2fa_disabled" --jq '.[].login'   # empty = everyone has 2FA
```

### 1.7 Branch protection on main

```bash
gh api -X PUT repos/SoftwareAIl/platform/branches/main/protection --input protection.json
```

```json
{
  "required_status_checks": { "strict": true, "contexts": ["Lint & test", "Build & scan image"] },
  "enforce_admins": false,
  "required_pull_request_reviews": { "dismiss_stale_reviews": true, "required_approving_review_count": 0 },
  "restrictions": null,
  "required_linear_history": true,
  "allow_force_pushes": false,
  "allow_deletions": false,
  "required_conversation_resolution": true
}
```

| Rule | Effect |
| --- | --- |
| PR required | Direct `git push origin main` is rejected |
| Required approvals: 0 | Owner can merge alone for now; raise to 1 so teammates review each other |
| Dismiss stale reviews | A new commit after approval needs a new approval |
| Required checks, strict | CI must pass and the branch must contain the latest `main` |
| Linear history | Only squash merges, no merge commits |
| enforce\_admins false | The owner can bypass in an emergency ("break glass") |

The required checks were added in Step 3, after the CI workflow existed, because GitHub only knows a check's name once it has run.

## Step 2: Codespaces development environment

Result: one click on GitHub opens a cloud Linux machine (2 CPU, 8 GB RAM) with Terraform, tflint, AWS CLI, kubectl, Helm, Docker, gh and Python 3.12 already installed. Three PRs: #1 structure, #2 build fix, #3 SSH.

### What Codespaces is

A Codespace is a virtual machine in GitHub's data center with your repo cloned into it, opened in VS Code in the browser or on the desktop. Your laptop only shows the screen. The free plan includes 120 core-hours per month, about 60 hours on a 2-core machine.

Why we use it: Docker and Kubernetes tools need several GB of RAM and disk; production servers run Linux while the laptop runs Windows; and every team member gets an identical environment from one file.

What runs where:

| Task | Where | Uses Codespaces hours |
| --- | --- | --- |
| Editing code, YAML, Terraform files | VS Code on the laptop, or github.dev (press `.` on the repo page) | No |
| `terraform`, `aws`, `gh` | Laptop, Windows or Mac ([setup](#set-up-your-laptop-for-terraform-windows-or-mac)) | No |
| Tests, image builds, security scans | GitHub Actions | No |
| `docker`, `kubectl`, `helm` against real clusters | Codespaces | Yes |

### Repository layout created in PR #1

```text
platform/
├── .devcontainer/        Codespaces machine definition
├── .github/
│   ├── workflows/        CI/CD pipelines
│   ├── CODEOWNERS        who reviews which folders
│   ├── dependabot.yml    automatic dependency updates
│   └── pull_request_template.md
├── app/                  microservices (product-service)
├── terraform/
│   ├── foundation/       long-lived, near-free AWS base
│   └── eks/              short-lived Kubernetes cluster
├── gitops/               Kubernetes manifests watched by Argo CD
└── docs/                 architecture, runbooks, postmortems
```

Other files: `.editorconfig` (consistent indentation), `.gitattributes` (forces LF line endings so shell scripts edited on Windows still run on Linux), and `.gitignore` additions that block `*.tfstate`, `*.tfvars`, `.terraform/`, `kubeconfig`, `*.pem`, `*.key` and `.env.*` from ever being committed.

### The dev container files explained

`.devcontainer/devcontainer.json` (final version):

```jsonc
{
  "name": "SoftwareAIl Platform",
  "build": { "dockerfile": "Dockerfile" },        // base image built from our Dockerfile
  "hostRequirements": { "cpus": 2 },               // smallest machine = slowest use of free hours
  "features": {                                     // reusable installers published by the devcontainers project
    "ghcr.io/devcontainers/features/terraform:1": { "version": "latest", "tflint": "latest" },
    "ghcr.io/devcontainers/features/aws-cli:1": {},
    "ghcr.io/devcontainers/features/kubectl-helm-minikube:1": { "helm": "latest", "minikube": "none" },
    "ghcr.io/devcontainers/features/docker-in-docker:2": {},  // a Docker engine inside the container
    "ghcr.io/devcontainers/features/github-cli:1": {},
    "ghcr.io/devcontainers/features/sshd:1": {}               // allows `gh codespace ssh` from a laptop
  },
  "customizations": { "vscode": { "extensions": ["hashicorp.terraform", "ms-python.python", "..."] } },
  "postCreateCommand": "bash .devcontainer/post-create.sh" // runs once after creation
}
```

`.devcontainer/Dockerfile`:

```dockerfile
FROM mcr.microsoft.com/devcontainers/python:1-3.12-bookworm
# The base image ships a Yarn apt repo whose GPG key expired; it breaks apt-get update.
RUN rm -f /etc/apt/sources.list.d/yarn.list /usr/share/keyrings/yarn*.gpg \
 && apt-get update \
 && rm -rf /var/lib/apt/lists/*
```

`.devcontainer/post-create.sh` prints each tool's version, or NOT FOUND if one is missing.

### Procedure: settings, open, verify, stop

1. github.com, **Settings**, **Codespaces**: **Default idle timeout** = 10 minutes; **Default retention period** = 7 days; choose the nearest region.
2. Optional: **Settings**, **Billing**, check the Codespaces spending limit is $0, so running out of free hours stops the service instead of charging.
3. Repo page, **Code**, **Codespaces**, **Create codespace on main**. First build takes 3 to 5 minutes.
4. Verify in its terminal: `bash .devcontainer/post-create.sh`. Our result:

| Tool | Version |
| --- | --- |
| Terraform | 1.17.3 |
| TFLint | 0.66.0 |
| AWS CLI | 2.43.7 |
| kubectl | 1.37.4 |
| Helm | 4.3.3 |
| Docker | 29.10.1 |
| GitHub CLI | 2.107.0 |
| Python | 3.12.11 |

5. Stop it when done: github.com/codespaces, the three-dot menu, **Stop codespace**, or from a laptop:

```bash
gh codespace list
gh codespace stop -c <codespace-name>
```

The timeout setting applies only to Codespaces created after you change it.

### Problem: recovery mode on first build

The first Codespace opened in "recovery mode". We read the creation log from the laptop (this needs the `codespace` scope: `gh auth refresh -h github.com -s codespace`):

```text
W: GPG error: https://dl.yarnpkg.com/debian stable InRelease: ... NO_PUBKEY 62D54FD4003F6525
ERROR: Feature "Docker (Docker-in-Docker)" failed to install!
... did not complete successfully: exit code: 100
```

Root cause: the Microsoft Python base image contains a Yarn package source whose signing key had expired. `apt-get update` fails on any bad source, and the Docker-in-Docker installer runs `apt-get update`, so the whole build failed. Fix: the Dockerfile above deletes the Yarn source before any feature installs. Then in the recovery Codespace: `git pull`, and Command Palette (Ctrl+Shift+P), **Codespaces: Full Rebuild Container**.

A second, smaller fix: `post-create.sh` originally used `set -euo pipefail` with `command | head -n1`. When `head` exits after one line, the first command receives a SIGPIPE signal and returns code 141; `pipefail` turns that into a script failure. The script now handles each tool separately.

## Step 3: product-service, Dockerfile and CI pipeline

Result (PR #4): a tested Python API, a hardened container image, and a pipeline that lints, tests, builds, smoke-tests and security-scans every PR. Its security gate blocked the first run because of 9 HIGH vulnerabilities, which we fixed before merging.

### 3.1 The application

Folder `app/product-service/`:

```text
src/product_service/__init__.py   version string "0.1.0"
src/product_service/main.py       the FastAPI app
tests/test_main.py                11 tests
requirements.txt                  runtime libraries (pinned versions)
requirements-dev.txt              test and lint tools
pyproject.toml                    pytest and ruff configuration
Dockerfile, .dockerignore         container build
```

**FastAPI** is a Python web framework that turns typed functions into HTTP endpoints and generates interactive docs at `/docs`. **Pydantic** models validate input: `price: float = Field(gt=0)` rejects zero or negative prices with HTTP 422.

| Endpoint | Purpose | Example response |
| --- | --- | --- |
| `GET /health/live` | Liveness: is the process alive? Kubernetes restarts the container if this fails | `{"status":"ok"}` |
| `GET /health/ready` | Readiness: can it serve traffic? Kubernetes stops sending requests if this fails | `{"status":"ready"}` |
| `GET /version` | Version, git commit (`GIT_SHA`) and environment (`APP_ENV`) | `{"version":"0.1.0","commit":"9e260ca...","environment":"local"}` |
| `GET /metrics` | Prometheus metrics, such as `http_requests_total` | text format |
| `GET /products`, `POST /products` | List, create (201) | `{"id":1,"name":"Laptop","price":999.0,"stock":5}` |
| `GET /products/{id}`, `DELETE /products/{id}` | Get, delete (204); 404 if missing |  |

Storage is an in-memory dictionary for now; a later step replaces it with PostgreSQL.

### 3.2 Tests, linting and coverage

```bash
cd app/product-service
python -m venv .venv && .venv\Scripts\activate     # Windows; Mac/Linux: python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
ruff check .              # lint: bugs, unused imports, insecure code (rule set S = bandit security rules)
ruff format --check .     # formatting
pytest                    # runs tests; fails if coverage < 80%
```

Result: 11 passed, coverage 100%. **Coverage** is the share of code lines executed by tests. Example test:

```python
def test_get_missing_product_returns_404(client):
    assert client.get("/products/999").status_code == 404
```

Versions were not guessed: we installed the latest libraries in a temporary virtual environment, read the exact versions with `pip freeze`, and pinned them (for example `fastapi==0.168.0`). A deprecation warning from the test client led to replacing `httpx` with `httpx2`.

### 3.3 The Dockerfile, line by line

```dockerfile
FROM python:3.12-slim AS builder               # stage 1: has pip, installs dependencies
ENV PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1
WORKDIR /build
COPY requirements.txt .                        # copied first so this layer is cached when only code changes
RUN pip install --prefix=/install -r requirements.txt

FROM python:3.12-slim                          # stage 2: the final, small runtime image
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PYTHONPATH=/app/src
RUN apt-get update && apt-get upgrade -y --no-install-recommends && rm -rf /var/lib/apt/lists/*   # OS security patches
RUN groupadd --system --gid 10001 app && useradd --system --uid 10001 --gid app --no-create-home app
WORKDIR /app
COPY --from=builder /install /usr/local        # only the installed libraries, not the build tools
COPY src/ ./src/
ARG GIT_SHA=unknown
ENV GIT_SHA=${GIT_SHA}                         # shown by /version
USER 10001                                     # never run as root
EXPOSE 8000
HEALTHCHECK CMD python -c "...urlopen('http://127.0.0.1:8000/health/live')..."
CMD ["uvicorn", "product_service.main:app", "--host", "0.0.0.0", "--port", "8000"]
```

**Non-root user**: if an attacker breaks into the app, they get an unprivileged user inside the container, not root. **.dockerignore** keeps tests, virtual environments and caches out of the image.

### 3.4 The CI workflow

File `.github/workflows/product-service-ci.yml` runs on every PR to `main`, every push to `main`, and manually (`workflow_dispatch`). Key settings:

- `concurrency` with `cancel-in-progress: true`: a new push cancels the older run of the same branch, saving minutes.
- `permissions: contents: read` at the top: least privilege for the workflow token. Only the scan job adds `security-events: write` to upload results.
- Every action is pinned to a commit SHA.

Job 1, **Lint & test** (about 15 seconds):

1. Check out the code (`actions/checkout`).
2. Install Python 3.12 with pip caching (`actions/setup-python`).
3. `pip install -r requirements-dev.txt`.
4. `ruff check --output-format=github .` (problems appear as annotations on the PR's lines).
5. `ruff format --check .`.
6. `pytest` with the 80% coverage floor.

Job 2, **Build & scan image** (about 1 minute, runs only if job 1 passed: `needs: test`):

1. Check out; set up Docker Buildx.
2. Build the image tagged with the commit SHA, with `load: true` (keep it on the runner) and `push: false` (pushing to ECR comes after Step 4). Layer cache is stored in GitHub Actions cache (`type=gha`).
3. **Smoke test**: start the container and poll `/health/live` for up to 20 seconds. Proves the image actually starts.
4. **Trivy scan to SARIF**: full report in SARIF format, uploaded to the repo's **Security** tab, Code scanning (`github/codeql-action/upload-sarif`).
5. **Trivy gate**: scan again with `severity: HIGH,CRITICAL`, `ignore-unfixed: true`, `exit-code: 1`. Any fixable HIGH or CRITICAL vulnerability fails the job and blocks the merge.

### 3.5 The security gate in action

First run result: `Total: 9 (HIGH: 9, CRITICAL: 0)`, all in Debian packages of the official base image:

| Package | CVE | Installed | Fixed in |
| --- | --- | --- | --- |
| libc-bin | CVE-2026-136270 | 2.41-12+deb13u5 | 2.41-12+deb13u6 |
| openssl, libssl3t64, openssl-provider-legacy | CVE-2026-107494, CVE-2026-124709 | 3.5.9-1\~deb13u1 | 3.5.10-1\~deb13u1 |
| libzstd1 | CVE-2026-124851 | 1.5.7+dfsg-1 | 1.5.7+dfsg-1+deb13u1 |

Fix: the `apt-get upgrade` line in the runtime stage. Second run: all checks green. Lesson: official base images are rebuilt only periodically, so security patches published in between are missing until you apply them.

### 3.6 Required checks and Dependabot

After the first green run, branch protection was updated so `Lint & test` and `Build & scan image` are required (see 1.7). Then PR #4 was squash-merged.

`.github/dependabot.yml` asks GitHub to check weekly for newer versions of: pip packages in `app/product-service`, the Docker base image in its Dockerfile, and the GitHub Actions used in workflows. Dependabot opens a PR for each update; CI tests it like any other PR, and a human decides to merge.

## Step 4a: AWS account access and security audit

Result: the CLI uses a temporary, MFA-protected role session; root cannot log in; no IAM users or permanent keys exist; a strong password policy is set; and we discovered the account only allows `us-east-2`.

### The new AWS "Project" account model

New AWS accounts (2026) open on a **Console home** page titled with a project name ("New Project"), with **Manage billing**, **Manage team** and **Manage projects** buttons. Behind this:

- The account is a member of an AWS-managed organization, which applies an SCP (guardrail).
- People sign in with an AWS Builder ID or IAM Identity Center login, not as root.
- Teammates are added through **Manage team**, which opens IAM Identity Center, **Users**, **Invite new team member**.
- The account starts on the **Free plan**: credits, with an end date.

### 4a.1 Log in to the CLI with temporary credentials

AWS CLI 2.32 and later include `aws login`, which signs in through the browser and stores a short-lived session instead of access keys. Run by the account owner in their own terminal:

```powershell
aws login --profile softwareail --region us-east-1
```

In the browser, sign in the same way as the console (with MFA) and allow. A first attempt offered "Root user" or "IAM user": root is never used for daily work, and an IAM user requires an account ID plus an existing user. The successful login went through the project sign-in.

Verify the identity:

```bash
aws sts get-caller-identity --profile softwareail
```

```json
{
  "Account": "<account-id>",
  "Arn": "arn:aws:sts::<account-id>:assumed-role/AccountFullAccessRole/<session-id>"
}
```

`assumed-role` proves this is a temporary role session, not root and not a stored key. When it expires, rerun `aws login --profile softwareail`.

Check the plan and credits:

```bash
aws freetier get-account-plan-state --profile softwareail
# accountPlanType FREE, ACTIVE, remaining credits 100.0 USD, expiration 2027-06-12
```

### 4a.2 The security audit (read-only commands)

```bash
aws configure list-profiles
aws iam get-account-summary --query 'SummaryMap.{RootMFA:AccountMFAEnabled,RootKeys:AccountAccessKeysPresent,Users:Users}'
aws iam list-users
aws iam list-mfa-devices --user-name <user>
aws iam list-access-keys --user-name <user>
aws iam list-attached-user-policies --user-name <user>
aws iam generate-credential-report && aws iam get-credential-report   # root password/MFA/keys status
aws iam list-roles --output table
```

Findings and actions:

| Finding | Risk | Action taken |
| --- | --- | --- |
| Laptop profiles `default` and `devops` held permanent access keys in plain text (`~/.aws/credentials`); both returned `InvalidClientTokenId` | Old secrets lying around | Deleted the credentials file and both profiles; only `softwareail` remains |
| IAM user `krishna-user` with AdministratorAccess, no MFA, never used | An unused admin without MFA | Detached the policy and deleted the user |
| No account password policy | Weak passwords allowed | Set: 14+ characters, upper, lower, number, symbol, 90-day expiry, 12 previous passwords blocked |
| Root: `password_enabled false`, no keys | None | Nothing to do: root cannot sign in at all ("centralized root access"), so root MFA is not applicable |
| Project login MFA | None | Already enabled (profile.aws.amazon.com, Security) |
| 12 roles: 3 under `/managed/` for the project, 8 AWS service roles, 1 SSM role in us-east-2 | None | Left alone; created and used by AWS itself |

Commands used for the fixes:

```bash
aws iam update-account-password-policy --minimum-password-length 14 --require-symbols \
  --require-numbers --require-uppercase-characters --require-lowercase-characters \
  --allow-users-to-change-password --password-reuse-prevention 12 --max-password-age 90
aws iam detach-user-policy --user-name krishna-user --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
aws iam delete-user --user-name krishna-user
```

Some IAM reads (`GetLoginProfile`, `ListAccountAliases`) returned `AccessDenied ... explicit deny in a service control policy`: the project guardrail blocks them even for full-access roles.

### 4a.3 Discovering the region lock with the policy simulator

Before writing Terraform we tested every permission it needs, without creating anything, using the IAM policy simulator. It evaluates identity policies and the organization's SCPs:

```bash
aws iam simulate-principal-policy \
  --policy-source-arn arn:aws:iam::<account-id>:role/managed/AccountFullAccessRole \
  --action-names s3:CreateBucket ecr:CreateRepository ec2:CreateVpc eks:CreateCluster iam:CreateRole \
  --context-entries "ContextKeyName=aws:RequestedRegion,ContextKeyValues=us-east-2,ContextKeyType=string"
```

| Region | S3, ECR, EC2, EKS | IAM, Budgets (global services) |
| --- | --- | --- |
| us-east-1 | explicitDeny | allowed |
| **us-east-2** | **allowed** | allowed |
| us-west-2 | explicitDeny | allowed |
| ap-south-1 | explicitDeny | allowed |
| eu-west-1 | explicitDeny | allowed |

Conclusion: the profile region was changed to `us-east-2` (`aws configure set region us-east-2 --profile softwareail`) and all Terraform uses it. EKS is allowed there, so the Free plan does not need upgrading for Kubernetes.

### 4a.4 Adding a teammate to AWS (when needed)

1. Console home, **Manage team** (or search IAM Identity Center), **Users**, **Invite new team member**, enter the email, **Send invitation**.
2. The teammate accepts the email, signs in with their own Builder ID, and registers MFA on their own phone.
3. IAM Identity Center, **Groups**, the group whose name starts with the account ID, **Add users to group**.
4. The teammate sets up their own laptop, Windows or Mac: see [Set up your laptop for Terraform](#set-up-your-laptop-for-terraform-windows-or-mac).

Never share one login between people: AWS CloudTrail logs then cannot tell who did what, and access cannot be removed for one person.

## Step 4b: Terraform foundation

Status: applied on 12 December 2026. 13 resources created, state moved to S3, and a follow-up plan reports "No changes". Cost about $0.10 per month.

### What the foundation provides

| Component | Resources | Why | Monthly cost |
| --- | --- | --- | --- |
| Terraform state bucket | S3 bucket + versioning, encryption, public access block, ownership controls, lifecycle, TLS-only policy (7 resources) | Shared, safe storage of Terraform state for every stack | about $0.01 |
| Budget alerts | 1 budget with 5 notifications | Email at $10, $25, $50, $75 actual spend, and when the month is forecast to pass $100 | free |
| GitHub OIDC | 1 OIDC provider, 1 IAM role, 1 inline policy | GitHub Actions can push images with no stored keys | free |
| Container registry | 1 ECR repository + 1 lifecycle policy | Private storage for product-service images | about $0.05 |

The foundation is long-lived and near-free. Expensive parts (EKS, load balancers) will live in a separate stack, `terraform/eks`, that is created and destroyed per work session.

### Set up your laptop for Terraform (Windows or Mac)

We run Terraform from our own laptops. It is a single small program, so 8 GB of RAM is enough. The Terraform code is the same on Windows and Mac; only the install commands differ. (The Mac commands come from the official install pages; nobody on the team has run them on a Mac yet.)

**1. Install the tools**

Windows (PowerShell; open a new terminal afterwards so PATH updates):

```powershell
winget install --id Git.Git -e
winget install --id GitHub.cli -e
winget install --id Amazon.AWSCLI -e
winget install --id Hashicorp.Terraform -e
```

Mac (Terminal). [Homebrew](https://brew.sh) is the Mac equivalent of winget; install it first using the command on its home page:

```bash
brew install git gh awscli
brew tap hashicorp/tap
brew install hashicorp/tap/terraform
```

These work on both Apple silicon (M1 and later) and Intel Macs.

**2. Check the versions**

```bash
terraform version     # 1.10 or newer is required; we use v1.17.3
aws --version         # 2.32 or newer is required for `aws login`
gh --version
```

Everyone should use the same Terraform version, so that one person does not upgrade the shared state to a format another person's older version cannot read.

**3. Get the code and log in to AWS**

A teammate must first be invited to the AWS project with their own login (section 4a.4).

```bash
gh auth login
gh repo clone SoftwareAIl/platform
cd platform/terraform/foundation
aws configure set region us-east-2 --profile softwareail
aws login --profile softwareail
```

**4. Connect to the shared state**

| Step | Mac | Windows PowerShell |
| --- | --- | --- |
| Choose the AWS profile | `export AWS_PROFILE=softwareail` | `$env:AWS_PROFILE = "softwareail"` |
| Create the local values file | `cp terraform.tfvars.example terraform.tfvars` | `Copy-Item terraform.tfvars.example terraform.tfvars` |

Open `terraform.tfvars` and set `budget_alert_email` to **the same address the owner uses** (ask them privately). With a different address, Terraform would plan to change who receives the budget alerts.

```bash
terraform init -backend-config="bucket=softwareail-tfstate-<account-id>"
terraform plan        # expected on an unchanged setup: "No changes"
```

"No changes" proves the laptop is set up correctly. Do not run `terraform apply` if the plan shows something you did not expect.

**Working together on one state**

- State lives in S3, not on a laptop, so both people see the same infrastructure.
- If two people apply at once, the state lock makes the second one fail with "Error acquiring the state lock". Wait for the other person to finish, then retry.
- Run `git pull` on `main` before every plan. With old code, Terraform may plan to undo a teammate's newer change.
- `.terraform.lock.hcl` was created on Windows, so `terraform init` on a Mac may add a checksum line to it. That is normal. To record all our platforms at once, run this and commit the result in a PR:

```bash
terraform providers lock -platform=windows_amd64 -platform=darwin_arm64 -platform=darwin_amd64 -platform=linux_amd64
```

**Docker on a Mac:** Terraform does not need Docker. When you do need it, use Codespaces, as on Windows. If you build images on an Apple silicon Mac instead, add `--platform linux/amd64`: those Macs build ARM images by default, and ARM images do not run on the Intel/AMD servers we plan to use.

**No local install at all:** Codespaces already has every tool. Open one, use `aws login --remote --profile softwareail` (it has no local browser), then continue from step 4.

### The files in terraform/foundation

| File | Contents |
| --- | --- |
| `versions.tf` | Terraform >= 1.10 (needed for S3 native locking) and provider `hashicorp/aws ~> 6.75` |
| `providers.tf` | AWS provider in `var.aws_region`; `default_tags` (Project, Environment, ManagedBy, Stack, Repository) on every resource; `aws_caller_identity` data source for the account ID |
| `variables.tf` | `aws_region` = us-east-2, `github_org`, `github_repo`, `budget_alert_email` (sensitive, no default), `monthly_budget_usd` = 100, `budget_alert_thresholds_usd` = \[10, 25, 50, 75\], `ecr_repositories` = \["product-service"\] |
| `state.tf` | The state bucket and its protections |
| `budgets.tf` | The monthly cost budget |
| `github_oidc.tf` | OIDC provider, CI role trust policy, ECR push policy |
| `ecr.tf` | Registries and their cleanup rules |
| `outputs.tf` | Account ID, bucket name, CI role ARN, ECR URLs |
| `terraform.tfvars.example` | Committed template: `budget_alert_email = "you@example.com"` |
| `terraform.tfvars` | Real values, git-ignored, never committed (the repo is public) |

Check that the real values file is ignored:

```bash
git check-ignore -v terraform.tfvars     # .gitignore:229:*.tfvars  terraform.tfvars
```

### state.tf: the state bucket

```hcl
resource "aws_s3_bucket" "tfstate" {
  bucket = "softwareail-tfstate-${data.aws_caller_identity.current.account_id}"  # bucket names are global; the account ID makes it unique
  lifecycle { prevent_destroy = true }   # terraform refuses to delete it by accident
}
```

| Protection | Setting | Why |
| --- | --- | --- |
| Versioning | Enabled | Recover an older state file if one is corrupted |
| Encryption | SSE-S3, AES256 | Encrypted at rest for free (a KMS key would cost $1 per month) |
| Public access block | All four options true | The bucket can never be made public |
| Ownership controls | BucketOwnerEnforced | Disables ACLs, the old error-prone permission system |
| Lifecycle | Delete non-current versions after 30 days | Keeps storage cost near zero |
| Bucket policy | Deny any request where `aws:SecureTransport` is false | Only HTTPS connections |

### budgets.tf: the credit trap

```hcl
cost_types {
  include_credit = false
  include_refund = false
}
```

By default an AWS budget subtracts credits. With $100 of credits, "cost" would stay at $0 while the credit drains, and no alert would ever fire. Excluding credits makes the alerts follow real usage. A `dynamic "notification"` block creates one ACTUAL alert per threshold; a fifth notification fires when spend is FORECASTED to pass 100% of the budget.

### github\_oidc.tf: keyless CI

The trust policy decides who may assume the role:

```hcl
condition {
  test     = "StringEquals"
  variable = "token.actions.githubusercontent.com:aud"
  values   = ["sts.amazonaws.com"]
}
condition {
  test     = "StringEquals"
  variable = "token.actions.githubusercontent.com:sub"
  values   = ["repo:SoftwareAIl/platform:ref:refs/heads/main"]
}
```

Only workflows running on the `main` branch of `SoftwareAIl/platform` match. A PR from a fork, another branch, or any other repository gets `AccessDenied`. The permission policy allows `ecr:GetAuthorizationToken` (needed for `docker login`, which does not support resource limits) and push/pull actions only on our ECR repositories. Sessions last at most 1 hour.

### ecr.tf: the registry

| Setting | Value | Why |
| --- | --- | --- |
| Tag mutability | IMMUTABLE | Tag `9e260ca` can never be overwritten with different code |
| Scan on push | true | Free basic vulnerability scan by AWS |
| Encryption | AES256 | Encrypted at rest |
| force\_delete | true | `terraform destroy` works even when images exist (learning project) |
| Lifecycle rule 1 | Expire untagged images after 1 day | Removes leftovers |
| Lifecycle rule 2 | Keep only the 10 newest images | Storage stays under 1 GB |

### Commands run so far (all read-only)

```bash
cd terraform/foundation
export AWS_PROFILE=softwareail          # PowerShell: $env:AWS_PROFILE = "softwareail"
terraform fmt -recursive
terraform init                          # Installed hashicorp/aws v6.75.0 (signed by HashiCorp)
terraform validate                      # Success! The configuration is valid.
terraform plan -out=foundation.tfplan   # Plan: 13 to add, 0 to change, 0 to destroy.
```

Before planning we confirmed nothing existed yet: `aws iam list-open-id-connect-providers`, `aws budgets describe-budgets`, `aws s3api list-buckets`, `aws ecr describe-repositories` all returned empty.

### Apply and bootstrap (done 12 December 2026)

1. Check the AWS session is valid: `aws sts get-caller-identity --profile softwareail`.
2. Apply exactly the reviewed plan (about 1 minute; the S3 lifecycle rule took longest, 56 seconds):

```bash
terraform apply foundation.tfplan
# Apply complete! Resources: 13 added, 0 changed, 0 destroyed.
# Outputs: aws_account_id, ecr_repository_urls, github_ci_role_arn, tfstate_bucket
```

3. Move state into S3 ("bootstrapping"). The bucket that stores state could not hold state before it existed, so the first apply used a local `terraform.tfstate`. We then added `backend.tf`:

```hcl
terraform {
  backend "s3" {
    key          = "foundation/terraform.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}
```

The bucket name contains the account ID, so it is not in the committed file. It is passed when initializing (a "partial backend configuration"):

```bash
terraform init -migrate-state -force-copy -backend-config="bucket=softwareail-tfstate-<account-id>"
# Successfully configured the backend "s3"!
aws s3 ls s3://softwareail-tfstate-<account-id>/foundation/    # terraform.tfstate, about 32 KB
terraform plan                                                  # No changes. Your infrastructure matches the configuration.
```

4. Delete the local `terraform.tfstate`, its backup and the used plan file.
5. Verify in AWS directly (not only Terraform's word):

| Check | Command | Result |
| --- | --- | --- |
| OIDC provider | `aws iam list-open-id-connect-providers` | `token.actions.githubusercontent.com` exists |
| CI role trust | `aws iam get-role --role-name github-ci-ecr-push` | `sub` = `repo:SoftwareAIl/platform:ref:refs/heads/main`, `aud` = `sts.amazonaws.com` |
| ECR | `aws ecr describe-repositories` | `product-service`, IMMUTABLE, scan on push true |
| Budget | `aws budgets describe-notifications-for-budget` | ACTUAL 10, 25, 50, 75 and FORECASTED 100% |
| State bucket | `aws s3api get-public-access-block` | all four blocks true |

6. Commit the code (including `.terraform.lock.hcl`, which pins the exact provider build) on branch `infra/aws-foundation`, open a PR, let CI pass, squash-merge.
7. Confirm the budget email subscription in the inbox if AWS asks.

At project end: set `prevent_destroy = false` on the bucket, empty it, then `terraform destroy`.

## Troubleshooting log

Fourteen problems came up in Steps 1 to 4; each row gives the symptom, the root cause and the fix, newest first.

| Step | Symptom | Root cause | Fix |
| --- | --- | --- | --- |
| 4b | `terraform init -backend-config="bucket="` failed with "Invalid Value" | The script read the bucket name with `terraform output` after adding `backend.tf`; Terraform refuses outputs until the new backend is initialized, so the name was empty | Pass the known bucket name directly; nothing had changed, local state was intact |
| 4b | `terraform: command not found` in Git Bash right after install | winget adds Terraform to PATH only for newly opened terminals | Open a new terminal, or call the full path of `terraform.exe` |
| 4a | Policy simulator: `explicitDeny` for `s3:CreateBucket`, `ecr:CreateRepository`, `eks:CreateCluster` | Project SCP allows these only in `us-east-2` | Use `us-east-2` everywhere; test with `--context-entries` for `aws:RequestedRegion` |
| 4a | Root sign-in says the account does not exist | Project accounts have no root password (credential report: `password_enabled false`) | Nothing to fix; secure the Builder ID / Identity Center login with MFA instead |
| 4a | `AccessDenied ... explicit deny in a service control policy` on `GetLoginProfile`, `DeleteLoginProfile` | Project guardrail blocks some IAM actions | Skip them; `delete-user` still succeeded because the user had no console password |
| 4a | `aws sts get-caller-identity` on `default` and `devops` profiles: `InvalidClientTokenId` | Access keys were already deleted in AWS but still in `~/.aws/credentials` | Deleted the file and the profiles |
| 4a | `aws login` sign-in page asks "root or IAM user", IAM asks for an account ID | Login page for classic identities; no IAM user existed | Sign in through the project login; never use root for the CLI |
| 3 | CI job "Build & scan image" failed at Trivy gate: `Total: 9 (HIGH: 9)` | Base image `python:3.12-slim` lacked recent Debian security patches | `apt-get upgrade` in the Dockerfile runtime stage |
| 3 | Test warning: "Using httpx with starlette.testclient is deprecated; install httpx2" | Library change in the test client | Replaced `httpx` with `httpx2==2.18.1` in `requirements-dev.txt` |
| 2 | `gh codespace ssh` / `gh codespace logs`: "failed to start SSH server" | The dev container had no SSH server (the recovery container did) | Added the `sshd` dev container feature (PR #3) |
| 2 | Codespace opened in recovery mode; log: `NO_PUBKEY 62D54FD4003F6525`, Docker-in-Docker exit code 100 | Expired Yarn apt repo in the Microsoft Python base image breaks `apt-get update` | `.devcontainer/Dockerfile` removes the Yarn source (PR #2), then Full Rebuild Container |
| 2 | `gh codespace list`: "HTTP 403 ... needs the codespace scope" | CLI token lacked the `codespace` scope | `gh auth refresh -h github.com -s codespace` (run by the owner) |
| 1 | `winget install GitHub.cli` stuck at "Starting package install..." | Windows waiting for the administrator (UAC) prompt, hidden behind other windows | Approve the prompt in the taskbar |
| 1 | Branch protection API: "Problems parsing JSON (HTTP 400)" | PowerShell piping altered the JSON text | Pass values with `-F key=value` flags, or a JSON file with `--input` from Bash |

General approach that worked every time: read the full error message, find the first real error in the log (not the last), check the identity and region in use, and test permissions with a read-only command before changing anything.

## Glossary

| Term | Meaning |
| --- | --- |
| 2FA / MFA | Second login factor, usually a 6-digit code from an authenticator app |
| Action (GitHub) | Reusable step in a workflow, for example `actions/checkout` |
| AdministratorAccess | AWS-managed policy allowing every action |
| ARN | Amazon Resource Name, the unique ID of an AWS resource |
| Availability zone | Isolated data center(s) inside a region |
| AWS Builder ID | Personal AWS login identity used by the new project accounts |
| Base image | Image a Dockerfile starts FROM |
| Branch | Independent line of commits in Git |
| Branch protection | Rules GitHub enforces on a branch (PRs, checks, no force-push) |
| Budget (AWS) | Spending limit that sends alerts; does not stop resources |
| CI / CD | Continuous Integration (auto test) / Continuous Delivery (auto release) |
| CODEOWNERS | File naming who reviews changes to which paths |
| Codespace | Cloud development VM created from a dev container definition |
| Commit / SHA | Saved snapshot in Git / its unique hash, such as `9e260ca` |
| Container | Running, isolated instance of an image |
| Coverage | Percentage of code lines executed by tests |
| Credential report | IAM CSV listing passwords, MFA and keys of root and every user |
| CVE | Public ID for a known security vulnerability |
| Dependabot | GitHub bot that opens PRs to update dependencies |
| Dev container | `devcontainer.json` + features describing a development environment |
| Dockerfile | Instructions to build a container image |
| ECR | Elastic Container Registry, AWS's private image registry |
| EKS | Elastic Kubernetes Service, managed Kubernetes on AWS |
| Explicit deny | A Deny statement; always overrides any Allow |
| FastAPI | Python framework for HTTP APIs |
| Free plan (AWS) | New-account plan with credits and an expiry date |
| gh | GitHub CLI |
| HCL | HashiCorp Configuration Language, used in `.tf` files |
| IaC | Infrastructure as Code |
| IAM | Identity and Access Management |
| IAM Identity Center | AWS service for workforce logins across accounts (formerly AWS SSO) |
| IAM role / user | Temporary assumable identity / permanent identity |
| Image | Built, read-only container package |
| Immutable tag | ECR setting: a tag can never point to a different image |
| Least privilege | Grant only the permissions needed |
| Lint | Automated check for bugs and style problems (ruff) |
| Liveness / readiness probe | Kubernetes health checks: restart if dead / route traffic only if ready |
| Monorepo | One repository holding several projects (app, infrastructure, config) |
| Multi-stage build | Dockerfile with a build stage and a smaller final stage |
| NAT Gateway | AWS service giving private subnets internet access; costly, avoided here |
| OIDC | OpenID Connect; token-based identity used for keyless CI login |
| Organization (GitHub) | Shared company account owning repos and teams |
| Organization (AWS) | Group of AWS accounts managed together, with SCPs |
| Pinning | Fixing an exact version or commit SHA of a dependency |
| Policy | JSON document of allowed or denied actions |
| Policy simulator | IAM tool that evaluates permissions without making changes |
| Profile (CLI) | Named identity + region settings in `~/.aws/config` |
| Provider (Terraform) | Plugin for one platform's API, such as `hashicorp/aws` |
| Pull request | Request to merge a branch, with diff, checks and review |
| Region | Geographic AWS location, such as `us-east-2` |
| Registry | Server that stores container images |
| Required status check | CI job that must pass before merging |
| Root user | Owner identity of an AWS account |
| Runner | VM that executes a GitHub Actions job |
| SARIF | Standard JSON format for scan results, shown in GitHub's Security tab |
| SCP | Service Control Policy: organization-level permission limit |
| Scope (token) | Permission granted to a CLI or API token |
| Shift-left | Doing tests and security checks early in development |
| Smoke test | Quick check that a build starts and answers at all |
| Spot instance | Spare AWS capacity at up to about 70% discount; can be reclaimed |
| Squash merge | Merge that combines a PR's commits into one |
| SSE-S3 | S3 server-side encryption with AWS-managed keys, free |
| State (Terraform) | Record mapping code to real resources |
| STS | Security Token Service; issues temporary credentials |
| Supply-chain attack | Compromising a dependency or tool to reach its users |
| Team (GitHub) | Group of organization members granted repo access together |
| Trivy | Open-source vulnerability scanner for images, files and IaC |
| Trust policy | Part of an IAM role saying who may assume it |
| UAC | Windows User Account Control admin prompt |
| Workflow | GitHub Actions YAML file of jobs triggered by events |

## What's next

The foundation is live; the next action is pushing images to ECR from CI, then four more steps take the app to a monitored Kubernetes deployment, then everything is destroyed. Target total spend: $25 to $35 of the $100 credit.

### Remaining steps

1. **Step 4 finish**: extend CI: on each merge to `main`, assume `github-ci-ecr-push` through OIDC and push the image to ECR, tagged with the commit SHA.
2. **Step 5, EKS**: a `terraform/eks` stack with a VPC using public subnets (no NAT Gateway), an EKS cluster, Spot worker nodes (2 x t3.medium), and the AWS Load Balancer Controller. About $0.20 per hour while running. Workflows to create and destroy it, plus a scheduled nightly auto-destroy.
3. **Step 6, GitOps**: Argo CD inside the cluster watches `gitops/`; CI updates the image tag there; Argo CD deploys it. Helm chart for product-service using the health endpoints as probes.
4. **Step 7, operations**: Prometheus and Grafana (scraping `/metrics`), Loki for logs, Alertmanager to Slack, a simulated incident and a written postmortem in `docs/postmortems/`.
5. **Step 8, teardown**: `terraform destroy` on every stack, empty and delete the state bucket, check Cost Explorer the next day.

### Cost rules

- Never leave EKS running; the nightly destroy is a safety net, not the plan.
- No NAT Gateways (about $32 per month each).
- One shared load balancer for all services.
- Spot instances for worker nodes.
- Watch the budget emails: $10, $25, $50, $75.
- Check spend anytime: `aws freetier get-account-plan-state --profile softwareail` (remaining credits).

### Daily workflow cheat sheet

```bash
# Start of a session
aws login --profile softwareail                 # temporary AWS credentials (expire within 12 hours)
cd platform && git checkout main && git pull

# Make a change
git checkout -b feat/<short-name>
# ...edit, test locally: ruff check . && pytest ...
git add -A && git commit -m "Describe the change"
git push -u origin feat/<short-name>
gh pr create --base main --fill
gh pr checks --watch                            # wait for CI
gh pr merge --squash --delete-branch

# Infrastructure change
cd terraform/<stack>
terraform plan -out=plan.tfplan                 # always read the plan
terraform apply plan.tfplan

# End of a session
terraform destroy                               # in terraform/eks only
gh codespace stop -c <name>                     # if a Codespace is running
```

### Open decisions

- Raise required PR approvals from 0 to 1 now that the teammate has joined?
- Build the infrastructure pipeline (`plan` on PRs, `apply` after approval) before Step 5? See [App pipelines and infrastructure pipelines](#app-pipelines-and-infrastructure-pipelines).
- Give the teammate full access in AWS, or a narrower developer permission set later?
