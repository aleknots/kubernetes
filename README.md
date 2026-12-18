# Kubernetes

[![YAML Lint & Syntax Validation](https://github.com/aleknots/kubernetes/actions/workflows/yaml-lint.yml/badge.svg?branch=main)](https://github.com/aleknots/kubernetes/actions/workflows/yaml-lint.yml)
[![Gitleaks](https://github.com/aleknots/kubernetes/actions/workflows/gitleaks.yml/badge.svg?branch=main)](https://github.com/aleknots/kubernetes/actions/workflows/gitleaks.yml)
[![Implantação do Docker Mailserver no Kubernetes](https://github.com/aleknots/kubernetes/actions/workflows/deploy-docker-mailserver.yml/badge.svg?branch=main)](https://github.com/aleknots/kubernetes/actions/workflows/deploy-docker-mailserver.yml)
[![Implantação do Backstage SRE Portal](https://github.com/aleknots/kubernetes/actions/workflows/deploy-backstage.yml/badge.svg?branch=main)](https://github.com/aleknots/kubernetes/actions/workflows/deploy-backstage.yml)
![Kubernetes](https://img.shields.io/badge/Kubernetes-k3d%20%7C%20kind%20%7C%20EKS-326CE5?logo=kubernetes&logoColor=white)
![Argo CD](https://img.shields.io/badge/Argo%20CD-GitOps-EF6C00?logo=argo&logoColor=white)
![Kong](https://img.shields.io/badge/Kong-API%20Gateway-003366?logo=kong&logoColor=white)
![Licença](https://img.shields.io/badge/License-MIT-green.svg)

Labs práticos de Kubernetes: GitOps com Argo CD, Helm e Kustomize, uma esteira CI/CD corporativa local, API Gateway com Kong, portal do desenvolvedor com Backstage, e-mail com Docker Mailserver e um repositório GitOps de referência para EKS.

## Projetos

| Pasta | O que é | Onde roda | RAM livre recomendada |
|---|---|---|---|
| [gitops-lab/](gitops-lab/README.md) | **Laboratório de estudo GitOps**: k3d, Argo CD (App of Apps + ApplicationSet), Helm chart próprio x Kustomize, KEDA escalando até zero, Vault com rotação de segredos e exercícios de HTTP, CORS e CSP. 9 módulos de fundamentos + 10 de Kubernetes/GitOps + 7 de ferramentas do dia a dia (bancos, Secrets/TLS, Keycloak, Nexus/SonarQube/Maven/Node, Rancher, AWS e uma app de teste com tela de sucesso e de erro). Funciona atrás de proxy corporativo | k3d (1 nó) | ~2,5 GB |
| [cicd-lab/](cicd-lab/README.md) | **Esteira CI/CD corporativa local**: Bitbucket, Bamboo (+ Agent), SonarQube, Nexus 3 (Docker Registry) e PostgreSQL 16 via Compose, ligados a k3d + Argo CD e a uma app FastAPI com Kustomize (DEV auto-sync, PRD manual) | Docker Compose + k3d | 10-12 GB |
| [kustomize-env-demo/](kustomize-env-demo/README.md) | App HTML multiambiente (DEV azul, STG amarelo, PRD verde) com `base` + overlays e Argo CD no kind | kind | 4 GB |
| [kong+manager-oss/](kong+manager-oss/README.md) | Kong Gateway Community 3.8 + Kong Ingress Controller + **Kong Manager OSS** e site de demonstração | kind | 4 GB |
| [kong+konga/](kong+konga/README.md) | Kong 3.4 legado + KIC + PostgreSQL + **Konga** e dois sites Nginx (público e admin com Basic Auth) | kind | 4 GB |
| [backstage/](backstage/README.md) | Portal do Desenvolvedor Backstage + PostgreSQL no namespace `backstage` | qualquer cluster | 2 GB |
| [docker-mailserver/](docker-mailserver/README.md) | Docker Mailserver no Kubernetes da OCI (Free Tier): relay de saída Brevo, recebimento via Cloudflare Email Routing, SPF/DKIM/DMARC e deploy pelo GitHub Actions via Bastion | cluster OCI (kind, 1 VM ARM) | 1 GB |
| [sre-portfolio/](sre-portfolio/README.md) | Site estático em Nginx com Deployment/Service e cadastro no Backstage | qualquer cluster | 64 MiB |

## Cluster na Oracle Cloud (usado pelos deploys automáticos)

`docker-mailserver`, `backstage` e `sre-portfolio` são implantados pelo GitHub Actions no cluster criado pelo repositório [aleknots/oci](https://github.com/aleknots/oci) (Always Free):

| Item | Valor |
| :--- | :--- |
| Contas | duas contas OCI (GitHub Environments `ashburn` e `madrid` no repo `oci`), cada uma com seu cluster |
| VM | **1 VM ARM** por conta (`VM.Standard.A1.Flex`, 2 OCPUs / 12 GB): `srv-k8s-iad-01` (Ashburn, `10.10.2.11`) ou `srv-k8s-mad-01` (Madrid, `10.20.2.11`) |
| Kubernetes | **kind** dentro da VM: `lab-control-plane` + `lab-worker` + `lab-worker2` (containers; workers com label `node-group=apps`) |
| API | `<IP privado da VM>:6443` (`10.10.2.11` em Ashburn, `10.20.2.11` em Madrid), acessível só pelo Bastion (`srv-bst-iad-01` / `srv-bst-mad-01`, IP público) |
| Arquitetura | **arm64**: as imagens dos deploys precisam ter variante `linux/arm64` |
| Volumes `hostPath` | `/var/lib/docker-mailserver` e `/mnt/data` da VM são montados nos workers (sobrevivem à recriação do cluster) |

Os workflows abrem o túnel `ssh -L 6443:${K8S_API_IP}:6443` pelo Bastion, trocam no kubeconfig qualquer `https://<ip>:6443` por `https://127.0.0.1:6443` e usam esta variable e estes secrets do repositório:

| Variable | Conteúdo |
| :--- | :--- |
| `K8S_API_IP` | IP privado da API do cluster alvo. Opcional: sem ela, vale `10.10.2.11` (Ashburn); para Madrid, use `10.20.2.11` |


| Secret | Conteúdo |
| :--- | :--- |
| `KUBECONFIG` | conteúdo de `~/.kube/config` da VM do cluster (ex.: Ashburn: `ssh -J opc@<IP_DO_BASTION> opc@10.10.2.11 'cat ~/.kube/config'`) |
| `BASTION_HOST` | IP público do Bastion (output `bastion_public_ip` da pipeline do repo `oci`) |
| `SSH_PRIVATE_KEY` | chave privada que forma par com o `SSH_PUBLIC_KEY` do repo `oci` |

> Sempre que a `main-stack` do repo `oci` for recriada, o cluster ganha certificados novos (e o Bastion pode ganhar outro IP): atualize `KUBECONFIG` e `BASTION_HOST`. Para trocar de conta (Ashburn ↔ Madrid), atualize `KUBECONFIG`, `BASTION_HOST` e `K8S_API_IP` juntos.

## Início rápido (gitops-lab)

```bash
cd gitops-lab
bash scripts/00-instalar-ferramentas.sh   # docker, k3d, kubectl, helm, yq, jq
bash scripts/01-criar-cluster.sh
bash scripts/02-instalar-argocd.sh        # imprime a URL e a senha do admin
bash scripts/03-bootstrap-gitops.sh
```

Depois abra http://argocd.localhost:8080 e siga o roteiro em [gitops-lab/README.md](gitops-lab/README.md).

## Senhas dos labs

São labs locais: as senhas padrão já estão nos arquivos para tudo funcionar sem configuração.

| Lab | Onde | Valores padrão |
| --- | --- | --- |
| cicd-lab | `cicd-lab/.env.example` (copiado para `.env`) | PostgreSQL `postgres` / `postgres_lab_admin`; Nexus e Bitbucket `admin` / `admin123` |
| backstage | `backstage/secrets/postgres-secrets.yaml` | PostgreSQL `backstage` / `hunter2` |
| gitops-lab | gerada pelo Argo CD | `bash scripts/02-instalar-argocd.sh` mostra a senha do `admin` |

O que depende de conta externa continua em branco ou como exemplo, porque não há valor de lab que funcione: o token e o OAuth App do GitHub no Backstage, o relay SMTP (Brevo/SES) do mailserver e o token do túnel Cloudflare.

## Onde alterar os dados (`# ⚠️ ALTERE AQUI`)

Os manifestos marcam com `# ⚠️ ALTERE AQUI:` o que muda de um ambiente para outro:

1. **`docker-mailserver/`**: `configmap.yaml` (`OVERRIDE_HOSTNAME`, `DOMAINNAME`), `secret.yaml` (`RELAY_USER`, `RELAY_PASS`) e `deployment.yaml` (certificados, se usar TLS manual).
2. **`backstage/secrets/`**: `backstage-secrets.yaml` (token e OAuth App do GitHub, em Base64; copie para `backstage-secrets.local.yaml`, que o Git ignora).
3. **`gitops-lab/argocd/`** e **`gitops-lab/ci-azure/`**: o `repoURL`, se você fizer fork.
4. **`kustomize-env-demo/cloudflare/`**: a Secret `cloudflared-token` do túnel.

## Segurança do repositório

- O workflow **gitleaks** e o hook do `.pre-commit-config.yaml` barram commits com segredos reais (`pre-commit install` ativa o hook local).
- Placeholders e senhas de lab já documentadas estão na allowlist do `.gitleaks.toml`.

## Requisitos gerais

- Docker Engine 24+ com Compose v2 (no Windows, dentro do WSL2).
- `k3d`, `kind`, `kubectl`, `helm`, `jq` e `yq` (o `gitops-lab/scripts/00-instalar-ferramentas.sh` instala).
- Atrás de proxy corporativo: exporte `HTTPS_PROXY` antes dos scripts do gitops-lab; eles repassam o proxy e a CA da empresa para o cluster.

## Validação (01/12/2026)

- Todos os overlays do Kustomize e charts Helm renderizam e passam no `kubeconform`; `helm lint` sem erros.
- `cicd-lab/app`: 7 testes `pytest` passando; imagem sobe e responde em `/`, `/healthz` e `/docs`.
- Imagens de `gitops-lab/app-site`, `kustomize-env-demo/app` e `sre-portfolio` constroem e respondem HTTP 200.
- `shellcheck` sem erros nos 32 scripts.

## Licença

Distribuído sob a [Licença MIT](LICENSE).
