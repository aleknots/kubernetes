#!/usr/bin/env bash
# shellcheck disable=SC2034  # as variáveis são usadas pelos scripts que fazem source deste arquivo
# Funções e variáveis comuns dos scripts do módulo 14.
set -euo pipefail
LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NEXUS_URL="http://localhost:8081"
SONAR_URL="http://localhost:9000"
NEXUS_PASS="${NEXUS_PASS:-Lab-Nexus-123}"   # senha de LAB do admin do Nexus
SONAR_PASS="${SONAR_PASS:-Lab-Sonar-123!}"  # senha de LAB do admin do SonarQube (exige 12+ caracteres)
NET="esteira-net"

# Rede corporativa: repassa o proxy e a CA da empresa aos containers de build (Maven, Node).
# Sem proxy no ambiente, as variáveis ficam vazias e nada muda.
PROXY="${HTTPS_PROXY:-${https_proxy:-}}"
CA_FILE="${LAB_CA_CERT:-$(find /usr/local/share/ca-certificates -name '*.crt' 2>/dev/null | head -1)}"
DOCKER_NET_ARGS=(--network "$NET")
DOCKER_PROXY_ARGS=()
if [[ -n "$PROXY" ]]; then
  DOCKER_PROXY_ARGS+=(-e "HTTPS_PROXY=$PROXY" -e "HTTP_PROXY=$PROXY" -e "https_proxy=$PROXY" -e "http_proxy=$PROXY"
                      -e "NO_PROXY=nexus,sonarqube,localhost" -e "no_proxy=nexus,sonarqube,localhost")
fi

info() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
ok()   { printf '  ✅ %s\n' "$*"; }

# curl sem proxy para os serviços locais
lcurl() { curl -s --noproxy '*' "$@"; }
