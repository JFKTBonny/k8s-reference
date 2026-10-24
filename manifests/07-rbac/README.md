# 07 - RBAC: ServiceAccounts, Roles and RoleBindings

Role-Based Access Control (RBAC) decides **who** can do **which actions** on **which resources**. Kubernetes denies by default: you get only the permissions you are given.

## Files

| File | Kind | What it does |
| --- | --- | --- |
| `serviceaccount.yaml` | ServiceAccount | An identity for an app: `pod-reader-sa` in `demo` |
| `role.yaml` | Role | Permission to get, list and watch pods and pod logs in `demo` |
| `rolebinding.yaml` | RoleBinding | Gives that Role to that ServiceAccount |

## The four RBAC objects

| Object | Scope | Answers |
| --- | --- | --- |
| **Role** | One namespace | *What* can be done (rules) |
| **ClusterRole** | Whole cluster | *What* can be done: cluster-wide kinds (nodes, PVs) or reusable in any namespace |
| **RoleBinding** | One namespace | *Who* gets a Role or ClusterRole, **in this namespace only** |
| **ClusterRoleBinding** | Whole cluster | *Who* gets a ClusterRole **in every namespace** |

Cluster-wide versions are in `objects/clusterrole.yaml` and `objects/clusterrolebinding.yaml`.

A useful pattern: define a **ClusterRole** once and reuse it with a **RoleBinding** in each namespace that needs it. The permissions apply only in that namespace.

**Who (subjects)**
- **User** and **Group**: people. Kubernetes has **no user objects**. Identities come from outside: client certificates, cloud IAM (AWS IAM / EKS access entries, Google accounts, Microsoft Entra ID), or OIDC.
- **ServiceAccount**: an identity for **pods**, stored as a Kubernetes object. Each namespace has a `default` ServiceAccount, used by pods that don't name one.

**What (rules)**

```yaml
rules:
  - apiGroups: [""]               # "" = core group (pods, services, secrets); "apps" = deployments, ...
    resources: ["pods", "pods/log"]  # pods/log, pods/exec are subresources, granted separately
    verbs: ["get", "list", "watch"]  # also: create, update, patch, delete, deletecollection
    # resourceNames: ["web-1"]    # optionally limit to specific objects
```

Rules only **add** permissions; there is no "deny" rule.

## How it is provisioned and enforced

1. Creating a ServiceAccount: the API server stores it. Since Kubernetes 1.24, no long-lived token Secret is created automatically.
2. Creating Roles and RoleBindings: they are stored, and take effect **immediately** for every later request.
3. A pod with `serviceAccountName: pod-reader-sa` gets a **short-lived token**, mounted by the kubelet at `/var/run/secrets/kubernetes.io/serviceaccount/token`. It expires and is renewed automatically (about every hour).
4. On **every API request** the API server:
   - **authenticates**: works out who is calling (certificate, cloud token, ServiceAccount token);
   - **authorizes**: the RBAC authorizer checks whether any binding grants that subject that verb on that resource in that namespace;
   - **admits**: admission controllers validate or modify the object;
   - only then carries out the request. A failure at authorization returns `403 Forbidden`.

You can't grant permissions you don't have yourself. This rule (privilege escalation prevention) keeps users from creating Roles more powerful than their own.

## Try it

```bash
kubectl apply -f manifests/00-namespace/namespace.yaml
kubectl apply -f manifests/07-rbac/

# Ask the API server what the ServiceAccount may do
kubectl auth can-i list pods -n demo --as=system:serviceaccount:demo:pod-reader-sa      # yes
kubectl auth can-i get pods/log -n demo --as=system:serviceaccount:demo:pod-reader-sa   # yes
kubectl auth can-i delete pods -n demo --as=system:serviceaccount:demo:pod-reader-sa    # no
kubectl auth can-i list pods -n default --as=system:serviceaccount:demo:pod-reader-sa   # no: other namespace
kubectl auth can-i --list -n demo --as=system:serviceaccount:demo:pod-reader-sa

# Use it from inside a pod
kubectl run rbac-test -n demo --rm -it --restart=Never \
  --image=registry.k8s.io/kubectl:v1.33.0 \
  --overrides='{"spec":{"serviceAccountName":"pod-reader-sa"}}' \
  -- get pods -n demo

# Get a temporary token for the ServiceAccount (for testing outside the cluster)
kubectl create token pod-reader-sa -n demo --duration=10m

# See the built-in roles
kubectl get clusterroles | grep -E '^(admin|edit|view|cluster-admin) '
kubectl describe clusterrole view
```

**Built-in ClusterRoles worth knowing**: `view` (read most things, not Secrets), `edit` (change most things, not RBAC), `admin` (full control of a namespace, including RBAC), `cluster-admin` (everything everywhere).

## Common mistakes

- **Using `cluster-admin` or `*` verbs "to make it work"**: grant only what the app needs, then expand when `can-i` shows something missing.
- **Forgetting subresources**: `pods` does not include `pods/log` or `pods/exec`.
- **Wrong `apiGroups`**: Deployments live in `apps`, not `""`. `kubectl api-resources` shows the group for every kind.
- **A RoleBinding's subject without `namespace`** for a ServiceAccount: it points at the wrong (or no) account.
- **Every pod using the `default` ServiceAccount**: give each app its own. Set `automountServiceAccountToken: false` for apps that never call the API.
- **Treating `list secrets` as harmless**: `list` returns full Secret contents, not only names.

## Read more

- https://kubernetes.io/docs/reference/access-authn-authz/rbac/
- https://kubernetes.io/docs/concepts/security/service-accounts/
- https://kubernetes.io/docs/concepts/security/rbac-good-practices/
