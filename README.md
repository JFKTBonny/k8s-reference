# Kubernetes Reference Repo

Copy-paste Kubernetes examples, cluster setup for local and cloud, and a deployable sample app.

## Repository layout

```
k8s-reference/
├── README.md
├── Makefile                      # shortcuts: make kind-up, make deploy-dev, make validate
├── .gitignore
├── .github/workflows/
│   └── validate.yaml             # CI: validates every manifest on push/PR
├── clusters/                     # HOW TO CREATE A CLUSTER
│   ├── README.md
│   ├── local/
│   │   ├── kind/                 # Kubernetes in Docker (recommended locally)
│   │   └── minikube/
│   ├── aws-eks/                  # Amazon EKS via eksctl
│   ├── gcp-gke/                  # Google GKE via gcloud
│   ├── azure-aks/                # Azure AKS via az
│   └── addons/                   # metrics-server + Gateway API controller
├── objects/                      # ONE FILE PER OBJECT KIND (pod.yaml, daemonset.yaml, ...)
├── manifests/                    # LEARNING EXAMPLES, one concept per folder, each with a README
│   ├── 00-namespace/
│   ├── 01-config/
│   ├── 02-workloads/
│   ├── 03-networking/
│   ├── 04-storage/
│   ├── 05-scaling/
│   ├── 06-jobs/
│   ├── 07-rbac/
│   ├── 08-security/
│   └── 09-scheduling/
├── apps/
│   └── web/                      # REAL APP LAYOUT with Kustomize
│       ├── base/
│       └── overlays/
│           ├── dev/
│           └── prod/
├── docs/                         # REFERENCE AND PRACTICE
│   ├── kubectl-cheatsheet.md
│   ├── troubleshooting.md
│   ├── production-checklist.md
│   ├── tips-and-gotchas.md
│   ├── tools.md
│   └── exercises.md
└── tools/
    └── k8s-aliases.sh            # source it: kubectl aliases and helper functions
```

**Why this split**

- `clusters/` is infrastructure: run once per environment.
- `objects/` is a reference: one complete manifest per Kubernetes kind.
- `manifests/` is for learning: apply one file at a time and observe.
- `apps/` is how you ship real software: one base, small per-environment overlays.

## Quick start (local)

Requires Docker, `kubectl`, `kind` and `helm`.

```bash
git clone https://github.com/<you>/k8s-reference.git
cd k8s-reference

./clusters/local/kind/cluster.sh up
LOCAL=true ./clusters/addons/install.sh all

kubectl apply -k apps/web/overlays/dev
kubectl -n demo-dev get pods,svc
kubectl -n demo-dev port-forward svc/web 8080:80
# open http://localhost:8080
```

Clean up:

```bash
./clusters/local/kind/cluster.sh down
```

## Trying the learning examples

Start with [`manifests/README.md`](manifests/README.md): it explains how Kubernetes provisions any object. Each folder's README covers its objects' role, provisioning, key fields and common mistakes.

```bash
kubectl apply -f manifests/00-namespace/
kubectl config set-context --current --namespace=demo

kubectl apply -f manifests/02-workloads/deployment.yaml
kubectl apply -f manifests/03-networking/service-clusterip.yaml
kubectl get pods,svc
```

## Docs: where to look

| I want to... | Read |
| --- | --- |
| Find the right kubectl command | [`docs/kubectl-cheatsheet.md`](docs/kubectl-cheatsheet.md) |
| Fix a pod that's Pending, crashing or not getting traffic | [`docs/troubleshooting.md`](docs/troubleshooting.md) |
| Check a workload is ready for production | [`docs/production-checklist.md`](docs/production-checklist.md) |
| Avoid the classic traps | [`docs/tips-and-gotchas.md`](docs/tips-and-gotchas.md) |
| Pick tools: k9s, stern, Helm, Argo CD, kube-linter... | [`docs/tools.md`](docs/tools.md) |
| Practise (CKAD/CKA-style drills with solutions) | [`docs/exercises.md`](docs/exercises.md) |
| Type less | `source tools/k8s-aliases.sh`, then `khelp` |

## Conventions

- One resource kind per file; file name = what it is (`deployment.yaml`, `service-nodeport.yaml`).
- Every workload carries the label `app: <name>`.
- Real secrets are never committed. Files named `*.example.yaml` hold placeholders; copy them to `*.local.yaml` (git-ignored) and fill in real values.
- Routing uses **Gateway API**. The community ingress-nginx controller was retired in March 2026; `manifests/03-networking/ingress.legacy.yaml` remains only as a reference for existing clusters.

## Deploy a cluster

See [`clusters/README.md`](clusters/README.md). Each platform has one script:

```bash
./clusters/local/kind/cluster.sh up        # local, Docker
./clusters/local/minikube/cluster.sh up    # local, VM or Docker
./clusters/aws-eks/cluster.sh up           # Amazon EKS
./clusters/gcp-gke/cluster.sh up           # Google GKE
./clusters/azure-aks/cluster.sh up         # Azure AKS
```

Replace `up` with `down` to delete. Cloud clusters cost money while running.
