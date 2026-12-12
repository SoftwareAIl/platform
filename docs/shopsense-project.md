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
| `api-gateway` | One entry point, authentication (API keys or JWT), rate limiting | FastAPI or Envoy |
| `traffic-generator` | Simulates thousands of users and orders per hour | Python, Faker, asyncio |

Skills: API design (OpenAPI), database schema design and migrations, idempotency, the outbox pattern
for reliable events, unit + integration tests with Testcontainers, contract tests between services,
load testing with k6.

The current `product-service` is replaced by `catalog-service`.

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
- **Training runs as a Dagster job** on fresh gold data; a model is promoted only if it beats the
  current one on a fixed test set.
- **`ml-service`** loads the Production model and serves `/recommendations/{user_id}`,
  `/forecast/{category}`, `/sentiment`.
- **Monitoring:** Evidently reports on data drift and prediction drift each week.

Skills: train/validation/test splits without leakage (time-based splits for forecasting), baselines
first, feature engineering, offline evaluation, reproducibility, model versioning, serving, drift.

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
├── ml/
│   ├── recommender/
│   ├── forecasting/
│   └── sentiment/
├── ai/
│   ├── mcp-server/           shopsense-mcp
│   ├── agents/               support-agent, analytics-agent
│   ├── prompts/              versioned prompt templates
│   └── evals/                eval datasets and runners
├── terraform/                foundation (exists), eks, data (S3 lake buckets)
├── gitops/                   Helm values and Argo CD apps
├── docker-compose.yml        local development stack
└── docs/
```

---

## 6. Roadmap

Each phase ends with a demo and a short write-up in `docs/`.

| Phase | Weeks | Focus | Deliverable |
| --- | --- | --- | --- |
| 1 | 1–2 | Foundations | `catalog-service` and `order-service` with Postgres, migrations, tests, CI; Docker Compose stack; traffic generator |
| 2 | 3–4 | Events and data lake | Outbox + Redpanda; bronze ingestion to S3; Terraform for lake buckets |
| 3 | 5–6 | Warehouse | dbt silver and gold models with tests; Dagster schedules; a sales dashboard |
| 4 | 7–8 | Machine learning | Sentiment and forecasting models with MLflow; `ml-service`; baseline vs model comparison |
| 5 | 9 | Recommendations | ALS recommender, offline evaluation, served by `ml-service` |
| 6 | 10–11 | LLM features and RAG | Review insights (batch), `rag-service` with hybrid search, reranking and an eval set |
| 7 | 12–13 | MCP | `shopsense-mcp` with tools and resources, tested with MCP Inspector and VS Code, then over HTTP |
| 8 | 14–15 | Agents | Support agent with refund approval; analytics agent with read-only SQL; agent evals |
| 9 | 16 | Production run and teardown | Full stack on EKS for a demo day, load test, dashboards, postmortem of one injected failure, `terraform destroy` |

Suggested split for two people: one leads services, MCP and agents; the other leads data and ML. Both
review each other's PRs, and both build part of the RAG pipeline.

---

## 7. Budget

| Item | Plan | Expected cost |
| --- | --- | --- |
| AWS | S3 lake (a few GB), ECR, EKS only during sessions, no NAT Gateway, Spot nodes | $30–60 of the $100 credit over 16 weeks |
| Azure OpenAI | Azure for Students or free-account credit; Azure budget alerts; Batch API for bulk work; mini deployment for simple tasks; small eval sets | Covered by Azure credit if usage stays modest; track it weekly in Cost Management |
| Embeddings, reranking, ML training | Open-source models on CPU in Codespaces or CI | $0 |
| Postgres, Redpanda, Dagster, MLflow | Containers in Docker Compose (and EKS for demos) | $0 |
| GitHub | Public repo: free Actions, free Codespaces hours | $0 |

Laptop limits still apply: develop in a Codespace. The full Compose stack may need the 4-core / 16 GB
machine type, which uses free hours twice as fast, so start only the containers a task needs.

---

## 8. Learning outcomes checklist

- [ ] Design and version a REST API; write migrations; test with real databases in containers
- [ ] Publish and consume events reliably (outbox pattern, at-least-once delivery, idempotent consumers)
- [ ] Build a bronze/silver/gold lake with partitioned Parquet on S3
- [ ] Model a warehouse in dbt with tests, docs and lineage; schedule it with Dagster
- [ ] Train, track, compare and serve three kinds of ML models; monitor drift
- [ ] Ship LLM features with structured outputs, evals, and cost tracking
- [ ] Build a RAG pipeline with hybrid search, reranking, citations and measured retrieval quality
- [ ] Build and secure an MCP server; connect it to MCP clients and to our own agents
- [ ] Build tool-using agents with human approval and an evaluation suite
- [ ] Run it all on Kubernetes with CI/CD, GitOps, observability and a teardown plan

---

## 9. Risks and how we handle them

| Risk | Mitigation |
| --- | --- |
| Scope is large | Each phase produces something that works on its own; stretch goals stay optional |
| AWS or Azure costs creep up | AWS budget alerts (already live), Azure budget alerts, EKS only during sessions, batch + caching for LLM jobs |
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
