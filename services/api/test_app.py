from app import app


def test_health_and_ready():
    c = app.test_client()
    assert c.get("/healthz").status_code == 200
    assert c.get("/readyz").status_code == 200


def test_items():
    r = app.test_client().get("/api/items")
    assert r.status_code == 200 and len(r.get_json()) == 3


def test_metrics_exposed():
    c = app.test_client()
    c.get("/api/items")
    assert b"http_requests_total" in c.get("/metrics").data
