# ShopSense backlog: epics and stories

An **epic** is a big goal. A **story** is a small piece of it that one person can finish in one pull
request. We write all the code ourselves; the background for every story is in
[shopsense-project.md](shopsense-project.md).

Each epic has two branches of work that run side by side:

| Branch | Person | Work |
| --- | --- | --- |
| **K** | krishna1899prasad | Major work: infrastructure, services, pipelines, data, ML, AI |
| **A** | aashu-27R | Simple, self-contained stories in every epic, so each area gets learned |

| Epic | Name | K stories | A stories |
| --- | --- | --- | --- |
| E1 | AWS foundation and team rules | 6 | 4 |
| E2 | The store | 7 | 3 |
| E3 | Pipelines | 5 | 3 |
| E4 | Kubernetes | 7 | 2 |
| E5 | Data platform | 6 | 3 |
| E6 | Machine learning | 6 | 3 |
| E7 | AI assistant (Azure OpenAI, RAG, MCP, agents) | 8 | 3 |
| E8 | Demo day and teardown | 4 | 2 |
| | **Total** | **49** | **23** |

## How we work

1. One story = one Git branch = one pull request. Name the branch after the story, for example
   `E1-K2-budget-alerts`, and put the ID in the PR title.
2. "Branch K" and "branch A" are only names for the two lists of work. Nobody keeps a personal
   long-lived Git branch; every story goes into `main`.
3. The other person reads every PR and asks at least one question before it is merged.
4. Work in order, and check "Needs" first: those stories must be finished before this one starts.
5. Tick the story here (`[x]`) in the same PR that finishes it.

Size is effort, estimated: **S** = up to a day, **M** = 2 to 3 days, **L** = about a week.

## Epic E1: AWS foundation and team rules

**Goal:** A safe AWS base, built with our own Terraform, and clear rules for working together.

**Demo:** `terraform plan` says "No changes" and the budget alerts exist.

### E1, branch K: krishna1899prasad

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E1-K1 | Connect Terraform to AWS and print the account ID | S | – | The plan shows the ID and creates nothing |
| [ ] | E1-K2 | Create a budget with email alerts | S | E1-K1 | The budget is visible in AWS and ignores credits |
| [ ] | E1-K3 | Create the S3 state bucket | M | E1-K2 | The bucket is private, encrypted and versioned |
| [ ] | E1-K4 | Move the Terraform state into the bucket | S | E1-K3 | The state is in S3 with locking on |
| [ ] | E1-K5 | Create the ECR image registry | S | E1-K4 | It has scanning and cleanup rules |
| [ ] | E1-K6 | Create the GitHub login role for AWS (no stored keys) | M | E1-K5 | The role trusts only `main` of this repo |

### E1, branch A: aashu-27R

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E1-A1 | Install the tools on the Mac and open a Codespace | S | – | Tool versions print in both; mistakes in the guide are fixed |
| [ ] | E1-A2 | Write `CONTRIBUTING.md`: branch names, PR size, review checklist | S | – | A new member could follow it alone |
| [ ] | E1-A3 | Add issue templates for bug and story | S | – | Both appear under "New issue" on GitHub |
| [ ] | E1-A4 | Write 5 store policies: returns, shipping, warranty, payments, privacy | M | – | Each has headings and exact rules (days, amounts) |

## Epic E2: The store

**Goal:** Customers can browse products and place orders.

**Demo:** Create a product and order it through the gateway, all in Docker Compose.

### E2, branch K: krishna1899prasad

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E2-K1 | Design the catalog database and its first migration | S | – | Tables are created by running the migration |
| [ ] | E2-K2 | Build the product API: create, read, list, search | M | E2-K1 | Tests pass |
| [ ] | E2-K3 | Write the Dockerfile and Docker Compose file with Postgres | M | E2-K2 | One command starts everything |
| [ ] | E2-K4 | Build the order API: cart and order | M | E2-K3 | A repeated request does not create a second order |
| [ ] | E2-K5 | Add order status and refunds | S | E2-K4 | Invalid status changes are refused |
| [ ] | E2-K6 | Put the Envoy gateway in front of both services | M | E2-K5 | All requests go through one address |
| [ ] | E2-K7 | Add login tokens and rate limits to the gateway | M | E2-K6 | Requests without a valid token are refused |

### E2, branch A: aashu-27R

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E2-A1 | Add a health endpoint with tests to `catalog-service` | S | E2-K2 | Tests pass |
| [ ] | E2-A2 | Create 50 sample products in a CSV file and a script to load them | S | E2-K3 | The catalog shows all 50 |
| [ ] | E2-A3 | Build a traffic generator: fake customers who browse and order | M | E2-K4 | It creates 100 orders without errors |

## Epic E3: Pipelines

**Goal:** Every change is checked and released by GitHub Actions.

**Demo:** A merged PR pushes an image; a Terraform PR shows its plan and applies after approval.

### E3, branch K: krishna1899prasad

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E3-K1 | Run lint and tests on every PR | S | E2-K2 | A failing test blocks the merge |
| [ ] | E3-K2 | Build and scan the image on every PR | M | E3-K1, E2-K3 | A serious known vulnerability blocks the merge |
| [ ] | E3-K3 | Push the image to ECR after merge | M | E3-K2, E1-K6 | The image is tagged with the commit ID |
| [ ] | E3-K4 | Show the Terraform plan on every infra PR | M | E1-K6 | The plan is readable and shows no private data |
| [ ] | E3-K5 | Apply Terraform after a person approves | M | E3-K4 | Nobody applies from a laptop any more |

### E3, branch A: aashu-27R

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E3-A1 | Add pre-commit hooks for formatting and secrets | S | – | A fake secret is blocked before commit |
| [ ] | E3-A2 | Turn on CodeQL scanning and add our services to Dependabot | S | E3-K1 | Both report on the repo |
| [ ] | E3-A3 | Write `SECURITY.md`: how to report a problem, fix deadlines | S | – | Merged |

## Epic E4: Kubernetes

**Goal:** The store runs on a real cluster that exists only while we use it.

**Demo:** Argo CD deploys the store to EKS and a dashboard shows it. Destroy the cluster afterwards.

### E4, branch K: krishna1899prasad

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E4-K1 | Create the network (VPC) with Terraform | M | E3-K5 | Public subnets in two zones, no NAT Gateway |
| [ ] | E4-K2 | Create the EKS cluster on Spot nodes | L | E4-K1 | The pipeline can create and destroy it |
| [ ] | E4-K3 | Destroy the cluster automatically every night | S | E4-K2 | A forgotten cluster is gone the next morning |
| [ ] | E4-K4 | Write Helm charts for both services | M | E4-K2 | Both run in the cluster |
| [ ] | E4-K5 | Install Argo CD and deploy from `gitops/` | M | E4-K4 | A change in Git reaches the cluster by itself |
| [ ] | E4-K6 | Add the load balancer | M | E4-K5 | The store answers on a public address |
| [ ] | E4-K7 | Install Prometheus, Grafana and log collection | M | E4-K5 | Request rate, errors and response time are visible |

### E4, branch A: aashu-27R

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E4-A1 | Write a runbook: start and stop the cluster | S | E4-K3 | The other person can follow it without asking |
| [ ] | E4-A2 | Build a Grafana dashboard for `catalog-service` | M | E4-K7 | It is saved as a file in Git |

## Epic E5: Data platform

**Goal:** Orders become clean tables that the business can use.

**Demo:** Orders from the traffic generator appear on a sales dashboard.

### E5, branch K: krishna1899prasad

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E5-K1 | Publish order events to Redpanda (outbox pattern) | M | E2-K5 | No event is lost when Redpanda is down |
| [ ] | E5-K2 | Create the S3 data lake with Terraform | S | E3-K5 | Old raw files are deleted by a rule |
| [ ] | E5-K3 | Write raw events from Redpanda to the lake | M | E5-K1, E5-K2 | Files arrive, split by date |
| [ ] | E5-K4 | Build the cleaned tables with dbt | M | E5-K3 | No duplicate orders |
| [ ] | E5-K5 | Build the business tables with dbt | M | E5-K4 | Daily sales by category is correct |
| [ ] | E5-K6 | Schedule everything with Dagster | M | E5-K5 | The flow runs and retries by itself |

### E5, branch A: aashu-27R

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E5-A1 | Document every event: fields, meaning, one example | S | E5-K1 | It matches what the service sends |
| [ ] | E5-A2 | Add dbt data tests: not empty, unique, allowed values | S | E5-K4 | Bad test data makes them fail |
| [ ] | E5-A3 | Build a sales dashboard in Streamlit | M | E5-K5 | It shows sales per day and per category |

## Epic E6: Machine learning

**Goal:** The store recommends products, forecasts sales and understands reviews.

**Demo:** The API returns recommendations, a forecast and the sentiment of a review.

### E6, branch K: krishna1899prasad

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E6-K1 | Create the training package with config files and MLflow | M | E5-K6 | Every run records code version, data and metrics |
| [ ] | E6-K2 | Build the evaluate and register jobs | M | E6-K1 | A worse model is not registered |
| [ ] | E6-K3 | Train the sales forecast model | M | E6-K2 | It beats a simple baseline |
| [ ] | E6-K4 | Train the recommendation model | L | E6-K2 | It beats "most popular products" |
| [ ] | E6-K5 | Train DistilBERT sentiment as a SageMaker Spot GPU job | L | E6-K2, E6-A2 | Compared with E6-A2 on the same test set; GPU cost written down |
| [ ] | E6-K6 | Build `ml-service` to serve approved models | M | E6-K3, E6-K4, E6-K5 | All three answers work through the gateway |

### E6, branch A: aashu-27R

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E6-A1 | Explore the review data in a notebook | S | – | 5 findings, each with a chart |
| [ ] | E6-A2 | Train a simple sentiment model (TF-IDF + logistic regression) | M | E6-K2, E6-A1 | It runs as a job and reports its F1 score |
| [ ] | E6-A3 | Write a model card for each model | S | E6-K5 | Covers data, metrics and limits |

## Epic E7: AI assistant (Azure OpenAI, RAG, MCP, agents)

**Goal:** Customers and staff can ask questions and get safe, correct answers.

**Demo:** The support agent answers a policy question with its source and asks a person before a refund.

### E7, branch K: krishna1899prasad

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E7-K1 | Set up Azure OpenAI with a budget and model deployments | S | – | A test call works; the key is not in Git |
| [ ] | E7-K2 | Split and index the policies and products | M | E7-K1, E1-A4 | A search finds the right policy |
| [ ] | E7-K3 | Improve search: keywords plus meaning, then reranking | M | E7-K2, E7-A1 | The score on E7-A1's questions goes up |
| [ ] | E7-K4 | Answer with sources in `rag-service` | M | E7-K3 | It says "I don't know" when the answer is not there |
| [ ] | E7-K5 | Build the `shopsense-mcp` server with read-only tools | M | E7-K4, E6-K6 | Works in MCP Inspector and VS Code |
| [ ] | E7-K6 | Add the refund tool with human approval | M | E7-K5 | No refund happens without approval |
| [ ] | E7-K7 | Build the support agent | L | E7-K6 | It uses the right tool in scripted conversations |
| [ ] | E7-K8 | Build the analytics agent | L | E7-K5 | Its database access is read-only |

### E7, branch A: aashu-27R

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E7-A1 | Write 40 test questions with answers and sources | S | E1-A4 | 10 of them have no answer in the policies |
| [ ] | E7-A2 | Build a product description writer (one prompt, 10 products) | S | E7-K1 | Output follows a short style guide |
| [ ] | E7-A3 | Attack the agents with 20 trick prompts | S | E7-K7, E7-K8 | Results written down; failures opened as issues |

## Epic E8: Demo day and teardown

**Goal:** Show the full system under load, then remove everything.

**Demo:** The store survives a load test and one failure; then all cloud resources are gone.

### E8, branch K: krishna1899prasad

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E8-K1 | Add the public path: DNS, CDN, firewall, certificates | L | E4-K6 | HTTPS works; it stays on for about a day only |
| [ ] | E8-K2 | Release a new version gradually and roll it back | M | E8-K1 | A bad version is removed without downtime |
| [ ] | E8-K3 | Cause one failure on purpose and recover | M | E8-K2 | Recovery time is measured |
| [ ] | E8-K4 | Destroy everything in AWS and Azure | S | All | Cost reports show no new spend the next day |

### E8, branch A: aashu-27R

| Done | Story | What to do | Size | Needs | Finished when |
| --- | --- | --- | --- | --- | --- |
| [ ] | E8-A1 | Run a load test with k6 | M | E8-K1 | Short report: how much traffic before it slows down |
| [ ] | E8-A2 | Write the postmortem of the failure | S | E8-K3 | Timeline, cause and actions, with no blame |

Extra practices (section 11 of the project plan) become new stories after the epic they belong to.
