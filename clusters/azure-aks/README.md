# Azure AKS

Creates a resource group and a cluster with 2 `Standard_D4s_v5` nodes (autoscaling to 4), Azure CNI overlay networking and workload identity.

## Install the tools

```bash
# macOS
brew install azure-cli kubectl

# Linux (Debian/Ubuntu)
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash
az aks install-cli
```

## Create

```bash
az login
az account set --subscription <subscription-id>
./clusters/azure-aks/cluster.sh up
./clusters/addons/install.sh all
```

Change location or size:

```bash
LOCATION=westeurope NODE_SIZE=Standard_D2s_v5 ./clusters/azure-aks/cluster.sh up
```

## Save money between sessions

```bash
./clusters/azure-aks/cluster.sh stop    # deallocates nodes, keeps config
./clusters/azure-aks/cluster.sh start
```

## Delete

```bash
./clusters/azure-aks/cluster.sh down
```

Deletes the whole resource group, including disks and public IPs created by the cluster.

## Notes

- Free tier has no control-plane fee; you pay for VMs, disks and load balancers.
- `az aks get-versions --location italynorth --output table` lists available versions.
