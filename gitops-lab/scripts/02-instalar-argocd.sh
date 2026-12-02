#!/usr/bin/env bash
# Instala o Argo CD no cluster usando o Helm chart oficial, com valores
# ajustados para um notebook de 8 GB (argocd/values-argocd-8gb.yaml).
# Uso (a partir da pasta gitops-lab): bash scripts/02-instalar-argocd.sh
set -euo pipefail
cd "$(dirname "$0")/.."

CHART_VERSION="10.11.6" # chart argo/argo-cd -> Argo CD v3.5.6

helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo update argo >/dev/null

# Rede corporativa: gera um values extra (temporário, fora do Git) com proxy e CA.
# shellcheck source=scripts/lib-rede.sh
source scripts/lib-rede.sh
VALUES_REDE="$(mktemp --suffix=.yaml)"
trap 'rm -f "$VALUES_REDE"' EXIT
echo "{}" > "$VALUES_REDE"

PROXY="$(lab_proxy)"
if [[ -n "$PROXY" ]]; then
  echo "🌐 Proxy detectado: o Argo CD vai usar ${PROXY}"
  P="$PROXY" NP="$(lab_no_proxy),argocd-repo-server,argocd-redis,argocd-server,argocd-applicationset-controller,argocd-dex-server" \
    yq -i '.global.env = [{"name":"HTTP_PROXY","value":strenv(P)},{"name":"HTTPS_PROXY","value":strenv(P)},{"name":"NO_PROXY","value":strenv(NP)}]' "$VALUES_REDE"
fi

# Inspeção TLS: o Argo CD só aceita certificados extras POR HOST, e para esse host
# deixa de usar as CAs públicas. Por isso só cadastramos os hosts realmente reassinados pelo proxy.
mapfile -t CAS < <(lab_ca_certs)
if (( ${#CAS[@]} > 0 )); then
  # As CAs vão por arquivo (load_str), não por variável: um bundle grande estoura o
  # limite de argumentos do Linux ("Argument list too long").
  CA_PEM_FILE="$(mktemp)"
  trap 'rm -f "$VALUES_REDE" "$CA_PEM_FILE"' EXIT
  cat "${CAS[@]}" > "$CA_PEM_FILE"
  HOSTS="$(grep -rhoE 'repoURL: *https://[^/ ]+' argocd | sed -E 's|.*https://||' | sort -u)"
  for h in $HOSTS; do
    for ca in "${CAS[@]}"; do
      if lab_host_inspecionado "$h" "$ca"; then
        echo "🔐 $h passa por inspeção TLS: Argo CD vai confiar na CA da empresa para ele"
        H="$h" F="$CA_PEM_FILE" yq -i '.configs.tls.certificates[strenv(H)] = load_str(strenv(F))' "$VALUES_REDE"
        break
      fi
    done
  done
fi

echo "Instalando/atualizando o Argo CD (chart ${CHART_VERSION})..."
helm upgrade --install argocd argo/argo-cd \
  --namespace argocd --create-namespace \
  --version "$CHART_VERSION" \
  --values argocd/values-argocd-8gb.yaml \
  --values "$VALUES_REDE" \
  --wait --timeout 10m

SENHA="$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"

echo
echo "=================================================="
echo " ✅ Argo CD instalado"
echo "    URL:     http://argocd.localhost:8080"
echo "    Usuário: admin"
echo "    Senha:   ${SENHA}"
echo
echo " Login pela linha de comando:"
echo "    argocd login argocd.localhost:8080 --plaintext --grpc-web --username admin --password '${SENHA}'"
echo "=================================================="
echo "Próximo passo: bash scripts/03-bootstrap-gitops.sh"
