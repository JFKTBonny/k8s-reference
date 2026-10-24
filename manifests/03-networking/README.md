# 03 - Networking: Services, Gateway API and Ingress

Pods come and go and change IP each time. A **Service** gives a group of pods one stable name and IP. A **Gateway** with **HTTPRoutes** brings traffic from outside the cluster to those Services.

## Files

| File | Kind | What it does |
| --- | --- | --- |
| `service-clusterip.yaml` | Service | Internal name `web` for pods labelled `app: web` |
| `service-nodeport.yaml` | Service | Exposes them on port 30080 of every node (`localhost:8080` on this repo's kind cluster) |
| `service-loadbalancer.yaml` | Service | Asks the cloud for a public load balancer |
| `gateway.yaml` | Gateway | HTTP entry point on port 80 (HTTPS listener commented out) |
| `httproute.yaml` | HTTPRoute | `/api` → `api` Service, everything else → `web` Service |
| `ingress.legacy.yaml` | Ingress | Older way to do the same; reference only |

## The networking model

- Every pod gets its own IP. Any pod can reach any other pod directly, across nodes, with no NAT. The **CNI plugin** (Calico, Cilium, the cloud's own CNI) provides this.
- Services add a stable virtual IP and DNS name in front of a changing set of pods.
- **CoreDNS** resolves `web` (same namespace) or `web.demo.svc.cluster.local` (full name) to the Service IP.
- By default all traffic is allowed. Use **NetworkPolicy** to restrict it (see `objects/networkpolicy.yaml`).

## Service types

| Type | Reachable from | How it works | Typical use |
| --- | --- | --- | --- |
| `ClusterIP` (default) | Inside the cluster | Virtual IP, handled by kube-proxy/CNI on every node | Service-to-service calls |
| `NodePort` | `<any-node-IP>:30000-32767` | Builds on ClusterIP, also opens a port on every node | Local labs, behind your own LB |
| `LoadBalancer` | Internet or VPC | Builds on NodePort; the cloud controller creates an external LB | Simple public exposure on cloud |
| `ExternalName` | Inside the cluster | DNS CNAME to an outside host | Pointing at an external database |
| Headless (`clusterIP: None`) | Inside the cluster | No virtual IP; DNS returns the pod IPs | StatefulSets, client-side balancing |

## How a Service is provisioned

1. The API server stores the Service and assigns it a **ClusterIP** from the service range.
2. The **EndpointSlice controller** finds every pod that matches `selector` and is **Ready**, and lists their IPs in EndpointSlices. It keeps this list updated as pods come and go.
3. **kube-proxy** (or the CNI, such as Cilium) on every node programs iptables/IPVS/eBPF rules: traffic to `ClusterIP:port` is sent to one of the endpoint IPs on `targetPort`.
4. **CoreDNS** answers DNS for the Service name.
5. For `LoadBalancer` only: the **cloud controller manager** creates an AWS NLB/ELB, GCP load balancer or Azure LB and writes its address to `status.loadBalancer`. This takes 1 to 3 minutes; `EXTERNAL-IP` shows `<pending>` until then, and stays pending forever on kind unless you install cloud-provider-kind.

## Gateway API (recommended for HTTP/HTTPS from outside)

Gateway API splits responsibility into three objects:

| Object | Owned by | Defines |
| --- | --- | --- |
| **GatewayClass** | Platform / controller installer | Which controller implements gateways (`nginx`, `gke-l7-...`) |
| **Gateway** | Cluster operator | Listeners: ports, protocols, hostnames, TLS certificates |
| **HTTPRoute** | App team | Routing rules: host, path, headers → backend Services, weights |

**Provisioning**: a Gateway controller (here NGINX Gateway Fabric, installed by `clusters/addons/install.sh gateway`) watches Gateways of its class. For each one it deploys or configures a proxy, usually exposed with a `LoadBalancer` Service, and sets the Gateway's condition to `Programmed`. It then reads attached HTTPRoutes and turns their rules into proxy configuration. Without a controller, Gateways and Routes are stored but **nothing happens**.

HTTPRoute can also do weighted traffic splits (canary releases), header matching, redirects and URL rewrites, with no controller-specific annotations.

## Ingress (legacy)

Ingress is one object holding both listeners and routes. Features beyond basic host/path routing depend on controller-specific annotations. The Ingress API is frozen and the community **ingress-nginx controller was retired in March 2026**. Existing Ingresses keep working with other controllers, but new work should use Gateway API.

## Try it

```bash
# Needs the Deployment from 02-workloads
kubectl apply -f manifests/02-workloads/deployment.yaml
kubectl apply -f manifests/03-networking/service-clusterip.yaml

kubectl get svc web
kubectl get endpointslices -l kubernetes.io/service-name=web

# Call it from inside the cluster
kubectl run tmp --rm -it --image=busybox:1.36 --restart=Never -- wget -qO- http://web

# Call it from your machine
kubectl port-forward svc/web 8080:80          # then open http://localhost:8080

# NodePort on this repo's kind cluster
kubectl apply -f manifests/03-networking/service-nodeport.yaml
curl http://localhost:8080

# Gateway API (needs ./clusters/addons/install.sh gateway)
kubectl apply -f manifests/03-networking/gateway.yaml -f manifests/03-networking/httproute.yaml
kubectl get gateway web-gateway        # wait for PROGRAMMED=True and an ADDRESS
kubectl describe httproute web-route
```

## Common mistakes

- **Selector doesn't match pod labels**: the Service exists but has no endpoints. Check with `kubectl get endpointslices -l kubernetes.io/service-name=<svc>`.
- **`port` vs `targetPort`**: `port` is what clients call; `targetPort` is the container's port.
- **Pods not Ready**: failing readiness probes remove pods from endpoints, so the Service returns errors although the pods are Running.
- **LoadBalancer for every app**: each one is a separate billed cloud LB. Use one Gateway in front of many Services.
- **Gateway stuck not Programmed**: no controller installed, or `gatewayClassName` is wrong. `kubectl get gatewayclass` shows what exists.

## Read more

- https://kubernetes.io/docs/concepts/services-networking/service/
- https://kubernetes.io/docs/concepts/services-networking/gateway/
- https://gateway-api.sigs.k8s.io/
- https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/
