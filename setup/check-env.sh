#!/usr/bin/env bash
# =============================================================
#  check-env.sh — Vérifie que le poste est prêt pour la formation
# =============================================================
ok()  { echo -e "  \e[32m✔\e[0m $1"; }
ko()  { echo -e "  \e[31m✘\e[0m $1"; FAIL=1; }
FAIL=0

echo "== Ressources de la VM =="
CPU=$(nproc); RAM=$(free -g | awk '/Mem:/{print $2}')
[ "$CPU" -ge 4 ] && ok "CPU : $CPU" || ko "CPU : $CPU (4 recommandés)"
[ "$RAM" -ge 7 ] && ok "RAM : ${RAM} Go" || ko "RAM : ${RAM} Go (8 recommandés)"

echo "== Outils =="
for t in docker kubectl minikube helm git curl jq; do
  command -v "$t" >/dev/null && ok "$t présent" || ko "$t absent"
done
docker ps >/dev/null 2>&1 && ok "docker utilisable sans sudo" || ko "docker sans sudo impossible (newgrp docker ?)"
docker compose version >/dev/null 2>&1 && ok "docker compose présent" || ko "docker compose absent"

echo "== Cluster (si démarré) =="
if kubectl get nodes >/dev/null 2>&1; then
  ok "cluster joignable : $(kubectl get nodes --no-headers | wc -l) nœud(s)"
else
  echo "  - cluster non démarré (normal avant le LAB-09)"
fi

[ $FAIL -eq 0 ] && echo -e "\n✅ Poste prêt" || echo -e "\n❌ Corrigez les points en rouge"
