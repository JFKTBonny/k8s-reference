#!/usr/bin/env bash
# Create or delete a local minikube cluster.
# Usage: ./cluster.sh up | down | status
set -euo pipefail

PROFILE="${PROFILE:-dev}"
CPUS="${CPUS:-4}"
MEMORY="${MEMORY:-8g}"
NODES="${NODES:-1}"
DRIVER="${DRIVER:-docker}"   # docker | podman | hyperkit | qemu | virtualbox

require() {
  command -v "$1" >/dev/null 2>&1 || { echo "Missing required tool: $1"; exit 1; }
}

up() {
  require minikube
  require kubectl
  minikube start \
    --profile "$PROFILE" \
    --driver "$DRIVER" \
    --cpus "$CPUS" \
    --memory "$MEMORY" \
    --nodes "$NODES"
  minikube addons enable metrics-server --profile "$PROFILE"
  kubectl get nodes
  echo
  echo "Tip: 'minikube tunnel --profile $PROFILE' gives LoadBalancer Services an IP."
  echo "Tip: 'minikube service <svc> --profile $PROFILE' opens a Service in the browser."
}

down() {
  require minikube
  minikube delete --profile "$PROFILE"
}

status() {
  minikube status --profile "$PROFILE"
}

case "${1:-}" in
  up) up ;;
  down) down ;;
  status) status ;;
  *) echo "Usage: $0 up | down | status"; exit 1 ;;
esac
