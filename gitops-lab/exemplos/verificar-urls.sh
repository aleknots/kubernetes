#!/usr/bin/env bash
# =============================================================================
# verificar-urls.sh — testa uma lista de URLs e compara com o código HTTP esperado.
# Script "gêmeo" de Verificar-Urls.ps1: mesma lógica, em Bash. Compare os dois!
#
# Uso:
#   bash exemplos/verificar-urls.sh                       # usa exemplos/urls.json
#   bash exemplos/verificar-urls.sh outro-arquivo.json
#   TIMEOUT=2 bash exemplos/verificar-urls.sh             # variável de ambiente
#
# Código de saída (exit code): 0 = tudo como esperado | 1 = alguma falha | 2 = erro de uso
# =============================================================================

# Modo "estrito": pare no primeiro erro (-e), erro ao usar variável inexistente (-u)
# e falha se qualquer comando de um pipe falhar (pipefail).
set -euo pipefail

# --- Variáveis ---------------------------------------------------------------
# ${VAR:-padrao} = use a variável de ambiente VAR; se não existir, use o padrão.
TIMEOUT="${TIMEOUT:-5}"
PASTA_DO_SCRIPT="$(cd "$(dirname "$0")" && pwd)"
ARQUIVO="${1:-$PASTA_DO_SCRIPT/urls.json}" # $1 = primeiro argumento

# --- Funções -----------------------------------------------------------------
verde()    { printf '\033[32m%s\033[0m' "$*"; }
vermelho() { printf '\033[31m%s\033[0m' "$*"; }

# Retorna só o código HTTP (ex.: 200). "000" = não conectou.
codigo_http() {
  local url="$1"
  curl --silent --output /dev/null --write-out '%{http_code}' --max-time "$TIMEOUT" "$url" || true
}

# --- Validações --------------------------------------------------------------
if ! command -v jq >/dev/null 2>&1; then
  echo "Preciso do 'jq' para ler JSON. Instale com: sudo apt install jq" >&2
  exit 2
fi
if [[ ! -f "$ARQUIVO" ]]; then
  echo "Arquivo não encontrado: $ARQUIVO" >&2
  exit 2
fi

# --- Programa principal ------------------------------------------------------
falhas=0
total=0

echo "Verificando URLs de $ARQUIVO (timeout ${TIMEOUT}s)"
printf '%-18s %-9s %-9s %s\n' "NOME" "ESPERADO" "RECEBIDO" "RESULTADO"

# jq transforma cada item do JSON numa linha "nome<TAB>url<TAB>esperado".
# O "while read" lê essas linhas uma a uma.
while IFS=$'\t' read -r nome url esperado; do
  total=$((total + 1))
  recebido="$(codigo_http "$url")"

  if [[ "$recebido" == "$esperado" ]]; then
    resultado="$(verde OK)"
  else
    resultado="$(vermelho FALHOU)"
    falhas=$((falhas + 1))
  fi
  printf '%-18s %-9s %-9s %s\n' "$nome" "$esperado" "$recebido" "$resultado"
done < <(jq -r '.urls[] | [.nome, .url, (.esperado | tostring)] | @tsv' "$ARQUIVO")

echo
echo "Total: $total | Falhas: $falhas"

# O exit code é o que pipelines (Bamboo, GitHub Actions) e monitoramento leem.
if (( falhas > 0 )); then
  exit 1
fi
exit 0
