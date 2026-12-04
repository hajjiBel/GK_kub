#!/usr/bin/env bash
# =============================================================
#  04-prepull-images.sh — Pré-télécharge les images de la formation
#  À lancer la veille sur chaque poste (évite 11 téléchargements
#  simultanés pendant les labs).
#   bash 04-prepull-images.sh docker    → images Docker (jours 1 et 2)
#   bash 04-prepull-images.sh cluster   → images dans les nœuds Minikube (jour 3)
# =============================================================
set -uo pipefail
IMAGES=(
  hello-world:latest alpine:3.20 busybox:1.36
  nginx:1.27-alpine httpd:2.4-alpine
  python:3.12-slim python:3.12-alpine postgres:16-alpine redis:7-alpine
  registry:2 adminer:4 traefik/whoami:v1.10.1
)
case "${1:-docker}" in
  docker)
    for i in "${IMAGES[@]}"; do echo "==> docker pull $i"; docker pull -q "$i"; done ;;
  cluster)
    for i in busybox:1.36 nginx:1.27-alpine python:3.12-alpine postgres:16-alpine redis:7-alpine traefik/whoami:v1.10.1; do
      echo "==> minikube image pull $i"; minikube image pull "$i"
    done ;;
  *) echo "Usage : $0 [docker|cluster]"; exit 1 ;;
esac
echo "✅ Terminé"
