#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${LAB_DIR}"

kubectl config use-context k3d-cicd-lab >/dev/null

echo "[INFO] Adicionando/atualizando repositório Helm do Argo CD..."
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo update argo >/dev/null

echo "[INFO] Instalando/atualizando Argo CD no namespace 'argocd'..."
helm upgrade --install argocd argo/argo-cd \
  --namespace argocd \
  --create-namespace \
  --values argocd/values-argocd-lab.yaml \
  --wait \
  --timeout 5m

echo "[INFO] Aguardando argocd-server ficar pronto..."
kubectl -n argocd rollout status deployment/argocd-server --timeout=180s

ADMIN_PASS=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)

echo ""
echo "=============================================================================="
echo " Argo CD instalado com sucesso!"
echo "   URL     : http://argocd.localhost:8090"
echo "   Usuário : admin"
echo "   Senha   : ${ADMIN_PASS}"
echo "=============================================================================="
