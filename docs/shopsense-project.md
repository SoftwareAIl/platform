# ShopSense: an AI-powered commerce intelligence platform

**Status:** proposal, nothing built yet · **Team:** 2 people · **Duration:** about 16 weeks part-time
**Builds on:** the existing `platform` setup (GitHub org, CI with Trivy, Terraform, AWS OIDC, ECR)

ShopSense is an online store's back office, built the way a real tech company would build it. It
has product and order microservices, a data platform that turns raw events into analytics, machine
learning models for recommendations and forecasting, a RAG assistant that answers questions from
product data and store policies, an MCP server that lets AI tools use the platform safely, and AI
agents for customer support and business analytics.

One domain, one codebase, and every major engineering skill gets practised on real data.

---

## 1. Why this project

| Goal | How ShopSense covers it |
| --- | --- |
| Software engineering | Microservices, REST APIs, databases, event-driven design, testing, CI/CD |
| Data engineering | Ingestion, data lake, warehouse modelling, orchestration, data quality, streaming |
| Machine learning | Recommendations, demand forecasting, sentiment classification, experiment tracking, model serving, drift monitoring |
| AI engineering | LLM features, structured outputs, prompt design, evaluations, cost and latency control, guardrails |
| RAG | Chunking, embeddings, vector + keyword search, reranking, citations, retrieval evaluation |
| MCP | Building an MCP server with tools and resources, connecting it to MCP clients and to our own agent |
| Agents | Tool-using support agent with human approval, text-to-SQL analytics agent |
| DevOps / MLOps | Docker, Terraform, EKS, GitHub Actions, observability, security |

Why e-commerce: the data is easy to understand (products, customers, orders, reviews), public
datasets exist, and every feature maps to something real companies run in production.

---

## 2. Architecture

```mermaid
flowchart LR
    subgraph apps["Applications (Software engineering)"]
        gw["API gateway"]
        catalog["catalog-service<br/>FastAPI + Postgres"]
        orders["order-service<br/>FastAPI + Postgres"]
        gen["traffic generator<br/>fake users and orders"]
    end

    subgraph data["Data platform (Data engineering)"]
        bus["Event bus<br/>Redpanda (Kafka API)"]
        lake["Data lake on S3<br/>bronze / silver / gold Parquet"]
        dbt["dbt + DuckDB<br/>warehouse models + tests"]
        orch["Dagster<br/>orchestration"]
    end

    subgraph ml["ML platform"]
        train["Training jobs<br/>recommender, forecaster, sentiment"]
        mlflow["MLflow<br/>tracking + registry"]
        serve["ml-service<br/>model serving API"]
    end

    subgraph ai["AI layer"]
        rag["rag-service<br/>pgvector + hybrid search"]
        mcp["shopsense-mcp<br/>MCP server"]
        agents["Agents<br/>support + analytics"]
        llm["Azure OpenAI<br/>chat + embeddings"]
    end

    gen --> gw --> catalog & orders
    orders -- "order events" --> bus --> lake
    catalog -- "nightly export" --> lake
    orch --> dbt --> lake
    lake --> train --> mlflow --> serve
    lake --> rag
    agents --> mcp --> catalog & orders & serve & rag
    agents --> llm
    rag --> llm
```

Everything runs as containers. Developers run it with Docker Compose in a Codespace; demos run on
EKS (created per session, destroyed after, as planned in the platform roadmap).

---

## 3. Data sources

| Data | Source | Used for |
| --- | --- | --- |
| Products and reviews | A public product-review dataset, for example the Amazon Reviews 2023 dataset (McAuley Lab), one category only to keep it small | Catalog, sentiment model, RAG knowledge base, review summaries |
| Customers, orders, clicks | Our own **traffic generator** (Python + Faker) that simulates users browsing, adding to cart and ordering, with realistic seasonality | Event streaming, warehouse, recommendations, forecasting |
| Store policies | Written by us in Markdown: returns, shipping, warranty, payments, privacy (10 to 20 pages) | RAG and the support agent |

Check each dataset's license and terms before downloading. Keep raw data out of Git; it lives in S3
(and a small sample in the repo for tests).

---

## 4. Components in detail

### 4.1 Software engineering: the store services

| Service | Responsibility | Tech |
| --- | --- | --- |
| `catalog-service` | Products, categories, prices, stock, search by keyword | FastAPI, SQLAlchemy, Postgres, Alembic migrations |
| `order-service` | Carts, orders, order status, refunds; publishes `order_created`, `order_shipped`, `order_refunded` events | FastAPI, Postgres, Redpanda producer, outbox pattern |
| `api-gateway` | One entry point: routing, JWT authentication, rate limiting, timeouts (see 4.9) | Envoy Gateway (Kubernetes Gateway API); plain Envoy in Docker Compose |
| `traffic-generator` | Simulates thousands of users and orders per hour | Python, Faker, asyncio |

Skills: API design (OpenAPI), database schema design and migrations, idempotency, the outbox pattern
for reliable events, unit + integration tests with Testcontainers, contract tests between services,
load testing with k6.

The earlier `product-service` was removed; `catalog-service` is the first service.

### 4.2 Data engineering: from events to analytics

Medallion layout in S3:

| Layer | Contents | Example |
| --- | --- | --- |
| Bronze | Raw events and exports, exactly as received | `s3://.../bronze/order_events/date=2027-02-01/*.json` |
| Silver | Cleaned, typed, de-duplicated tables in Parquet | `orders`, `order_items`, `reviews` |
| Gold | Business-ready models | `daily_sales_by_category`, `customer_lifetime_value`, `product_popularity` |

Pipeline:

1. **Ingest:** a consumer reads Redpanda topics and writes bronze files every few minutes; a batch
   job exports catalog tables nightly.
2. **Transform:** dbt models (running on DuckDB, which reads Parquet straight from S3) build silver
   and gold tables.
3. **Test data quality:** dbt tests (`not_null`, `unique`, `accepted_values`, relationships) plus
   freshness checks; a failed test stops the pipeline and alerts.
4. **Orchestrate:** Dagster defines assets and schedules, retries failures, and shows lineage.
5. **Serve:** gold tables feed ML training, the analytics agent and a simple dashboard (Streamlit or
   Metabase).

Skills: batch vs streaming, partitioning, Parquet, idempotent loads, slowly changing dimensions,
dimensional modelling (facts and dimensions), data contracts, lineage, backfills.

### 4.3 Machine learning

| Model | Type | Data | Metric |
| --- | --- | --- | --- |
| Product recommendations ("customers also bought") | Implicit-feedback collaborative filtering (ALS), then a two-tower model as a stretch goal | Orders and clicks | Recall@10, NDCG@10 |
| Demand forecasting per category | Gradient boosting (LightGBM) with calendar and lag features; compare against a naive seasonal baseline | `daily_sales_by_category` | MAPE, WAPE |
| Review sentiment | Baseline TF-IDF + logistic regression, then a fine-tuned small transformer (DistilBERT) | Reviews with star ratings as labels | F1 |

MLOps around them:

- **MLflow** records every experiment (parameters, metrics, artifacts) and holds the model registry
  (Staging and Production stages).
- **Training runs as a job, never by hand in a notebook** (see 4.3.1); a model is promoted only if
  it beats the current one on a fixed test set.
- **`ml-service`** loads the Production model and serves `/recommendations/{user_id}`,
  `/forecast/{category}`, `/sentiment`.
- **Monitoring:** Evidently reports on data drift and prediction drift each week.

Skills: train/validation/test splits without leakage (time-based splits for forecasting), baselines
first, feature engineering, offline evaluation, reproducibility, model versioning, serving, drift.

#### 4.3.1 Company-style training: scripts and jobs, not notebooks

Notebooks are only for exploring data and trying ideas (`notebooks/`, never imported by anything).
Anything worth keeping moves into the training package and runs as a **job**: a versioned script, in
a container, started by a scheduler or a pipeline, with every run recorded.

**The training code**

- One Python package, `ml/`, with one entry point per model:
  `python -m shopsense_ml.sentiment.train --config ml/configs/sentiment_distilbert.yaml`
- All settings in YAML config files (hyperparameters, data snapshot, random seed, output path); no
  values hard-coded in the script.
- Shared code for loading data, metrics, and MLflow logging in `ml/common/`.
- Unit tests for feature code and metrics, plus a **smoke-train** test in CI: train on a 1% sample and
  finish in under 2 minutes, so a broken training script fails the PR, not the weekly run.

**Reproducibility: every run records**

| What | Example |
| --- | --- |
| Git commit of the training code | `9e260ca` |
| Container image | `.../shopsense-train:9e260ca` |
| Data snapshot | `s3://.../gold/reviews/snapshot=2027-03-01/` + row count + content hash |
| Config and seed | `sentiment_distilbert.yaml`, seed 42 |
| Metrics and artifacts | F1 on the fixed test set, confusion matrix, the model files |

**The pipeline for every model**

1. **Train job**: reads a gold snapshot, trains, writes the model and metrics to S3.
2. **Evaluate job**: scores the new model and the current Production model on the same fixed holdout set.
3. **Register job**: logs the run to MLflow; registers the model as Staging if it is better, and
   writes a short model card (data, metrics, limitations).
4. **Promote**: a human approves Staging to Production (a PR or a manual Dagster step); `ml-service`
   picks up the new version.

**Where each job runs**

| Model | Compute | Runs as | Trigger |
| --- | --- | --- | --- |
| ALS recommender | CPU | Dagster job running the training container (Docker locally, Kubernetes Job on EKS) | Weekly schedule + manual |
| LightGBM forecaster | CPU | Same | Weekly schedule + manual |
| TF-IDF + logistic regression sentiment | CPU | Same | When new reviews land |
| DistilBERT sentiment | **GPU** | **Amazon SageMaker training job on a Spot `ml.g5.xlarge`**, launched by Dagster or a GitHub Actions workflow | Manual or monthly |

**The GPU job on SageMaker**

Checked on our AWS account (read-only, December 2026): SageMaker training jobs are allowed in
`us-east-2`, and the quota is **1 `ml.g5.xlarge` for Spot training** (the `ml.g4dn` quotas are 0, so we
do not use them). No quota request is needed.

- The job uses an AWS-provided PyTorch / Hugging Face training container with our script as the
  source code (or our own image from ECR).
- Input: the gold reviews snapshot in S3. Output: `model.tar.gz` and a metrics file in S3.
- **Spot** capacity is much cheaper than on-demand but can be interrupted, so the script saves
  checkpoints to S3 and resumes from them; `max_run` (1 hour) and `max_wait` limits stop runaway
  jobs and costs.
- MLflow runs in our own stack, not reachable from SageMaker, so the training job only writes files
  to S3 and the **register job** logs them to MLflow afterwards. (SageMaker's managed MLflow costs
  extra; we do not need it.)
- IAM, in Terraform: a **SageMaker execution role** that can read the gold prefix and write the
  models prefix only; the CI role (OIDC) gets `sagemaker:CreateTrainingJob` plus `iam:PassRole` for
  that one execution role.
- Cost: a 20 to 30 minute Spot run should cost well under $1. Check current SageMaker pricing before
  the first run.

Fallback, only if SageMaker becomes unavailable: run the **same script** on a free Kaggle GPU, pushed
non-interactively with the Kaggle CLI (`kaggle kernels push`), then download the outputs and run the
register job. Same code, same config, same records; only the compute differs.

#### 4.3.2 Company style everywhere else

The same rule (code in Git, run as a job, every run recorded, no manual steps) applies across the
project:

| Work | Runs as |
| --- | --- |
| Data ingestion and dbt models | Dagster assets and schedules; backfills are parameterized runs, never ad-hoc SQL |
| Bulk LLM jobs (review insights) | Scheduled batch job using the Azure OpenAI Batch API; idempotent, outputs versioned in S3 |
| RAG index builds | Indexing job writes a new index version; the service switches to it only after retrieval evals pass |
| LLM and agent evaluations | CI job on every prompt or model change, plus a nightly run |
| Infrastructure | Terraform plan on PR, apply on merge |
| Deployments | Image built by CI, deployed by Argo CD from `gitops/` |

### 4.4 AI engineering: LLM features

| Feature | What it does | Technique |
| --- | --- | --- |
| Review insights | For each product, extract pros, cons and common issues from hundreds of reviews | Structured outputs (JSON schema), batch processing |
| Product description writer | Generate a clean description from messy attributes | Prompt templates, style guide in the system prompt |
| Query understanding | Turn "cheap waterproof headphones for running" into filters | Structured outputs |

Every LLM feature gets an **evaluation set** (30 to 100 examples with expected outputs or grading
rules) and runs in CI when its prompt changes. We log tokens, cost and latency per call.

**LLM provider: Azure OpenAI** (models hosted by Microsoft in your Azure subscription, deployed
from the Azure AI Foundry model catalog).

| Deployment | Purpose | How to choose |
| --- | --- | --- |
| `chat-main` | Agents, RAG answers, anything needing judgment | The most capable chat model your Azure region offers that supports tool/function calling and structured outputs |
| `chat-mini` | High-volume jobs: bulk review extraction, LLM-as-judge in evals | A smaller, cheaper model from the same family |
| `embed` (optional) | Embeddings, if we move off the open-source model | An Azure OpenAI embedding model |

Model names, versions and prices change often and differ by region, so pick them from the model
catalog when Phase 6 starts and record the choice (and why) in `docs/`. Our code only refers to
the **deployment names** above, so swapping a model never changes code.

Setup and cost control:

1. Azure subscription: the Azure for Students offer ($100 credit, no card) or the Azure free account
   ($200 credit for 30 days). Create it only when Phase 6 starts, because credits expire.
2. Create an **Azure OpenAI** (Azure AI Foundry) resource in a region that offers the models we need,
   then create the deployments.
3. Set a **budget with alerts** in Azure Cost Management, like the AWS budget.
4. Authentication: Microsoft Entra ID (`az login`, keyless) for local development; for services
   running on AWS, an API key stored in AWS Secrets Manager, never in Git.
5. Learn the cost levers: the Batch API for offline jobs (cheaper), prompt caching, short prompts,
   the mini deployment for simple tasks, and token limits per request.

### 4.5 RAG: the knowledge assistant

Knowledge base: store policies, product descriptions and specifications, and review insights.

1. **Ingest and chunk:** split documents by headings (policies) or by product (catalog); 300 to 800
   tokens per chunk with metadata (source, product ID, category, updated date).
2. **Embed:** an open-source embedding model (for example `bge-small` or `all-MiniLM` via
   sentence-transformers) running on CPU, so embeddings cost nothing.
3. **Store:** Postgres with the `pgvector` extension, so there is no separate paid vector database.
4. **Retrieve:** hybrid search, combining vector similarity with Postgres full-text (BM25-style)
   ranking, plus metadata filters (category, price).
5. **Rerank:** a cross-encoder reranker on the top 20 results, keeping the best 5.
6. **Generate:** the `chat-main` deployment answers using only the retrieved chunks and cites them; if the context does
   not contain the answer, it says so.
7. **Evaluate:** a question set with known source documents. Measure retrieval (recall@5, MRR) and
   answer quality (faithfulness to sources, correctness) with an LLM judge plus human spot checks.

Skills: chunking trade-offs, embeddings, vector indexes (HNSW), hybrid search, reranking, citation,
handling "I don't know", prompt-injection risks from retrieved text, keeping the index fresh.

### 4.6 MCP: the ShopSense MCP server

The Model Context Protocol (MCP) is an open standard that lets AI applications (IDE assistants such
as VS Code agent mode, desktop AI apps, our own agents) discover and call tools and read resources from external systems. We
build one server, `shopsense-mcp`, using the official MCP Python SDK.

| Kind | Name | Backed by | Access |
| --- | --- | --- | --- |
| Tool | `search_products(query, filters)` | catalog-service + rag-service | Read |
| Tool | `get_order(order_id)` | order-service | Read, only the caller's own orders |
| Tool | `get_recommendations(user_id)` | ml-service | Read |
| Tool | `sales_metrics(metric, period, category)` | gold tables, fixed parameterized queries | Read |
| Tool | `request_refund(order_id, reason)` | order-service | Write, needs human approval |
| Resource | `policy://returns`, `policy://shipping`, ... | Policy Markdown files | Read |
| Prompt | `summarize_product_feedback` | Template | Read |

Steps: run it locally over stdio and test it with **MCP Inspector** (the official debugging tool) and
an MCP-capable client such as VS Code agent mode; then serve it over HTTP
with authentication so our own agents (and teammates) can use it remotely.

Skills: tool design (clear names, descriptions, input schemas), least-privilege access, input
validation, auditing every call, rate limits, versioning tools.

### 4.7 Agents

| Agent | Users | Tools | Safety rules |
| --- | --- | --- | --- |
| **Support agent** | Customers | RAG search, `get_order`, `request_refund` (via MCP) | Refunds over a threshold need a human; never reveals other customers' data; cites policies |
| **Analytics agent** | Internal staff | `sales_metrics`, read-only SQL on gold tables, chart generation | Read-only database role, query timeout, row limits, SQL validated before running |

Build them with Azure OpenAI tool (function) calling. The agent code acts as an **MCP client**: it
lists the tools from `shopsense-mcp`, passes their schemas to the model, runs the calls the model
asks for, and returns the results. An agent framework with built-in MCP support (for example the
OpenAI Agents SDK or Semantic Kernel) can replace the hand-written loop once we understand it.
Evaluate them with scripted conversations: did the agent call the right tools, follow the rules and
give the correct answer?

Skills: the agent loop, tool selection, human-in-the-loop approval, guardrails, conversation state,
agent evaluation, tracing each step.

### 4.8 Platform, DevOps and security

Reuse and extend what already exists:

- **CI/CD:** one GitHub Actions workflow per service (lint, test, build, Trivy scan), image push to
  ECR through OIDC, Terraform plan on PRs and apply on merge.
- **Runtime:** Docker Compose for development; EKS with Spot nodes for demos; Helm charts; Argo CD
  for GitOps.
- **Observability:** OpenTelemetry traces across services and agent steps; Prometheus + Grafana for
  metrics; logs in Loki; an LLM dashboard for tokens, cost and latency per feature.
- **Security:** secrets in AWS Secrets Manager (never in Git), least-privilege IAM per service, PII
  redaction before text is sent to an LLM, prompt-injection tests for RAG and agents.

---

### 4.9 Traffic: DNS, CDN, firewall, load balancers and gateways

Real companies put several layers between the internet and their services. Each layer has one job,
and together they give security, scaling and zero-downtime releases. ShopSense builds the same chain.

```mermaid
flowchart LR
    user["Customer / client"] --> dns["Route 53<br/>DNS"]
    dns --> cdn["CloudFront<br/>CDN + TLS"]
    cdn --> waf["AWS WAF<br/>firewall rules"]
    waf --> alb["Application Load Balancer<br/>public subnets, HTTPS"]
    subgraph eks["EKS cluster"]
        gw["API gateway<br/>Envoy Gateway"]
        catalog["catalog-service"]
        orders["order-service"]
        ml["ml-service"]
        rag["rag-service"]
        mcp["shopsense-mcp"]
    end
    alb --> gw
    gw --> catalog & orders & ml & rag & mcp
    idp["Identity provider<br/>Cognito or Keycloak"] -. "JWT" .-> gw
    staff["Staff (VPN/SSO)"] --> ialb["Internal ALB<br/>+ SSO login"] --> tools["Grafana, Dagster,<br/>MLflow, Argo CD"]
```

| Layer | Job | AWS / tool | What we configure |
| --- | --- | --- | --- |
| DNS | Turns `api.shopsense.example` into the address of the next layer | Route 53 | Hosted zone, alias records, health-checked failover (stretch) |
| CDN | Serves cached content close to users, terminates TLS, absorbs traffic spikes | CloudFront | Cache product images and public catalog responses; never cache user or order data |
| Web application firewall | Blocks common attacks and abusive clients before they reach us | AWS WAF | AWS managed rule groups (SQL injection, bad inputs), a rate-based rule per IP, geo or bot rules |
| Load balancer (layer 7) | Spreads requests across healthy pods in several availability zones | Application Load Balancer, created by the **AWS Load Balancer Controller** from Kubernetes resources | HTTPS only with an ACM certificate, HTTP to HTTPS redirect, health checks on `/health/ready`, connection draining, one shared ALB for all services (IngressGroup) |
| API gateway | One front door for all APIs: routing, auth, limits, release control | **Envoy Gateway** implementing the Kubernetes **Gateway API** (`Gateway`, `HTTPRoute`) | Path routing (`/api/catalog/*` to catalog-service), JWT validation, rate limits per API key, CORS, request size limits, timeouts and retries, request IDs, **weighted routing** for canary releases and A/B tests (for example 90% recommender v1, 10% v2) |
| Identity provider | Logs users in and issues tokens the gateway checks | Amazon Cognito (managed) or Keycloak (open source, in the cluster) | Customer user pool; machine-to-machine clients for agents and the MCP server |
| Service-to-service | Internal calls stay inside the cluster | Kubernetes `ClusterIP` services and cluster DNS; **Linkerd** service mesh as a stretch goal for automatic mTLS | No service is reachable from the internet except through the gateway |
| Internal tools | Admin UIs only for staff | Internal ALB with OIDC login (ALB authentication with Cognito), or `kubectl port-forward` while learning | Grafana, Dagster, MLflow, Argo CD never public |
| Scaling | More pods and nodes when traffic grows | Horizontal Pod Autoscaler; Karpenter or Cluster Autoscaler for nodes | Scale on CPU and request rate; tested with k6 load tests through the whole chain |

Why a separate API gateway behind the ALB: the ALB is a fast, managed traffic spreader, while the
gateway holds application rules (auth, per-client limits, canary weights) as code in `gitops/`,
reviewed in PRs like everything else. A common alternative is **Amazon API Gateway** (managed,
priced per request) with a VPC link to the cluster; we note it, but keep Envoy Gateway because its
config lives in Git and it costs nothing extra.

**Network layout.** Real companies run nodes in **private subnets** and reach the internet through a
NAT Gateway; only load balancers sit in public subnets. A NAT Gateway costs about $32 per month, so
day to day we use public subnets with strict security groups (nodes accept traffic only from the
ALB). In the phase 9 demo we switch on the real layout (private subnets + one NAT Gateway) for a day,
which costs about $1 to $2.

**Locally (Docker Compose)** the same idea runs smaller: an Envoy container is the gateway in front of
the services, with the same routes and JWT checks, so the code never assumes it is talking to a
service directly.

**What it costs, and when it is on**

| Piece | Approximate cost | When we run it |
| --- | --- | --- |
| ALB | About $0.02 per hour plus usage | Every EKS session (one shared ALB) |
| Envoy Gateway, Keycloak, Linkerd | $0 (open source, in the cluster) | Every EKS session |
| WAF | About $5 per month per web ACL plus $1 per rule, charged pro rata | Phase 9 demo only, then deleted |
| CloudFront | Free tier covers our traffic | Phase 9 demo |
| Route 53 hosted zone | About $0.50 per month | Phase 9, only if we use a custom domain |
| Domain name | About $10–15 per year, usually not covered by AWS credits | Optional; without one we use the ALB's AWS DNS name |
| Cognito | Free tier covers our user count | From phase 8 (agents) onwards |

Skills: TLS and certificates, layer 4 vs layer 7 load balancing, health checks and connection
draining, rate limiting, JWT and OAuth 2.0 / OIDC, CORS, canary releases and traffic splitting, WAF
rules, private vs public subnets, autoscaling, testing the whole path under load.

## 5. Repository layout

```text
platform/
├── services/
│   ├── catalog-service/
│   ├── order-service/
│   ├── api-gateway/
│   ├── ml-service/
│   ├── rag-service/
│   └── traffic-generator/
├── data/
│   ├── ingestion/            Redpanda consumers, batch exports
│   ├── dbt/                  dbt project (models, tests, docs)
│   └── orchestration/        Dagster assets, jobs, schedules
├── ml/                       training package (shopsense_ml)
│   ├── common/               data loading, metrics, MLflow logging
│   ├── configs/              YAML config per model and run type
│   ├── recommender/
│   ├── forecasting/
│   ├── sentiment/
│   └── Dockerfile            training image (pushed to ECR)
├── notebooks/                exploration only, never imported
├── ai/
│   ├── mcp-server/           shopsense-mcp
│   ├── agents/               support-agent, analytics-agent
│   ├── prompts/              versioned prompt templates
│   └── evals/                eval datasets and runners
├── terraform/                foundation, eks, data (S3 lake buckets)
├── gitops/                   Helm values and Argo CD apps
├── docker-compose.yml        local development stack
└── docs/
```

---

## 6. Roadmap

Each phase ends with a demo and a short write-up in `docs/`.

| Phase | Weeks | Focus | Deliverable |
| --- | --- | --- | --- |
| 1 | 1–2 | Foundations | `catalog-service` and `order-service` with Postgres, migrations, tests, CI; Docker Compose stack with an Envoy gateway in front; traffic generator |
| 2 | 3–4 | Events and data lake | Outbox + Redpanda; bronze ingestion to S3; Terraform for lake buckets |
| 3 | 5–6 | Warehouse | dbt silver and gold models with tests; Dagster schedules; a sales dashboard |
| 4 | 7–8 | Machine learning | Training package and image; train, evaluate and register jobs for sentiment and forecasting; DistilBERT as a SageMaker Spot job; `ml-service` |
| 5 | 9 | Recommendations | ALS recommender, offline evaluation, served by `ml-service` |
| 6 | 10–11 | LLM features and RAG | Review insights (batch), `rag-service` with hybrid search, reranking and an eval set |
| 7 | 12–13 | MCP | `shopsense-mcp` with tools and resources, tested with MCP Inspector and VS Code, then over HTTP |
| 8 | 14–15 | Agents | Support agent with refund approval; analytics agent with read-only SQL; agent evals |
| 9 | 16 | Production run and teardown | Full stack on EKS behind the complete edge (Route 53, CloudFront, WAF, ALB, Envoy Gateway, private subnets + NAT for the day); canary release of recommender v2; k6 load test; dashboards; postmortem of one injected failure; `terraform destroy` |

The work is split into epics and stories per person in [tasks.md](tasks.md). Where the order differs from this
table (pipelines and Kubernetes come earlier there), follow `tasks.md`.

---

## 7. Budget

| Item | Plan | Expected cost |
| --- | --- | --- |
| AWS | S3 lake (a few GB), ECR, EKS + one shared ALB only during sessions, no NAT Gateway except the demo day, WAF and CloudFront only for the demo, Spot nodes | $30–60 of the $100 credit over 16 weeks |
| Azure OpenAI | Azure for Students or free-account credit; Azure budget alerts; Batch API for bulk work; mini deployment for simple tasks; small eval sets | Covered by Azure credit if usage stays modest; track it weekly in Cost Management |
| Embeddings, reranking, CPU training | Open-source models on CPU in Codespaces, CI or EKS jobs | $0 |
| GPU training | SageMaker Spot `ml.g5.xlarge`, a few runs of 20–30 minutes | A few dollars at most, from the AWS credit |
| Postgres, Redpanda, Dagster, MLflow | Containers in Docker Compose (and EKS for demos) | $0 |
| GitHub | Public repo: free Actions, free Codespaces hours | $0 |
| Practices in section 11 | Open-source tools in the cluster; AWS security services only during free trials; free subdomain or cheap domain | $0, or about $3–15 per year if we buy a domain |

Laptop limits still apply: develop in a Codespace. The full Compose stack may need the 4-core / 16 GB
machine type, which uses free hours twice as fast, so start only the containers a task needs.

---

## 8. Learning outcomes checklist

- [ ] Design and version a REST API; write migrations; test with real databases in containers
- [ ] Publish and consume events reliably (outbox pattern, at-least-once delivery, idempotent consumers)
- [ ] Build a bronze/silver/gold lake with partitioned Parquet on S3
- [ ] Model a warehouse in dbt with tests, docs and lineage; schedule it with Dagster
- [ ] Run ML training as versioned, containerized jobs (CPU jobs and a SageMaker Spot GPU job) with evaluation and promotion gates
- [ ] Train, track, compare and serve three kinds of ML models; monitor drift
- [ ] Ship LLM features with structured outputs, evals, and cost tracking
- [ ] Build a RAG pipeline with hybrid search, reranking, citations and measured retrieval quality
- [ ] Build and secure an MCP server; connect it to MCP clients and to our own agents
- [ ] Build tool-using agents with human approval and an evaluation suite
- [ ] Put the platform behind a real edge: DNS, CDN, WAF, load balancer, API gateway, identity provider; release with canary traffic splits
- [ ] Run it all on Kubernetes with CI/CD, GitOps, observability and a teardown plan
- [ ] Work through the company practices checklist in section 11: TLS and certificates, identity, secrets, environments, supply-chain security, SRE, governance, FinOps

---

## 9. Risks and how we handle them

| Risk | Mitigation |
| --- | --- |
| Scope is large | Each phase produces something that works on its own; stretch goals stay optional |
| AWS or Azure costs creep up | AWS budget alerts (story E1-K2, before anything that costs money), Azure budget alerts, EKS only during sessions, batch + caching for LLM jobs |
| Codespace runs out of memory | Start only needed containers; use DuckDB instead of a warehouse server; small dataset slice |
| LLM output is wrong or unsafe | Eval sets in CI, citations required, human approval for any write action, prompt-injection tests |
| Personal data leaks into prompts or logs | Synthetic customers only; PII redaction step; no real customer data |

---

## 10. Stretch goals

- Real-time features: a streaming job that updates "trending now" every minute
- A two-tower neural recommender trained on GPU (short cloud session)
- A small web storefront (Next.js) using the gateway, with the support agent as a chat widget
- Feature store (Feast) shared by training and serving
- A/B test framework comparing two recommenders on simulated traffic
- Multi-agent workflow: a "merchandising agent" that proposes price or stock changes for human review

---

## 11. Company practices checklist: everything else a real company runs

Sections 4.1 to 4.9 cover the product. This section lists the practices around it that companies
also run, and how we learn each one cheaply. "Phase" says when it fits in the roadmap; "Always" means
it is a standing rule from week 1.

### 11.1 Certificates, TLS and PKI

| Practice | How it works in companies | How we learn it | Cost | Phase |
| --- | --- | --- | --- | --- |
| Public TLS certificates | Every public endpoint is HTTPS; certificates are issued and renewed automatically | **cert-manager** in the cluster with **Let's Encrypt** (free); AWS Certificate Manager on the ALB | $0 | 9 |
| A domain to put certificates on | The company owns its domain and DNS | Either a cheap domain in Route 53 (about $3–15 per year, usually not covered by credits), or a **free subdomain** from a dynamic-DNS provider (for example DuckDNS) with Let's Encrypt DNS validation | $0–15 per year | 9 |
| Certificate expiry monitoring | Alerts weeks before a certificate expires (a classic cause of outages) | Prometheus alert on cert-manager's certificate expiry metric | $0 | 9 |
| Internal CA and mTLS | Services prove their identity to each other with short-lived certificates | **Linkerd** issues and rotates workload certificates automatically; inspect them with `linkerd viz` and `openssl s_client` | $0 | 9 (stretch) |
| HTTPS hardening | TLS 1.2+, HSTS header, HTTP redirected to HTTPS | ALB listener policy and gateway headers; check with an online TLS scanner | $0 | 9 |
| Local HTTPS | Developers test with HTTPS too | **mkcert** creates a local trusted CA for the Docker Compose gateway | $0 | 1 |

Basics to understand first: public/private keys, certificate chains (root, intermediate, leaf), how a
browser validates a certificate, DNS-01 vs HTTP-01 validation, why short certificate lifetimes help.

### 11.2 Identity and access

| Practice | How we learn it | Cost | Phase |
| --- | --- | --- | --- |
| Single sign-on for tools (Grafana, Argo CD, internal ALB) with one identity provider | Keycloak (or Cognito) as the OIDC provider for all internal tools | $0 | 8–9 |
| Kubernetes RBAC: who can do what in which namespace | Roles and RoleBindings per team; a read-only role for "developers" in prod | $0 | 5 |
| Pods get AWS access without keys | **EKS Pod Identity** (or IRSA): each service has its own IAM role, for example only `rag-service` can read the docs bucket | $0 | 5 |
| Joiner/leaver process and access reviews | A checklist in `docs/runbooks/` and a monthly review of GitHub, AWS and cluster access | $0 | Always |
| Break-glass access | A documented emergency procedure, logged and reviewed after use | $0 | 9 |

### 11.3 Secrets and configuration

| Practice | How we learn it | Cost | Phase |
| --- | --- | --- | --- |
| Central secret store | **AWS SSM Parameter Store (SecureString, standard tier, free)** for most secrets; Secrets Manager only where automatic rotation is the lesson (about $0.40 per secret per month) | $0–1 | 2 |
| Secrets delivered to pods | **External Secrets Operator** syncs from AWS into Kubernetes secrets | $0 | 5 |
| Rotation | Rotate the database password and API keys once, with zero downtime | $0 | 9 |
| Config per environment | Same image everywhere; settings from environment variables and Helm values per environment | $0 | Always |
| Feature flags | Turn features on and off without deploying: **OpenFeature + flagd** (open source) | $0 | 8 |
| Secret leak prevention | GitHub secret scanning with push protection, plus a **gitleaks** pre-commit hook | $0 | 1 |

### 11.4 Environments and release engineering

| Practice | How we learn it | Cost | Phase |
| --- | --- | --- | --- |
| dev / staging / prod environments | Kubernetes namespaces with separate config, data and access; promotion dev to staging to prod through Git (Argo CD). Separate AWS accounts are the company norm, but our project account model may not allow more accounts, so namespaces are our substitute | $0 | 5 |
| Preview environment per PR | A temporary namespace per PR, created by CI and deleted on merge | $0 (inside session time) | 9 (stretch) |
| Versioning and changelogs | Semantic versioning, **Conventional Commits**, automatic changelog and GitHub Releases (release-please) | $0 | 1 |
| Supply-chain security | **SBOM** for every image (syft), **image signing** with cosign keyless (GitHub OIDC), **build provenance** with GitHub artifact attestations (free for public repos); the cluster only runs signed images (Kyverno policy) | $0 | 5 |
| Progressive delivery | **Argo Rollouts** canary and blue/green with automatic rollback when error rate rises | $0 | 9 |
| Rollback drill | Practise rolling back a bad release and a bad database migration | $0 | 9 |
| Database migrations in CI/CD | Migrations run as a job before the new version starts; backward-compatible ("expand and contract") changes only | $0 | 1–2 |

### 11.5 Application and cloud security

| Practice | How we learn it | Cost | Phase |
| --- | --- | --- | --- |
| Static analysis (SAST) | **CodeQL** code scanning (free for public repos) | $0 | 1 |
| Dependency and license review | Dependabot (exists), dependency-review action on PRs, license scan of dependencies | $0 | 1 |
| IaC scanning | **Checkov** or tfsec on every Terraform PR | $0 | 2 |
| Dynamic testing (DAST) | **OWASP ZAP** baseline scan against the staging gateway | $0 | 9 |
| Kubernetes policies | **Kyverno**: no root containers, resource limits required, only images from our ECR, only signed images | $0 | 5 |
| Network policies | Default deny between namespaces; allow only the paths the architecture diagram shows | $0 | 5 |
| Runtime threat detection | **Falco** alerts on suspicious behaviour inside containers | $0 | 9 |
| Cloud audit and threat detection | CloudTrail (management events, free), **GuardDuty** and **Security Hub** during their free trials (typically 30 days), then disabled | $0 if disabled in time | 9 |
| Threat modelling | A STRIDE threat model per service in `docs/security/`; for AI: the **OWASP Top 10 for LLM applications** (prompt injection, data leakage, excessive agency) | $0 | 4, 8 |
| Security policy | `SECURITY.md` with how to report a vulnerability; severity levels and fix deadlines | $0 | 1 |

### 11.6 Reliability (SRE) and operations

| Practice | How we learn it | Cost | Phase |
| --- | --- | --- | --- |
| SLIs, SLOs and error budgets | For example: 99.5% of `/api/catalog` requests succeed in under 300 ms; alert on budget burn rate, not on single errors | $0 | 9 |
| Alerting and on-call | Alertmanager routes to an on-call schedule (Grafana OnCall open source, or a free on-call tool plan); escalation rules | $0 | 9 |
| Incident management | Severity levels, an incident commander, a status update template, a timeline; blameless postmortem afterwards | $0 | 9 |
| Runbooks | One runbook per alert: what it means, how to check, how to fix | $0 | 9 |
| Backups and disaster recovery | Scheduled Postgres backups to S3 (pg_dump job or RDS snapshots), **a restore drill**, written RPO/RTO targets | Pennies | 3, 9 |
| Resilience in Kubernetes | Resource requests/limits, readiness and liveness probes, PodDisruptionBudgets, graceful shutdown, pods spread across availability zones | $0 | 5 |
| Chaos engineering | **Chaos Mesh** or LitmusChaos: kill pods, add latency, cut the database, and watch alerts and recovery | $0 | 9 |
| Capacity planning | Use k6 results to size pods and nodes; document the limits | $0 | 9 |
| Synthetic monitoring | A scheduled job that calls key endpoints and alerts if they fail | $0 | 9 |

Not possible in our account: **multi-region disaster recovery**, because the account guardrails allow
only `us-east-2`. We learn it on paper: a written DR design with a second region.

### 11.7 Messaging, integration and distributed systems

| Practice | How we learn it | Cost | Phase |
| --- | --- | --- | --- |
| Event schemas and compatibility | **Schema registry** (Redpanda includes one) with Avro or Protobuf schemas; CI blocks breaking changes | $0 | 2 |
| Change data capture | **Debezium** streams Postgres changes into Redpanda (an alternative to the outbox) | $0 | 2 (stretch) |
| Queues, retries and dead-letter queues | Retry with backoff; failed messages go to a dead-letter topic with an alert and a replay tool | $0 | 2 |
| Distributed transactions | **Saga pattern** for order, payment and stock reservation, with compensating actions | $0 | 2 |
| Payments | **Stripe test mode** (free, fake cards): payment intents, webhooks with signature verification, idempotency keys, refunds | $0 | 2 |
| Email and notifications | Order emails sent to **Mailpit** locally (a fake inbox), Amazon SES sandbox in the cloud | $0 | 2 |
| Caching | **Redis** for product cache, sessions and rate-limit counters; cache invalidation on product updates | $0 | 1–2 |
| File uploads | Product images uploaded straight to S3 with **pre-signed URLs**, served through CloudFront | Pennies | 9 |

### 11.8 Data, ML and AI governance

| Practice | How we learn it | Cost | Phase |
| --- | --- | --- | --- |
| Data catalog and lineage | **OpenMetadata** or DataHub (open source), fed by dbt and Dagster | $0 | 3 (stretch: heavy on memory) |
| PII classification and masking | Tag PII columns; masked views for analysts and the analytics agent | $0 | 3 |
| Privacy requests (GDPR-style) | A "delete my data" job that removes a customer across Postgres, the lake, the vector index and logs | $0 | 3, 6 |
| Data retention | Lifecycle rules: raw events kept 90 days, logs 30 days, aggregates kept | $0 | 3 |
| Model governance | Model cards, bias checks across product categories, shadow deployment before promotion | $0 | 4–5 |
| AI safety and governance | Prompt and model versioning, content filtering (Azure OpenAI's built-in filters), red-team test set for prompt injection and data leakage, an AI usage policy page | Small, from Azure credit | 6–8 |
| LLM cost attribution | Tokens and cost logged per feature and per team | $0 | 6 |

### 11.9 Networking basics we configure ourselves

| Practice | How we learn it | Cost | Phase |
| --- | --- | --- | --- |
| VPC design | Plan CIDR ranges, subnets per availability zone, route tables | $0 | 5 |
| Security groups vs network ACLs | Stateful vs stateless rules; least-open rules | $0 | 5 |
| VPC endpoints | **S3 gateway endpoint (free)** so S3 traffic stays private and avoids NAT data charges | $0 | 5 |
| Private DNS | Route 53 private hosted zone for internal names (about $0.50 per month, demo only) | About $0.50 | 9 |

### 11.10 Engineering process and developer experience

| Practice | How we learn it | Cost | Phase |
| --- | --- | --- | --- |
| Design docs and ADRs | A short design doc before each phase; **Architecture Decision Records** in `docs/adr/` for every important choice | $0 | Always |
| Planning | GitHub Issues with templates, a GitHub Project board, milestones per phase, weekly planning and a retrospective | $0 | Always |
| Code review standards | `CONTRIBUTING.md`: PR size, review checklist, response time; approvals set to 1 so both members review | $0 | 1 |
| Pre-commit hooks | ruff, formatting, gitleaks, Terraform fmt before every commit | $0 | 1 |
| Test strategy | Test pyramid: unit, integration (Testcontainers), contract, end-to-end (**Playwright** if we build the web storefront), performance (k6) | $0 | Always |
| API lifecycle | OpenAPI specs in Git, versioned URLs (`/v1/`), a deprecation policy, generated client SDKs | $0 | 1 |
| Docs as code | A documentation site generated from `docs/` (**MkDocs**) on GitHub Pages | $0 | 3 |
| Developer onboarding | A new member goes from zero to running the stack in one hour using only the README | $0 | 1 |

### 11.11 Cost management (FinOps)

| Practice | How we learn it | Cost | Phase |
| --- | --- | --- | --- |
| Cost allocation tags | Every resource tagged with project, environment, service, owner (Terraform `default_tags`, already started) | $0 | Always |
| Cost reports | A weekly look at AWS Cost Explorer and Azure Cost Management, grouped by tag | $0 | Always |
| Budgets and alerts | AWS budget (story E1-K2); Azure budget when the account is created | $0 | Always |
| Rightsizing and Spot | Compare requested vs used CPU and memory; Spot for every non-critical node | $0 | 9 |
| Unit economics | Cost per 1,000 orders and per 1,000 assistant questions, reported at demo day | $0 | 9 |

### 11.12 What we cannot fully learn here

| Practice | Why not | What we do instead |
| --- | --- | --- |
| Multi-region active/active | Account guardrails allow one region | Written design and a DR plan on paper |
| Multiple AWS accounts with an organization (dev/prod/security) | The project account model is managed by AWS | Namespaces per environment; document the multi-account design |
| Compliance audits (SOC 2, ISO 27001, PCI DSS) | Need auditors and a real company | Map our controls to SOC 2 categories in a short doc |
| Large-scale traffic | No real users | Simulated load with k6 and the traffic generator |
| Hardware security modules and dedicated KMS keys at scale | Costly | One KMS key for a short demo (about $1 per month, pro rata) if we want the lesson |
