import os
import time

import requests
from flask import Flask, Response, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

app = Flask(__name__)
SERVICE = os.getenv("SERVICE_NAME", "web")
API_URL = os.getenv("API_URL", "http://api:80")

REQS = Counter("http_requests_total", "Total HTTP requests",
               ["service", "method", "endpoint", "status"])
LAT = Histogram("http_request_duration_seconds", "Request latency in seconds",
                ["service", "endpoint"])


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


@app.get("/")
def index():
    return ("<h1>Cloud-Native Kubernetes Deployment Platform</h1>"
            "<p>Served by pod <code>%s</code></p>"
            "<ul><li><a href='/status'>/status</a> (web -> api call)</li>"
            "<li><a href='/api/items'>/api/items</a> (routed by Ingress)</li></ul>"
            % os.getenv("HOSTNAME"))


@app.get("/status")
def status():
    """Calls the api Service over in-cluster DNS."""
    try:
        r = requests.get(f"{API_URL}/api/info", timeout=2)
        return jsonify(web_pod=os.getenv("HOSTNAME"), api=r.json())
    except requests.RequestException as e:
        return jsonify(error=str(e)), 502


@app.get("/healthz")
def healthz():
    return jsonify(status="alive")


@app.get("/readyz")
def readyz():
    return jsonify(status="ready")


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
