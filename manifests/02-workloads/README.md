# 02 - Workloads: Pods, Deployments, ReplicaSets and DaemonSets

Workloads are the objects that run your containers. You almost never create Pods directly. You create a controller (Deployment, DaemonSet, StatefulSet, Job) that creates and replaces Pods for you.

## Files

| File | Kind | What it does |
| --- | --- | --- |
| `pod.yaml` | Pod | A single nginx pod, the smallest runnable unit |
| `deployment.yaml` | Deployment | 3 nginx replicas with rolling updates, resources and probes |
| `pod-sidecar.yaml` | Pod | Init container + main container + sidecar sharing a volume |
| `daemonset.yaml` | DaemonSet | One agent pod on every node |

## Role in Kubernetes

| Kind | Use it for | Pods are |
| --- | --- | --- |
| **Pod** | Tests and debugging only | Not replaced if they die |
| **Deployment** | Stateless apps: web servers, APIs, workers | Interchangeable, random names (`web-7d9f8-abcde`) |
| **ReplicaSet** | Managed by a Deployment; don't create it yourself | Kept at N copies |
| **DaemonSet** | Per-node agents: log shippers, monitoring, CNI, storage drivers | One per node (or per matching node) |
| **StatefulSet** | Databases, queues (see `04-storage`) | Stable names and per-pod disks |
| **Job / CronJob** | Tasks that finish (see `06-jobs`) | Run to completion |

**Pod**: one or more containers that are always scheduled together on the same node. They share an IP address (they talk over `localhost`) and can share volumes. Pods are disposable: when one dies, it is replaced by a new one with a new IP.

**Container patterns inside a pod**
- **Init containers** run first, one after another, and must succeed before the app starts. Use them to wait for dependencies or prepare files.
- **Sidecars** run alongside the main container: log forwarders, proxies, config reloaders. Since Kubernetes 1.29 you can also declare a native sidecar as an init container with `restartPolicy: Always`.

## How they are provisioned

Applying `deployment.yaml` sets off a chain of controllers:

```
Deployment  ──(Deployment controller)──►  ReplicaSet (one per version of the pod template)
ReplicaSet  ──(ReplicaSet controller)──►  Pods with no node yet (status: Pending)
Pod         ──(kube-scheduler)─────────►  assigned to a node: filters by resources, taints, affinity, then scores
Pod on node ──(kubelet)────────────────►  pulls image, creates containers, runs probes, reports Running/Ready
```

**Rolling update**: when you change the pod template (for example the image), the Deployment creates a **new ReplicaSet** and shifts pods over gradually. `maxSurge` sets how many extra pods may exist; `maxUnavailable` sets how many may be missing. The old ReplicaSet is kept at 0 replicas so `kubectl rollout undo` can switch back.

**DaemonSet**: the DaemonSet controller creates one pod for each eligible node. When a node joins, it gets a pod; when it leaves, the pod goes with it. Taints keep pods off some nodes (such as the control plane) unless the DaemonSet has matching **tolerations**.

## Key fields

```yaml
spec:
  replicas: 3
  selector:
    matchLabels: {app: web}        # must match template labels; cannot change after creation
  template:                        # the pod blueprint; changing it triggers a rollout
    metadata:
      labels: {app: web}
    spec:
      containers:
        - name: web
          image: nginx:1.27          # pin a version, never rely on :latest
          resources:
            requests: {cpu: 100m, memory: 128Mi}  # used by the scheduler to place the pod
            limits: {memory: 256Mi}               # over memory limit = OOMKilled
          readinessProbe: ...        # failing = removed from Service, no traffic
          livenessProbe: ...         # failing = container restarted
```

**Pod lifecycle phases**: `Pending` (waiting for a node or image) → `Running` → `Succeeded` / `Failed`. `CrashLoopBackOff` and `ImagePullBackOff` are container states shown in `STATUS`, not phases.

## Try it

```bash
kubectl apply -f manifests/02-workloads/deployment.yaml
kubectl get deploy,rs,pods -l app=web

# Self-healing: delete a pod and watch it come back
kubectl delete pod -l app=web --wait=false
kubectl get pods -l app=web --watch

# Rolling update and rollback
kubectl set image deployment/web web=nginx:1.27.3
kubectl rollout status deployment/web
kubectl get rs -l app=web             # old ReplicaSet scaled to 0, new one at 3
kubectl rollout undo deployment/web

# Scale
kubectl scale deployment web --replicas=5

# DaemonSet: one pod per node
kubectl apply -f manifests/02-workloads/daemonset.yaml
kubectl get pods -l app=node-agent -o wide
```

## Common mistakes

- Creating bare Pods for real apps: nothing restarts them if their node dies.
- No `resources.requests`: the scheduler packs nodes blindly and the HPA cannot work.
- A `livenessProbe` that is too aggressive restarts healthy but slow apps in a loop. Use a `startupProbe` for slow starts.
- Using `:latest`: a rollout may not happen (the template didn't change) and nodes may run different versions.
- Changing `selector` on an existing Deployment: it is immutable; delete and recreate instead.

## Read more

- https://kubernetes.io/docs/concepts/workloads/pods/
- https://kubernetes.io/docs/concepts/workloads/controllers/deployment/
- https://kubernetes.io/docs/concepts/workloads/controllers/daemonset/
- https://kubernetes.io/docs/concepts/workloads/pods/init-containers/
