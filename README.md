# Cloud-Native Kubernetes Deployment Platform

Microservices on Kubernetes (Minikube) packaged as a **reusable Helm chart**, with **Ingress routing**,
**ConfigMaps/Secrets**, **Horizontal Pod Autoscaling**, **liveness/readiness probes**,
**GitHub Actions CI/CD → Docker Hub**, and **Prometheus + Grafana** observability.

```
                 platform.local
                       │
              ┌────────▼────────┐
              │ NGINX Ingress   │   /api → api     / → web
              └───┬─────────┬───┘
         ┌────────▼───┐ ┌───▼────────┐
         │ web (2-5)  │→│ api (2-6)  │   each = Deployment + Service + HPA
         └────────────┘ └────────────┘   config ← ConfigMap, API_KEY ← Secret
                 ▲ /metrics (ServiceMonitor)
         Prometheus ──► Grafana dashboard + alert rules
```

## Repo layout
| Path | What |
|---|---|
| `services/api`, `services/web` | Flask microservices (health, readiness, `/metrics`, CPU-burn endpoint for HPA demo) |
| `charts/microservice` | One reusable chart: Deployment, Service, Ingress, ConfigMap, Secret, HPA, ServiceMonitor |
| `deploy/values-*-prod.yaml` | Per-service production values (same chart, deployed twice) |
| `monitoring/` | kube-prometheus-stack values, Grafana dashboard, Prometheus alert rules |
| `.github/workflows/ci-cd.yml` | test → lint → build/push to Docker Hub → deploy + smoke test on ephemeral Minikube |
| `scripts/` | `setup.sh`, `load-test.sh`, `teardown.sh` |

## Quick start (local, ~10 min)
Prereqs: Docker, Minikube, kubectl, Helm 3.
```bash
make setup                      # Minikube + ingress + metrics-server + monitoring + both services
curl -H "Host: platform.local" http://$(minikube ip)/status
curl -H "Host: platform.local" http://$(minikube ip)/api/items
```
Docker driver on macOS/Windows: run `minikube tunnel` and curl `http://127.0.0.1` instead.
To use `http://platform.local` in a browser: `echo "$(minikube ip) platform.local" | sudo tee -a /etc/hosts`.

## The blueprint commands
```bash
helm upgrade --install api ./charts/microservice -f deploy/values-api-prod.yaml -n production --create-namespace
kubectl get hpa,ingress,pods -n production
# Metrics scraped by Prometheus & visualized in Grafana
```

## Demo: autoscaling
```bash
make load                      # in one terminal: 3 load generators hit /api/load
kubectl get hpa,pods -n production -w   # api scales 2 → up to 6; Ctrl+C the load and watch it scale back
```

## Demo: observability
```bash
make grafana                   # http://localhost:3000  (admin / admin) → dashboard "K8s Platform Overview"
kubectl -n monitoring port-forward svc/monitoring-prometheus-kube-prom-prometheus 9090  # Prometheus UI
```
Dashboard panels: request rate, p95 latency, HPA replica count, CPU/memory per pod, 5xx ratio.
Alerts: high error rate, high p95 latency, HPA maxed out.

## Docker Hub + GitHub Actions
1. Create a Docker Hub access token.
2. In GitHub → Settings → Secrets → Actions add: `DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN`, `API_KEY`.
3. Push to `main`. The pipeline tests, lints the chart, builds and pushes both images tagged with the commit SHA,
   then spins up Minikube on the runner, deploys with Helm and curls the endpoints through the Ingress.

Deploy to your own Minikube from Docker Hub images:
```bash
make push deploy DOCKERUSER=<your-user> TAG=latest API_KEY=<secret>
```

## Design notes (good interview talking points)
- **One chart, many services**: `fullnameOverride` + per-service values files avoid copy-pasted manifests.
- **Zero-downtime rollouts**: `maxUnavailable: 0`, readiness probes, and `--atomic` rollback on failed upgrades.
- **Config changes roll pods**: checksum annotations on the Deployment hash the ConfigMap/Secret.
- **HPA needs resource requests + metrics-server**; scale-down stabilization window is 60s.
- **Secrets**: injected at deploy time (`--set` / GitHub Secrets), never committed. For production use
  Sealed Secrets / External Secrets instead of plain Kubernetes Secrets.
- **Metrics**: gunicorn runs 1 worker + threads so `prometheus_client` counters stay consistent per pod.

## Cleanup
`make teardown && minikube delete`
