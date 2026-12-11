# Production readiness checklist

Go through this before a workload takes real traffic. Each item links to the folder that shows it.

## Workload

- [ ] **Image pinned** to a version tag or digest (`nginx:1.27.3`, `@sha256:...`), never `:latest`.
- [ ] **Resource requests** on every container (CPU and memory). The scheduler, HPA and quotas all depend on them. → `02-workloads`
- [ ] **Memory limit** set. A CPU limit is optional: it throttles the app even when the node is idle, so many teams leave it off for latency-sensitive services.
- [ ] **Readiness probe**: the pod gets traffic only when it can serve it.
- [ ] **Liveness probe** only if the app can hang without crashing. Make it cheap and independent of databases, or one DB outage restarts every pod.
- [ ] **Startup probe** for slow starters (JVM, big caches) instead of a long `initialDelaySeconds`.
- [ ] **≥ 2 replicas**, spread across nodes (and zones on cloud). → `09-scheduling`
- [ ] **PodDisruptionBudget** with `maxUnavailable: 1`. → `09-scheduling`
- [ ] **Graceful shutdown**: the app handles SIGTERM, `terminationGracePeriodSeconds` is longer than the slowest request, and a short `preStop` sleep gives endpoints time to update:

  ```yaml
  lifecycle:
    preStop:
      sleep:
        seconds: 5      # native sleep action (1.30+); older clusters: exec ["sleep","5"]
  ```

- [ ] **Rolling update** with `maxUnavailable: 0` for user-facing services. `revisionHistoryLimit` kept small (5).
- [ ] **HPA** if load varies, with `minReplicas ≥ 2`. Don't set `spec.replicas` in Git if an HPA owns it, or every apply resets the count. → `05-scaling`

## Configuration and secrets

- [ ] Config in **ConfigMaps**, credentials in **Secrets**, nothing environment-specific baked into the image. → `01-config`
- [ ] Secrets **not in Git** as plain YAML. Use External Secrets Operator, Sealed Secrets, SOPS, or the cloud's secret store CSI driver.
- [ ] **Encryption at rest** for Secrets enabled (managed clusters: check the setting; EKS needs a KMS key).
- [ ] Config changes trigger a rollout (Kustomize `configMapGenerator` hash suffix, or a checksum annotation in Helm).

## Security

- [ ] Namespace labelled with **Pod Security** `baseline` at least, `restricted` where possible. → `08-security`
- [ ] Containers run as **non-root**, `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]`, `seccompProfile: RuntimeDefault`.
- [ ] `readOnlyRootFilesystem: true` with `emptyDir` for writable paths.
- [ ] **Dedicated ServiceAccount** per app; `automountServiceAccountToken: false` when it doesn't call the API. → `07-rbac`
- [ ] **Least-privilege RBAC**: no `*` verbs or resources; no `cluster-admin` for apps or CI.
- [ ] **Default-deny NetworkPolicy** plus explicit allows (DNS included). → `08-security`
- [ ] Images **scanned** (Trivy, Grype) in CI and come from a trusted registry.
- [ ] Cloud access via **workload identity** (EKS Pod Identity / IRSA, GKE Workload Identity, AKS Workload Identity), not static keys in Secrets.

## Namespace and cluster

- [ ] **ResourceQuota** and **LimitRange** per team namespace. → `00-namespace`
- [ ] **PriorityClasses** so critical services win over batch work. → `09-scheduling`
- [ ] **Recommended labels** on everything: `app.kubernetes.io/name`, `instance`, `version`, `component`, `part-of`, `managed-by`.
- [ ] Cluster version within the **supported window** (the 3 most recent minor releases); upgrade plan in place.
- [ ] Deprecated APIs checked before each upgrade (`kubent`, `pluto`).

## Networking

- [ ] Exposed through a **Gateway** (or Ingress) with TLS; certificates automated with cert-manager. → `03-networking`
- [ ] Health endpoints not exposed publicly if they leak internals.
- [ ] Timeouts and retries set on routes, and the app is idempotent where retries happen.

## Storage and data

- [ ] StatefulSets use a StorageClass with `reclaimPolicy: Retain` for important data. → `04-storage`
- [ ] `volumeBindingMode: WaitForFirstConsumer` so volumes are created in the pod's zone.
- [ ] **Backups tested by restoring them** (Velero for cluster objects + volumes, or the database's own tooling).
- [ ] Prefer a managed database for production data unless you have an operator and people who know it.

## Observability

- [ ] Logs go to **stdout/stderr**, structured (JSON), collected centrally.
- [ ] **Metrics** scraped (Prometheus / managed equivalent): RED (rate, errors, duration) for services, USE (utilization, saturation, errors) for nodes.
- [ ] **Alerts** on symptoms users feel (error rate, latency), not just CPU.
- [ ] Alerts for: pods restarting, Deployment replicas unavailable, PVC almost full, node NotReady, certificate expiry.
- [ ] Traces for multi-service request paths (OpenTelemetry).

## Delivery

- [ ] Manifests in Git, validated in CI (`make validate`, kubeconform, policy checks).
- [ ] Deploys from Git via **GitOps** (Argo CD, Flux) or a CI pipeline. No hand-run `kubectl apply` in production.
- [ ] `kubectl diff` / Argo CD diff reviewed before changes.
- [ ] Rollback tested: `kubectl rollout undo` or reverting the Git commit.
