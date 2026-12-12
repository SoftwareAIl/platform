"""Product catalog API.

Storage is in-memory for now; it is replaced by PostgreSQL in a later step.
"""

import os
from threading import Lock

from fastapi import FastAPI, HTTPException, status
from prometheus_fastapi_instrumentator import Instrumentator
from pydantic import BaseModel, Field

from product_service import __version__


class ProductIn(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    price: float = Field(gt=0)
    stock: int = Field(default=0, ge=0)


class Product(ProductIn):
    id: int


class ProductStore:
    """Thread-safe in-memory store."""

    def __init__(self) -> None:
        self._items: dict[int, Product] = {}
        self._next_id = 1
        self._lock = Lock()

    def list(self) -> list[Product]:
        return list(self._items.values())

    def get(self, product_id: int) -> Product | None:
        return self._items.get(product_id)

    def add(self, data: ProductIn) -> Product:
        with self._lock:
            product = Product(id=self._next_id, **data.model_dump())
            self._items[product.id] = product
            self._next_id += 1
            return product

    def delete(self, product_id: int) -> bool:
        with self._lock:
            return self._items.pop(product_id, None) is not None


def create_app() -> FastAPI:
    app = FastAPI(title="product-service", version=__version__)
    store = ProductStore()

    # Exposes /metrics for Prometheus (used in the monitoring step).
    Instrumentator().instrument(app).expose(app, include_in_schema=False)

    @app.get("/health/live", tags=["health"])
    def live() -> dict[str, str]:
        """Kubernetes liveness probe: is the process alive?"""
        return {"status": "ok"}

    @app.get("/health/ready", tags=["health"])
    def ready() -> dict[str, str]:
        """Kubernetes readiness probe: can it serve traffic?"""
        return {"status": "ready"}

    @app.get("/version", tags=["meta"])
    def version() -> dict[str, str]:
        return {
            "version": __version__,
            "commit": os.getenv("GIT_SHA", "unknown"),
            "environment": os.getenv("APP_ENV", "local"),
        }

    @app.get("/products", response_model=list[Product], tags=["products"])
    def list_products() -> list[Product]:
        return store.list()

    @app.get("/products/{product_id}", response_model=Product, tags=["products"])
    def get_product(product_id: int) -> Product:
        product = store.get(product_id)
        if product is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Product not found")
        return product

    @app.post(
        "/products",
        response_model=Product,
        status_code=status.HTTP_201_CREATED,
        tags=["products"],
    )
    def create_product(data: ProductIn) -> Product:
        return store.add(data)

    @app.delete(
        "/products/{product_id}",
        status_code=status.HTTP_204_NO_CONTENT,
        tags=["products"],
    )
    def delete_product(product_id: int) -> None:
        if not store.delete(product_id):
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Product not found")

    return app


app = create_app()
