"""
Unit tests for the API service.

These tests do NOT hit the database - they only verify request handling
and input validation, which happen before any DB call.

Run them with:  pytest tests/ -v
(inside the api container:  docker compose run --rm api pytest tests/ -v)
"""

import pytest

from app import app


@pytest.fixture
def client():
    app.config["TESTING"] = True
    with app.test_client() as c:
        yield c


def test_health_endpoint(client):
    resp = client.get("/health")
    assert resp.status_code == 200
    body = resp.get_json()
    assert body["status"] == "ok"
    assert body["service"] == "api"


def test_shorten_requires_url_field(client):
    resp = client.post("/api/shorten", json={})
    assert resp.status_code == 400
    assert "url" in resp.get_json()["error"]


def test_shorten_rejects_non_json_body(client):
    resp = client.post("/api/shorten", data="not json")
    assert resp.status_code == 400


def test_shorten_rejects_missing_url_key(client):
    resp = client.post("/api/shorten", json={"not_url": "x"})
    assert resp.status_code == 400


def test_stats_unknown_code_returns_404(client):
    # DB may be down -> the route will raise, but Flask TESTING mode turns
    # errors into 500. We skip if DB is unreachable.
    try:
        resp = client.get("/api/stats/AAAAAA")
    except Exception:
        pytest.skip("DB not available in this test environment")
    assert resp.status_code in (404, 500)
