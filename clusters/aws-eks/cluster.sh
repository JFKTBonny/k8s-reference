#!/usr/bin/env bash
# Create or delete an Amazon EKS cluster with eksctl.
# Prerequisites: aws CLI (authenticated), eksctl, kubectl.
# Usage: ./cluster.sh up | down | status
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-k8s-reference}"
REGION="${REGION:-eu-south-1}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

require() {
  command -v "$1" >/dev/null 2>&1 || { echo "Missing required tool: $1"; exit 1; }
}

render_config() {
  # Substitute name and region into the template.
  sed -e "s/^  name: .*/  name: ${CLUSTER_NAME}/" \
      -e "s/^  region: .*/  region: ${REGION}/" \
      "$SCRIPT_DIR/cluster.yaml"
}

up() {
  require aws
  require eksctl
  require kubectl
  aws sts get-caller-identity >/dev/null || { echo "Not logged in to AWS. Run: aws configure  (or aws sso login)"; exit 1; }

  render_config | eksctl create cluster -f -

  eksctl utils write-kubeconfig --cluster "$CLUSTER_NAME" --region "$REGION"
  kubectl apply -f "$SCRIPT_DIR/storageclass-gp3.yaml"
  kubectl get nodes
  kubectl get storageclass
}

down() {
  require eksctl
  # Delete LoadBalancer Services first so AWS load balancers are not left behind.
  kubectl delete svc --all-namespaces --field-selector spec.type=LoadBalancer --ignore-not-found || true
  render_config | eksctl delete cluster -f - --wait
}

status() {
  eksctl get cluster --name "$CLUSTER_NAME" --region "$REGION"
  eksctl get nodegroup --cluster "$CLUSTER_NAME" --region "$REGION"
}

case "${1:-}" in
  up) up ;;
  down) down ;;
  status) status ;;
  *) echo "Usage: $0 up | down | status"; exit 1 ;;
esac
