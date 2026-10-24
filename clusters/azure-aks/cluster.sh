#!/usr/bin/env bash
# Create or delete an Azure AKS cluster.
# Prerequisites: az CLI (logged in), kubectl.
# Usage: ./cluster.sh up | down | status
set -euo pipefail

CLUSTER_NAME="${CLUSTER_NAME:-k8s-reference}"
RESOURCE_GROUP="${RESOURCE_GROUP:-rg-${CLUSTER_NAME}}"
LOCATION="${LOCATION:-italynorth}"
NODE_SIZE="${NODE_SIZE:-Standard_D4s_v5}"
NODE_COUNT="${NODE_COUNT:-2}"

require() {
  command -v "$1" >/dev/null 2>&1 || { echo "Missing required tool: $1"; exit 1; }
}

up() {
  require az
  require kubectl
  az account show >/dev/null || { echo "Not logged in. Run: az login"; exit 1; }

  az group create --name "$RESOURCE_GROUP" --location "$LOCATION" --output table

  az aks create \
    --resource-group "$RESOURCE_GROUP" \
    --name "$CLUSTER_NAME" \
    --location "$LOCATION" \
    --node-count "$NODE_COUNT" \
    --node-vm-size "$NODE_SIZE" \
    --enable-cluster-autoscaler --min-count 2 --max-count 4 \
    --network-plugin azure --network-plugin-mode overlay \
    --enable-managed-identity \
    --enable-oidc-issuer --enable-workload-identity \
    --generate-ssh-keys \
    --output table

  az aks get-credentials --resource-group "$RESOURCE_GROUP" --name "$CLUSTER_NAME" --overwrite-existing
  kubectl get nodes
}

down() {
  require az
  # Deleting the resource group removes the cluster and everything created for it.
  az group delete --name "$RESOURCE_GROUP" --yes --no-wait
  echo "Deletion started for resource group $RESOURCE_GROUP (runs in background)."
}

status() {
  az aks show --resource-group "$RESOURCE_GROUP" --name "$CLUSTER_NAME" \
    --query "{name:name, state:provisioningState, version:kubernetesVersion, power:powerState.code}" \
    --output table
}

case "${1:-}" in
  up) up ;;
  down) down ;;
  status) status ;;
  stop) az aks stop --resource-group "$RESOURCE_GROUP" --name "$CLUSTER_NAME" ;;
  start) az aks start --resource-group "$RESOURCE_GROUP" --name "$CLUSTER_NAME" ;;
  *) echo "Usage: $0 up | down | status | stop | start"; exit 1 ;;
esac
