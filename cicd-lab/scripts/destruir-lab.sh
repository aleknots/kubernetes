#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${LAB_DIR}"

REMOVE_VOLUMES=false
for arg in "$@"; do
  if [[ "${arg}" == "--volumes" ]]; then
    REMOVE_VOLUMES=true
  fi
done

echo "[INFO] Removendo cluster k3d 'cicd-lab' (se existir)..."
if k3d cluster list --no-headers 2>/dev/null | awk '{print $1}' | grep -qx "cicd-lab"; then
  k3d cluster delete cicd-lab
fi

if [[ "${REMOVE_VOLUMES}" == "true" ]]; then
  echo "[INFO] Derrubando containers e APAGANDO TODOS OS VOLUMES de dados..."
  docker compose --profile agent down -v --remove-orphans
else
  echo "[INFO] Derrubando containers (mantendo volumes de dados Bitbucket/Bamboo/Sonar/Nexus)..."
  docker compose --profile agent down --remove-orphans
  echo "[DICA] Para apagar também os volumes e recomeçar do zero, rode:"
  echo "       bash scripts/destruir-lab.sh --volumes"
fi

echo "[OK] Laboratório limpo."
