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

NEXUS_URL="http://localhost:${NEXUS_HTTP_PORT:-8081}"
NEXUS_USER="${NEXUS_ADMIN_USER:-admin}"
TARGET_PASS="${NEXUS_ADMIN_PASSWORD:-admin123}"
DOCKER_PORT="${NEXUS_DOCKER_PORT:-5000}"

echo "[INFO] Aguardando Sonatype Nexus responder em ${NEXUS_URL}..."
for i in $(seq 1 60); do
  if curl -fsS "${NEXUS_URL}/service/rest/v1/status" >/dev/null 2>&1; then
    break
  fi
  sleep 5
  if (( i == 60 )); then
    echo "[ERRO] Nexus não respondeu após 5 minutos. Verifique: docker logs cicd-nexus"
    exit 1
  fi
done

# Detecta se ainda está usando a senha inicial aleatória gerada no primeiro boot
CURRENT_PASS="${TARGET_PASS}"
if ! curl -fsS -u "${NEXUS_USER}:${CURRENT_PASS}" "${NEXUS_URL}/service/rest/v1/security/users" >/dev/null 2>&1; then
  INITIAL_PASS=$(docker exec cicd-nexus cat /nexus-data/admin.password 2>/dev/null || true)
  if [[ -n "${INITIAL_PASS}" ]] && curl -fsS -u "${NEXUS_USER}:${INITIAL_PASS}" "${NEXUS_URL}/service/rest/v1/security/users" >/dev/null 2>&1; then
    echo "[INFO] Alterando senha inicial do admin do Nexus para o valor definido em .env..."
    curl -fsS -X PUT -u "${NEXUS_USER}:${INITIAL_PASS}" \
      -H "Content-Type: text/plain" \
      --data "${TARGET_PASS}" \
      "${NEXUS_URL}/service/rest/v1/security/users/${NEXUS_USER}/change-password"
    CURRENT_PASS="${TARGET_PASS}"
    echo "[OK] Senha do admin atualizada."
  else
    echo "[ERRO] Não foi possível autenticar no Nexus com NEXUS_ADMIN_PASSWORD do .env nem com /nexus-data/admin.password."
    exit 1
  fi
fi

# Habilita acesso anônimo de leitura (permite ao k3d fazer docker pull sem imagePullSecret)
echo "[INFO] Habilitando leitura anônima no Nexus (para pull do k3d)..."
curl -fsS -X PUT -u "${NEXUS_USER}:${CURRENT_PASS}" \
  -H "Content-Type: application/json" \
  -d '{"enabled":true,"userId":"anonymous","realmName":"NexusAuthorizingRealm"}' \
  "${NEXUS_URL}/service/rest/v1/security/anonymous" >/dev/null

# Ativa o Docker Bearer Token Realm (necessário para docker login/push)
echo "[INFO] Ativando Docker Bearer Token Realm..."
ACTIVE_REALMS=$(curl -fsS -u "${NEXUS_USER}:${CURRENT_PASS}" "${NEXUS_URL}/service/rest/v1/security/realms/active")
if ! echo "${ACTIVE_REALMS}" | grep -q "DockerToken"; then
  curl -fsS -X PUT -u "${NEXUS_USER}:${CURRENT_PASS}" \
    -H "Content-Type: application/json" \
    -d '["NexusAuthenticatingRealm","NexusAuthorizingRealm","DockerToken"]' \
    "${NEXUS_URL}/service/rest/v1/security/realms/active" >/dev/null
fi

# Cria o repositório docker-hosted 'docker-local' na porta 5000 (se ainda não existir)
if curl -fsS -u "${NEXUS_USER}:${CURRENT_PASS}" "${NEXUS_URL}/service/rest/v1/repositories/docker/hosted/docker-local" >/dev/null 2>&1; then
  echo "[OK] Repositório Docker 'docker-local' já existe no Nexus."
else
  echo "[INFO] Criando repositório Docker Hosted 'docker-local' na porta ${DOCKER_PORT}..."
  curl -fsS -X POST -u "${NEXUS_USER}:${CURRENT_PASS}" \
    -H "Content-Type: application/json" \
    -d "{
      \"name\": \"docker-local\",
      \"online\": true,
      \"storage\": {
        \"blobStoreName\": \"default\",
        \"strictContentTypeValidation\": true,
        \"writePolicy\": \"ALLOW\"
      },
      \"docker\": {
        \"v1Enabled\": false,
        \"forceBasicAuth\": false,
        \"httpPort\": ${DOCKER_PORT}
      }
    }" \
    "${NEXUS_URL}/service/rest/v1/repositories/docker/hosted" >/dev/null
  echo "[OK] Repositório 'docker-local' criado!"
fi

echo ""
echo "=============================================================================="
echo " Sonatype Nexus pronto!"
echo "   Web UI          : ${NEXUS_URL}  (usuário: ${NEXUS_USER})"
echo "   Docker Registry : localhost:${DOCKER_PORT}  (interno na rede cicd-net: nexus:${DOCKER_PORT})"
echo "   Teste de login  : echo \"${CURRENT_PASS}\" | docker login localhost:${DOCKER_PORT} -u ${NEXUS_USER} --password-stdin"
echo "=============================================================================="
