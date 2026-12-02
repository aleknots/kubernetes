#!/usr/bin/env bash
# Configura Nexus e SonarQube pela API REST (o mesmo que se faria clicando na interface):
#  - Nexus: troca a senha inicial do admin, aceita a EULA da Community Edition, cria o repositório npm-hosted
#    e ativa o realm de token do npm.
#  - SonarQube: troca a senha padrão do admin e gera um token de análise (gravado em .sonar-token).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"
cd "$LAB_DIR" || exit 1

info "Nexus"
if [[ -n "$(docker exec nexus sh -c 'cat /nexus-data/admin.password 2>/dev/null')" ]]; then
  INICIAL="$(docker exec nexus cat /nexus-data/admin.password)"
  lcurl -u "admin:$INICIAL" -X PUT -H 'Content-Type: text/plain' --data "$NEXUS_PASS" \
    "$NEXUS_URL/service/rest/v1/security/users/admin/change-password" -o /dev/null -w '  troca de senha: HTTP %{http_code}\n'
  docker exec nexus rm -f /nexus-data/admin.password
fi
NX=(-u "admin:$NEXUS_PASS" -H 'Content-Type: application/json')

# A Community Edition exige aceitar a EULA antes de usar os repositórios
EULA="$(lcurl "${NX[@]}" "$NEXUS_URL/service/rest/v1/system/eula" || true)"
if [[ -n "$EULA" ]] && ! grep -q '"accepted" *: *true' <<<"$EULA"; then
  DISC="$(jq -r '.disclaimer' <<<"$EULA")"
  lcurl "${NX[@]}" -X POST "$NEXUS_URL/service/rest/v1/system/eula" \
    -d "$(jq -n --arg d "$DISC" '{accepted: true, disclaimer: $d}')" -o /dev/null -w '  EULA: HTTP %{http_code}\n'
fi

if ! lcurl "${NX[@]}" "$NEXUS_URL/service/rest/v1/repositories" | jq -e '.[] | select(.name=="npm-hosted")' >/dev/null; then
  lcurl "${NX[@]}" -X POST "$NEXUS_URL/service/rest/v1/repositories/npm/hosted" -d '{
    "name": "npm-hosted", "online": true,
    "storage": {"blobStoreName": "default", "strictContentTypeValidation": true, "writePolicy": "ALLOW_ONCE"}
  }' -o /dev/null -w '  repositório npm-hosted: HTTP %{http_code}\n'
fi
# npm faz login com token: o realm "NpmToken" precisa estar ativo
REALMS="$(lcurl "${NX[@]}" "$NEXUS_URL/service/rest/v1/security/realms/active")"
if ! grep -q NpmToken <<<"$REALMS"; then
  lcurl "${NX[@]}" -X PUT "$NEXUS_URL/service/rest/v1/security/realms/active" \
    -d "$(jq -c '. + ["NpmToken"]' <<<"$REALMS")" -o /dev/null -w '  realm NpmToken: HTTP %{http_code}\n'
fi
ok "repositórios: $(lcurl "${NX[@]}" "$NEXUS_URL/service/rest/v1/repositories" | jq -r '[.[].name] | join(", ")')"

info "SonarQube"
if lcurl -u admin:admin "$SONAR_URL/api/authentication/validate" | grep -q '"valid":true'; then
  lcurl -u admin:admin -X POST "$SONAR_URL/api/users/change_password" \
    --data-urlencode login=admin --data-urlencode previousPassword=admin --data-urlencode "password=$SONAR_PASS" \
    -o /dev/null -w '  troca de senha: HTTP %{http_code}\n'
fi
lcurl -u "admin:$SONAR_PASS" -X POST "$SONAR_URL/api/user_tokens/revoke" -d name=lab-ci -o /dev/null || true
TOKEN="$(lcurl -u "admin:$SONAR_PASS" -X POST "$SONAR_URL/api/user_tokens/generate" -d name=lab-ci -d type=GLOBAL_ANALYSIS_TOKEN | jq -r .token)"
[[ "$TOKEN" == null || -z "$TOKEN" ]] && { echo "❌ não consegui gerar o token do SonarQube"; exit 1; }
echo "$TOKEN" > "$LAB_DIR/.sonar-token" && chmod 600 "$LAB_DIR/.sonar-token"
ok "token de análise gravado em labs/esteira-local/.sonar-token (fora do Git)"

echo
echo "Logins de LAB: Nexus admin / $NEXUS_PASS   |   SonarQube admin / $SONAR_PASS"
echo "Próximo passo: bash scripts/03-pipeline.sh"
