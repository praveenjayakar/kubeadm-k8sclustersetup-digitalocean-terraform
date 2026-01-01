# Kubernetes Single Master & Worker Node Infrastructure

This Terraform configuration automates the provisioning and setup of a single-master, single-worker Kubernetes cluster on DigitalOcean. The infrastructure uses Infrastructure as Code (IaC) principles to create a reproducible, scalable Kubernetes environment.

## Overview

This repository contains Terraform code to:
- Provision two Ubuntu 24.04 droplets on DigitalOcean (one master, one worker)
- Configure SSH keys for secure access
- Automatically initialize and configure a Kubernetes 1.35 cluster
- Join the worker node to the master node
- Install essential Kubernetes components and tools

## Architecture

### Infrastructure Components

```
┌─────────────────────────────────────────────┐
│        DigitalOcean (BLR1 Region)          │
├─────────────────────────────────────────────┤
│                                             │
│  ┌──────────────────────────────────────┐  │
│  │   k8s-master (2vCPU, 4GB RAM)        │  │
│  │                                      │  │
│  │  • Kubernetes Control Plane          │  │
│  │  • CRI-O Container Runtime           │  │
│  │  • Calico CNI (Pod Networking)       │  │
│  │  • Metrics Server (Resource Monitor) │  │
│  │  • Helm Package Manager              │  │
│  │  • KubeColor (Enhanced CLI)          │  │
│  └──────────────────────────────────────┘  │
│              ▲                              │
│              │ kubeadm join command         │
│              │                              │
│  ┌──────────────────────────────────────┐  │
│  │   k8s-worker (4vCPU, 8GB RAM)        │  │
│  │                                      │  │
│  │  • Kubernetes Worker Node            │  │
│  │  • CRI-O Container Runtime           │  │
│  │  • Kubelet (Node Agent)              │  │
│  └──────────────────────────────────────┘  │
│                                             │
└─────────────────────────────────────────────┘
```

### Key Features

- **Container Runtime**: CRI-O v1.35
- **Kubernetes Version**: 1.35
- **CNI (Pod Networking)**: Calico v3.31.3
- **Monitoring**: Metrics Server for resource monitoring
- **Package Manager**: Helm for Kubernetes package management
- **CLI Enhancement**: kubecolor for colorized kubectl output
- **OS**: Ubuntu 24.04 LTS x64

## Prerequisites

### Software Requirements

1. **Terraform** >= 1.0
   - Download from https://www.terraform.io/downloads.html

2. **DigitalOcean CLI** (optional, for management)
   - Download from https://github.com/digitalocean/doctl

3. **kubectl** (optional, for cluster management post-deployment)
   - Download from https://kubernetes.io/docs/tasks/tools/

### DigitalOcean Account

1. Create a DigitalOcean account at https://www.digitalocean.com
2. Generate an API token:
   - Navigate to: Account > API > Tokens > Generate New Token
   - Grant "Read" and "Write" permissions
   - Copy the token for use in configuration

### SSH Keys

1. Generate or use existing SSH key pairs (ed25519 recommended):
   ```bash
   ssh-keygen -t ed25519 -f do-laptop -C "user@laptop"
   ssh-keygen -t ed25519 -f do-mobile -C "user@mobile"
   ```

2. Place public keys in `k8s_setup/ssh_keys/`:
   - `do-laptop.pub`
   - `do-mobile.pub`

3. Place private key for worker SSH access:
   - `k8s_setup/ssh_keys/do-laptop-privatekey` (used by worker to access master)

## Repository Structure

```
.
├── main.tf                    # Main infrastructure resources
├── provider.tf               # DigitalOcean provider configuration
├── variables.tf              # Variable definitions
├── terraform.tfvars          # Variable values (DO NOT COMMIT with secrets)
├── terraform.tfstate         # State file (DO NOT COMMIT)
├── terraform.tfstate.backup  # State backup (DO NOT COMMIT)
├── README.md                 # This file
└── k8s_setup/
    ├── master.sh             # Master node initialization script
    ├── worker.sh             # Worker node initialization script
    ├── worker.sh.tpl         # Worker script template (with SSH key injection)
    └── ssh_keys/
        ├── do-laptop.pub         # Laptop SSH public key
        ├── do-laptop-privatekey  # Laptop SSH private key
        └── do-mobile.pub         # Mobile SSH public key
```

## Configuration Files

### provider.tf

Configures the DigitalOcean provider with the required API token.

```hcl
provider "digitalocean" {
  token = var.do_token
}
```

### variables.tf

Defines input variables:
- `do_token`: DigitalOcean API token (sensitive)
- `ssh_key_fingerprints`: List of SSH key fingerprints for access

### terraform.tfvars

**⚠️ IMPORTANT: This file contains sensitive information and should NEVER be committed to version control.**

Contains actual values for variables:
```hcl
do_token = "dop_v1_xxx..."
ssh_key_fingerprints = [...]
```

## Setup Instructions

### Step 1: Clone or Download Repository

```bash
cd /path/to/repository
```

### Step 2: Configure Variables

Create `terraform.tfvars` with your DigitalOcean credentials:

```hcl
do_token = "your_digitalocean_api_token_here"
ssh_key_fingerprints = ["paste_your_ssh_key_fingerprint_here"]
```

To get your SSH key fingerprint:
```bash
ssh-keygen -l -f k8s_setup/ssh_keys/do-laptop.pub
```

### Step 3: Initialize Terraform

```bash
terraform init
```

This downloads the DigitalOcean provider and initializes the working directory.

### Step 4: Review Planned Changes

```bash
terraform plan
```

Review the resources that will be created. You should see:
- 2 SSH key resources
- 2 Droplets (master and worker)
- 1 null_resource for joining worker to master

### Step 5: Apply Configuration

```bash
terraform apply
```

Confirm the action when prompted. Terraform will:
1. Create SSH keys in DigitalOcean
2. Provision master droplet (~2-3 minutes)
3. Provision worker droplet (~2-3 minutes)
4. Run initialization scripts automatically
5. Join worker to master cluster (~2-3 minutes)

**Total deployment time**: ~8-10 minutes

### Step 6: Verify Cluster

Once deployment completes, retrieve the master node's IP:

```bash
terraform output
```

SSH into the master node:

```bash
ssh -i k8s_setup/ssh_keys/do-laptop-privatekey root@<master_ip>
```

Check cluster status:

```bash
kubectl get nodes
```

You should see:
- k8s-master (Ready)
- k8s-worker (Ready)

## Deployment Process Details

### Master Node Initialization (master.sh)

1. **System Preparation**
   - Disables swap (required by Kubernetes)
   - Loads kernel modules: `br_netfilter`
   - Configures sysctl settings for network forwarding and iptables

2. **Kubernetes Repository Setup**
   - Adds official Kubernetes APT repository
   - Adds CRI-O container runtime repository

3. **Component Installation**
   - CRI-O v1.35 (Container Runtime Interface)
   - kubelet (Node agent)
   - kubeadm (Bootstrap tool)
   - kubectl (CLI tool)
   - Helm (Package manager)
   - kubecolor (Enhanced kubectl output)

4. **Cluster Initialization**
   - Runs `kubeadm init` with Calico pod CIDR
   - Configures kubeconfig for root user
   - Creates join command script at `/root/kubeadm_join.sh`

5. **CNI & Monitoring**
   - Installs Calico v3.31.3 for pod-to-pod networking
   - Installs Metrics Server for resource monitoring
   - Patches Metrics Server to disable TLS verification (for POC)

### Worker Node Initialization (worker.sh.tpl)

1. **SSH Configuration**
   - Injects laptop SSH private key for master communication
   - Disables StrictHostKeyChecking for automation

2. **System Preparation**
   - Same as master: disables swap, loads modules, configures sysctl

3. **Component Installation**
   - CRI-O v1.35
   - kubelet
   - kubeadm

4. **Service Enablement**
   - Enables CRI-O and kubelet to start on boot

### Worker-to-Master Join Process (null_resource.join_worker)

Terraform's `null_resource` with `remote-exec` provisioner:

1. Waits for `/root/kubeadm_join.sh` to be created on master (polls every 15 seconds)
2. Copies join script from master to worker via SCP
3. Executes join script on worker to add it to the cluster

## Best Practices Implemented

### Infrastructure as Code
- ✅ All infrastructure defined in code (reproducible)
- ✅ Version control friendly
- ✅ Easy to modify and redeploy

### Security
- ✅ SSH key-based authentication only (no passwords)
- ✅ Multiple SSH keys supported (laptop + mobile)
- ✅ Sensitive variables marked as `sensitive = true`
- ✅ Private keys never stored in state or config files

### High Availability Preparation
- ✅ Separate master and worker nodes for scalability
- ✅ CRI-O for container runtime flexibility
- ✅ Calico CNI for advanced networking
- ✅ Metrics Server for resource-aware scheduling

### Automation
- ✅ User data scripts for automatic setup
- ✅ Provisioners for cluster joining
- ✅ Idempotent scripts (safe to rerun)

### Monitoring & Management
- ✅ kubecolor for enhanced CLI visibility
- ✅ Metrics Server for monitoring
- ✅ Proper tagging for resource identification

## Post-Deployment Operations

### Access the Cluster

```bash
# Get master IP
MASTER_IP=$(terraform output -raw master_ip 2>/dev/null || terraform state show digitalocean_droplet.master | grep ipv4_address)

# SSH into master
ssh -i k8s_setup/ssh_keys/do-laptop-privatekey root@$MASTER_IP
```

### View Cluster Status

```bash
kubectl get nodes -o wide
kubectl get pods --all-namespaces
kubectl get services --all-namespaces
```

### Deploy Applications

```bash
# Example: Deploy Nginx
kubectl create deployment nginx --image=nginx:latest
kubectl expose deployment nginx --type=LoadBalancer --port=80
```

### Using Helm

```bash
helm repo add stable https://charts.helm.sh/stable
helm search repo stable
helm install my-release stable/mysql
```

## Scaling the Cluster

To add more worker nodes:

1. **Add new worker resource** in `main.tf`:
   ```hcl
   resource "digitalocean_droplet" "worker2" {
     image  = "ubuntu-24-04-x64"
     name   = "k8s-worker-2"
     ...
   }
   ```

2. **Create join script provisioner** for the new worker

3. **Apply Terraform**:
   ```bash
   terraform apply
   ```

## Troubleshooting

### Worker Node Not Joining

**Symptom**: Worker appears in `NotReady` state

**Solution**:
```bash
# SSH to worker
ssh -i k8s_setup/ssh_keys/do-laptop-privatekey root@<worker_ip>

# Check kubelet status
systemctl status kubelet
journalctl -u kubelet -f

# Check node logs
kubectl describe node k8s-worker
```

### Pod Networking Issues

**Symptom**: Pods cannot communicate with each other

**Check Calico**:
```bash
kubectl get pods -n kube-system | grep calico
kubectl logs -n kube-system -l k8s-app=calico-node
```

### Master Connection Issues

**Symptom**: Cannot SSH to master node

**Solution**:
```bash
# Verify master IP
terraform show | grep ipv4_address

# Check DigitalOcean console for boot logs
# Verify SSH key is in k8s_setup/ssh_keys/

# Retrieve admin kubeconfig
scp -i k8s_setup/ssh_keys/do-laptop-privatekey \
  root@<master_ip>:/etc/kubernetes/admin.conf \
  ./admin.conf
```

### Terraform State Issues

**If state becomes corrupted**:
```bash
# Backup current state
cp terraform.tfstate terraform.tfstate.backup

# Refresh state
terraform refresh

# Force update
terraform apply -refresh-only
```

## Cleanup & Destruction

⚠️ **WARNING**: This will permanently delete all resources.

```bash
terraform destroy
```

Confirm when prompted. Terraform will delete:
- Both droplets
- SSH keys
- All associated data

## Maintenance

### Update Kubernetes Version

1. Modify `KUBERNETES_VERSION` in shell scripts
2. Update `digitalocean` provider version in `provider.tf`
3. Run `terraform apply` to recreate droplets

### Backup kubeconfig

```bash
scp -i k8s_setup/ssh_keys/do-laptop-privatekey \
  root@<master_ip>:/etc/kubernetes/admin.conf \
  ./backups/admin.conf-$(date +%Y%m%d)
```

### Monitor Resource Usage

```bash
kubectl top nodes
kubectl top pods --all-namespaces
```

## Security Considerations

### DO NOT COMMIT

- `terraform.tfvars` (contains API tokens)
- `.tfstate` files (contains sensitive data)
- SSH private keys in `k8s_setup/ssh_keys/`

### Recommended .gitignore

```
# Terraform
*.tfstate
*.tfstate.backup
*.tfvars
!*.tfvars.example

# SSH Keys
k8s_setup/ssh_keys/
!k8s_setup/ssh_keys/*.pub

# Local development
.terraform/
.terraform.lock.hcl
```

### Future Hardening

- [ ] Enable firewall rules between master and worker
- [ ] Implement RBAC for Kubernetes access
- [ ] Use sealed secrets for sensitive configuration
- [ ] Enable audit logging
- [ ] Implement network policies
- [ ] Use private networking between nodes

## Support & References

### Official Documentation
- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [DigitalOcean API](https://docs.digitalocean.com/reference/api/)
- [Terraform DigitalOcean Provider](https://registry.terraform.io/providers/digitalocean/digitalocean/latest/docs)
- [CRI-O Documentation](https://cri-o.io/)
- [Calico Documentation](https://docs.tigera.io/calico/latest/about/)

### Useful Commands Reference

```bash
# Terraform
terraform init          # Initialize working directory
terraform plan          # Preview changes
terraform apply         # Apply changes
terraform destroy       # Delete infrastructure
terraform show          # Display state
terraform output        # View outputs

# Kubernetes
kubectl get nodes                      # List nodes
kubectl get pods --all-namespaces     # List all pods
kubectl describe node <node_name>     # Node details
kubectl logs <pod_name> -n <namespace> # Pod logs
kubectl exec -it <pod_name> -- sh     # Access pod shell
```

## License

This infrastructure code is provided as-is for educational and development purposes.

## Version History

- **v1.0** (January 2026): Initial single master/worker setup
  - Kubernetes 1.35
  - CRI-O 1.35
  - Calico 3.31.3
  - DigitalOcean provider 2.72.0

---

**Last Updated**: January 2, 2026
**Kubernetes Version**: 1.35
**Infrastructure Provider**: DigitalOcean
