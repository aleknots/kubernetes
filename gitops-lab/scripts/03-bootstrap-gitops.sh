#!/usr/bin/env bash
# "Bootstrap" do GitOps: aplica, UMA única vez, o AppProject e a aplicação raiz
# (App of Apps). Daqui em diante, tudo o que acontece no cluster vem do Git.
# Uso (a partir da pasta gitops-lab): bash scripts/03-bootstrap-gitops.sh
set -euo pipefail
cd "$(dirname "$0")/.."

kubectl apply -f argocd/projeto-gitops-lab.yaml
kubectl apply -f argocd/root-app.yaml

echo
echo "Aplicação raiz criada. O Argo CD vai ler o Git e criar as outras aplicações."
echo "Acompanhe (Ctrl+C para sair):"
echo "   kubectl -n argocd get applications -w"
echo
echo "Em 2-5 minutos, abra no navegador:"
echo "   http://argocd.localhost:8080      Argo CD"
echo "   http://helm-dev.localhost:8080    app via Helm (DEV)"
echo "   http://helm-prd.localhost:8080    app via Helm (PRD)"
echo "   http://kust-dev.localhost:8080    app via Kustomize (DEV)"
echo "   http://kust-prd.localhost:8080    app via Kustomize (PRD)"
echo
echo "As apps recall-web-preview/prod têm sync MANUAL e ficam OutOfSync de propósito."
echo "Elas recebem deploy no módulo 9: bash scripts/bamboo-simulado.sh build preview"
echo
echo "Agora siga o roteiro em modulos/01-primeiros-passos.md"
