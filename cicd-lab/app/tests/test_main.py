"""Testes unitários da demo-app (executados no Bamboo e enviados ao SonarQube)."""

from fastapi.testclient import TestClient

from src.main import app, compute_sum

client = TestClient(app)


def test_healthz() -> None:
    response = client.get("/healthz")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_readyz() -> None:
    response = client.get("/readyz")
    assert response.status_code == 200
    assert response.json() == {"status": "ready"}


def test_index_renders_html() -> None:
    response = client.get("/")
    assert response.status_code == 200
    assert "text/html" in response.headers["content-type"]
    assert "demo-app" in response.text
    assert "Argo CD" in response.text


def test_api_info() -> None:
    response = client.get("/api/info")
    assert response.status_code == 200
    payload = response.json()
    assert payload["app"] == "demo-app"
    assert "version" in payload
    assert "environment" in payload
    assert "commit" in payload


def test_api_sum_ok() -> None:
    response = client.get("/api/sum", params={"a": 12.5, "b": 7.5})
    assert response.status_code == 200
    assert response.json()["result"] == 20.0


def test_api_sum_out_of_range() -> None:
    response = client.get("/api/sum", params={"a": 1e12, "b": 1})
    assert response.status_code == 400


def test_compute_sum_rounding() -> None:
    assert compute_sum(0.1, 0.2) == 0.3
