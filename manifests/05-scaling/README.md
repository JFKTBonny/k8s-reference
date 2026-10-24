# 05 - Scaling: HorizontalPodAutoscaler

The HorizontalPodAutoscaler (HPA) adds or removes pods from a Deployment or StatefulSet as load changes.

## Files

| File | Kind | What it does |
| --- | --- | --- |
| `hpa.yaml` | HorizontalPodAutoscaler | Keeps `web` between 2 and 10 replicas, aiming for 70% average CPU |
| `load-generator.yaml` | Pod | Sends nonstop requests to `web` so you can watch it scale |

## The layers of autoscaling

| What scales | Tool | Reacts to |
| --- | --- | --- |
| Number of pods | **HorizontalPodAutoscaler** (this folder) | CPU, memory, custom or external metrics |
| Size of each pod | VerticalPodAutoscaler (add-on) | Observed usage vs requests |
| Number of nodes | Cluster Autoscaler or Karpenter (cloud) | Pods stuck Pending for lack of room |
| Pods from events | KEDA (add-on) | Queue length, Kafka lag, cron, scale to zero |

They work together: the HPA adds pods → the new pods don't fit → the node autoscaler adds nodes. The cloud scripts in `clusters/` enable node autoscaling (EKS node group max 4, GKE `--enable-autoscaling`, AKS `--enable-cluster-autoscaler`).

## How the HPA is provisioned and works

1. The API server stores the HPA. No pods or other resources are created.
2. The **HPA controller** (in kube-controller-manager) checks every **15 seconds**:
   - reads the current usage of each pod from the **metrics API**, which **metrics-server** provides;
   - compares usage to the pods' **requests**: 70% utilization of a 100m request means 70m;
   - computes `desiredReplicas = ceil(currentReplicas × currentUsage / target)`;
   - writes the new number to the Deployment's `replicas` field (through its `scale` subresource).
3. The Deployment then creates or removes pods as usual.

Example: 3 pods averaging 140% of their CPU request, target 70% → `ceil(3 × 140 / 70)` = 6 pods.

**Stability built in**
- **Scale up** happens quickly.
- **Scale down** waits for a **5-minute stabilization window** by default, so a brief dip does not remove pods you need again a minute later.
- Pods that are still starting are left out of the calculation so they don't skew it.
- Tune it with `spec.behavior` (see below).

## Key fields

```yaml
spec:
  scaleTargetRef:                 # what to scale
    apiVersion: apps/v1
    kind: Deployment
    name: web
  minReplicas: 2                  # never fewer (keep >= 2 for availability)
  maxReplicas: 10                 # never more (protects your budget)
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization       # percent of the pods' requests
          averageUtilization: 70
  behavior:                       # optional tuning
    scaleDown:
      stabilizationWindowSeconds: 300
      policies:
        - type: Percent
          value: 50               # remove at most 50% of pods
          periodSeconds: 60       # per minute
```

## Try it

Needs metrics-server: `LOCAL=true ./clusters/addons/install.sh metrics` on kind, or `./clusters/addons/install.sh metrics` on EKS/AKS (GKE has it already).

```bash
kubectl apply -f manifests/02-workloads/deployment.yaml
kubectl apply -f manifests/03-networking/service-clusterip.yaml
kubectl apply -f manifests/05-scaling/hpa.yaml

kubectl top pods                       # confirms metrics are flowing
kubectl get hpa web-hpa                # TARGETS shows e.g. cpu: 1%/70%

# Generate load in a second terminal and watch replicas grow
kubectl apply -f manifests/05-scaling/load-generator.yaml
kubectl get hpa web-hpa --watch

# Stop the load and watch it scale back after ~5 minutes
kubectl delete -f manifests/05-scaling/load-generator.yaml
kubectl describe hpa web-hpa           # Events explain every scaling decision
```

Quick alternative to the YAML:

```bash
kubectl autoscale deployment web --cpu-percent=70 --min=2 --max=10
```

## Common mistakes

- **TARGETS shows `<unknown>`**: metrics-server is missing or not ready, or the pods have **no CPU requests**.
- **`replicas` set in the Deployment YAML and an HPA**: each `kubectl apply` resets the count. Leave `replicas` out of the Deployment once an HPA manages it, or let your GitOps tool ignore that field.
- **Scaling on memory for apps that never release memory** (many JVM and Node.js apps): pods are added but usage per pod doesn't drop, so it never scales down.
- **`maxReplicas` above what the nodes can hold, with no node autoscaler**: extra pods stay Pending.
- **`minReplicas: 1` in production**: one pod means downtime during every node drain or update. Pair `minReplicas: 2+` with a PodDisruptionBudget (see `objects/poddisruptionbudget.yaml`).

## Read more

- https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/
- https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale-walkthrough/
- https://github.com/kubernetes-sigs/metrics-server
