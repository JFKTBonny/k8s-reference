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

## Shell setup (bash)

```bash
echo 'source <(kubectl completion bash)' >> ~/.bashrc
echo 'alias k=kubectl' >> ~/.bashrc
echo 'complete -o default -F __start_kubectl k' >> ~/.bashrc
source ~/.bashrc
```
