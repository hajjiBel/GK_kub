#!/usr/bin/env bash
# =============================================================
#  02-install-k8s-tools.sh — Installe kubectl, minikube et helm
#  À lancer APRÈS 01-install-docker.sh
# =============================================================
set -euo pipefail
ARCH=$(dpkg --print-architecture)   # amd64 ou arm64

echo "==> kubectl (dernière version stable)"
KVER=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/${KVER}/bin/linux/${ARCH}/kubectl"
sudo install -m 0755 /tmp/kubectl /usr/local/bin/kubectl

echo "==> minikube"
curl -fsSLo /tmp/minikube "https://storage.googleapis.com/minikube/releases/latest/minikube-linux-${ARCH}"
sudo install -m 0755 /tmp/minikube /usr/local/bin/minikube

echo "==> helm"
curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

echo "==> Autocomplétion + alias 'k'"
grep -q "kubectl completion" ~/.bashrc || cat >> ~/.bashrc <<'RC'
# --- Formation Kubernetes ---
source <(kubectl completion bash)
alias k=kubectl
complete -o default -F __start_kubectl k
RC

echo
kubectl version --client
minikube version | head -1
helm version --short
echo "✅ Outils installés. Tapez : source ~/.bashrc"
