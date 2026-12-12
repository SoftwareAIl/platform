import pytest
from fastapi.testclient import TestClient

from product_service.main import create_app


@pytest.fixture
def client() -> TestClient:
    # Fresh app (and empty store) for every test.
    return TestClient(create_app())


def test_liveness(client: TestClient) -> None:
    resp = client.get("/health/live")
    assert resp.status_code == 200
    assert resp.json() == {"status": "ok"}


def test_readiness(client: TestClient) -> None:
    assert client.get("/health/ready").status_code == 200


def test_version_reports_commit(client: TestClient, monkeypatch) -> None:
    monkeypatch.setenv("GIT_SHA", "abc123")
    assert client.get("/version").json()["commit"] == "abc123"


def test_create_and_get_product(client: TestClient) -> None:
    resp = client.post("/products", json={"name": "Laptop", "price": 999.0, "stock": 5})
    assert resp.status_code == 201
    product = resp.json()
    assert product["id"] == 1

    resp = client.get(f"/products/{product['id']}")
    assert resp.status_code == 200
    assert resp.json()["name"] == "Laptop"


def test_list_products(client: TestClient) -> None:
    client.post("/products", json={"name": "A", "price": 1})
    client.post("/products", json={"name": "B", "price": 2})
    assert [p["name"] for p in client.get("/products").json()] == ["A", "B"]


def test_get_missing_product_returns_404(client: TestClient) -> None:
    assert client.get("/products/999").status_code == 404


@pytest.mark.parametrize(
    "payload",
    [
        {"name": "", "price": 10},
        {"name": "X", "price": 0},
        {"name": "X", "price": 10, "stock": -1},
    ],
)
def test_invalid_product_rejected(client: TestClient, payload: dict) -> None:
    assert client.post("/products", json=payload).status_code == 422


def test_delete_product(client: TestClient) -> None:
    pid = client.post("/products", json={"name": "A", "price": 1}).json()["id"]
    assert client.delete(f"/products/{pid}").status_code == 204
    assert client.delete(f"/products/{pid}").status_code == 404


def test_metrics_exposed(client: TestClient) -> None:
    client.get("/health/live")
    resp = client.get("/metrics")
    assert resp.status_code == 200
    assert "http_requests_total" in resp.text
