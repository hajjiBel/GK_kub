#!/usr/bin/env bash
# Remet le poste à zéro entre deux sessions (⚠️ supprime tout !)
read -rp "Supprimer TOUS les conteneurs, images, volumes Docker et le cluster minikube ? (oui/non) " r
[ "$r" = "oui" ] || exit 0
minikube delete --all 2>/dev/null || true
docker rm -f $(docker ps -aq) 2>/dev/null || true
docker system prune -af --volumes
echo "✅ Poste nettoyé"
