#!/usr/bin/env bash
# =============================================================
#  01-install-docker.sh — Installe Docker Engine (Community)
#  Cible : Ubuntu 22.04 / 24.04 — à lancer avec : bash 01-install-docker.sh
# =============================================================
set -euo pipefail

echo "==> 1/4 Paquets de base"
sudo apt-get update -q
sudo apt-get install -y -q ca-certificates curl gnupg git jq tree htop

echo "==> 2/4 Dépôt officiel Docker"
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor --yes -o /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

echo "==> 3/4 Installation de Docker Engine + plugin Compose"
sudo apt-get update -q
sudo apt-get install -y -q docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

echo "==> 4/4 Ajout de l'utilisateur '$USER' au groupe docker"
sudo usermod -aG docker "$USER"

echo
echo "✅ Docker installé : $(docker --version)"
echo "⚠️  Déconnectez-vous puis reconnectez-vous (ou tapez : newgrp docker)"
echo "    pour utiliser docker sans sudo."
