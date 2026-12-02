#!/usr/bin/env bash
# Para tudo. Com --volumes apaga também os dados (repositórios do Nexus, projetos do SonarQube, cache do Maven).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"
cd "$LAB_DIR" || exit 1
if [[ "${1:-}" == "--volumes" ]]; then
  docker compose down -v
  docker volume rm esteira-m2 >/dev/null 2>&1 || true
  rm -f .sonar-token
else
  docker compose down
fi
ok "esteira local parada"
