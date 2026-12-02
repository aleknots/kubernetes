#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Simula/executa a esteira ponta a ponta a partir do terminal WSL2:
#   1. Testes unitários + cobertura XML (pytest em container Python)
#   2. Análise estática no SonarQube (se SONAR_TOKEN estiver no .env)
#   3. Build da imagem Docker + push para o Sonatype Nexus (localhost:5000)
#   4. Atualização da tag no manifesto GitOps no Bitbucket -> Argo CD sincroniza!
#
# Uso:
#   bash scripts/06-simular-esteira.sh v1.0.1            # deploy em DEV
#   bash scripts/06-simular-esteira.sh v1.0.1 --env prd  # promove para PRD (sync manual)
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${LAB_DIR}"

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

TAG="${1:-v1.0.0}"
TARGET_ENV="dev"
shift || true
while (( $# > 0 )); do
  case "$1" in
    --env)
      TARGET_ENV="${2:-dev}"
      shift 2
      ;;
    *)
      shift
      ;;
  esac
done

REGISTRY="localhost:${NEXUS_DOCKER_PORT:-5000}"
IMAGE="${REGISTRY}/demo-app:${TAG}"
NEXUS_USER="${NEXUS_ADMIN_USER:-admin}"
NEXUS_PASS="${NEXUS_ADMIN_PASSWORD:-admin123}"
BB_USER="${BITBUCKET_USER:-admin}"
BB_PASS="${BITBUCKET_PASSWORD:-admin123}"
PROJECT_KEY_LOWER="$(echo "${BITBUCKET_PROJECT_KEY:-DEMO}" | tr '[:upper:]' '[:lower:]')"
REPO_SLUG="${BITBUCKET_REPO_SLUG:-demo-app}"
SHORT_SHA="$(git rev-parse --short HEAD 2>/dev/null || echo 'local')"

echo "=============================================================================="
echo " Iniciando esteira da demo-app | Tag: ${TAG} | Ambiente: ${TARGET_ENV}"
echo "=============================================================================="

echo ""
echo "[ETAPA 1/4] Executando testes unitários e cobertura XML (pytest)..."
docker run --rm \
  -v "${LAB_DIR}/app:/work" \
  -w /work \
  python:3.12-slim \
  bash -lc "pip install --quiet -r requirements-dev.txt && pytest --cov=src --cov-report=xml:coverage.xml --cov-report=term-missing"

echo ""
echo "[ETAPA 2/4] Análise de qualidade no SonarQube..."
if [[ -n "${SONAR_TOKEN:-}" ]] && docker ps --format '{{.Names}}' | grep -qx "cicd-sonarqube"; then
  docker run --rm \
    --network cicd-net \
    -v "${LAB_DIR}/app:/usr/src" \
    sonarsource/sonar-scanner-cli:latest \
    -Dsonar.host.url=http://sonarqube:9000 \
    -Dsonar.token="${SONAR_TOKEN}" \
    -Dsonar.projectVersion="${TAG}"
  echo "[OK] Análise enviada para http://localhost:${SONARQUBE_HTTP_PORT:-9000}/dashboard?id=demo-app"
else
  echo "[PULADO] Defina SONAR_TOKEN no .env e mantenha o container cicd-sonarqube rodando para enviar ao SonarQube."
fi

echo ""
echo "[ETAPA 3/4] Build da imagem Docker e push no Sonatype Nexus (${IMAGE})..."
echo "${NEXUS_PASS}" | docker login "${REGISTRY}" -u "${NEXUS_USER}" --password-stdin
docker build \
  --build-arg APP_VERSION="${TAG}" \
  --build-arg GIT_COMMIT="${SHORT_SHA}" \
  -t "${IMAGE}" \
  ./app
docker push "${IMAGE}"
echo "[OK] Imagem publicada no Nexus: ${IMAGE}"

echo ""
echo "[ETAPA 4/4] Atualizando manifesto GitOps (${TARGET_ENV}) no Bitbucket..."
if docker ps --format '{{.Names}}' | grep -qx "cicd-bitbucket"; then
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "${TMP_DIR}"' EXIT
  REPO_URL="http://${BB_USER}:${BB_PASS}@localhost:${BITBUCKET_HTTP_PORT:-7990}/scm/${PROJECT_KEY_LOWER}/${REPO_SLUG}.git"
  if git clone --quiet "${REPO_URL}" "${TMP_DIR}/repo" 2>/dev/null; then
    MANIFEST="${TMP_DIR}/repo/gitops/demo-app/overlays/${TARGET_ENV}/kustomization.yaml"
    sed -i -E "s|^([[:space:]]*newTag:[[:space:]]*).*|\1${TAG}|" "${MANIFEST}"
    (
      cd "${TMP_DIR}/repo"
      git config user.name "Esteira Simulada"
      git config user.email "esteira@cicd-lab.local"
      git add "gitops/demo-app/overlays/${TARGET_ENV}/kustomization.yaml"
      if git diff --cached --quiet; then
        echo "[INFO] Tag ${TAG} já estava configurada em ${TARGET_ENV}."
      else
        git commit -m "chore(gitops): atualiza demo-app ${TARGET_ENV} para ${TAG}" >/dev/null
        git push --quiet origin main
        echo "[OK] Commit GitOps enviado ao Bitbucket! O Argo CD sincronizará em até 30s."
      fi
    )
  else
    echo "[AVISO] Não foi possível clonar ${REPO_SLUG} do Bitbucket. Rode primeiro: bash scripts/05-bootstrap-gitops.sh --init-repo"
  fi
else
  echo "[PULADO] Container cicd-bitbucket não está rodando."
fi

echo ""
echo "=============================================================================="
echo " Esteira concluída para ${TAG} (${TARGET_ENV})!"
echo "   Argo CD : http://argocd.localhost:8090"
echo "   App DEV : http://demo-app-dev.localhost:8090"
echo "   App PRD : http://demo-app-prd.localhost:8090  (requer Sync manual no Argo CD)"
echo "=============================================================================="
