#!/usr/bin/env bash
# Funções de rede corporativa usadas pelos scripts 01 e 02 (carregue com: source scripts/lib-rede.sh).
#
# Em casa você não precisa de nada disto: sem proxy e sem CA extra, as funções
# não fazem nada. Na rede de uma empresa, normalmente acontecem três coisas:
#
#   1. Proxy HTTP obrigatório (variável HTTPS_PROXY). O Docker do notebook usa,
#      mas os containers do cluster não herdam: as imagens não baixam.
#   2. O nome do proxy só resolve no DNS do notebook, não dentro dos containers.
#      Solução: usar o IP do proxy.
#   3. Inspeção TLS: o proxy abre o HTTPS e reassina com a CA da empresa.
#      Sem confiar nessa CA, aparece "x509: certificate signed by unknown authority".
#
# Variáveis que você pode definir antes de rodar os scripts:
#   LAB_PROXY=http://10.0.0.1:3128   força um proxy (padrão: $HTTPS_PROXY / $https_proxy)
#   LAB_PROXY=nenhum                 ignora o proxy do ambiente
#   LAB_CA_CERT=/caminho/ca.crt      CA da empresa (padrão: os .crt de /usr/local/share/ca-certificates)
#   LAB_CA_CERT=nenhum               não instala CA extra

# Redes internas do cluster que NUNCA passam pelo proxy:
# pods (10.42), services (10.43), rede docker do k3d (172.16/12) e nomes internos.
LAB_NO_PROXY_BASE="localhost,127.0.0.1,::1,10.42.0.0/16,10.43.0.0/16,172.16.0.0/12,192.168.0.0/16,.svc,.cluster.local,.local,.localhost,registry.localhost,kubernetes.default.svc"

# Imprime a URL do proxy com o nome trocado pelo IP (ou nada, se não houver proxy).
lab_proxy() {
  local url="${LAB_PROXY:-${HTTPS_PROXY:-${https_proxy:-}}}"
  [[ -z "$url" || "$url" == "nenhum" ]] && return 0
  url="${url%/}"
  local esquema="${url%%://*}"; [[ "$esquema" == "$url" ]] && esquema="http"
  local resto="${url#*://}"
  local cred=""; [[ "$resto" == *@* ]] && { cred="${resto%@*}@"; resto="${resto##*@}"; }
  local host="${resto%%:*}" porta="${resto##*:}"
  [[ "$porta" == "$resto" ]] && porta="3128"
  local ip
  ip="$(getent ahostsv4 "$host" 2>/dev/null | awk 'NR==1 {print $1}')"
  echo "${esquema}://${cred}${ip:-$host}:${porta}"
}

# NO_PROXY do cluster = redes internas + o que já estiver no NO_PROXY do notebook.
lab_no_proxy() {
  local extra="${NO_PROXY:-${no_proxy:-}}"
  echo "${LAB_NO_PROXY_BASE}${extra:+,$extra}"
}

# Imprime, um por linha, os arquivos de CA extra a instalar no cluster.
lab_ca_certs() {
  [[ "${LAB_CA_CERT:-}" == "nenhum" ]] && return 0
  if [[ -n "${LAB_CA_CERT:-}" ]]; then
    [[ -r "$LAB_CA_CERT" ]] || { echo "❌ LAB_CA_CERT=$LAB_CA_CERT não existe/não é legível" >&2; return 1; }
    echo "$LAB_CA_CERT"
    return 0
  fi
  find /usr/local/share/ca-certificates -type f -name '*.crt' 2>/dev/null | sort
}

# Verdadeiro se o HTTPS de <host> chega reassinado pela CA da empresa (inspeção TLS).
# Uso: lab_host_inspecionado <host> <arquivo-ca>
lab_host_inspecionado() {
  local host="$1" ca="$2" proxy args=()
  proxy="$(lab_proxy)"
  if [[ -n "$proxy" ]]; then
    proxy="${proxy#*://}"; proxy="${proxy##*@}"
    args=(-proxy "$proxy")
  fi
  # Valida a cadeia usando SÓ a CA da empresa: se der certo, quem assinou foi o proxy.
  echo | timeout 15 openssl s_client "${args[@]}" -connect "${host}:443" -servername "$host" \
    -CAfile "$ca" -no-CApath -no-CAstore -verify_return_error >/dev/null 2>&1
}
