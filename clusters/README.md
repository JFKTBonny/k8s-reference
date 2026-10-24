# Clusters

Every folder creates and destroys a cluster with one script: `cluster.sh up` or `cluster.sh down`.
Settings (name, region, size) are environment variables with sensible defaults, shown at the top of each script.

| Folder | Platform | Tool | Cost | Time to create |
| --- | --- | --- | --- | --- |
| `local/kind` | Docker on your machine | kind | Free | ~1 min |
| `local/minikube` | VM or Docker on your machine | minikube | Free | ~2 min |
| `aws-eks` | Amazon EKS | eksctl | Control plane + EC2 nodes | ~15-20 min |
| `gcp-gke` | Google GKE | gcloud | Control plane + nodes (Autopilot: per pod) | ~5-10 min |
| `azure-aks` | Azure AKS | az | Nodes (free control-plane tier) | ~5-10 min |

**Cloud clusters cost money while they exist. Always run `cluster.sh down` when finished.**

## Local

```bash
./clusters/local/kind/cluster.sh up
LOCAL=true ./clusters/addons/install.sh all
kubectl get nodes
```

## AWS EKS

```bash
aws configure                       # or: aws sso login
./clusters/aws-eks/cluster.sh up
./clusters/addons/install.sh all
```

## Google GKE

```bash
gcloud auth login
gcloud config set project <your-project-id>
./clusters/gcp-gke/cluster.sh up
./clusters/addons/install.sh gateway   # GKE already ships metrics
```

## Azure AKS

```bash
az login
./clusters/azure-aks/cluster.sh up
./clusters/addons/install.sh all
```

## After any cluster is up

```bash
kubectl config current-context
kubectl get nodes -o wide
kubectl apply -k apps/web/overlays/dev
```

## Addons

`addons/install.sh` installs, on any cluster:

- **metrics-server**: needed by `kubectl top` and the HorizontalPodAutoscaler.
- **Gateway API CRDs + NGINX Gateway Fabric**: routes outside HTTP traffic to Services. Replaces the retired ingress-nginx controller.

Defaults place clusters in Italy-based regions (`eu-south-1` Milan, `europe-west8` Milan, `italynorth`). Override with `REGION=...` or `LOCATION=...`.
