# 00 - Namespaces, ResourceQuotas and LimitRanges

Namespaces split one cluster into separate areas. ResourceQuotas cap what a namespace can use in total. LimitRanges set defaults and bounds for each container.

## Files

| File | Kind | What it does |
| --- | --- | --- |
| `namespace.yaml` | Namespace | Creates the `demo` namespace |
| `resourcequota.yaml` | ResourceQuota | Caps `demo` at 4 CPU / 8 Gi requested, 30 pods, 10 PVCs |
| `limitrange.yaml` | LimitRange | Gives containers without settings 100m CPU / 128 Mi request and a 256 Mi memory limit |

## Role in Kubernetes

**Namespace**
- A scope for names: two `web` Deployments can exist in `dev` and `prod`.
- A boundary for permissions (RBAC Roles are namespaced), quotas and network policies.
- Not a security wall by itself: pods in different namespaces can still talk to each other unless a NetworkPolicy blocks it.
- Built-in namespaces: `default` (where things go if you don't say), `kube-system` (cluster components), `kube-public`, `kube-node-lease`.
- Cluster-scoped kinds (Node, PersistentVolume, StorageClass, ClusterRole, Namespace itself) do not belong to any namespace. List them with `kubectl api-resources --namespaced=false`.

**ResourceQuota**
- Limits the **sum** across the namespace: total CPU/memory requested, number of pods, Services, PVCs, LoadBalancers.
- Stops one team or app from consuming the whole cluster.

**LimitRange**
- Applies **per container** (or per pod / PVC): default request, default limit, min and max.
- Fills in values when a container doesn't declare them.

## How they are provisioned

1. **Namespace**: the API server stores it in etcd and it is usable right away. Deleting it puts it in `Terminating` while the namespace controller deletes **everything inside**, then removes it.
2. **ResourceQuota**: enforced by an **admission controller** in the API server. When you create a pod, the server adds up current usage plus the new pod. If that would exceed the quota, the request is **rejected** with `403 Forbidden: exceeded quota`. Nothing is created.
3. **LimitRange**: also enforced at admission, and it **mutates** the object. A pod without resource settings gets the defaults written into its spec before it is stored. Values outside min/max are rejected.

Order matters. A quota that covers CPU/memory makes every new pod **require** requests/limits. The LimitRange supplies them, so pods without them are not rejected.

## Key fields

```yaml
# ResourceQuota
spec:
  hard:
    requests.cpu: "4"          # sum of all containers' CPU requests
    requests.memory: 8Gi
    limits.memory: 16Gi
    pods: "30"
    services.loadbalancers: "2"

# LimitRange
spec:
  limits:
    - type: Container
      defaultRequest: {cpu: 100m, memory: 128Mi}   # used when request is missing
      default: {memory: 256Mi}                       # used when limit is missing
      max: {cpu: "2", memory: 2Gi}                   # hard ceiling per container
```

Units: CPU `1` = one core, `100m` = 0.1 core. Memory `Mi` and `Gi` are powers of two (MiB, GiB).

## Try it

```bash
kubectl apply -f manifests/00-namespace/
kubectl get namespaces
kubectl describe namespace demo
kubectl describe resourcequota demo-quota -n demo
kubectl describe limitrange demo-defaults -n demo

# See the LimitRange defaults injected into a pod that set none
kubectl run probe --image=nginx:1.27 -n demo
kubectl get pod probe -n demo -o jsonpath='{.spec.containers[0].resources}'; echo
kubectl delete pod probe -n demo

# Work in this namespace by default
kubectl config set-context --current --namespace=demo
```

## Common mistakes

- Forgetting `-n <namespace>` and looking in `default`, then thinking the object is missing.
- Deleting a namespace to "clean up" and losing PVCs and Secrets along with it.
- A namespace stuck in `Terminating`, usually because of a finalizer from a removed CRD or controller. `kubectl get namespace demo -o yaml` shows which.
- Setting a quota on CPU/memory with no LimitRange, then every Deployment without resources fails to create pods. Look for `FailedCreate` in `kubectl describe replicaset`.

## Read more

- https://kubernetes.io/docs/concepts/overview/working-with-objects/namespaces/
- https://kubernetes.io/docs/concepts/policy/resource-quotas/
- https://kubernetes.io/docs/concepts/policy/limit-range/
