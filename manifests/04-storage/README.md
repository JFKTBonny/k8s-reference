# 04 - Storage: PersistentVolumeClaims, PersistentVolumes, StorageClasses and StatefulSets

A container's filesystem is wiped when the container restarts. Data that must survive goes on a **PersistentVolume**, which a pod requests through a **PersistentVolumeClaim**.

## Files

| File | Kind | What it does |
| --- | --- | --- |
| `pvc.yaml` | PersistentVolumeClaim | Requests 1 Gi of read-write storage from the default StorageClass |
| `deployment-with-pvc.yaml` | Deployment | One nginx pod serving files from that PVC |
| `postgres-secret.example.yaml` | Secret | PostgreSQL password, **placeholder** |
| `postgres-service.yaml` | Service (headless) | Stable DNS names for the database pods |
| `postgres-statefulset.yaml` | StatefulSet | PostgreSQL with its own 5 Gi disk per pod |

## Role in Kubernetes

| Object | Scope | Who creates it | What it is |
| --- | --- | --- | --- |
| **StorageClass** | Cluster | Admin / cloud provider | A type of storage and the driver that creates it (`gp3`, `pd-balanced`, `Premium_LRS`) |
| **PersistentVolume (PV)** | Cluster | Usually created automatically | A real piece of storage: a cloud disk, NFS share, local disk |
| **PersistentVolumeClaim (PVC)** | Namespace | You | A request: "I need 5 Gi, ReadWriteOnce, of class X" |
| **StatefulSet** | Namespace | You | Pods with stable identities, each with its own PVC |

The split lets app teams ask for storage (PVC) without knowing which disk system the cluster uses (PV + StorageClass).

**Volume types that are not persistent**
- `emptyDir`: scratch space that lives as long as the pod (see `02-workloads/pod-sidecar.yaml`).
- `configMap` / `secret`: configuration as files (see `01-config`).
- `hostPath`: a directory on the node. Tied to one node and a security risk, so use it only for node agents (see `objects/daemonset.yaml`).

## How storage is provisioned (dynamic provisioning)

```
You create a PVC (5Gi, RWO, class gp3)
      │
      ▼
PV controller looks for an existing PV that fits ── none found
      │
      ▼
CSI driver for the StorageClass (e.g. ebs.csi.aws.com) creates a real cloud disk
      │
      ▼
A PV object is created for that disk and BOUND to the PVC (1-to-1, exclusive)
      │
      ▼
When a pod uses the PVC: the disk is attached to the pod's node, then mounted into the container
```

- `volumeBindingMode: WaitForFirstConsumer` delays creating the disk until a pod is scheduled, so the disk lands in the **same zone** as the node. Most cloud StorageClasses use it, which is why a new PVC can show `Pending` until a pod uses it.
- **Static provisioning**: an admin creates PVs by hand and PVCs bind to them (see `objects/persistentvolume.yaml`).
- `reclaimPolicy` decides what happens after the PVC is deleted: `Delete` removes the disk (default for dynamic), `Retain` keeps it for manual recovery.

**Access modes**

| Mode | Meaning | Typical backends |
| --- | --- | --- |
| `ReadWriteOnce` (RWO) | Read-write from one **node** at a time | Cloud block disks (EBS, PD, Azure Disk) |
| `ReadWriteOncePod` | Read-write from one **pod** | CSI block disks |
| `ReadOnlyMany` (ROX) | Read-only from many nodes | NFS, some CSI drivers |
| `ReadWriteMany` (RWX) | Read-write from many nodes | NFS, EFS, Filestore, Azure Files, CephFS |

## StatefulSets

A StatefulSet is like a Deployment, but each pod has an identity it keeps:

- **Stable names**: `postgres-0`, `postgres-1`, ... A replacement for `postgres-0` is also called `postgres-0`.
- **Stable DNS** through the headless Service: `postgres-0.postgres.<namespace>.svc.cluster.local`.
- **Own storage**: `volumeClaimTemplates` creates one PVC per pod (`pgdata-postgres-0`). A rescheduled pod reattaches **its** disk.
- **Ordered operations**: pods are created 0, 1, 2 and removed in reverse, each waiting for the previous one to be Ready. `podManagementPolicy: Parallel` turns this off.

**Provisioning**: the StatefulSet controller creates `postgres-0`'s PVC, then the pod, waits for it to be Ready, then moves on to `postgres-1`. Scaling down or deleting the StatefulSet **keeps** the PVCs, so data is not lost by accident.

A StatefulSet does **not** set up database replication or backups. For production databases, consider a managed service (RDS, Cloud SQL, Azure Database) or an operator such as CloudNativePG.

## Try it

```bash
kubectl get storageclass                      # the one marked (default) is used when none is named

kubectl apply -f manifests/04-storage/pvc.yaml
kubectl get pvc data-pvc                      # Pending until used, if WaitForFirstConsumer
kubectl apply -f manifests/04-storage/deployment-with-pvc.yaml
kubectl get pvc,pv                            # now Bound to an automatically created PV

# Prove the data survives a pod restart
POD=$(kubectl get pod -l app=files -o jsonpath='{.items[0].metadata.name}')
kubectl exec "$POD" -- sh -c 'echo "hello from a persistent volume" > /usr/share/nginx/html/index.html'
kubectl delete pod "$POD"
kubectl wait --for=condition=Ready pod -l app=files --timeout=120s
kubectl exec "$(kubectl get pod -l app=files -o jsonpath='{.items[0].metadata.name}')" -- cat /usr/share/nginx/html/index.html

# StatefulSet
kubectl apply -f manifests/04-storage/postgres-secret.example.yaml
kubectl apply -f manifests/04-storage/postgres-service.yaml
kubectl apply -f manifests/04-storage/postgres-statefulset.yaml
kubectl get statefulset,pods,pvc -l app=postgres
kubectl exec -it postgres-0 -- psql -U postgres -c 'select version();'

# Clean up (PVCs must be deleted separately)
kubectl delete -f manifests/04-storage/
kubectl delete pvc pgdata-postgres-0
```

## Common mistakes

- **PVC stuck Pending**: no default StorageClass (common on new EKS clusters, see `clusters/aws-eks/storageclass-gp3.yaml`), or no pod is using it yet with `WaitForFirstConsumer`.
- **Two replicas sharing an RWO PVC**: the second pod can't attach the disk if it lands on another node. Use a StatefulSet or RWX storage.
- **Deployment with RWO and RollingUpdate**: the new pod waits for the disk the old pod still holds. Use `strategy: Recreate` (as in `deployment-with-pvc.yaml`).
- **Pod stuck Pending after a node failure in another zone**: block disks are zonal and can only attach in their own zone.
- **Assuming deleting the StatefulSet deletes the data**: it doesn't; delete the PVCs too when you are sure.

## Read more

- https://kubernetes.io/docs/concepts/storage/persistent-volumes/
- https://kubernetes.io/docs/concepts/storage/storage-classes/
- https://kubernetes.io/docs/concepts/workloads/controllers/statefulset/
