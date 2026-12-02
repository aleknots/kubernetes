#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${LAB_DIR}"

if [[ ! -f .env ]]; then
  cp .env.example .env
  echo "[OK] Arquivo .env criado a partir de .env.example."
fi

# Verifica memória disponível no WSL2
TOTAL_MEM_MB=$(awk '/MemTotal/ {printf "%d", $2/1024}' /proc/meminfo)
if (( TOTAL_MEM_MB < 8000 )); then
  echo "[AVISO] Seu WSL2 tem ${TOTAL_MEM_MB} MB de RAM."
  echo "        Subir todos os 5 containers + k3d simultaneamente recomenda 10-12 GB no .wslconfig."
  echo "        Você também pode subir serviços sob demanda, por exemplo:"
  echo "          bash scripts/01-subir-stack.sh bitbucket nexus"
  echo "          bash scripts/01-subir-stack.sh sonarqube"
  echo ""
fi

# Verifica vm.max_map_count (requisito do Elasticsearch interno do SonarQube)
CURRENT_MAP_COUNT=$(sysctl -n vm.max_map_count 2>/dev/null || echo 0)
if (( CURRENT_MAP_COUNT < 262144 )); then
  echo "[INFO] Ajustando vm.max_map_count para 262144 (requisito do SonarQube)..."
  sudo sysctl -w vm.max_map_count=262144 || echo "[AVISO] Execute manualmente: sudo sysctl -w vm.max_map_count=262144"
fi

WITH_AGENT=false
SERVICES=()
for arg in "$@"; do
  if [[ "${arg}" == "--with-agent" ]]; then
    WITH_AGENT=true
  else
    SERVICES+=("${arg}")
  fi
done

if [[ "${WITH_AGENT}" == "true" ]]; then
  echo "[INFO] Subindo stack + bamboo-agent (com build local do agente)..."
  docker compose --profile agent up -d --build "${SERVICES[@]}"
elif (( ${#SERVICES[@]} > 0 )); then
  echo "[INFO] Subindo serviços selecionados: ${SERVICES[*]}"
  docker compose up -d "${SERVICES[@]}"
else
  echo "[INFO] Subindo stack completa (PostgreSQL, Bitbucket, Bamboo, SonarQube, Nexus)..."
  docker compose up -d
fi

echo ""
echo "=============================================================================="
echo " Serviços em inicialização (1º boot JVM leva ~1-3 minutos):"
echo "   Bitbucket : http://localhost:${BITBUCKET_HTTP_PORT:-7990}"
echo "   Bamboo    : http://localhost:${BAMBOO_HTTP_PORT:-8085}"
echo "   SonarQube : http://localhost:${SONARQUBE_HTTP_PORT:-9000}  (login inicial: admin / admin)"
echo "   Nexus     : http://localhost:${NEXUS_HTTP_PORT:-8081}  (Docker Registry em :${NEXUS_DOCKER_PORT:-5000})"
echo ""
echo " Próximos passos:"
echo "   1) bash scripts/02-criar-cluster.sh"
echo "   2) bash scripts/03-instalar-argocd.sh"
echo "   3) bash scripts/04-configurar-nexus.sh"
echo "=============================================================================="
