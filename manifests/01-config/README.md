# 01 - ConfigMaps and Secrets

ConfigMaps and Secrets keep configuration out of container images, so one image runs in dev, staging and prod with different settings.

## Files

| File | Kind | What it does |
| --- | --- | --- |
| `configmap.yaml` | ConfigMap | Two settings (`LOG_LEVEL`, `FEATURE_X`) and one file (`app.properties`) |
| `secret.example.yaml` | Secret | DB username and password, **placeholder values** |
| `deployment-using-config.yaml` | Deployment | Consumes both: as env vars and as a mounted file |

## Role in Kubernetes

| | ConfigMap | Secret |
| --- | --- | --- |
| Holds | Non-sensitive settings, config files | Passwords, tokens, keys, certificates |
| Stored as | Plain text | Base64 (encoding, **not** encryption) |
| Size limit | 1 MiB | 1 MiB |
| Visible to | Anyone who can read ConfigMaps | Restricted by RBAC; often only the app |
| Extra protection | None | Can be encrypted at rest in etcd; kept in memory (tmpfs) on nodes |

Built-in Secret types: `Opaque` (generic), `kubernetes.io/tls` (cert + key, used by Gateway/Ingress), `kubernetes.io/dockerconfigjson` (registry login for `imagePullSecrets`), `kubernetes.io/service-account-token`.

## How they are provisioned

1. The API server stores the object in etcd. No controller acts on it, and nothing runs.
2. When a **pod** references it, the **kubelet** on that pod's node fetches it and delivers it to the container:
   - **As environment variables** (`env`, `envFrom`): read **once at container start**. Later changes are not seen until the pod restarts.
   - **As a mounted volume**: each key becomes a file. The kubelet **refreshes the files** within about a minute of a change (not with `subPath` mounts).
3. If a pod references a ConfigMap/Secret or key that does not exist, the container does not start. The status is `CreateContainerConfigError`. Mark it `optional: true` if that is acceptable.

## Ways to consume them

```yaml
envFrom:                         # every key becomes an env var
  - configMapRef:
      name: app-config

env:                             # one key, renamed
  - name: DB_PASSWORD
    valueFrom:
      secretKeyRef:
        name: db-creds
        key: password

volumes:                         # keys become files under mountPath
  - name: config-files
    configMap:
      name: app-config
```

## Try it

```bash
kubectl apply -f manifests/01-config/configmap.yaml
kubectl apply -f manifests/01-config/secret.example.yaml
kubectl apply -f manifests/01-config/deployment-using-config.yaml

POD=$(kubectl get pod -l app=api -o jsonpath='{.items[0].metadata.name}')
kubectl exec "$POD" -- env | grep -E 'LOG_LEVEL|DB_'
kubectl exec "$POD" -- cat /etc/app/app.properties

# Decode a secret value
kubectl get secret db-creds -o jsonpath='{.data.password}' | base64 -d; echo

# Change config, then restart to pick up env var changes
kubectl edit configmap app-config
kubectl rollout restart deployment/api
```

Create them without YAML (good for real secrets, which never go in git):

```bash
kubectl create configmap app-config --from-literal=LOG_LEVEL=debug --from-file=app.properties
kubectl create secret generic db-creds --from-literal=username=app --from-literal=password='real-password'
kubectl create secret tls app-tls --cert=tls.crt --key=tls.key
```

## Managing real secrets

Committing a Secret YAML, even base64-encoded, publishes the password. In real projects use one of:

- **External Secrets Operator**: syncs from AWS Secrets Manager, GCP Secret Manager, Azure Key Vault or Vault.
- **Sealed Secrets**: encrypts the Secret so the encrypted file is safe to commit.
- **SOPS**: encrypts values in YAML files, decrypted at deploy time.
- **Secrets Store CSI Driver**: mounts secrets from the cloud vault directly as files.

## Common mistakes

- Expecting env vars to update after `kubectl edit configmap`. They don't; restart the pods.
- Putting the value under `data:` without base64-encoding it. Use `stringData:` for plain text.
- Granting broad `get secrets` rights. Anyone who can create a pod in the namespace can also mount any Secret in it.
- `FEATURE_X: true` without quotes: ConfigMap values must be strings, so write `"true"`.

## Read more

- https://kubernetes.io/docs/concepts/configuration/configmap/
- https://kubernetes.io/docs/concepts/configuration/secret/
- https://kubernetes.io/docs/concepts/security/secrets-good-practices/
