# product-service

Product catalog REST API (FastAPI).

| Endpoint | Purpose |
|---|---|
| `GET /health/live` | Liveness probe |
| `GET /health/ready` | Readiness probe |
| `GET /version` | Version, git commit, environment |
| `GET /metrics` | Prometheus metrics |
| `GET/POST /products`, `GET/DELETE /products/{id}` | Product CRUD |
| `GET /docs` | Swagger UI |

## Run tests (laptop or Codespace)

```bash
cd app/product-service
python -m venv .venv
# Windows: .venv\Scripts\activate   |   Linux/Codespaces: source .venv/bin/activate
pip install -r requirements-dev.txt
ruff check . && ruff format --check .
pytest
```

## Run locally

```bash
PYTHONPATH=src uvicorn product_service.main:app --reload
# open http://127.0.0.1:8000/docs
```

## Docker (Codespace — needs Docker)

```bash
docker build -t product-service .
docker run --rm -p 8000:8000 product-service
```
