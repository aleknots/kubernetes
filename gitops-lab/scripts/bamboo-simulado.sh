#!/usr/bin/env bash
# =============================================================================
# bamboo-simulado.sh — imita o que o Atlassian Bamboo faz no cliente (módulo 09).
#
#   build preview   -> "Build plan": gera a imagem, numera o build, envia ao registry
#                      e faz COMMIT no Git trocando a tag (como o Bamboo do print:
#                      "Updated by Bamboo deployment: preview-32").
#   promover prod   -> "Deployment project": leva a MESMA imagem testada em preview
#                      para prod (sem build novo), atualizando a branch main.
#
# Depois de cada execução, o Argo CD mostra a app como OutOfSync e alguém clica em SYNC.
#
# Uso (a partir de qualquer pasta do repositório):
#   bash gitops-lab/scripts/bamboo-simulado.sh build preview
#   bash gitops-lab/scripts/bamboo-simulado.sh promover prod
# =============================================================================
set -euo pipefail

ACAO="${1:-}"
AMBIENTE="${2:-}"

REGISTRY_PUSH="${REGISTRY_PUSH:-localhost:5001}" # endereço visto do notebook
IMAGEM="recall-web"
CHART_DIR="gitops-lab/charts/recall-web"
CONTADOR="${HOME}/.cache/gitops-lab/bamboo-build-number"
# Quem aparece como autor do commit. O pipeline do Azure DevOps (módulo 10) reaproveita
# este script trocando estas variáveis: CI_NOME, AUTOR_NOME, AUTOR_EMAIL e BUILD_NUMBER.
CI_NOME="${CI_NOME:-Bamboo}"
AUTOR_NOME="${AUTOR_NOME:-Atlassian Bamboo (lab)}"
AUTOR_EMAIL="${AUTOR_EMAIL:-bamboo@lab.local}"

log()  { printf '\033[36m[%s]\033[0m %s\n' "$CI_NOME" "$*"; }
erro() { printf '\033[31m[%s] ERRO:\033[0m %s\n' "$CI_NOME" "$*" >&2; exit 1; }

uso() {
  sed -n '3,15p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

# Branch do Git onde vive cada ambiente (padrão "uma branch por ambiente" do print)
branch_do_ambiente() {
  case "$1" in
    preview) echo "preview" ;;
    prod)    echo "main" ;;
    *)       erro "ambiente desconhecido: $1 (use preview ou prod)" ;;
  esac
}

# Faz alterações numa cópia separada do repositório (git worktree), como o Bamboo,
# que trabalha no próprio checkout dele. Assim o seu diretório de trabalho não é tocado.
com_worktree() {
  local branch="$1"; shift
  local wt
  wt="$(mktemp -d)"
  git worktree add --quiet --detach "$wt" "origin/${branch}"
  local status=0
  ( cd "$wt" && "$@" ) || status=$?
  git worktree remove --force "$wt" # limpa a cópia temporária mesmo se algo falhou
  return "$status"
}

commit_e_push() {
  local branch="$1" mensagem="$2"
  git add -A
  if git diff --cached --quiet; then
    log "Nada mudou no Git (a tag já era esta)."
    return 0
  fi
  git -c user.name="$AUTOR_NOME" -c user.email="$AUTOR_EMAIL" commit --quiet -m "$mensagem"
  git push --quiet origin "HEAD:${branch}"
  log "Commit $(git rev-parse --short HEAD) enviado para a branch ${branch}: \"${mensagem}\""
}

atualizar_tag() {
  local ambiente="$1" tag="$2" branch="$3" mensagem="$4"
  yq -i ".image.tag = \"${tag}\"" "${CHART_DIR}/values-${ambiente}.yaml"
  commit_e_push "$branch" "$mensagem"
}

# --- Pré-requisitos ----------------------------------------------------------
[[ -n "$ACAO" && -n "$AMBIENTE" ]] || uso
for cmd in git yq docker curl; do
  command -v "$cmd" >/dev/null 2>&1 || erro "comando '$cmd' não encontrado (rode scripts/00-instalar-ferramentas.sh)"
done
cd "$(git rev-parse --show-toplevel)" || erro "rode dentro do repositório"
BRANCH="$(branch_do_ambiente "$AMBIENTE")"

log "Buscando o estado atual do repositório remoto..."
git fetch --quiet origin

# A branch preview nasce da main na primeira vez
if ! git rev-parse --verify --quiet "origin/${BRANCH}" >/dev/null; then
  log "Branch '${BRANCH}' não existe no GitHub. Criando a partir da main..."
  git push --quiet origin "origin/main:refs/heads/${BRANCH}"
  git fetch --quiet origin
fi

case "$ACAO" in
  # ---------------------------------------------------------------------------
  build)
    [[ "$AMBIENTE" == "preview" ]] || erro "builds novos vão para preview; para prod use: promover prod"
    curl -fsS --max-time 5 "http://${REGISTRY_PUSH}/v2/" >/dev/null \
      || erro "registry ${REGISTRY_PUSH} não responde. O cluster foi criado com a versão nova de cluster/k3d-gitops-lab.yaml?"

    if [[ -n "${BUILD_NUMBER:-}" ]]; then
      NUMERO="$BUILD_NUMBER" # número vindo do CI (ex.: $(Build.BuildId) no Azure DevOps)
    else
      mkdir -p "$(dirname "$CONTADOR")"
      NUMERO=$(( $(cat "$CONTADOR" 2>/dev/null || echo 0) + 1 ))
      echo "$NUMERO" > "$CONTADOR"
    fi
    TAG="${AMBIENTE}-${NUMERO}"
    COMMIT_CODIGO="$(git rev-parse --short origin/main)"

    log "=== Plano RECALL-WEB / build #${NUMERO} ==="
    log "Estágio 1/3: build da imagem ${IMAGEM}:${TAG} (código do commit ${COMMIT_CODIGO})"
    docker build --quiet \
      --build-arg VERSAO="$TAG" \
      --build-arg GIT_COMMIT="$COMMIT_CODIGO" \
      -t "${REGISTRY_PUSH}/${IMAGEM}:${TAG}" \
      gitops-lab/app-site >/dev/null

    log "Estágio 2/3: publicando o artefato no registry"
    docker push --quiet "${REGISTRY_PUSH}/${IMAGEM}:${TAG}" >/dev/null

    log "Estágio 3/3: atualizando o Git de deploy (branch ${BRANCH})"
    com_worktree "$BRANCH" atualizar_tag "$AMBIENTE" "$TAG" "$BRANCH" \
      "Updated by ${CI_NOME} deployment: ${TAG}"

    log "Build #${NUMERO} concluído. Imagem: ${IMAGEM}:${TAG}"
    ;;

  # ---------------------------------------------------------------------------
  promover)
    [[ "$AMBIENTE" == "prod" ]] || erro "promoção é de preview para prod: use 'promover prod'"
    git rev-parse --verify --quiet origin/preview >/dev/null || erro "ainda não existe branch preview: rode 'build preview' antes"
    TAG="$(git show "origin/preview:${CHART_DIR}/values-preview.yaml" | yq '.image.tag')"
    [[ "$TAG" != "ainda-sem-build" ]] || erro "preview ainda não recebeu nenhum build"

    log "=== Deployment project RECALL-WEB / release ${TAG} -> prod ==="
    log "Mesma imagem testada em preview, sem build novo: ${IMAGEM}:${TAG}"
    curl -fsS --max-time 5 -o /dev/null \
      -H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' \
      "http://${REGISTRY_PUSH}/v2/${IMAGEM}/manifests/${TAG}" \
      || erro "a imagem ${IMAGEM}:${TAG} não está no registry"

    com_worktree "$BRANCH" atualizar_tag "$AMBIENTE" "$TAG" "$BRANCH" \
      "Updated by ${CI_NOME} deployment: release ${TAG} to prod"
    log "Atualize sua cópia local da main depois: git pull"
    ;;

  *) uso ;;
esac

APP="recall-web-${AMBIENTE}"
echo
log "Próximo passo: o Argo CD vai mostrar '${APP}' como OutOfSync em até 60 s."
log "  Interface: http://argocd.localhost:8080/applications/argocd/${APP}  -> DIFF e depois SYNC"
log "  Terminal:  argocd app diff ${APP}; argocd app sync ${APP}"
