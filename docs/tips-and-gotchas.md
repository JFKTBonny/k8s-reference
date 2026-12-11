# Tips and gotchas

Hard-won lessons: things that work differently from how they look.

## Workloads

- **Changing a ConfigMap does not restart pods.** Env vars from it are read once at start; mounted files update after about a minute, but most apps don't reload them. Use `kubectl rollout restart`, or Kustomize's `configMapGenerator`, which renames the ConfigMap on every change and so triggers a rollout.
- **`subPath` mounts never update** when the ConfigMap/Secret changes.
- **`kubectl rollout restart`** just adds an annotation with a timestamp to the pod template. That is the whole trick.
- **The `:latest` tag** means `imagePullPolicy: Always`. Any other tag defaults to `IfNotPresent`: pushing a new image under the same tag won't reach nodes that already have it.
- **`command` overrides the image's ENTRYPOINT, `args` overrides CMD.** Set only `args` to keep the entrypoint.
- **Env var references** use `$(VAR)` in `command`/`args`, not `${VAR}`. `$(VAR)` is expanded by Kubernetes; `${VAR}` only works if a shell runs the command.
- **Probes start counting at container start.** A liveness probe with no `startupProbe` and a slow app = endless restart loop.
- **A readiness failure removes the pod from Services but doesn't restart it.** A liveness failure restarts it. Don't point both at the same deep health check.
- **Requests are for scheduling, limits are for enforcing.** Over the memory limit → OOMKilled. Over the CPU limit → throttled, never killed.
- **QoS class** comes from requests/limits: `Guaranteed` (requests = limits for every container), `Burstable`, `BestEffort` (none set). Under node memory pressure `BestEffort` pods are evicted first.
- **Selectors are immutable** on Deployments, StatefulSets, DaemonSets and Jobs. Plan labels before the first apply.
- **A Deployment's `replicas`** fights with an HPA. Leave it out of Git once an HPA exists.

## Networking

- **Services select pods by label, not by Deployment.** Two Deployments with `app: web` both receive traffic from the `web` Service. Great for canaries, a nasty surprise otherwise.
- **`port` vs `targetPort` vs `containerPort`:** clients call the Service `port`; it forwards to the pod's `targetPort`. `containerPort` is mostly documentation. Name the ports (`targetPort: http`) so changing the container port doesn't break the Service.
- **DNS:** `<svc>` (same namespace), `<svc>.<ns>` (other namespace), `<svc>.<ns>.svc.cluster.local` (full name). Pods in a StatefulSet: `<pod>.<headless-svc>.<ns>.svc.cluster.local`.
- **A ClusterIP doesn't answer ping**: it is a virtual IP handled by iptables/IPVS/eBPF rules. Test with curl, not ping.
- **`kubectl port-forward` goes to one pod**, even when you pass `svc/web`. It doesn't load-balance, and with most CNIs it bypasses NetworkPolicies, so a working port-forward proves nothing about pod-to-pod access.
- **`externalTrafficPolicy: Local`** keeps the client IP but sends traffic only to nodes that run a pod of the Service.
- **NetworkPolicy without a supporting CNI is silently ignored.**

## Storage

- **Deleting a StatefulSet does not delete its PVCs** (by design). Use `persistentVolumeClaimRetentionPolicy` or delete them yourself.
- **`ReadWriteOnce` means one node, not one pod.** Two pods on the same node can both mount it. For one pod only, use `ReadWriteOncePod`.
- **Cloud disks are zonal.** A pod whose PV is in zone A can't run in zone B. Use `WaitForFirstConsumer`.
- **`emptyDir` lives and dies with the pod**; it counts against node disk (or memory with `medium: Memory`, which counts against the memory limit).

## Config and secrets

- **Secrets are base64-encoded, not encrypted.** Anyone who can `get` secrets in a namespace can read them, and so can anyone who can create pods there (they can mount them).
- **`stringData`** lets you write Secrets in plain text; the API server encodes it into `data`.
- **`echo -n`** when encoding by hand: `echo 'pass' | base64` includes a newline in the secret.
- **Optional references** (`optional: true`) stop a missing ConfigMap/Secret from blocking pod start.

## kubectl

- **`kubectl apply` remembers what you applied** (annotation, or field managers with `--server-side`). Fields deleted from your file are removed from the cluster only if apply set them earlier.
- **`kubectl get all` isn't all**: it skips ConfigMaps, Secrets, PVCs, Ingresses, Roles, CRDs...
- **`kubectl delete -f dir/`** deletes everything defined there, including Namespaces and everything inside them.
- **`--force --grace-period=0`** removes the object from the API immediately. The container may still be running on the node.
- **Set a default namespace** per context instead of typing `-n` everywhere: `kubectl config set-context --current --namespace=demo`.
- **`kubectl explain`** works offline from the cluster's own schema, CRDs included. Faster than searching the docs.
- **Your prompt should show the current context.** Most production accidents are "I thought I was on dev". Use kube-ps1 or starship.

## Scheduling and nodes

- **The scheduler uses requests, not real usage.** "Insufficient cpu" on a quiet cluster means too much was requested.
- **Pods take ~5 minutes to leave a dead node** (default 300 s `NoExecute` tolerations).
- **`kubectl drain` waits on PDBs.** If it hangs, check `kubectl get pdb -A` for `ALLOWED DISRUPTIONS 0`.
- **DaemonSet pods ignore `unschedulable`** (cordon), so `drain` needs `--ignore-daemonsets`.

## YAML

- **`yes`, `no`, `on`, `off`, `1.10`** can turn into booleans or numbers. Quote env values and versions: `"true"`, `"1.10"`.
- **Indentation matters in lists**: `- name: x` at the wrong level silently creates a different structure. `kubectl apply --dry-run=server` and kubeconform catch most of these.
- **Multiple documents** in one file are separated by `---`.
