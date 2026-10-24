#!/usr/bin/env bash
# Install cluster addons on the current kubectl context.
# Usage: ./install.sh all | metrics | gateway
#   LOCAL=true  -> settings for kind/minikube (insecure kubelet TLS, NodePort gateway)
# Prerequisites: kubectl, helm.
set -euo pipefail

LOCAL="${LOCAL:-false}"
GATEWAY_API_VERSION="${GATEWAY_API_VERSION:-v1.4.0}"

require() {
  command -v "$1" >/dev/null 2>&1 || { echo "Missing required tool: $1"; exit 1; }
}

install_metrics() {
  require kubectl
  echo ">> metrics-server"
  kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
  if [ "$LOCAL" = "true" ]; then
    # Local clusters use self-signed kubelet certificates.
    kubectl -n kube-system patch deployment metrics-server --type=json \
      -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
  fi
  kubectl -n kube-system rollout status deployment/metrics-server --timeout=180s
}

install_gateway() {
  require kubectl
  require helm
  echo ">> Gateway API CRDs ${GATEWAY_API_VERSION}"
  kubectl apply -f "https://github.com/kubernetes-sigs/gateway-api/releases/download/${GATEWAY_API_VERSION}/standard-install.yaml"

  echo ">> NGINX Gateway Fabric (GatewayClass: nginx)"
  local extra=()
  if [ "$LOCAL" = "true" ]; then
    extra+=(--set nginx.service.type=NodePort)
  fi
  helm upgrade --install ngf oci://ghcr.io/nginx/charts/nginx-gateway-fabric \
    --namespace nginx-gateway --create-namespace \
    --wait ${extra[@]+"${extra[@]}"}
  kubectl get gatewayclass
}

case "${1:-}" in
  all) install_metrics; install_gateway ;;
  metrics) install_metrics ;;
  gateway) install_gateway ;;
  *) echo "Usage: $0 all | metrics | gateway"; exit 1 ;;
esac
