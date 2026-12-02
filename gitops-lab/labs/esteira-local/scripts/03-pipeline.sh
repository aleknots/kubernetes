#!/usr/bin/env bash
# "Esteira" das duas apps, como um Bamboo/Jenkins/Azure Pipelines faria, cada etapa num container:
#   Java: mvn verify (compila + testes + cobertura) -> mvn deploy (publica o .jar no Nexus) -> SonarQube
#   Node: npm test (testes + cobertura) -> npm publish (publica o pacote no Nexus) -> SonarQube
# Uso: bash scripts/03-pipeline.sh [java|node|all]
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"
cd "$LAB_DIR" || exit 1
ALVO="${1:-all}"
TOKEN="$(cat .sonar-token 2>/dev/null)" || { echo "❌ rode antes: bash scripts/02-configurar.sh"; exit 1; }
VERSAO="${VERSAO:-1.0.$(date +%s)}"   # versão nova a cada execução: maven-releases e npm-hosted não aceitam sobrescrever

# CA da empresa (inspeção TLS) dentro do container: Java usa o cacerts, Node usa NODE_EXTRA_CA_CERTS
CA_ARGS=()
[[ -n "$CA_FILE" && -r "$CA_FILE" ]] && CA_ARGS=(-v "$CA_FILE:/tmp/ca-empresa.crt:ro")

sonar() { # $1 = pasta, demais = propriedades extras
  local pasta="$1"; shift
  docker run --rm "${DOCKER_NET_ARGS[@]}" -v "$LAB_DIR/$pasta:/usr/src" sonarsource/sonar-scanner-cli:12.5 \
    -Dsonar.host.url=http://sonarqube:9000 -Dsonar.token="$TOKEN" -Dsonar.qualitygate.wait=true "$@" \
    | grep -E 'QUALITY GATE|ANALYSIS SUCCESSFUL|ERROR' || true
}

if [[ "$ALVO" == java || "$ALVO" == all ]]; then
  info "Java (Maven) — versão $VERSAO"
  # O Maven só usa proxy declarado no settings.xml (variáveis de ambiente e -Dhttps.proxyHost não valem para downloads)
  PROXIES=""
  if [[ -n "$PROXY" ]]; then
    h="${PROXY#*://}"; h="${h%/}"; h="${h##*@}"
    for proto in http https; do
      PROXIES+="<proxy><id>empresa-$proto</id><active>true</active><protocol>$proto</protocol><host>${h%%:*}</host><port>${h##*:}</port><nonProxyHosts>nexus|sonarqube|localhost</nonProxyHosts></proxy>"
    done
  fi
  SETTINGS="$(mktemp)"
  cat > "$SETTINGS" <<EOF
<settings>
  <servers>
    <server><id>nexus</id><username>admin</username><password>${NEXUS_PASS}</password></server>
  </servers>
  <proxies>${PROXIES}</proxies>
</settings>
EOF
  docker run --rm "${DOCKER_NET_ARGS[@]}" "${CA_ARGS[@]}" \
    -v "$LAB_DIR/app-java:/app" -v "$SETTINGS:/root/.m2/settings.xml:ro" -v esteira-m2:/root/.m2/repository -w /app \
    maven:3.9-eclipse-temurin-21 sh -c '
      [ -f /tmp/ca-empresa.crt ] && keytool -importcert -cacerts -storepass changeit -noprompt -alias empresa -file /tmp/ca-empresa.crt >/dev/null
      mvn -B -q versions:set -DnewVersion='"$VERSAO"' -DgenerateBackupPoms=false &&
      mvn -B deploy' | grep -E 'Tests run:|BUILD|Uploaded to nexus|ERROR' | grep -v '^\[INFO\] *$'
  rm -f "$SETTINGS"
  sonar app-java -Dsonar.projectKey=calculadora -Dsonar.sources=src/main/java -Dsonar.tests=src/test/java \
    -Dsonar.java.binaries=target/classes -Dsonar.coverage.jacoco.xmlReportPaths=target/site/jacoco/jacoco.xml
  # volta o pom.xml para a versão do Git
  docker run --rm -v "$LAB_DIR/app-java:/app" -w /app alpine:3.21 sed -i "0,/<version>$VERSAO<\/version>/s//<version>1.0.0<\/version>/" pom.xml
fi

if [[ "$ALVO" == node || "$ALVO" == all ]]; then
  info "Node.js (npm) — versão $VERSAO"
  AUTH="$(printf 'admin:%s' "$NEXUS_PASS" | base64 -w0)"
  docker run --rm "${DOCKER_NET_ARGS[@]}" "${CA_ARGS[@]}" "${DOCKER_PROXY_ARGS[@]}" \
    -e NODE_EXTRA_CA_CERTS=/tmp/ca-empresa.crt -v "$LAB_DIR/app-node:/app" -w /app node:24-alpine sh -c '
      npm run -s test:cov | grep -E "^# (tests|pass|fail)|all files" ;
      npm version '"$VERSAO"' --no-git-tag-version >/dev/null &&
      printf "//nexus:8081/repository/npm-hosted/:_auth='"$AUTH"'\n" > /tmp/npmrc &&
      npm publish --userconfig /tmp/npmrc 2>&1 | grep -E "^\+|npm error" ;
      npm version 1.0.0 --no-git-tag-version --allow-same-version >/dev/null'
  sonar app-node -Dsonar.projectKey=status-api -Dsonar.sources=index.js,status.js -Dsonar.tests=test \
    -Dsonar.javascript.lcov.reportPaths=coverage/lcov.info
fi

info "Artefatos no Nexus"
lcurl -u "admin:$NEXUS_PASS" "$NEXUS_URL/service/rest/v1/search?repository=maven-releases&name=calculadora" | jq -r '.items[] | "  maven-releases: \(.group):\(.name):\(.version)"' | tail -3
lcurl -u "admin:$NEXUS_PASS" "$NEXUS_URL/service/rest/v1/search?repository=npm-hosted" | jq -r '.items[] | "  npm-hosted: \(.name)@\(.version)"' | tail -3
info "Quality Gate no SonarQube"
for p in calculadora status-api; do
  echo "  $p: $(lcurl -u "$TOKEN:" "$SONAR_URL/api/qualitygates/project_status?projectKey=$p" | jq -r '.projectStatus.status // "sem análise"')"
done
echo
echo "Veja no navegador: $NEXUS_URL/#browse/browse (repositórios) e $SONAR_URL/projects"
