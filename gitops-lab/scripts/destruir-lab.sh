#!/usr/bin/env bash
# Apaga o cluster inteiro (Argo CD, apps, tudo). O Git não é afetado:
# recriar o lab com os scripts 01 -> 02 -> 03 traz tudo de volta igual.
# Isso é GitOps: o cluster é descartável, o Git é a fonte da verdade.
# Uso: bash scripts/destruir-lab.sh
set -euo pipefail

read -r -p "Apagar o cluster 'gitops-lab'? [s/N] " RESP
if [[ "${RESP,,}" == "s" ]]; then
  k3d cluster delete gitops-lab
  echo "✅ Cluster removido."
else
  echo "Nada foi feito. Dica: para só liberar memória use 'k3d cluster stop gitops-lab'."
fi
