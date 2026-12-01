#!/usr/bin/env bash
# One-shot local setup: Minikube + ingress + metrics-server + monitoring + both services
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> Starting Minikube"
minikube status >/dev/null 2>&1 || minikube start --cpus=4 --memory=6144
minikube addons enable ingress
minikube addons enable metrics-server   # required for HPA
kubectl -n ingress-nginx wait --for=condition=ready pod \
  -l app.kubernetes.io/component=controller --timeout=180s

echo "==> Installing Prometheus + Grafana (kube-prometheus-stack)"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo update >/dev/null
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace -f monitoring/values-monitoring.yaml --wait --timeout 30m
kubectl apply -f monitoring/grafana-dashboard.yaml -f monitoring/alerts.yaml

echo "==> Building images inside Minikube's Docker daemon"
minikube image build -t k8s-platform-api:local services/api
minikube image build -t k8s-platform-web:local services/web

echo "==> Deploying Helm releases to namespace 'production'"
for svc in api web; do
  EXTRA=()
  [ "$svc" = "api" ] && EXTRA=(--set secret.data.API_KEY="${API_KEY:-local-dev-key}")
  helm upgrade --install "$svc" ./charts/microservice \
    -f "deploy/values-${svc}-prod.yaml" \
    --set image.repository="k8s-platform-${svc}" --set image.tag=local \
    --set image.pullPolicy=Never "${EXTRA[@]}" \
    -n production --create-namespace --atomic --timeout 3m
done

kubectl get hpa,ingress,pods -n production
cat <<MSG

Done. Test routing without editing /etc/hosts:
  curl -H "Host: platform.local" http://\$(minikube ip)/status
  curl -H "Host: platform.local" http://\$(minikube ip)/api/items
(Docker driver on macOS/Windows: run 'minikube tunnel' and use http://127.0.0.1 instead.)

Grafana:  kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80   (admin / admin)
Load/HPA: ./scripts/load-test.sh
MSG
