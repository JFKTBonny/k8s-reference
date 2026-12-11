# 09 - Scheduling: affinity, taints, topology spread, disruption and priority

The **kube-scheduler** picks a node for every new pod. By default it puts the pod wherever it fits. These objects and fields let you steer that choice: keep replicas apart, reserve nodes for some workloads, and survive node maintenance.

## Files

| File | Kind | What it does |
| --- | --- | --- |
| `deployment-affinity.yaml` | Deployment | Node affinity (linux only, prefer SSD) + pod anti-affinity (one replica per node) |
| `deployment-topology-spread.yaml` | Deployment | 6 replicas spread evenly over zones and nodes |
| `pod-toleration.yaml` | Pod | Runs only on nodes tainted and labelled `dedicated=batch` |
| `pdb.yaml` | PodDisruptionBudget | At most 1 `web-spread` pod down during drains |
| `priorityclass.yaml` | PriorityClass ×2 | `business-critical` (can preempt) and `batch-low` (never preempts) |

## How the scheduler decides

```
new Pod (no nodeName)
   │
   ▼
Filter  ── drop nodes that cannot run it:
   │       not enough free requests, nodeSelector/affinity mismatch,
   │       untolerated taint, hard topology spread, volume zone mismatch, port conflicts
   ▼
Score   ── rank the remaining nodes:
   │       preferred affinity weights, soft spread, image already present, balanced usage
   ▼
Bind    ── writes spec.nodeName; the kubelet on that node starts the pod
```

No node passes the filter → the pod stays **Pending**, and `kubectl describe pod` shows why, for example `0/3 nodes are available: 1 node(s) had untolerated taint..., 2 Insufficient cpu`.

The scheduler uses **requests**, not real usage. A node at 10% CPU can still be "full" if its pods requested all of it.

## Which tool for which job

| Goal | Use | Example |
| --- | --- | --- |
| Run only on certain nodes | `nodeSelector` (simple) or `nodeAffinity` (expressions, soft rules) | GPU nodes, arm64 nodes |
| Keep pods **off** nodes unless they opt in | **Taint** on the node + **toleration** on the pod | Dedicated batch pool, control plane |
| Put pods **next to** other pods | `podAffinity` | Cache next to its app |
| Keep replicas **apart** | `topologySpreadConstraints` (preferred) or `podAntiAffinity` | HA across nodes and zones |
| Survive drains and upgrades | `PodDisruptionBudget` | Never drop below N healthy pods |
| Decide who wins when the cluster is full | `PriorityClass` | Customer traffic over batch jobs |

**Taints repel, tolerations permit, affinity attracts.** To *dedicate* nodes you need both: a taint keeps others off, and a nodeSelector/affinity sends your pods there.

### Taint effects

| Effect | New pods without a toleration | Running pods without a toleration |
| --- | --- | --- |
| `NoSchedule` | Not scheduled | Stay |
| `PreferNoSchedule` | Avoided if possible | Stay |
| `NoExecute` | Not scheduled | **Evicted** (after `tolerationSeconds`, if set) |

Kubernetes taints nodes itself: `node.kubernetes.io/not-ready`, `unreachable`, `disk-pressure`, `memory-pressure`. Every pod gets default `NoExecute` tolerations of 300 s for not-ready/unreachable: that is why pods take ~5 minutes to move off a dead node.

### Well-known node labels

```
kubernetes.io/hostname           kubernetes.io/os            kubernetes.io/arch
topology.kubernetes.io/zone      topology.kubernetes.io/region
node.kubernetes.io/instance-type
```

### Affinity naming

`requiredDuringSchedulingIgnoredDuringExecution` = a hard rule checked **only when scheduling**. If node labels change later, running pods are not moved. `preferred...` = soft, adds `weight` (1-100) to a node's score.

### PodDisruptionBudget

Only **voluntary** disruptions respect it: `kubectl drain`, node upgrades, cluster autoscaler scale-down, the eviction API. Node crashes and OOM kills ignore it.

- `minAvailable: 2` with `replicas: 2` = no pod can ever be evicted, and drains hang forever. Prefer `maxUnavailable: 1`.
- A PDB on a single-replica Deployment blocks every node upgrade.

## Try it

Works best on the multi-node kind cluster (`./clusters/local/kind/cluster.sh up`).

```bash
kubectl get nodes --show-labels
kubectl describe node <node> | grep -A3 Taints

# Spread: 6 replicas, balanced over nodes
kubectl apply -f manifests/09-scheduling/deployment-topology-spread.yaml -f manifests/09-scheduling/pdb.yaml
kubectl get pods -l app=web-spread -o wide

# Count pods per node
kubectl get pods -l app=web-spread -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' | sort | uniq -c

# Drain respects the PDB: pods leave one at a time
kubectl drain <node> --ignore-daemonsets --delete-emptydir-data
kubectl get pdb web-spread                 # ALLOWED DISRUPTIONS
kubectl uncordon <node>

# Taints and tolerations
kubectl apply -f manifests/09-scheduling/pod-toleration.yaml
kubectl get pod batch-worker               # Pending: no node labelled dedicated=batch
kubectl label nodes <node> dedicated=batch
kubectl taint nodes <node> dedicated=batch:NoSchedule
kubectl get pod batch-worker -o wide       # now scheduled on <node>

# Clean up the node
kubectl taint nodes <node> dedicated=batch:NoSchedule-   # trailing "-" removes it
kubectl label nodes <node> dedicated-
```

## Common mistakes

- Expecting a toleration to *send* a pod to a node: it only permits it. Add a nodeSelector.
- Required anti-affinity with more replicas than nodes: the extra replicas stay Pending forever.
- `DoNotSchedule` spread on `topology.kubernetes.io/zone` in clusters where nodes have no zone label: pods stay Pending.
- Hard spread on `kubernetes.io/hostname` when some nodes are tainted (control plane, dedicated pools): by default those nodes count as empty domains, so skew can never be met and pods stay Pending. Set `nodeTaintsPolicy: Honor`.
- Forgetting the `labelSelector` in a spread constraint or anti-affinity term: it then matches nothing and does nothing.
- Too many PriorityClasses, or `globalDefault: true` set high: everything preempts everything.
- `minAvailable` equal to `replicas`: node upgrades hang.

## Read more

- https://kubernetes.io/docs/concepts/scheduling-eviction/assign-pod-node/
- https://kubernetes.io/docs/concepts/scheduling-eviction/taint-and-toleration/
- https://kubernetes.io/docs/concepts/scheduling-eviction/topology-spread-constraints/
- https://kubernetes.io/docs/concepts/workloads/pods/disruptions/
- https://kubernetes.io/docs/concepts/scheduling-eviction/pod-priority-preemption/
