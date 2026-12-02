#!/bin/sh
# Executado automaticamente pela imagem nginx ao iniciar o container (antes do nginx).
# Lê as VARIÁVEIS DE AMBIENTE e gera o index.html a partir do template.
set -eu

# ${VAR:?mensagem} = se a variável não existir ou estiver vazia, para com erro.
: "${AMBIENTE:?defina a variável AMBIENTE}"
: "${COR_FUNDO:?defina a variável COR_FUNDO}"
: "${MENSAGEM:?defina a variável MENSAGEM}"
: "${VERSAO:?defina a variável VERSAO}"

# HOSTNAME é preenchida automaticamente: no Docker é o ID do container; no Kubernetes, o nome do pod.
export HOSTNAME="${HOSTNAME:-desconhecido}"

# envsubst troca ${AMBIENTE} etc. pelos valores. Listamos as variáveis permitidas
# para não substituir outras coisas por engano. As aspas SIMPLES são de propósito:
# o envsubst precisa receber o texto literal ${AMBIENTE}, não o valor.
# shellcheck disable=SC2016
envsubst '${AMBIENTE} ${COR_FUNDO} ${MENSAGEM} ${VERSAO} ${HOSTNAME}' \
  < /usr/share/nginx/html/index.html.tmpl \
  > /usr/share/nginx/html/index.html

echo "40-gerar-pagina.sh: página gerada para AMBIENTE=${AMBIENTE} VERSAO=${VERSAO}"
