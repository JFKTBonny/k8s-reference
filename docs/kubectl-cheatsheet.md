# kubectl cheatsheet

Add `-n <namespace>` or `-A` (all namespaces) to any command.

## Viewing resources

```bash
kubectl get pods
kubectl get pods -o wide
kubectl get pods -A
kubectl get pods -l app=web
kubectl get deploy,svc,gateway,httproute
kubectl get all -n demo
kubectl get pod <pod> -o yaml
kubectl get pods --watch
kubectl describe pod <pod>
kubectl api-resources
kubectl explain deployment.spec.strategy
```

## Creating and applying

```bash
kubectl apply -f manifests/02-workloads/deployment.yaml
kubectl apply -f manifests/02-workloads/
kubectl apply -k apps/web/overlays/dev
kubectl diff -f manifests/02-workloads/deployment.yaml
kubectl delete -f manifests/02-workloads/deployment.yaml
kubectl create namespace demo
```

## Generating YAML (dry run)

```bash
kubectl create deployment web --image=nginx:1.27 --replicas=3 --dry-run=client -o yaml > deployment.yaml
kubectl expose deployment web --port=80 --target-port=80 --dry-run=client -o yaml > service.yaml
kubectl run debug --image=busybox:1.36 --restart=Never --dry-run=client -o yaml -- sleep 3600 > pod.yaml
```

## Logs and debugging

```bash
kubectl logs <pod>
kubectl logs -f <pod>
kubectl logs <pod> -c <container>
kubectl logs <pod> --previous
kubectl logs -l app=web --tail=100
kubectl exec -it <pod> -- sh
kubectl port-forward svc/web 8080:80
kubectl get events --sort-by=.metadata.creationTimestamp
kubectl top pods
kubectl top nodes
```

## Deployments and rollouts

```bash
kubectl scale deployment web --replicas=5
kubectl set image deployment/web web=nginx:1.27.2
kubectl rollout status deployment/web
kubectl rollout history deployment/web
kubectl rollout undo deployment/web
kubectl rollout undo deployment/web --to-revision=2
kubectl rollout restart deployment/web
```

## Contexts and namespaces

```bash
kubectl config get-contexts
kubectl config current-context
kubectl config use-context kind-dev
kubectl config set-context --current --namespace=demo
```

## Nodes

```bash
kubectl get nodes
kubectl cordon <node>
kubectl drain <node> --ignore-daemonsets --delete-emptydir-data
kubectl uncordon <node>
```

## Secrets and config

```bash
kubectl create configmap app-config --from-literal=LOG_LEVEL=info
kubectl create secret generic db-creds --from-literal=username=app --from-literal=password='change-me'
kubectl get secret db-creds -o jsonpath='{.data.password}' | base64 -d
kubectl create secret tls app-tls --cert=tls.crt --key=tls.key
```

## Jobs

```bash
kubectl get jobs,cronjobs
kubectl logs job/db-migrate
kubectl create job manual-backup --from=cronjob/nightly-backup
kubectl patch cronjob nightly-backup -p '{"spec":{"suspend":true}}'
```

## Permissions

```bash
kubectl auth can-i list pods -n demo
kubectl auth can-i --list -n demo
kubectl auth can-i list pods -n demo --as=system:serviceaccount:demo:pod-reader-sa
```

## Output formatting: jsonpath, custom-columns, sorting

```bash
# One field
kubectl get pod web-abc -o jsonpath='{.status.podIP}'
# One line per item
kubectl get pods -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.spec.nodeName}{"\n"}{end}'
# Filter inside jsonpath
kubectl get nodes -o jsonpath='{.items[*].status.addresses[?(@.type=="InternalIP")].address}'
# Table with your own columns
kubectl get pods -o custom-columns=NAME:.metadata.name,NODE:.spec.nodeName,IMAGE:.spec.containers[*].image
kubectl get pods -o custom-columns=NAME:.metadata.name,RESTARTS:.status.containerStatuses[0].restartCount --sort-by=.status.containerStatuses[0].restartCount
# Sort
kubectl get pods --sort-by=.metadata.creationTimestamp
kubectl get events -A --sort-by=.lastTimestamp
# Names only (great for loops)
kubectl get pods -o name
# Labels as columns
kubectl get pods -L app,version
# Server-side filtering by field
kubectl get pods -A --field-selector=status.phase!=Running
kubectl get pods -A --field-selector=spec.nodeName=<node>
# With jq, for anything jsonpath can't do
kubectl get pods -o json | jq -r '.items[] | select(.status.containerStatuses[]?.restartCount > 3) | .metadata.name'
```

## Changing objects in place

```bash
kubectl edit deployment web                              # opens $EDITOR (KUBE_EDITOR wins)
kubectl label pod web-abc env=dev                        # add
kubectl label pod web-abc env=prod --overwrite           # change
kubectl label pod web-abc env-                           # remove (trailing -)
kubectl annotate deployment web kubernetes.io/change-cause="bump to 1.27.3"
# Strategic merge patch (default): merges lists by name
kubectl patch deployment web -p '{"spec":{"template":{"spec":{"containers":[{"name":"web","image":"nginx:1.27.3"}]}}}}'
# JSON patch: exact operations, works on any list index
kubectl patch deployment web --type=json -p '[{"op":"replace","path":"/spec/replicas","value":4}]'
kubectl set env deployment/web LOG_LEVEL=debug
kubectl set resources deployment web -c web --requests=cpu=200m,memory=256Mi --limits=memory=512Mi
kubectl replace --force -f pod.yaml                      # delete + recreate (for immutable fields)
```

## Server-side apply and dry runs

```bash
kubectl apply --server-side -f manifests/02-workloads/   # field ownership tracked by the API server
kubectl apply --dry-run=server -f file.yaml              # runs admission + validation, saves nothing
kubectl diff -k apps/web/overlays/prod                   # what would change in the live cluster
kubectl get deploy web -o yaml --show-managed-fields     # who owns which field
```

## Waiting (scripts and CI)

```bash
kubectl wait --for=condition=Available deployment/web --timeout=120s
kubectl wait --for=condition=Ready pod -l app=web --timeout=60s
kubectl wait --for=condition=complete job/db-migrate --timeout=300s
kubectl wait --for=delete pod/web-abc --timeout=60s
kubectl wait --for=jsonpath='{.status.phase}'=Active namespace/demo
kubectl rollout status deployment/web --timeout=120s     # non-zero exit if the rollout fails
```

## Debugging power moves

```bash
kubectl logs deploy/web --all-containers --since=10m --timestamps
kubectl logs -l app=web --prefix --max-log-requests=10 -f   # all replicas at once
kubectl exec deploy/web -- env                             # any pod of the Deployment
kubectl cp demo/web-abc:/etc/nginx/nginx.conf ./nginx.conf
kubectl debug web-abc -it --copy-to=web-debug --container=web -- sh   # copy of the pod, with a shell
kubectl debug web-abc -it --copy-to=web-debug --set-image=*=busybox:1.36
kubectl run tmp --rm -it --restart=Never --image=busybox:1.36 -- sh
kubectl get --raw /readyz?verbose                          # API server health checks
kubectl get --raw /api/v1/nodes/<node>/proxy/stats/summary | jq '.node.memory'
kubectl events --for pod/web-abc --watch                   # newer kubectl events command
kubectl top pods -A --sort-by=memory | head
kubectl top pods --containers
```

## Discovery and inspection

```bash
kubectl api-resources --namespaced=true -o wide          # every kind, short names, verbs
kubectl api-resources --api-group=apps
kubectl api-versions
kubectl explain pod.spec.containers.securityContext
kubectl explain deployment --recursive | less
kubectl get all,cm,secret,pvc,ingress,gateway,httproute -n demo   # "all" isn't really all
kubectl get crd
kubectl version
kubectl cluster-info
kubectl get --raw /metrics | head
# Everything in a namespace, every kind (slow but complete)
kubectl api-resources --verbs=list --namespaced -o name | xargs -n1 kubectl get -n demo --ignore-not-found --show-kind
```

## Cleanup

```bash
kubectl delete pods -l app=web
kubectl delete pod web-abc --grace-period=0 --force       # last resort: skips graceful shutdown
kubectl delete pods -A --field-selector=status.phase=Succeeded
kubectl delete pods -A --field-selector=status.phase=Failed
kubectl delete all -l app.kubernetes.io/part-of=k8s-reference -A
```

## Imperative generators (fast YAML)

```bash
kubectl create deployment web --image=nginx:1.27 --replicas=3 --port=80 --dry-run=client -o yaml
kubectl create service clusterip web --tcp=80:8080 --dry-run=client -o yaml
kubectl create job once --image=busybox:1.36 --dry-run=client -o yaml -- echo hi
kubectl create cronjob nightly --image=busybox:1.36 --schedule="0 2 * * *" --dry-run=client -o yaml -- echo hi
kubectl create role pod-reader --verb=get,list,watch --resource=pods --dry-run=client -o yaml
kubectl create rolebinding pr --role=pod-reader --serviceaccount=demo:app --dry-run=client -o yaml
kubectl create ingress web --rule="app.example.com/*=web:80" --dry-run=client -o yaml
kubectl create quota q --hard=pods=10,requests.cpu=2 --dry-run=client -o yaml
kubectl create pdb web --selector=app=web --max-unavailable=1 --dry-run=client -o yaml
kubectl autoscale deployment web --min=2 --max=10 --cpu-percent=70 --dry-run=client -o yaml
kubectl create token app -n demo --duration=1h            # short-lived ServiceAccount token
```

## Shell setup (bash)

```bash
echo 'source <(kubectl completion bash)' >> ~/.bashrc
echo 'alias k=kubectl' >> ~/.bashrc
echo 'complete -o default -F __start_kubectl k' >> ~/.bashrc
source ~/.bashrc
```

More aliases and helper functions: `source tools/k8s-aliases.sh` (see that file for the list).

```bash
# Handy environment variables
export KUBE_EDITOR="code --wait"        # or vim, nano
export do="--dry-run=client -o yaml"    # kubectl create deploy x --image=nginx $do
export now="--grace-period=0 --force"   # kubectl delete pod x $now
```

Multiple kubeconfigs: `export KUBECONFIG=~/.kube/config:~/.kube/eks.yaml`, then `kubectl config view --flatten > merged.yaml` to merge them.
