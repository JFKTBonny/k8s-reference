# Objects

One file per Kubernetes object kind. Each file is a complete, standalone manifest.

```bash
kubectl apply -f objects/deployment.yaml
kubectl get -f objects/deployment.yaml
kubectl delete -f objects/deployment.yaml
```

## Index

| Group | Kind | File | apiVersion | Scope |
| --- | --- | --- | --- | --- |
| Workloads | Pod | [pod.yaml](pod.yaml) | v1 | Namespaced |
| Workloads | ReplicaSet | [replicaset.yaml](replicaset.yaml) | apps/v1 | Namespaced |
| Workloads | Deployment | [deployment.yaml](deployment.yaml) | apps/v1 | Namespaced |
| Workloads | StatefulSet | [statefulset.yaml](statefulset.yaml) | apps/v1 | Namespaced |
| Workloads | DaemonSet | [daemonset.yaml](daemonset.yaml) | apps/v1 | Namespaced |
| Workloads | Job | [job.yaml](job.yaml) | batch/v1 | Namespaced |
| Workloads | CronJob | [cronjob.yaml](cronjob.yaml) | batch/v1 | Namespaced |
| Networking | Service | [service.yaml](service.yaml) | v1 | Namespaced |
| Networking | Service (headless) | [service-headless.yaml](service-headless.yaml) | v1 | Namespaced |
| Networking | Ingress (legacy) | [ingress.yaml](ingress.yaml) | networking.k8s.io/v1 | Namespaced |
| Networking | Gateway | [gateway.yaml](gateway.yaml) | gateway.networking.k8s.io/v1 | Namespaced |
| Networking | HTTPRoute | [httproute.yaml](httproute.yaml) | gateway.networking.k8s.io/v1 | Namespaced |
| Networking | NetworkPolicy | [networkpolicy.yaml](networkpolicy.yaml) | networking.k8s.io/v1 | Namespaced |
| Config | ConfigMap | [configmap.yaml](configmap.yaml) | v1 | Namespaced |
| Config | Secret | [secret.yaml](secret.yaml) | v1 | Namespaced |
| Storage | StorageClass | [storageclass.yaml](storageclass.yaml) | storage.k8s.io/v1 | Cluster |
| Storage | PersistentVolume | [persistentvolume.yaml](persistentvolume.yaml) | v1 | Cluster |
| Storage | PersistentVolumeClaim | [persistentvolumeclaim.yaml](persistentvolumeclaim.yaml) | v1 | Namespaced |
| Cluster | Namespace | [namespace.yaml](namespace.yaml) | v1 | Cluster |
| Cluster | ResourceQuota | [resourcequota.yaml](resourcequota.yaml) | v1 | Namespaced |
| Cluster | LimitRange | [limitrange.yaml](limitrange.yaml) | v1 | Namespaced |
| Cluster | PriorityClass | [priorityclass.yaml](priorityclass.yaml) | scheduling.k8s.io/v1 | Cluster |
| Scaling | HorizontalPodAutoscaler | [horizontalpodautoscaler.yaml](horizontalpodautoscaler.yaml) | autoscaling/v2 | Namespaced |
| Scaling | PodDisruptionBudget | [poddisruptionbudget.yaml](poddisruptionbudget.yaml) | policy/v1 | Namespaced |
| RBAC | ServiceAccount | [serviceaccount.yaml](serviceaccount.yaml) | v1 | Namespaced |
| RBAC | Role | [role.yaml](role.yaml) | rbac.authorization.k8s.io/v1 | Namespaced |
| RBAC | RoleBinding | [rolebinding.yaml](rolebinding.yaml) | rbac.authorization.k8s.io/v1 | Namespaced |
| RBAC | ClusterRole | [clusterrole.yaml](clusterrole.yaml) | rbac.authorization.k8s.io/v1 | Cluster |
| RBAC | ClusterRoleBinding | [clusterrolebinding.yaml](clusterrolebinding.yaml) | rbac.authorization.k8s.io/v1 | Cluster |

## How the files connect

- `service.yaml`, `networkpolicy.yaml`, `poddisruptionbudget.yaml` and `horizontalpodautoscaler.yaml` target the pods of `deployment.yaml` (`app: nginx`).
- `statefulset.yaml` needs `service-headless.yaml`.
- `gateway.yaml` -> `httproute.yaml` -> `service.yaml`.
- `persistentvolumeclaim.yaml` binds to `persistentvolume.yaml`.
- `resourcequota.yaml`, `limitrange.yaml`, `serviceaccount.yaml`, `role.yaml` and `rolebinding.yaml` live in the namespace from `namespace.yaml` (`development`). Apply it first.
- `daemonset.yaml` runs in `kube-system`.

## Apply in dependency order

```bash
kubectl apply -f objects/namespace.yaml
kubectl apply -f objects/priorityclass.yaml -f objects/storageclass.yaml
kubectl apply -f objects/
```

Gateway and HTTPRoute need the Gateway API CRDs (`./clusters/addons/install.sh gateway`). Without them, `kubectl apply -f objects/` reports errors for those two files and applies the rest.

## Inspect any field

```bash
kubectl explain daemonset.spec.template.spec.tolerations
kubectl explain deployment.spec.strategy --recursive
```
