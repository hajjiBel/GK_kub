#!/usr/bin/env bash
# =============================================================
#  03-start-cluster.sh — Démarre le cluster de formation
#  3 nœuds (1 control-plane + 2 workers), driver docker, CNI Calico
#  Usage : bash 03-start-cluster.sh        (3 nœuds, défaut)
#          NODES=1 bash 03-start-cluster.sh (si la VM manque de RAM)
# =============================================================
set -euo pipefail
NODES=${NODES:-3}
MEMORY=${MEMORY:-2048}   # Mo par nœud

echo "==> Démarrage de minikube : ${NODES} nœud(s), ${MEMORY} Mo chacun"
minikube start \
  --driver=docker \
  --nodes="${NODES}" \
  --cpus=2 \
  --memory="${MEMORY}" \
  --cni=calico \
  --profile=minikube

echo "==> Activation des modules complémentaires (addons)"
minikube addons enable metrics-server   # métriques CPU/RAM (kubectl top, HPA)
minikube addons enable ingress          # contrôleur Ingress NGINX
minikube addons enable dashboard        # interface web

echo "==> Étiquetage des workers (purement visuel)"
for n in $(kubectl get nodes -o name | grep -v "node/minikube$"); do
  kubectl label "$n" node-role.kubernetes.io/worker=worker --overwrite
done

echo
kubectl get nodes -o wide
echo "✅ Cluster prêt."
