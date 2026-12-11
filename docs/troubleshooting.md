# Troubleshooting

Start with `kubectl describe` (Events at the bottom) and `kubectl logs --previous`.

## The 60-second triage

```bash
kubectl get pods -o wide                                     # STATUS, RESTARTS, NODE
kubectl describe pod <pod>                                   # Events at the bottom: the "why"
kubectl logs <pod> --previous                                # output of the crashed run
kubectl get events -n <ns> --sort-by=.lastTimestamp | tail -20
kubectl get endpointslices -l kubernetes.io/service-name=<svc>   # does the Service have pods?
kubectl get pods --show-labels                               # do labels match the selector?
```

Work **outside in**: Is the object there? Scheduled? Image pulled? Container started? Ready? Receiving traffic?

## Pod status table

| Status | Usual cause | First check |
| --- | --- | --- |
| Pending | No node has enough CPU/memory, taint not tolerated, affinity/spread unsatisfiable, or PVC not bound | `kubectl describe pod` -> Events (`0/3 nodes are available: ...`) |
| ContainerCreating (stuck) | Volume can't attach/mount, Secret/ConfigMap volume missing, CNI not ready | `kubectl describe pod`; `kubectl get pvc`; CNI pods in `kube-system` |
| ImagePullBackOff / ErrImagePull | Wrong image name/tag, private registry without credentials, rate limit, wrong architecture | Image name; `imagePullSecrets`; `docker manifest inspect <image>` |
| CrashLoopBackOff | App exits on start: bad config, missing env, failing liveness probe | `kubectl logs --previous`; exit code in `describe` |
| Init:CrashLoopBackOff / Init:0/1 | An init container fails or waits forever (dependency not up) | `kubectl logs <pod> -c <init-container>` |
| OOMKilled | Container exceeded its memory limit (exit code 137) | Raise `limits.memory` or fix the leak; JVM/Node heap flags |
| CreateContainerConfigError | Referenced ConfigMap/Secret or key missing | `kubectl get cm,secret`; key names |
| CreateContainerError / RunContainerError | Bad command/entrypoint, mount path conflict | `kubectl describe pod` |
| Running, 0/1 Ready | Readiness probe failing: wrong port/path, app slow to start | `describe` -> `Readiness probe failed`; `kubectl exec` and curl it |
| Running but no traffic | Service selector doesn't match pod labels, or `targetPort` wrong | `kubectl get endpointslices`; compare labels |
| Evicted | Node ran out of memory/disk (node pressure) | `kubectl describe node` -> Conditions; set requests correctly |
| Terminating (stuck) | Finalizer not removed, node unreachable, app ignoring SIGTERM | See "Stuck deleting" below |
| Completed (in a Deployment) | Main process exits successfully: it is not a long-running server | Command/args; use a Job instead |
| PVC Pending | No default StorageClass (common on new EKS), or `WaitForFirstConsumer` and no pod yet | `kubectl get storageclass`; `kubectl describe pvc` |
| Gateway not Programmed | No controller installed or wrong `gatewayClassName` | `kubectl get gatewayclass`; `kubectl describe gateway` |
| HPA `<unknown>/70%` | metrics-server missing, or the pods have no CPU requests | `kubectl top pods`; requests set? |

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Exited normally. In a Deployment that is still a restart: servers shouldn't exit |
| 1 | Generic application error: read the logs |
| 126 | Command found but not executable (permissions) |
| 127 | Command not found: typo in `command`, or a shell isn't in the image |
| 137 | SIGKILL: OOMKilled, or killed after `terminationGracePeriodSeconds` |
| 139 | Segmentation fault |
| 143 | SIGTERM: normal graceful shutdown |

```bash
kubectl get pod <pod> -o jsonpath='{.status.containerStatuses[*].lastState.terminated}'
```

## Debugging sequence

```bash
kubectl get pods -o wide
kubectl describe pod <pod>
kubectl logs <pod> --previous
kubectl get events -n <namespace> --sort-by=.metadata.creationTimestamp
kubectl get endpoints <service>
kubectl get pods --show-labels
```

## Crashes too fast to exec into

Override the command so the container just sleeps, then poke around:

```bash
kubectl debug <pod> -it --copy-to=<pod>-debug --container=<container> -- sh
# or, in the Deployment for a moment:
kubectl patch deploy web --type=json -p '[{"op":"add","path":"/spec/template/spec/containers/0/command","value":["sleep","infinity"]}]'
# remember to roll it back: kubectl rollout undo deploy/web
```

## Networking from inside the cluster

```bash
kubectl run netdebug --rm -it --image=nicolaka/netshoot --restart=Never -- bash
# inside the pod:
nslookup web
curl -v http://web.demo.svc.cluster.local
```

Walk the path one hop at a time:

```bash
# 1. Does the pod answer on its own IP?
kubectl get pod <pod> -o wide                  # note the IP
curl http://<pod-ip>:<containerPort>           # from netdebug
# 2. Does the Service have endpoints?
kubectl get endpointslices -l kubernetes.io/service-name=web
# 3. Does DNS resolve?
nslookup web.demo.svc.cluster.local
# 4. Does the Service IP answer?
curl http://web.demo.svc.cluster.local:<port>
# 5. Is a NetworkPolicy in the way?
kubectl get networkpolicy -n demo
```

Service has **no endpoints**? Compare `kubectl get svc web -o jsonpath='{.spec.selector}'` with `kubectl get pods --show-labels`, and check the pods are Ready.

## DNS problems

```bash
kubectl -n kube-system get pods -l k8s-app=kube-dns
kubectl -n kube-system logs -l k8s-app=kube-dns
kubectl run dnstest --rm -it --restart=Never --image=busybox:1.36 -- nslookup kubernetes.default
kubectl exec <pod> -- cat /etc/resolv.conf     # search domains, ndots:5
```

`ndots:5` means a name with fewer than 5 dots is tried with every search domain first. For external names called often, end them with a dot (`api.example.com.`) to skip that.

## Stuck deleting (Terminating forever)

```bash
# Pod on a dead node: the kubelet can't confirm it's gone
kubectl delete pod <pod> --grace-period=0 --force

# Object held by a finalizer
kubectl get <kind> <name> -o jsonpath='{.metadata.finalizers}'
kubectl patch <kind> <name> --type=merge -p '{"metadata":{"finalizers":null}}'   # last resort: skips cleanup

# Namespace stuck Terminating: find what is left inside
kubectl api-resources --verbs=list --namespaced -o name | xargs -n1 kubectl get -n <ns> --ignore-not-found --show-kind
kubectl get ns <ns> -o jsonpath='{.status.conditions}'
```

A finalizer exists so a controller can clean something up (a cloud load balancer, a volume). Removing it by hand may leave that resource behind, so find out which controller owns it first.

## Node problems

```bash
kubectl get nodes
kubectl describe node <node>          # Conditions: Ready, MemoryPressure, DiskPressure, PIDPressure
kubectl top nodes
kubectl get pods -A -o wide --field-selector spec.nodeName=<node>
```

| Node state | Usual cause |
| --- | --- |
| NotReady | kubelet stopped, container runtime down, CNI broken, node out of resources |
| DiskPressure | Images and logs filled the disk; kubelet starts evicting pods and garbage-collecting images |
| MemoryPressure | Pods with no or low memory limits use more than the node has |
| SchedulingDisabled | Someone cordoned it: `kubectl uncordon <node>` |

## Debug a node

```bash
kubectl debug node/<node-name> -it --image=busybox:1.36
# host filesystem is mounted at /host
chroot /host            # then journalctl -u kubelet, crictl ps, df -h
```

## Ephemeral debug container (no shell in the image)

```bash
kubectl debug -it <pod> --image=busybox:1.36 --target=<container-name>
# --target shares the process namespace: ps aux shows the app; its files are at /proc/1/root/
```

## Rollout problems

```bash
kubectl rollout status deploy/web              # "Waiting for ... new replicas" = new pods not becoming Ready
kubectl get rs -l app=web                      # old and new ReplicaSets side by side
kubectl describe deploy web                    # Conditions: Progressing=False, ProgressDeadlineExceeded
kubectl rollout undo deploy/web
```

## Gateway API routing

```bash
kubectl get gatewayclass
kubectl get gateway,httproute -A
kubectl describe gateway web-gateway           # Accepted / Programmed conditions, address
kubectl describe httproute web                 # Parents: Accepted, ResolvedRefs
```

`ResolvedRefs: False` on an HTTPRoute usually means a wrong Service name/port, or a Service in another namespace without a `ReferenceGrant`.

## RBAC "forbidden"

```text
Error from server (Forbidden): pods is forbidden: User "system:serviceaccount:demo:app" cannot list resource "pods" in API group "" in the namespace "demo"
```

The message tells you everything: **who** (`system:serviceaccount:demo:app`), **verb** (`list`), **resource** (`pods`), **API group** (`""` = core), **namespace** (`demo`). Then:

```bash
kubectl auth can-i list pods -n demo --as=system:serviceaccount:demo:app
kubectl get rolebinding,clusterrolebinding -A -o wide | grep <subject>
```
