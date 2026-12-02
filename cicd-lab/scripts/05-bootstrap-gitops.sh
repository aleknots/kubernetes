#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${LAB_DIR}"

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

BB_HOST_URL="http://localhost:${BITBUCKET_HTTP_PORT:-7990}"
BB_INTERNAL_URL="http://bitbucket:7990"
BB_USER="${BITBUCKET_USER:-admin}"
BB_PASS="${BITBUCKET_PASSWORD:-admin123}"
PROJECT_KEY="${BITBUCKET_PROJECT_KEY:-DEMO}"
PROJECT_KEY_LOWER="$(echo "${PROJECT_KEY}" | tr '[:upper:]' '[:lower:]')"
REPO_SLUG="${BITBUCKET_REPO_SLUG:-demo-app}"

INIT_REPO=false
for arg in "$@"; do
  if [[ "${arg}" == "--init-repo" ]]; then
    INIT_REPO=true
  fi
done

if [[ "${INIT_REPO}" == "true" ]]; then
  echo "[INFO] Verificando projeto '${PROJECT_KEY}' e repositório '${REPO_SLUG}' no Bitbucket..."
  # Cria o projeto se ainda não existir
  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -u "${BB_USER}:${BB_PASS}" \
    "${BB_HOST_URL}/rest/api/1.0/projects/${PROJECT_KEY}")
  if [[ "${HTTP_CODE}" != "200" ]]; then
    echo "[INFO] Criando projeto '${PROJECT_KEY}' no Bitbucket..."
    curl -fsS -X POST -u "${BB_USER}:${BB_PASS}" \
      -H "Content-Type: application/json" \
      -d "{\"key\":\"${PROJECT_KEY}\",\"name\":\"Demo CI/CD Lab\",\"description\":\"Projeto da esteira local\"}" \
      "${BB_HOST_URL}/rest/api/1.0/projects" >/dev/null
  fi

  # Cria o repositório se ainda não existir
  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -u "${BB_USER}:${BB_PASS}" \
    "${BB_HOST_URL}/rest/api/1.0/projects/${PROJECT_KEY}/repos/${REPO_SLUG}")
  if [[ "${HTTP_CODE}" != "200" ]]; then
    echo "[INFO] Criando repositório '${REPO_SLUG}' no Bitbucket..."
    curl -fsS -X POST -u "${BB_USER}:${BB_PASS}" \
      -H "Content-Type: application/json" \
      -d "{\"name\":\"${REPO_SLUG}\",\"scmId\":\"git\",\"forkable\":true,\"defaultBranch\":\"main\"}" \
      "${BB_HOST_URL}/rest/api/1.0/projects/${PROJECT_KEY}/repos" >/dev/null
  fi

  # Faz push inicial de app/, gitops/ e bamboo-specs/ para a branch main
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "${TMP_DIR}"' EXIT
  cp -r app gitops bamboo-specs "${TMP_DIR}/"
  (
    cd "${TMP_DIR}"
    git init -b main >/dev/null
    git config user.name "CICD Lab Bootstrap"
    git config user.email "bootstrap@cicd-lab.local"
    git add .
    git commit -m "feat: commit inicial da demo-app, gitops e bamboo-specs" >/dev/null
    git remote add origin "http://${BB_USER}:${BB_PASS}@localhost:${BITBUCKET_HTTP_PORT:-7990}/scm/${PROJECT_KEY_LOWER}/${REPO_SLUG}.git"
    git push -u origin main --force
  )
  echo "[OK] Código inicial enviado para ${BB_HOST_URL}/projects/${PROJECT_KEY}/repos/${REPO_SLUG}"
fi

kubectl config use-context k3d-cicd-lab >/dev/null

echo "[INFO] Registrando credencial do repositório Bitbucket no Argo CD..."
kubectl -n argocd create secret generic bitbucket-demo-app-repo \
  --from-literal=type=git \
  --from-literal=url="${BB_INTERNAL_URL}/scm/${PROJECT_KEY_LOWER}/${REPO_SLUG}.git" \
  --from-literal=username="${BB_USER}" \
  --from-literal=password="${BB_PASS}" \
  --dry-run=client -o yaml \
  | kubectl label --local -f - argocd.argoproj.io/secret-type=repository -o yaml \
  | kubectl apply -f -

echo "[INFO] Aplicando AppProject e Applications DEV/PRD no Argo CD..."
kubectl apply -f argocd/projeto-cicd-lab.yaml
kubectl apply -f argocd/app-demo-dev.yaml
kubectl apply -f argocd/app-demo-prd.yaml

echo ""
echo "=============================================================================="
echo " GitOps configurado no Argo CD!"
echo "   Argo CD      : http://argocd.localhost:8090"
echo "   App DEV      : http://demo-app-dev.localhost:8090  (auto-sync ativado)"
echo "   App PRD      : http://demo-app-prd.localhost:8090  (sync manual / aprovação)"
echo "=============================================================================="
