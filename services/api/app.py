import os
import time

from flask import Flask, Response, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

app = Flask(__name__)
SERVICE = os.getenv("SERVICE_NAME", "api")

REQS = Counter("http_requests_total", "Total HTTP requests",
               ["service", "method", "endpoint", "status"])
LAT = Histogram("http_request_duration_seconds", "Request latency in seconds",
                ["service", "endpoint"])

ITEMS = [{"id": 1, "name": "pod"}, {"id": 2, "name": "service"}, {"id": 3, "name": "ingress"}]


@app.before_request
def _start():
    request._t0 = time.perf_counter()


@app.after_request
def _record(resp):
    endpoint = request.url_rule.rule if request.url_rule else "unmatched"
    if endpoint != "/metrics":
        REQS.labels(SERVICE, request.method, endpoint, resp.status_code).inc()
        LAT.labels(SERVICE, endpoint).observe(time.perf_counter() - request._t0)
    return resp


@app.get("/healthz")  # liveness probe
def healthz():
    return jsonify(status="alive")


@app.get("/readyz")  # readiness probe
def readyz():
    return jsonify(status="ready")


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


@app.get("/api/items")
def items():
    return jsonify(ITEMS)


@app.get("/api/info")
def info():
    # Values come from the ConfigMap (APP_ENV, LOG_LEVEL) and the Secret (API_KEY).
    return jsonify(service=SERVICE,
                   pod=os.getenv("HOSTNAME"),
                   app_env=os.getenv("APP_ENV", "unset"),
                   log_level=os.getenv("LOG_LEVEL", "unset"),
                   api_key_configured=bool(os.getenv("API_KEY")))


@app.get("/api/load")
def load():
    """CPU burner used to demo the HPA: /api/load?ms=200"""
    ms = min(int(request.args.get("ms", 100)), 2000)
    end = time.perf_counter() + ms / 1000
    while time.perf_counter() < end:
        sum(i * i for i in range(1000))
    return jsonify(burned_ms=ms, pod=os.getenv("HOSTNAME"))


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
