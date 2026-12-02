#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${LAB_DIR}"

echo "=== Memória WSL2 ==="
free -h

echo ""
echo "=== Containers Docker Compose (cicd-lab) ==="
docker compose --profile agent ps || true

echo ""
echo "=== Cluster k3d ==="
k3d cluster list 2>/dev/null | grep -E "NAME|cicd-lab" || echo "Cluster cicd-lab não encontrado."

if kubectl config get-contexts -o name 2>/dev/null | grep -qx "k3d-cicd-lab"; then
  echo ""
  echo "=== Argo CD Applications ==="
  kubectl --context k3d-cicd-lab -n argocd get applications 2>/dev/null || echo "Argo CD ainda não instalado."

  echo ""
  echo "=== Pods da demo-app (DEV e PRD) ==="
  kubectl --context k3d-cicd-lab get pods -n demo-app-dev 2>/dev/null || true
  kubectl --context k3d-cicd-lab get pods -n demo-app-prd 2>/dev/null || true
fi

echo ""
echo "=== URLs do Laboratório ==="
echo "  Bitbucket      : http://localhost:7990"
echo "  Bamboo         : http://localhost:8085"
echo "  SonarQube      : http://localhost:9000"
echo "  Sonatype Nexus : http://localhost:8081  (Docker Registry: localhost:5000)"
echo "  Argo CD        : http://argocd.localhost:8090"
echo "  Demo App (DEV) : http://demo-app-dev.localhost:8090"
echo "  Demo App (PRD) : http://demo-app-prd.localhost:8090"
