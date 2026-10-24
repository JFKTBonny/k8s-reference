#!/usr/bin/env bash
# Create or delete a local kind cluster.
# Usage: ./cluster.sh up | down | status
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-dev}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

require() {
  command -v "$1" >/dev/null 2>&1 || { echo "Missing required tool: $1"; exit 1; }
}

up() {
  require docker
  require kind
  require kubectl
  if kind get clusters | grep -qx "$CLUSTER_NAME"; then
    echo "Cluster '$CLUSTER_NAME' already exists."
  else
    kind create cluster --name "$CLUSTER_NAME" --config "$SCRIPT_DIR/kind-config.yaml" --wait 120s
  fi
  kubectl cluster-info --context "kind-$CLUSTER_NAME"
  kubectl get nodes
}

down() {
  require kind
  kind delete cluster --name "$CLUSTER_NAME"
}

status() {
  kind get clusters
  kubectl get nodes --context "kind-$CLUSTER_NAME"
}

case "${1:-}" in
  up) up ;;
  down) down ;;
  status) status ;;
  *) echo "Usage: $0 up | down | status"; exit 1 ;;
esac
