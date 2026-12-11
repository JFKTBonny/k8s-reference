# Manifests: learning path

Each folder covers one area of Kubernetes. Each has a README to read first, then YAML files you apply one at a time and observe.

| Folder | Topic | Objects |
| --- | --- | --- |
| [00-namespace](00-namespace/) | Isolation and limits | Namespace, ResourceQuota, LimitRange |
| [01-config](01-config/) | Configuration | ConfigMap, Secret |
| [02-workloads](02-workloads/) | Running containers | Pod, Deployment, ReplicaSet, DaemonSet |
| [03-networking](03-networking/) | Reaching your app | Service, Gateway, HTTPRoute, Ingress |
| [04-storage](04-storage/) | Keeping data | PersistentVolumeClaim, PersistentVolume, StorageClass, StatefulSet |
| [05-scaling](05-scaling/) | Scaling automatically | HorizontalPodAutoscaler |
| [06-jobs](06-jobs/) | Run-to-completion work | Job, CronJob |
| [07-rbac](07-rbac/) | Permissions | ServiceAccount, Role, RoleBinding |
| [08-security](08-security/) | Hardening | Pod Security Admission, securityContext, NetworkPolicy |
| [09-scheduling](09-scheduling/) | Placing pods | Affinity, taints/tolerations, topology spread, PodDisruptionBudget, PriorityClass |

## How any object gets provisioned

Every object, whatever its kind, goes through the same path when you run `kubectl apply`:

```
kubectl apply -f file.yaml
      │
      ▼
kube-apiserver ── authenticates you, checks RBAC, runs admission (defaults, quotas, policies), validates the schema
      │
      ▼
etcd ── stores the object: this is now the "desired state"
      │
      ▼
controllers ── each watches its own kinds and acts to make reality match
      │         (Deployment controller creates ReplicaSets, ReplicaSet controller creates Pods, ...)
      ▼
kube-scheduler ── assigns each new Pod to a node
      │
      ▼
kubelet (on that node) ── pulls images, starts containers, mounts volumes, runs probes, reports status
```

Kubernetes is **declarative**: you say what you want, not how to do it. Controllers keep reconciling forever, which is why a deleted Pod comes back and a failed node's Pods move elsewhere.

## Anatomy of every manifest

```yaml
apiVersion: apps/v1        # API group/version that defines this kind
kind: Deployment           # object type
metadata:                  # identity: name, namespace, labels, annotations
  name: web
  labels:
    app: web
spec:                      # desired state: what you want
  replicas: 3
# status:                  # actual state: written by Kubernetes, never by you
```

## Suggested order

```bash
kubectl apply -f manifests/00-namespace/
kubectl config set-context --current --namespace=demo
```

Then work through `01` to `09`, reading each README before applying its files.
