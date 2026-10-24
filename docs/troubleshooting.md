# Troubleshooting

Start with `kubectl describe` (Events at the bottom) and `kubectl logs --previous`.

| Status | Usual cause | First check |
| --- | --- | --- |
| Pending | No node has enough CPU/memory, or PVC not bound | `kubectl describe pod` -> Events |
| ImagePullBackOff / ErrImagePull | Wrong image name/tag, or private registry without credentials | Image name; `imagePullSecrets` |
| CrashLoopBackOff | App exits on start: bad config, missing env, failing liveness probe | `kubectl logs --previous` |
| OOMKilled | Container exceeded its memory limit | Raise `limits.memory` or fix the leak |
| CreateContainerConfigError | Referenced ConfigMap/Secret or key missing | `kubectl get cm,secret` |
| Running but no traffic | Service selector does not match pod labels, or readiness failing | `kubectl get endpoints <svc>` |
| PVC Pending | No default StorageClass (common on new EKS) | `kubectl get storageclass` |
| Gateway not Programmed | No controller installed or wrong `gatewayClassName` | `kubectl get gatewayclass`; `kubectl describe gateway` |

## Debugging sequence

```bash
kubectl get pods -o wide
kubectl describe pod <pod>
kubectl logs <pod> --previous
kubectl get events -n <namespace> --sort-by=.metadata.creationTimestamp
kubectl get endpoints <service>
kubectl get pods --show-labels
```

## Networking from inside the cluster

```bash
kubectl run netdebug --rm -it --image=nicolaka/netshoot --restart=Never -- bash
# inside the pod:
nslookup web
curl -v http://web.demo.svc.cluster.local
```

## Ephemeral debug container (no shell in the image)

```bash
kubectl debug -it <pod> --image=busybox:1.36 --target=<container-name>
```

## Debug a node

```bash
kubectl debug node/<node-name> -it --image=busybox:1.36
# host filesystem is mounted at /host
```

## Gateway API routing

```bash
kubectl get gatewayclass
kubectl get gateway,httproute -A
kubectl describe gateway web-gateway
kubectl describe httproute web
```
