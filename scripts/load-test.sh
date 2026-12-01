#!/usr/bin/env bash
# Generates CPU load on the api so the HPA scales it out. Ctrl+C to stop, then watch scale-down.
set -euo pipefail
N=${1:-3}
trap 'kubectl -n production delete pod -l run=loadgen --ignore-not-found --wait=false; exit 0' INT TERM
for i in $(seq 1 "$N"); do
  kubectl -n production run "loadgen-$i" --labels run=loadgen --image=busybox:1.36 --restart=Never -- \
    /bin/sh -c 'while true; do wget -q -O- "http://api:80/api/load?ms=200" >/dev/null; done'
done
echo "Watching HPA (Ctrl+C to stop load)..."
kubectl -n production get hpa -w
