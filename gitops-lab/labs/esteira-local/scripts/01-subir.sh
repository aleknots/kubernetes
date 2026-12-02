#!/usr/bin/env bash
# Sobe Nexus e SonarQube e espera os dois ficarem prontos (~3-5 min na primeira vez).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"
cd "$LAB_DIR" || exit 1

LIVRE_MB="$(free -m | awk '/^Mem:/ {print $7}')"
(( LIVRE_MB < 3500 )) && echo "⚠️  Só ${LIVRE_MB} MB livres. Pare o cluster antes: k3d cluster stop gitops-lab"

info "Subindo Nexus e SonarQube"
docker compose up -d

info "Aguardando ficarem saudáveis"
for s in nexus sonarqube; do
  until [[ "$(docker inspect -f '{{.State.Health.Status}}' "$s")" == "healthy" ]]; do sleep 10; printf '.'; done
  echo; ok "$s pronto"
done
echo
echo "Nexus:     $NEXUS_URL"
echo "SonarQube: $SONAR_URL"
echo "Próximo passo: bash scripts/02-configurar.sh"
