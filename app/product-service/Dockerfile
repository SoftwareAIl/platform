# ---------- Stage 1: build dependencies ----------
FROM python:3.13-slim AS builder

ENV PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1
WORKDIR /build

COPY requirements.txt .
RUN pip install --prefix=/install -r requirements.txt

# ---------- Stage 2: small runtime image ----------
FROM python:3.13-slim

# Image metadata (OCI labels)
LABEL org.opencontainers.image.source="https://github.com/SoftwareAIl/platform" \
      org.opencontainers.image.title="product-service"

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PYTHONPATH=/app/src

# Apply OS security patches (base images lag behind Debian security fixes).
RUN apt-get update \
 && apt-get upgrade -y --no-install-recommends \
 && rm -rf /var/lib/apt/lists/*

# Run as a non-root user (security best practice)
RUN groupadd --system --gid 10001 app \
 && useradd --system --uid 10001 --gid app --no-create-home app

WORKDIR /app
COPY --from=builder /install /usr/local
COPY src/ ./src/

ARG GIT_SHA=unknown
ENV GIT_SHA=${GIT_SHA}

USER 10001
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health/live').status==200 else 1)"

CMD ["uvicorn", "product_service.main:app", "--host", "0.0.0.0", "--port", "8000"]
