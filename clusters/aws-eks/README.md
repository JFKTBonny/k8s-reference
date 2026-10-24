# Amazon EKS

Creates a cluster with 2 managed `m6i.large` nodes (autoscaling to 4), the EBS CSI driver and a default `gp3` StorageClass.

## Install the tools

```bash
# macOS
brew install awscli eksctl kubectl

# Linux: AWS CLI
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o awscliv2.zip
unzip awscliv2.zip && sudo ./aws/install

# Linux: eksctl
curl -sLO "https://github.com/eksctl-io/eksctl/releases/latest/download/eksctl_Linux_amd64.tar.gz"
tar -xzf eksctl_Linux_amd64.tar.gz && sudo mv eksctl /usr/local/bin/
```

## Create

```bash
aws configure                      # or: aws sso login --profile <profile>
./clusters/aws-eks/cluster.sh up
./clusters/addons/install.sh all
```

Change name or region:

```bash
CLUSTER_NAME=demo REGION=eu-central-1 ./clusters/aws-eks/cluster.sh up
```

## Use

```bash
kubectl get nodes
kubectl apply -k apps/web/overlays/prod
kubectl -n demo-prod get gateway,httproute,svc
```

## Delete

```bash
./clusters/aws-eks/cluster.sh down
```

The script removes LoadBalancer Services before deleting the cluster, so no AWS load balancers are orphaned.

## Notes

- Control plane is billed per hour, plus EC2 nodes, EBS volumes and NAT gateway.
- For AWS-native load balancers you can install the AWS Load Balancer Controller instead of NGINX Gateway Fabric.
