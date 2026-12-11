# Tools around kubectl

Install these as you need them. Each line says what it saves you.

## Daily use

| Tool | What it does | Install |
| --- | --- | --- |
| **k9s** | Terminal UI: browse, logs, exec, port-forward, delete with keystrokes | `brew install k9s` |
| **kubectx / kubens** | Switch context / namespace in one word (`kubectx prod`, `kubens demo`) | `brew install kubectx` |
| **stern** | Tail logs from many pods at once, colour-coded, by regex | `brew install stern` |
| **kube-ps1** or **starship** | Shows the current context and namespace in your prompt | `brew install kube-ps1` |
| **krew** | Plugin manager for kubectl | https://krew.sigs.k8s.io |
| **jq / yq** | Slice JSON / YAML output | `brew install jq yq` |

```bash
stern web -n demo --since 10m          # all pods whose name matches "web"
stern -l app=web --container web -o raw
k9s -n demo                            # ":" then a kind (pods, deploy, svc); "/" to filter; "?" for help
```

### Useful krew plugins

```bash
kubectl krew install neat tree view-secret who-can node-shell ctx ns
kubectl neat get pod web-abc -o yaml      # strips status and managed fields: clean YAML to copy
kubectl tree deployment web               # Deployment -> ReplicaSet -> Pods ownership tree
kubectl view-secret db-creds password     # decodes for you
kubectl who-can delete pods -n demo       # reverse RBAC lookup
```

## Building and packaging manifests

| Tool | Use it when |
| --- | --- |
| **Kustomize** (built into kubectl: `-k`) | Same app, small per-environment differences. No templating. See `apps/web/` |
| **Helm** | Installing third-party software, or shipping your app to others with many options |
| **Helmfile** | Many Helm releases declared in one file |

```bash
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm repo update
helm search repo metrics-server
helm show values metrics-server/metrics-server > values.yaml   # every setting, with defaults
helm install ms metrics-server/metrics-server -n monitoring --create-namespace -f values.yaml
helm upgrade --install ms metrics-server/metrics-server -n monitoring -f values.yaml   # idempotent: use this in CI
helm template ms metrics-server/metrics-server -f values.yaml # render YAML without installing
helm list -A
helm history ms -n monitoring
helm rollback ms 1 -n monitoring
helm get values ms -n monitoring                              # what you set
helm get manifest ms -n monitoring                            # what was applied
helm uninstall ms -n monitoring
# Charts published to OCI registries need no "repo add":
helm show chart oci://ghcr.io/nginx/charts/nginx-gateway-fabric
```

Kustomize can render Helm charts too (`helmCharts:` in `kustomization.yaml`, with `kubectl kustomize --enable-helm`).

## Validation and policy (CI)

| Tool | Checks |
| --- | --- |
| **kubeconform** | Schema: is this valid Kubernetes YAML? (used by `make validate`) |
| **kube-linter** / **Polaris** | Best practices: probes, resources, non-root, ... |
| **Trivy** | Image CVEs, misconfigurations in manifests, secrets in files |
| **Kyverno** / **OPA Gatekeeper** | In-cluster policy: reject or mutate objects that break your rules |
| **pluto** / **kubent** | Deprecated or removed API versions before an upgrade |
| **yamllint** | YAML syntax and style |

```bash
kube-linter lint manifests/
trivy config manifests/
trivy image nginx:1.27
pluto detect-files -d manifests/
```

## GitOps and delivery

| Tool | Model |
| --- | --- |
| **Argo CD** | Watches Git, syncs to the cluster, UI shows drift and history |
| **Flux** | Same idea, CLI and CRD driven, no UI by default |
| **Argo Rollouts** / **Flagger** | Canary and blue/green with automatic analysis and rollback |

## Local development loops

| Tool | Use |
| --- | --- |
| **kind** / **minikube** / **k3d** | Local clusters (see `clusters/local/`) |
| **Skaffold** / **Tilt** | Rebuild image and redeploy on every file save |
| `kind load docker-image my-app:dev` | Use a local image in kind without a registry |

## Cluster add-ons you'll meet everywhere

| Add-on | Job |
| --- | --- |
| **metrics-server** | `kubectl top`, HPA on CPU/memory |
| **cert-manager** | Issues and renews TLS certificates (Let's Encrypt and others) |
| **external-dns** | Creates DNS records for Gateways, Ingresses and Services |
| **External Secrets Operator** | Syncs secrets from Vault, AWS/GCP/Azure secret managers |
| **Cluster Autoscaler** / **Karpenter** | Adds and removes nodes based on Pending pods |
| **KEDA** | Scales on events: queue length, Kafka lag, cron, down to zero |
| **kube-prometheus-stack** | Prometheus, Alertmanager, Grafana, node-exporter, dashboards |
| **Velero** | Backup and restore of cluster objects and volumes |

## Learning resources

- Official docs and tasks: https://kubernetes.io/docs/
- API reference for every field: https://kubernetes.io/docs/reference/kubernetes-api/
- Kubernetes the Hard Way (build a cluster by hand): https://github.com/kelseyhightower/kubernetes-the-hard-way
- Killercoda free interactive labs: https://killercoda.com
- Certifications: CKAD (developer), CKA (administrator), CKS (security). All are hands-on, terminal-based exams; `docs/exercises.md` drills the same skills.
