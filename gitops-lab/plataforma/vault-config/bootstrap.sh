#!/bin/sh
# Configura o Vault para o recall-web. É IDEMPOTENTE: pode rodar mil vezes,
# só cria o que estiver faltando (por isso pode rodar num CronJob).
#
# Desenho de segurança: cada ambiente tem sua POLÍTICA e sua ROLE.
# O pod de preview só consegue ler segredos de preview; o de prod, só de prod.
set -eu

echo "Aguardando o Vault responder em ${VAULT_ADDR}..."
until vault status >/dev/null 2>&1; do sleep 3; done

# 1. Método de autenticação "kubernetes": o pod prova quem é com o token da sua ServiceAccount.
if ! vault auth list | grep -q '^kubernetes/'; then
  vault auth enable kubernetes
fi
vault write auth/kubernetes/config \
  kubernetes_host="https://${KUBERNETES_SERVICE_HOST}:${KUBERNETES_SERVICE_PORT}"

for AMB in preview prod; do
  # 2. Política: quem tiver esta política só LÊ o caminho do seu ambiente.
  printf 'path "secret/data/recall-web/%s" {\n  capabilities = ["read"]\n}\n' "$AMB" \
    | vault policy write "recall-web-${AMB}" -

  # 3. Role: liga ServiceAccount + namespace à política.
  vault write "auth/kubernetes/role/recall-web-${AMB}" \
    bound_service_account_names=recall-web \
    bound_service_account_namespaces="recall-web-${AMB}" \
    policies="recall-web-${AMB}" \
    audience=vault \
    ttl=20m

  # 4. Segredos iniciais: só cria se ainda não existir (não desfaz uma rotação manual).
  if ! vault kv get "secret/recall-web/${AMB}" >/dev/null 2>&1; then
    vault kv put "secret/recall-web/${AMB}" \
      db-password="senha-inicial-${AMB}-$(date +%s)" \
      api-key="chave-${AMB}-exemplo"
    echo "Segredos de ${AMB} criados."
  fi
done

echo "Vault configurado."
