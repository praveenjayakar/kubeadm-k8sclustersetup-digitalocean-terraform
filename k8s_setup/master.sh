#!/bin/bash
set -Eeuo pipefail

####################################
# VARIABLES
####################################
KUBERNETES_VERSION="v1.35"
CRIO_VERSION="v1.35"
POD_CIDR="192.168.0.0/16"
export DEBIAN_FRONTEND=noninteractive

####################################
# FUNCTIONS
####################################
log() {
  echo -e "\n[INFO] $1\n"
}

####################################
# PRECHECK
####################################
if [ "$EUID" -ne 0 ]; then
  echo "Run as root"
  exit 1
fi

####################################
# SYSTEM PREP
####################################
log "Disabling swap"
swapoff -a || true
sed -i '/ swap / s/^/#/' /etc/fstab

log "Loading kernel modules and sysctl settings"
modprobe br_netfilter || true

cat <<EOF >/etc/sysctl.d/k8s.conf
net.ipv4.ip_forward = 1
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
EOF

sysctl --system

####################################
# OS UPDATE (SAFE)
####################################
log "Updating OS packages"
apt-get update -qy
apt-get upgrade -qy -o Dpkg::Options::="--force-confold"

####################################
# BASE PACKAGES
####################################
log "Installing base dependencies"
apt-get install -y curl gpg software-properties-common apt-transport-https ca-certificates

####################################
# KUBERNETES REPO
####################################
log "Adding Kubernetes repository"
mkdir -p /etc/apt/keyrings

curl -fsSL https://pkgs.k8s.io/core:/stable:/$KUBERNETES_VERSION/deb/Release.key |
  gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg

echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/$KUBERNETES_VERSION/deb/ /" \
  >/etc/apt/sources.list.d/kubernetes.list

####################################
# CRI-O REPO
####################################
log "Adding CRI-O repository"
curl -fsSL https://download.opensuse.org/repositories/isv:/cri-o:/stable:/$CRIO_VERSION/deb/Release.key |
  gpg --dearmor -o /etc/apt/keyrings/crio-apt-keyring.gpg

echo "deb [signed-by=/etc/apt/keyrings/crio-apt-keyring.gpg] https://download.opensuse.org/repositories/isv:/cri-o:/stable:/$CRIO_VERSION/deb/ /" \
  >/etc/apt/sources.list.d/crio.list

apt-get update -qy

####################################
# INSTALL K8s COMPONENTS
####################################
log "Installing Kubernetes components (master)"
apt-get install -y cri-o kubelet kubeadm kubectl
apt-mark hold kubelet kubeadm kubectl

systemctl enable --now crio

####################################
# INIT CLUSTER
####################################
log "Initializing Kubernetes control plane"

if [ ! -f /etc/kubernetes/admin.conf ]; then
  kubeadm init --pod-network-cidr=${POD_CIDR}
else
  log "Cluster already initialized – skipping kubeadm init"
fi

####################################
# KUBECTL CONFIG
####################################
export KUBECONFIG=/etc/kubernetes/admin.conf
mkdir -p /root/.kube
cp -f /etc/kubernetes/admin.conf /root/.kube/config

####################################
# CNI (CALICO)
####################################
log "Installing Calico CNI"
kubectl apply -f https://raw.githubusercontent.com/projectcalico/calico/v3.31.3/manifests/calico.yaml

####################################
# METRICS SERVER
####################################
log "Installing Metrics Server"
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

log "Patching Metrics Server (TLS issue fix)"
kubectl -n kube-system patch deployment metrics-server \
  --type='json' \
  -p='[
    {
      "op": "add",
      "path": "/spec/template/spec/containers/0/args/-",
      "value": "--kubelet-insecure-tls"
    }
  ]'

####################################
# HELM
####################################
log "Installing Helm"
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-4 | bash

####################################
# KUBECOLOR
####################################
log "Installing kubecolor"

apt-get install -y kubecolor

log "Configuring kubecolor alias (k)"

cat <<'EOF' >/etc/profile.d/kubecolor.sh
alias k='kubecolor'
alias kubectl='kubecolor'
EOF

chmod +x /etc/profile.d/kubecolor.sh
sleep 5


####################################
# FINAL STATUS
####################################
log "Cluster status"
kubecolor get nodes

kubeadm token create --print-join-command > /root/kubeadm_join.sh


log "Master node setup complete ✅"