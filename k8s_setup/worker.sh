#!/bin/bash
set -Eeuo pipefail

####################################
# VARIABLES
####################################
KUBERNETES_VERSION="v1.35"
CRIO_VERSION="v1.35"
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
log "Installing Kubernetes components (worker)"
apt-get install -y cri-o kubelet kubeadm
apt-mark hold kubelet kubeadm

####################################
# START SERVICES
####################################
systemctl enable --now crio
systemctl enable kubelet

####################################
# FINAL MESSAGE
####################################
log "Worker node setup complete ✅"
echo "👉 Run the kubeadm join command from the master node to join this worker."