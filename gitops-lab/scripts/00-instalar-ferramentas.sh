#!/usr/bin/env bash
# Instala as ferramentas do laboratório no Ubuntu (testado para 26.04/26.10).
# Só instala o que estiver faltando: pode rodar quantas vezes quiser.
#
# Uso (a partir da pasta gitops-lab):
#   bash scripts/00-instalar-ferramentas.sh            # ferramentas de linha de comando
#   bash scripts/00-instalar-ferramentas.sh --freelens # + Freelens (interface gráfica)
set -euo pipefail

K3D_VERSION="v5.9.0"
ARGOCD_VERSION="v3.5.6" # mesma versão que o chart do Argo CD instala no cluster
BIN_DIR="/usr/local/bin"
ARCH="$(dpkg --print-architecture)" # amd64 ou arm64

ok()   { printf '  \033[32m✔\033[0m %s\n' "$*"; }
info() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
tem()  { command -v "$1" >/dev/null 2>&1; }

info "Pacotes básicos (curl, git, jq, yamllint, shellcheck)"
sudo apt-get update -qq
sudo apt-get install -y -qq curl git jq yamllint shellcheck ca-certificates >/dev/null
ok "curl, git, jq, yamllint, shellcheck"

info "Ferramentas dos módulos de Fundamentos (yq, PowerShell)"
if tem yq; then ok "yq já instalado"; else sudo snap install yq; ok "yq instalado"; fi
if tem pwsh; then ok "pwsh já instalado"; else sudo snap install powershell --classic; ok "PowerShell 7 (pwsh) instalado"; fi

info "Docker"
if tem docker; then
  ok "docker já instalado ($(docker --version))"
else
  # Pacote do próprio Ubuntu: funciona em qualquer versão nova do Ubuntu,
  # sem depender do repositório da Docker Inc. já suportar a versão.
  sudo apt-get install -y -qq docker.io docker-buildx >/dev/null
  sudo systemctl enable --now docker
  ok "docker instalado"
fi
if ! id -nG "$USER" | grep -qw docker; then
  sudo usermod -aG docker "$USER"
  echo "  ⚠️  Seu usuário entrou no grupo 'docker'. Faça logout/login (ou rode 'newgrp docker') antes do próximo script."
fi

info "kubectl"
if tem kubectl; then
  ok "kubectl já instalado"
else
  KVER="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
  curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/${KVER}/bin/linux/${ARCH}/kubectl"
  sudo install -m 0755 /tmp/kubectl "$BIN_DIR/kubectl"
  ok "kubectl ${KVER}"
fi

info "Helm"
if tem helm; then
  ok "helm já instalado ($(helm version --short))"
else
  curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-4 | bash
  ok "helm instalado"
fi

info "k3d"
if tem k3d; then
  ok "k3d já instalado ($(k3d version | head -1))"
else
  curl -fsSL https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | TAG="$K3D_VERSION" bash
  ok "k3d ${K3D_VERSION}"
fi

info "Argo CD CLI"
if tem argocd; then
  ok "argocd já instalado"
else
  curl -fsSLo /tmp/argocd "https://github.com/argoproj/argo-cd/releases/download/${ARGOCD_VERSION}/argocd-linux-${ARCH}"
  sudo install -m 0755 /tmp/argocd "$BIN_DIR/argocd"
  ok "argocd ${ARGOCD_VERSION}"
fi

if [[ "${1:-}" == "--freelens" ]]; then
  info "Freelens (interface gráfica para Kubernetes)"
  if tem freelens || snap list freelens >/dev/null 2>&1; then
    ok "freelens já instalado"
  else
    sudo snap install freelens --classic
    ok "freelens instalado (procure 'Freelens' no menu de aplicativos)"
  fi
fi

info "Resumo"
free -h | awk 'NR<=2'
echo
echo "Pronto! Próximo passo: bash scripts/01-criar-cluster.sh"
