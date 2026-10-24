#!/usr/bin/env bash
# Create or delete a Google GKE cluster.
# Prerequisites: gcloud CLI (authenticated, project set), kubectl, gke-gcloud-auth-plugin.
# Usage: ./cluster.sh up | down | status
#   MODE=standard  (default) - you manage node pools
#   MODE=autopilot           - Google manages nodes, billed per pod
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-k8s-reference}"
REGION="${REGION:-europe-west8}"           # Milan
MODE="${MODE:-standard}"
MACHINE_TYPE="${MACHINE_TYPE:-e2-standard-4}"
NODES_PER_ZONE="${NODES_PER_ZONE:-1}"      # regional cluster = 3 zones -> 3 nodes
PROJECT="${PROJECT:-$(gcloud config get-value project 2>/dev/null)}"

require() {
  command -v "$1" >/dev/null 2>&1 || { echo "Missing required tool: $1"; exit 1; }
}

up() {
  require gcloud
  require kubectl
  [ -n "$PROJECT" ] || { echo "No project set. Run: gcloud config set project <id>"; exit 1; }

  gcloud components install gke-gcloud-auth-plugin --quiet 2>/dev/null || \
    echo "Install gke-gcloud-auth-plugin with your package manager if the command above failed."

  gcloud services enable container.googleapis.com --project "$PROJECT"

  if [ "$MODE" = "autopilot" ]; then
    gcloud container clusters create-auto "$CLUSTER_NAME" \
      --project "$PROJECT" \
      --region "$REGION" \
      --release-channel regular
  else
    gcloud container clusters create "$CLUSTER_NAME" \
      --project "$PROJECT" \
      --region "$REGION" \
      --release-channel regular \
      --machine-type "$MACHINE_TYPE" \
      --num-nodes "$NODES_PER_ZONE" \
      --enable-autoscaling --min-nodes 1 --max-nodes 3 \
      --gateway-api standard \
      --workload-pool "${PROJECT}.svc.id.goog"
  fi

  gcloud container clusters get-credentials "$CLUSTER_NAME" --region "$REGION" --project "$PROJECT"
  kubectl get nodes
}

down() {
  require gcloud
  kubectl delete svc --all-namespaces --field-selector spec.type=LoadBalancer --ignore-not-found || true
  gcloud container clusters delete "$CLUSTER_NAME" --region "$REGION" --project "$PROJECT" --quiet
}

status() {
  gcloud container clusters describe "$CLUSTER_NAME" --region "$REGION" --project "$PROJECT" \
    --format="table(name,status,currentMasterVersion,currentNodeCount)"
}

case "${1:-}" in
  up) up ;;
  down) down ;;
  status) status ;;
  *) echo "Usage: $0 up | down | status"; exit 1 ;;
esac
