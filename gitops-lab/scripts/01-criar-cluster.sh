#!/usr/bin/env bash
# Cria o cluster Kubernetes local (k3d) do laboratório.
# Uso (a partir da pasta gitops-lab): bash scripts/01-criar-cluster.sh
set -euo pipefail
cd "$(dirname "$0")/.."

CLUSTER="gitops-lab"

if ! docker info >/dev/null 2>&1; then
  echo "❌ O Docker não está respondendo. Ele está rodando? Seu usuário está no grupo 'docker'?"
  echo "   Teste com: docker ps"
  exit 1
fi

# Aviso de memória: o lab inteiro usa ~2,5 GB; o Ubuntu com navegador usa outros ~3 GB.
LIVRE_MB="$(free -m | awk '/^Mem:/ {print $7}')"
if (( LIVRE_MB < 3000 )); then
  echo "⚠️  Só ${LIVRE_MB} MB de RAM disponíveis. Feche abas do navegador/apps pesados antes de continuar."
fi

# Rede corporativa (proxy / CA da empresa). Sem proxy e sem CA extra, EXTRAS fica vazio.
# shellcheck source=scripts/lib-rede.sh
source scripts/lib-rede.sh
EXTRAS=()
PROXY="$(lab_proxy)"
if [[ -n "$PROXY" ]]; then
  NOPROXY="$(lab_no_proxy)"
  echo "🌐 Proxy detectado: o nó do cluster vai usar ${PROXY}"
  for v in HTTP_PROXY HTTPS_PROXY http_proxy https_proxy; do EXTRAS+=(-e "${v}=${PROXY}@server:0"); done
  for v in NO_PROXY no_proxy; do EXTRAS+=(-e "${v}=${NOPROXY}@server:0"); done
fi
# Cada CA extra é montada em /etc/ssl/certs do nó: o containerd passa a confiar nela.
while IFS= read -r ca; do
  [[ -z "$ca" ]] && continue
  echo "🔐 CA extra confiável no cluster: $ca"
  EXTRAS+=(--volume "${ca}:/etc/ssl/certs/lab-extra-$(basename "$ca" .crt).pem@server:0")
done < <(lab_ca_certs)

if k3d cluster list -o json | jq -e --arg c "$CLUSTER" '.[] | select(.name == $c)' >/dev/null; then
  echo "Cluster '$CLUSTER' já existe. Garantindo que está ligado..."
  echo "(proxy/CA só são aplicados na criação; se mudou de rede, recrie com scripts/destruir-lab.sh)"
  k3d cluster start "$CLUSTER"
else
  echo "Criando cluster '$CLUSTER'..."
  k3d cluster create --config cluster/k3d-gitops-lab.yaml "${EXTRAS[@]}"
fi

kubectl config use-context "k3d-${CLUSTER}"

echo "Aguardando o Traefik (Ingress Controller) ficar pronto..."
until kubectl -n kube-system get deploy traefik >/dev/null 2>&1; do sleep 3; done
kubectl -n kube-system rollout status deploy/traefik --timeout=300s

echo
kubectl get nodes -o wide
echo
echo "✅ Cluster pronto. Próximo passo: bash scripts/02-instalar-argocd.sh"
