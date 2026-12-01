#!/usr/bin/env bash
helm uninstall web api -n production 2>/dev/null || true
helm uninstall monitoring -n monitoring 2>/dev/null || true
kubectl delete ns production monitoring --ignore-not-found
