# Exercises

Hands-on drills in the style of the CKAD/CKA exams. Run them against the local kind cluster (`make kind-up && make addons`). Try each one before opening the solution. Aim for speed: use imperative commands and `--dry-run=client -o yaml`, then edit.

Setup once:

```bash
kubectl create namespace drills
kubectl config set-context --current --namespace=drills
source tools/k8s-aliases.sh     # optional: k, kgp, $do, ...
```

---

## Level 1: core objects

### 1.1 Pod with labels and resources

Create a pod `nginx` (image `nginx:1.27`) with label `tier=frontend`, requesting 100m CPU and 64Mi memory, with a 128Mi memory limit.

<details><summary>Solution</summary>

```bash
kubectl run nginx --image=nginx:1.27 --labels=tier=frontend --dry-run=client -o yaml > 1.1.yaml
# add under the container:
#   resources:
#     requests: {cpu: 100m, memory: 64Mi}
#     limits: {memory: 128Mi}
kubectl apply -f 1.1.yaml
kubectl get pod nginx --show-labels
```
</details>

### 1.2 Deployment, scale, expose

Create Deployment `web` with 3 replicas of `nginx:1.27`, expose it as ClusterIP Service `web` on port 80, then scale to 5 and check the Service has 5 endpoints.

<details><summary>Solution</summary>

```bash
kubectl create deployment web --image=nginx:1.27 --replicas=3 --port=80
kubectl expose deployment web --port=80
kubectl scale deployment web --replicas=5
kubectl get endpointslices -l kubernetes.io/service-name=web
```
</details>

### 1.3 Rolling update and rollback

Update `web` to `nginx:1.27.3`, record why, check history, then roll back to the previous revision.

<details><summary>Solution</summary>

```bash
kubectl set image deployment/web nginx=nginx:1.27.3
kubectl annotate deployment web kubernetes.io/change-cause="upgrade to 1.27.3"
kubectl rollout status deployment/web
kubectl rollout history deployment/web
kubectl rollout undo deployment/web
```
The container name created by `kubectl create deployment` is the image name without the tag (`nginx`).
</details>

### 1.4 ConfigMap and Secret as env and files

Create ConfigMap `app-cfg` with `MODE=dev` and Secret `app-sec` with `TOKEN=s3cr3t`. Run pod `cfg` (`busybox:1.36`, `sleep 3600`) that gets `MODE` as an env var and mounts the Secret at `/etc/sec`.

<details><summary>Solution</summary>

```bash
kubectl create configmap app-cfg --from-literal=MODE=dev
kubectl create secret generic app-sec --from-literal=TOKEN=s3cr3t
kubectl run cfg --image=busybox:1.36 --dry-run=client -o yaml -- sleep 3600 > 1.4.yaml
```
```yaml
spec:
  containers:
    - name: cfg
      image: busybox:1.36
      args: ["sleep", "3600"]
      envFrom:
        - configMapRef: {name: app-cfg}
      volumeMounts:
        - {name: sec, mountPath: /etc/sec, readOnly: true}
  volumes:
    - name: sec
      secret: {secretName: app-sec}
```
```bash
kubectl apply -f 1.4.yaml
kubectl exec cfg -- sh -c 'echo $MODE; cat /etc/sec/TOKEN'
```
</details>

### 1.5 Job and CronJob

Create a Job `pi` that computes 100 digits of pi with `perl:5.40 perl -Mbignum=bpi -wle 'print bpi(100)'`, with `backoffLimit: 2`. Then a CronJob `hello` that prints the date every minute and keeps only 2 successful Jobs.

<details><summary>Solution</summary>

```bash
kubectl create job pi --image=perl:5.40 --dry-run=client -o yaml -- perl -Mbignum=bpi -wle 'print bpi(100)' > 1.5.yaml
# add spec.backoffLimit: 2
kubectl apply -f 1.5.yaml && kubectl wait --for=condition=complete job/pi --timeout=120s && kubectl logs job/pi

kubectl create cronjob hello --image=busybox:1.36 --schedule="* * * * *" --dry-run=client -o yaml -- date > cron.yaml
# add spec.successfulJobsHistoryLimit: 2
kubectl apply -f cron.yaml
```
</details>

---

## Level 2: probes, scheduling, scaling

### 2.1 Probes

Give `web` a readiness probe (`GET /` on port 80, every 5 s) and a liveness probe (TCP 80, starting after 10 s). Then break readiness (path `/nope`) and watch what happens to the endpoints, and restore it.

<details><summary>Solution</summary>

```bash
kubectl edit deployment web
```
```yaml
readinessProbe:
  httpGet: {path: /, port: 80}
  periodSeconds: 5
livenessProbe:
  tcpSocket: {port: 80}
  initialDelaySeconds: 10
```
Changing the path to `/nope` makes the new pods never become Ready. Because of `maxUnavailable`, the rollout stalls and old pods keep serving: `kubectl rollout status` hangs. `kubectl rollout undo deployment/web` fixes it.
</details>

### 2.2 Pending pod

Create a pod requesting `cpu: 100` (100 cores). Explain why it is Pending, using only kubectl.

<details><summary>Solution</summary>

```bash
kubectl run big --image=nginx:1.27 --overrides='{"spec":{"containers":[{"name":"big","image":"nginx:1.27","resources":{"requests":{"cpu":"100"}}}]}}'
kubectl describe pod big | tail -5     # 0/3 nodes are available: ... Insufficient cpu
kubectl delete pod big
```
</details>

### 2.3 Dedicated node

Reserve one worker node for pods that tolerate `team=data:NoSchedule`, then run a pod that lands on it, and only on it.

<details><summary>Solution</summary>

```bash
NODE=$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o name | head -1 | cut -d/ -f2)
kubectl taint node $NODE team=data:NoSchedule
kubectl label node $NODE team=data
```
```yaml
spec:
  nodeSelector: {team: data}
  tolerations:
    - {key: team, operator: Equal, value: data, effect: NoSchedule}
```
Clean up: `kubectl taint node $NODE team-` and `kubectl label node $NODE team-`. See `manifests/09-scheduling/`.
</details>

### 2.4 Autoscaling

Create an HPA for `web`: 2-6 replicas at 50% CPU. What must be true for it to show a real percentage instead of `<unknown>`?

<details><summary>Solution</summary>

```bash
kubectl autoscale deployment web --min=2 --max=6 --cpu-percent=50
kubectl get hpa web --watch
```
metrics-server must be running (`kubectl top pods` works), and **every container has a CPU request**: utilization is a percentage of the request.
</details>

### 2.5 Multi-container pod

Pod `logger`: an init container writes `hello` to `/data/index.html`, the main `nginx:1.27` container serves `/data` as its web root, and a native sidecar (`busybox:1.36`) tails the access log.

<details><summary>Solution</summary>

See `manifests/02-workloads/pod-sidecar.yaml` for the full pattern. Key points: share an `emptyDir` volume; native sidecars go in `initContainers` with `restartPolicy: Always`; mount the same volume for logs (`/var/log/nginx`).
</details>

---

## Level 3: networking, security, troubleshooting

### 3.1 Cross-namespace DNS

From a pod in `default`, reach the `web` Service in `drills`. What are the three names that work, and from where?

<details><summary>Solution</summary>

```bash
kubectl -n default run t --rm -it --restart=Never --image=busybox:1.36 -- wget -qO- web.drills
```
`web` (same namespace only), `web.drills`, `web.drills.svc.cluster.local` (anywhere).
</details>

### 3.2 Lock down a namespace

In `drills`: deny all ingress traffic, then allow only pods labelled `role=client` to reach `app=web` on port 80. Prove it.

<details><summary>Solution</summary>

`kubectl create deployment web` already labels the pods `app=web`. Apply a `podSelector: {}` Ingress deny policy, plus an allow policy for `app: web` from `podSelector: {matchLabels: {role: client}}` on port 80 (see `manifests/08-security/`).
```bash
kubectl run c1 --rm -it --restart=Never --image=busybox:1.36 -- wget -qO- -T3 web                          # times out
kubectl run c2 --rm -it --restart=Never --image=busybox:1.36 --labels=role=client -- wget -qO- -T3 web   # works
```
Needs a CNI that enforces NetworkPolicy.
</details>

### 3.3 RBAC for a CI bot

Create ServiceAccount `deployer` that can get, list, update and patch Deployments in `drills` only. Verify it cannot delete them, and cannot touch other namespaces.

<details><summary>Solution</summary>

```bash
kubectl create serviceaccount deployer
kubectl create role deployer --verb=get,list,update,patch --resource=deployments.apps
kubectl create rolebinding deployer --role=deployer --serviceaccount=drills:deployer
kubectl auth can-i patch deployments --as=system:serviceaccount:drills:deployer          # yes
kubectl auth can-i delete deployments --as=system:serviceaccount:drills:deployer         # no
kubectl auth can-i list deployments -n default --as=system:serviceaccount:drills:deployer # no
```
</details>

### 3.4 Fix the broken app

Apply this and make it serve traffic through the Service. There are **three** bugs.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata: {name: broken}
spec:
  replicas: 2
  selector: {matchLabels: {app: broken}}
  template:
    metadata: {labels: {app: broken}}
    spec:
      containers:
        - name: web
          image: nginx:1.277
          readinessProbe:
            httpGet: {path: /, port: 8080}
---
apiVersion: v1
kind: Service
metadata: {name: broken}
spec:
  selector: {app: brokn}
  ports: [{port: 80, targetPort: 80}]
```

<details><summary>Solution</summary>

1. `nginx:1.277` doesn't exist → `ImagePullBackOff`. Use `nginx:1.27`.
2. Readiness probe on port 8080, but nginx listens on 80 → pods never Ready.
3. Service selector `app: brokn` typo → no endpoints.

Found with: `kubectl get pods`, `kubectl describe pod`, `kubectl get endpointslices -l kubernetes.io/service-name=broken`.
</details>

### 3.5 Find the noisy pod

Which pod in the cluster uses the most memory? Which has restarted most? One command each.

<details><summary>Solution</summary>

```bash
kubectl top pods -A --sort-by=memory | head -2
kubectl get pods -A --sort-by='.status.containerStatuses[0].restartCount' | tail -1
```
</details>

### 3.6 Cluster admin (CKA style)

Cordon and drain a worker, confirm its pods moved, then bring it back. Then list every image running in the cluster, de-duplicated.

<details><summary>Solution</summary>

```bash
kubectl drain <node> --ignore-daemonsets --delete-emptydir-data
kubectl get pods -A -o wide | grep <node>     # only DaemonSet pods left
kubectl uncordon <node>

kubectl get pods -A -o jsonpath='{range .items[*]}{range .spec.containers[*]}{.image}{"\n"}{end}{end}' | sort -u
```
</details>

---

Clean up:

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace drills
```

## Exam-speed tips

- `alias k=kubectl`, completion on, and `export do="--dry-run=client -o yaml"`.
- Generate, don't type: `k create ... $do > x.yaml`, then edit.
- `k explain <kind>.spec.<field>` instead of searching docs.
- Vim: `set expandtab tabstop=2 shiftwidth=2` in `~/.vimrc`; `:set paste` before pasting YAML.
- Always check which context and namespace a task wants before you start it.
- `k replace --force -f x.yaml` for changes to immutable fields on a pod.
