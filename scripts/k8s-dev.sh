#!/usr/bin/env bash
# ============================================================
# k8s-dev.sh - local Kubernetes dev helper.
#
# What it does:
#   1. Ensures minikube is running (starts it if not).
#   2. Enables metrics-server (needed for HPA).
#   3. Builds api + redirect images INSIDE minikube's docker daemon
#      (so no registry push needed for local dev).
#   4. helm upgrade --install with values-dev.yaml.
#
# Usage:  ./scripts/k8s-dev.sh
# ============================================================
set -euo pipefail

CHART_DIR="${CHART_DIR:-./helm}"
NAMESPACE="${NAMESPACE:-shortener-dev}"

echo "==> [1/4] Checking minikube..."
if ! command -v minikube >/dev/null 2>&1; then
    echo "ERROR: minikube not installed."
    echo "  Install: https://minikube.sigs.k8s.io/docs/start/"
    exit 1
fi
if ! minikube status >/dev/null 2>&1; then
    echo "    Starting minikube (docker driver, 2 CPU, 4GB RAM)..."
    minikube start --cpus 2 --memory 3072mb --driver=docker --container-runtime=docker
else
    echo "    minikube already running."
fi

echo "==> [2/4] Enabling metrics-server (for HPA)..."
minikube addons enable metrics-server >/dev/null 2>&1 || true

echo "==> [3/4] Building images inside minikube's docker daemon..."
# Point local docker at minikube's docker daemon so images built here
# are visible to minikube pods (pullPolicy: Never in values-dev.yaml).
eval "$(minikube docker-env)"

docker build -t shortener-api:latest      ./api
docker build -t shortener-redirect:latest ./redirect
echo "    Built: shortener-api:latest, shortener-redirect:latest"

echo "==> [4/4] helm upgrade --install..."
helm upgrade --install shortener "${CHART_DIR}" \
    --namespace "${NAMESPACE}" --create-namespace \
    --values "${CHART_DIR}/values-dev.yaml" \
    --wait --timeout 120s

echo ""
echo "==> Done. Access the app:"
echo "    minikube service shortener-nginx -n ${NAMESPACE} --url"
echo "    or open: http://$(minikube ip):30080"
echo ""
echo "    Pods: kubectl -n ${NAMESPACE} get pods"
echo "    Rollback: helm rollback shortener -n ${NAMESPACE}"
