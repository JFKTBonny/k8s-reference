# 08 - Security: Pod Security, securityContext and NetworkPolicy

A default Kubernetes cluster is permissive: containers can run as root, every pod can talk to every other pod, and every pod gets an API token. This folder locks one namespace down, layer by layer.

## Files

| File | Kind | What it does |
| --- | --- | --- |
| `namespace-restricted.yaml` | Namespace | Namespace `secure` with Pod Security Admission set to `restricted` |
| `deployment-hardened.yaml` | Deployment | Non-root, read-only root filesystem, no capabilities, no API token |
| `service.yaml` | Service | ClusterIP for the hardened app |
| `networkpolicy-default-deny.yaml` | NetworkPolicy | Blocks all traffic in and out of every pod in `secure` |
| `networkpolicy-allow.yaml` | NetworkPolicy ×3 | Re-opens DNS, and traffic on port 8080 between pods labelled `access: web` and the app (ingress on the app, egress on the client) |
| `test-client.yaml` | Pod | Calls the app every 5 s and prints `OK` or `BLOCKED` |

## The layers

| Layer | Question it answers | Object / field |
| --- | --- | --- |
| **Authentication + RBAC** | Who may change things through the API? | Roles, bindings (see `07-rbac`) |
| **Pod Security Admission** | Which pods are allowed to exist at all? | Namespace labels `pod-security.kubernetes.io/*` |
| **securityContext** | What can the process do inside its container? | `spec.securityContext`, `containers[].securityContext` |
| **NetworkPolicy** | Who can talk to whom over the network? | `NetworkPolicy` |
| **Secrets handling** | Who can read credentials? | RBAC on `secrets`, encryption at rest, external secret stores |
| **Supply chain** | Is the image what you think it is? | Pinned tags or digests, image scanning, signed images |

## Pod Security Standards

PSA replaced PodSecurityPolicy (removed in 1.25). It is built in: you only label the namespace.

| Profile | Allows | Use for |
| --- | --- | --- |
| `privileged` | Everything | System namespaces: CNI, CSI drivers, node agents |
| `baseline` | Blocks known escalations: hostNetwork, hostPath, privileged | A sensible default for most namespaces |
| `restricted` | Also requires non-root, seccomp, dropped capabilities, no privilege escalation | Application namespaces |

| Mode label | Effect |
| --- | --- |
| `enforce` | Pod is **rejected** |
| `warn` | `kubectl` prints a warning, pod is created |
| `audit` | Logged to the API server audit log, pod is created |

Tip: roll out with `warn` + `audit` first, then switch to `enforce` once warnings stop. Check an existing namespace before enforcing:

```bash
kubectl label --dry-run=server --overwrite ns demo pod-security.kubernetes.io/enforce=restricted
```

PSA checks **pods**, but only when they are created. A Deployment whose pods violate the policy is accepted; its ReplicaSet then fails to create pods. Look at `kubectl describe rs` or `kubectl get events`.

## securityContext fields that matter

```yaml
spec:
  automountServiceAccountToken: false     # no API token unless the app needs one
  securityContext:                         # pod level
    runAsNonRoot: true                     # kubelet refuses to start a container running as UID 0
    runAsUser: 101
    fsGroup: 101                           # group ownership for mounted volumes
    seccompProfile: {type: RuntimeDefault} # syscall filtering
  containers:
    - securityContext:                     # container level, overrides pod level
        allowPrivilegeEscalation: false    # blocks setuid binaries / sudo
        readOnlyRootFilesystem: true       # mount emptyDir where the app must write
        capabilities: {drop: ["ALL"]}      # add back one at a time, e.g. NET_BIND_SERVICE
        privileged: false                  # never true for apps: privileged = root on the node
```

## NetworkPolicy rules of thumb

- Policies are **additive allow-lists**. Once any policy selects a pod for a direction (Ingress/Egress), everything not allowed in that direction is denied.
- Start with `default-deny-all`, then allow DNS, then each real flow. With egress denied, every flow needs **two** rules: egress on the client and ingress on the server.
- `from: [{namespaceSelector, podSelector}]` (one list item) means **AND**. Two separate list items mean **OR**. This is the most common NetworkPolicy bug.
- Policies match **pod labels and namespaces**, never Service names. Ports are the **container** port, not the Service port.
- Your CNI must support it. Without that, policies are accepted and silently ignored.

## Try it

```bash
kubectl apply -f manifests/08-security/namespace-restricted.yaml
kubectl apply -f manifests/08-security/

# PSA in action: a root pod is rejected
kubectl -n secure run root-test --image=nginx:1.27
# Error from server (Forbidden): ... violates PodSecurity "restricted:latest" ...

# The hardened app runs fine
kubectl -n secure get pods -l app=web-hardened
kubectl -n secure exec deploy/web-hardened -- id          # uid=101
kubectl -n secure exec deploy/web-hardened -- touch /etc/x  # Read-only file system

# NetworkPolicy: the client is blocked until it carries the access=web label
kubectl -n secure logs -f client                 # BLOCKED, BLOCKED, ...
kubectl -n secure label pod client access=web    # in another terminal: logs switch to OK
```

Audit what a ServiceAccount can do:

```bash
kubectl auth can-i --list --as=system:serviceaccount:secure:default -n secure
```

## Common mistakes

- Default-deny with no DNS rule: every app fails with "could not resolve host".
- Images that need root (stock `nginx`, many databases): use an unprivileged variant or set `runAsUser` and fix file permissions.
- `readOnlyRootFilesystem: true` without an `emptyDir` for `/tmp` or the cache directory: the app crashes on its first write.
- Granting `secrets` `list` or `watch`: it returns every secret's contents, not just names.
- Using `privileged: true` or `hostPath` to "make it work": either one gives the pod control of the node.

## Read more

- https://kubernetes.io/docs/concepts/security/pod-security-standards/
- https://kubernetes.io/docs/tasks/configure-pod-container/security-context/
- https://kubernetes.io/docs/concepts/services-networking/network-policies/
- https://kubernetes.io/docs/concepts/security/secrets-good-practices/
