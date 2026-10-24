# Google GKE

Creates a regional Standard cluster (3 zones x 1 `e2-standard-4` node, autoscaling to 3 per zone), or an Autopilot cluster.

## Install the tools

```bash
# macOS
brew install --cask google-cloud-sdk
brew install kubectl

# Any OS with gcloud installed
gcloud components install kubectl gke-gcloud-auth-plugin
```

## Create

```bash
gcloud auth login
gcloud config set project <your-project-id>

./clusters/gcp-gke/cluster.sh up                  # Standard
MODE=autopilot ./clusters/gcp-gke/cluster.sh up   # Autopilot
```

## Routing options on GKE

GKE has its own Gateway API controller, enabled by `--gateway-api standard` in the script. To use it instead of NGINX Gateway Fabric, set the Gateway's class:

```yaml
spec:
  gatewayClassName: gke-l7-global-external-managed
```

Otherwise install the portable controller used everywhere else in this repo:

```bash
./clusters/addons/install.sh gateway
```

GKE already includes metrics for `kubectl top` and the HPA.

## Delete

```bash
./clusters/gcp-gke/cluster.sh down
```

## Notes

- One zonal cluster per billing account has a free control-plane tier; regional clusters are billed per hour.
- `gcloud container get-server-config --region europe-west8` lists available versions.
