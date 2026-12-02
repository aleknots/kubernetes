#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${LAB_DIR}"

if [[ ! -f .env ]]; then
  cp .env.example .env
fi

# Garante que a rede 'cicd-net' exista com labels do Docker Compose antes do k3d,
# evitando conflito caso o cluster seja criado antes de subir os containers.
if ! docker network inspect cicd-net >/dev/null 2>&1; then
  echo "[INFO] Criando rede compartilhada 'cicd-net' via Docker Compose..."
  docker compose up --no-start postgres >/dev/null
fi

if k3d cluster list --no-headers 2>/dev/null | awk '{print $1}' | grep -qx "cicd-lab"; then
  echo "[INFO] Cluster k3d 'cicd-lab' já existe. Garantindo que esteja iniciado..."
  k3d cluster start cicd-lab
else
  echo "[INFO] Criando cluster k3d 'cicd-lab' conectado à rede 'cicd-net'..."
  k3d cluster create --config cluster/k3d-cicd-lab.yaml
fi

kubectl config use-context k3d-cicd-lab >/dev/null
echo "[OK] Cluster pronto:"
kubectl get nodes
