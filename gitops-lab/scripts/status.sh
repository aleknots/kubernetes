#!/usr/bin/env bash
# Fotografia rápida do laboratório: aplicações do Argo CD, pods e uso de memória.
# Uso: bash scripts/status.sh
set -uo pipefail

echo "== Aplicações do Argo CD (SYNC = Git x cluster, HEALTH = saúde dos recursos)"
kubectl -n argocd get applications \
  -o custom-columns='NOME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status,REVISAO:.status.sync.revision' 2>/dev/null \
  | cut -c1-90
echo
echo "== Pods fora do estado Running/Completed"
kubectl get pods -A --no-headers 2>/dev/null | awk '$4 != "Running" && $4 != "Completed"' || true
echo
echo "== Consumo do nó (kubectl top)"
kubectl top nodes 2>/dev/null || echo "(metrics-server ainda iniciando)"
echo
echo "== Memória do notebook"
free -h | awk 'NR<=2'
