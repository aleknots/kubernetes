# gitops-lab — Laboratório GitOps no seu notebook

![k3d](https://img.shields.io/badge/k3d-v5.9-0075A8)
![Argo CD](https://img.shields.io/badge/Argo%20CD-v3.5-EF6C00?logo=argo&logoColor=white)
![Helm](https://img.shields.io/badge/Helm-chart%20próprio-0F1689?logo=helm&logoColor=white)
![Kustomize](https://img.shields.io/badge/Kustomize-overlays-326CE5)
![KEDA](https://img.shields.io/badge/KEDA-2.21-1f4e8c)

Um laboratório para **aprender fazendo**: Kubernetes, GitOps, Argo CD, Helm, Kustomize, App of Apps, ApplicationSet, KEDA, códigos HTTP, CORS e CSP, e depois bancos de dados, Secrets e TLS, Keycloak, a esteira com Nexus e SonarQube, Rancher e AWS, e uma app de teste própria que mostra "Parabéns" ou uma tela de erro genérica.

Feito para **Ubuntu com 8 GB de RAM**: o laboratório base usa cerca de 3 GB; os módulos 11 a 15 e o 17 sobem coisas extras que você liga e desliga quando precisar.

## Como funciona

```mermaid
flowchart LR
    VC[Você edita um YAML] -->|git push| GH[(GitHub<br/>aleknots/kubernetes)]
    GH -->|Argo CD lê a cada 60s| ARGO[Argo CD<br/>no cluster k3d]
    ARGO --> ROOT[gitops-lab-root<br/>App of Apps]
    ROOT --> KEDA[keda<br/>chart de terceiros]
    ROOT --> HD[web-helm-dev]
    ROOT --> HP[web-helm-prd]
    ROOT --> AS[ApplicationSet<br/>web-kustomize]
    AS --> KD[web-kustomize-dev]
    AS --> KP[web-kustomize-prd]
    ROOT --> KDEMO[keda-demo]
    ROOT --> PLAT[Vault + CSI Driver<br/>cofre de segredos]
    ROOT --> RP[recall-web-preview<br/>branch preview, sync manual]
    ROOT --> RPROD[recall-web-prod<br/>branch main, sync manual]
```

Você nunca roda `kubectl apply` nas aplicações. Você muda o **Git**; o Argo CD percebe a diferença e deixa o cluster igual ao Git. Se alguém mudar algo direto no cluster, o Argo CD desfaz.

## Início rápido

No Ubuntu, clone o repositório e entre na pasta:

```bash
git clone https://github.com/aleknots/kubernetes.git
cd kubernetes/gitops-lab

bash scripts/00-instalar-ferramentas.sh --freelens   # docker, kubectl, helm, k3d, argocd, pwsh, yq, freelens
# se o script avisar do grupo docker: faça logout/login (ou: newgrp docker)

bash scripts/01-criar-cluster.sh     # ~1 min
bash scripts/02-instalar-argocd.sh   # ~3 min, mostra a senha do admin
bash scripts/03-bootstrap-gitops.sh  # entrega o controle ao Git
```

> **Está na rede da empresa (proxy, inspeção TLS)?** Os scripts 01 e 02 detectam o proxy (`HTTPS_PROXY`) e a CA da empresa (`/usr/local/share/ca-certificates`) sozinhos. Se algo não baixar, veja [Rede corporativa no módulo 8](modulos/08-troubleshooting.md#rede-corporativa-proxy-dns-e-inspeção-tls).

> **Fez fork ou mudou o nome do repositório?** Troque `https://github.com/aleknots/kubernetes.git` nos arquivos marcados com `⚠️ ALTERE AQUI` (pasta `argocd/`). O Argo CD lê o repositório pela internet, então ele precisa ser **público** (ou cadastre credenciais com `argocd repo add`).

## Endereços

| URL | O que é |
|---|---|
| http://argocd.localhost:8080 | Argo CD (usuário `admin`, senha mostrada pelo script 02) |
| http://helm-dev.localhost:8080 | App via **Helm**, DEV (azul) |
| http://helm-prd.localhost:8080 | App via **Helm**, PRD (verde, 2 réplicas, cabeçalhos de segurança) |
| http://kust-dev.localhost:8080 | App via **Kustomize**, DEV (roxo) |
| http://kust-prd.localhost:8080 | App via **Kustomize**, PRD (laranja, 2 réplicas, cabeçalhos de segurança) |
| http://recall-preview.localhost:8080 | App estilo corporativo, PREVIEW (deploy manual após o "Bamboo", módulo 9) |
| http://recall-prod.localhost:8080 | App estilo corporativo, PROD (promovida a partir de preview, módulo 9) |

Endereços `*.localhost` apontam para o seu próprio notebook automaticamente; não precisa mexer no `/etc/hosts`.

## Roteiro de estudo

Siga na ordem. Cada módulo tem teoria curta, comparação com o mundo de infra (VMware, AD, datacenter) e exercícios.

### Trilha 0 — Fundamentos

A base de tudo o que vem depois. F1 a F4 não precisam do cluster; F5 a F7 usam Docker; F8 e F9 usam o cluster.

| # | Módulo | Você vai aprender |
|---|---|---|
| F1 | [YAML](modulos/fundamentos/F1-yaml.md) | Estrutura, tipos, os erros que mais quebram, `yq`, `yamllint` |
| F2 | [JSON](modulos/fundamentos/F2-json.md) | JSON x YAML, `jq`, APIs, payload, `kubectl -o json` |
| F3 | [Script Bash](modulos/fundamentos/F3-bash.md) | Anatomia de um script, variáveis, `if`, laços, código de saída, `shellcheck` |
| F4 | [Script PowerShell](modulos/fundamentos/F4-powershell.md) | Objetos no pipeline, `ConvertFrom-Json`, tradução Bash ↔ PowerShell |
| F5 | [Variáveis de ambiente](modulos/fundamentos/F5-variaveis-de-ambiente.md) | Linux, Windows, `.env`, Docker, ConfigMap e Secret |
| F6 | [Dockerfile](modulos/fundamentos/F6-dockerfile.md) | Imagem x container, multi-stage, `ARG` x `ENV`, levar a imagem ao Kubernetes |
| F7 | [O que é "build"](modulos/fundamentos/F7-build.md) | Compilar, imagem, pipeline, artefato, versão: todos os sentidos da palavra |
| F8 | [API](modulos/fundamentos/F8-api.md) | REST, métodos, Bearer token/JWT, OpenAPI; chamadas reais às APIs do Kubernetes, Argo CD e GitHub |
| F9 | [Endpoint](modulos/fundamentos/F9-endpoint.md) | Os sentidos da palavra: rota de API, `/healthz` e `/metrics`, EndpointSlice do Service, VPC Endpoint |

### Trilha 1 — Kubernetes e GitOps

| # | Módulo | Você vai aprender |
|---|---|---|
| 1 | [Primeiros passos](modulos/01-primeiros-passos.md) | Cluster, pods, namespaces, kubectl, Freelens |
| 2 | [GitOps com Argo CD](modulos/02-gitops-argocd.md) | Sync, drift, selfHeal, prune, rollback com `git revert` |
| 3 | [Helm](modulos/03-helm.md) | Chart, templates, values por ambiente, chart de terceiros |
| 4 | [Kustomize](modulos/04-kustomize.md) | Base, overlays, patches; Helm x Kustomize |
| 5 | [App of Apps x ApplicationSet](modulos/05-app-of-apps-vs-applicationset.md) | Os dois padrões, sync waves, criar ambiente novo sem escrever Application |
| 6 | [HTTP, CORS e CSP](modulos/06-http-cors-csp.md) | Códigos 2xx a 5xx na prática, payload, cabeçalhos de segurança |
| 7 | [KEDA e Karpenter](modulos/07-keda-e-karpenter.md) | Escalar por evento/horário, escalar até zero; o que o Karpenter faz na AWS |
| 8 | [Troubleshooting](modulos/08-troubleshooting.md) | Como investigar quando algo não sobe |
| 9 | [Ambiente corporativo](modulos/09-ambiente-corporativo.md) | CI "Bamboo" fazendo commit da tag, branch por ambiente, sync manual, rollback, promoção, cofre de segredos com CSI Driver e rotação |
| 10 | [Azure DevOps](modulos/10-azure-devops.md) | Boards, Repos, Pipelines e Artifacts; pipeline YAML com agente próprio e aprovação antes de produção |

### Trilha 2 — Ferramentas do dia a dia na empresa

Módulos independentes: cada um sobe o que precisa (pasta `labs/`) e explica como limpar.

| # | Módulo | Você vai aprender | Roda em | RAM extra |
|---|---|---|---|---|
| 11 | [Bancos de dados](modulos/11-bancos-de-dados.md) | PostgreSQL, MySQL e MongoDB com StatefulSet, connection string, backup e restauração | Cluster | ~1 GB |
| 12 | [Secrets e SSL/TLS](modulos/12-secrets-e-tls.md) | Opaque x base64 x criptografia, tipos de Secret, CA interna e HTTPS com cert-manager | Cluster | ~200 MB |
| 13 | [Keycloak e SSO](modulos/13-keycloak-sso.md) | Realm, client, usuários e grupos como código; tokens OIDC; ler o JWT; como Argo CD e Grafana usam | Cluster | ~700 MB |
| 14 | [Esteira: Maven, Node, Nexus e SonarQube](modulos/14-esteira-nexus-sonarqube.md) | Build, testes, cobertura, Quality Gate e publicação de `.jar` e pacote npm no Nexus; Jira/Bitbucket/Bamboo locais | Docker Compose | ~3 GB (pare o cluster) |
| 15 | [Rancher e KubeSphere](modulos/15-rancher-e-kubesphere.md) | Plataforma de gestão multi-cluster; importar o cluster do lab no Rancher | Docker + cluster | ~1,5 GB |
| 16 | [AWS: rede e segurança](modulos/16-aws-rede-e-seguranca.md) | EC2 criptografada com KMS, CloudFront + WAF, Transit Gateway, Direct Connect, SD-WAN e Bedrock, em Terraform | Conta AWS (ou só `validate`) | — |
| 17 | [App de teste: tela de sucesso e de erro](modulos/17-app-de-teste-sucesso-e-erro.md) | App própria (4 variantes por Kustomize) que mostra "Parabéns" ou uma tela de erro genérica com código de suporte; quebrar o banco, a senha e a rede e achar a causa no log; liveness x readiness | Cluster + módulo 11 | ~200 MB |

## Estrutura

```text
gitops-lab/
├── cluster/k3d-gitops-lab.yaml      # definição do cluster (1 nó, Traefik, porta 8080)
├── scripts/                         # 00 a 03 montam o lab; lib-rede.sh (proxy/CA); bamboo-simulado.sh; status.sh; destruir-lab.sh
├── argocd/
│   ├── values-argocd-8gb.yaml       # Argo CD enxuto para 8 GB
│   ├── projeto-gitops-lab.yaml      # AppProject (o que pode e o que não pode)
│   ├── root-app.yaml                # App of Apps (aplicado uma única vez)
│   └── apps/                        # cada arquivo aqui = uma Application
├── charts/web-app/                  # NOSSO Helm chart
├── charts/recall-web/               # chart no padrão corporativo: SA, sidecar, segredos do cofre (módulo 9)
├── plataforma/vault-config/         # configuração do Vault como código (políticas, roles, segredos)
├── kustomize/web-app/               # a MESMA app em Kustomize (base + overlays)
├── keda-demo/                       # worker escalado por horário (KEDA cron)
├── app-site/                        # Dockerfile multi-stage + manifesto com ConfigMap/Secret (F5, F6)
├── ci-azure/                        # pipeline do Azure DevOps (módulo 10)
├── exemplos/                        # YAML/JSON de estudo e scripts gêmeos Bash + PowerShell (F1-F4)
├── labs/                            # trilha 2: bancos/, secrets-tls/, keycloak/, esteira-local/, aws/, app-status/
└── modulos/                         # roteiro de estudo (fundamentos/ = trilha 0)
```

## Dia a dia com 8 GB de RAM

```bash
k3d cluster stop gitops-lab    # terminou de estudar: libera ~3 GB, nada é perdido
k3d cluster start gitops-lab   # voltou: tudo sobe como estava
bash scripts/status.sh         # visão rápida de apps, pods e memória
bash scripts/destruir-lab.sh   # apaga tudo; os scripts 01-03 recriam igualzinho a partir do Git
```

## Versões usadas

| Componente | Versão |
|---|---|
| k3d / k3s | v5.9.0 / v1.35.9+k3s1 (Traefik 3) |
| Argo CD (chart `argo/argo-cd`) | v3.5.6 (chart 10.11.6) |
| KEDA (chart `kedacore/keda`) | 2.21.0 |
| Vault (chart `hashicorp/vault`) | 2.0.4 (chart 0.34.1), modo dev |
| Secrets Store CSI Driver | 1.6.1 |
| App de exemplo | [podinfo](https://github.com/stefanprodan/podinfo) 6.17.0 |

A cada push, o workflow [`gitops-lab-validate.yml`](../.github/workflows/gitops-lab-validate.yml) roda `helm lint`, renderiza Helm e Kustomize e valida tudo contra os schemas do Kubernetes.

## Validação da trilha 2 (02/12/2026)

Rodado no mesmo WSL2 de 6 GB, atrás de proxy corporativo:

| Módulo | Resultado |
|---|---|
| F9 | `/healthz`, `/readyz`, `/api/info` e `/metrics` respondem; o EndpointSlice esvazia com 0 réplicas (HTTP 503) e o selfHeal do Argo CD restaura |
| 11 | PostgreSQL 17, MySQL 8.4 e MongoDB 8.0 prontos; `pg_dump` + restauração, `mysqldump` e `mongodump` funcionam; dados continuam após apagar o pod |
| 12 | Os 4 tipos de Secret aplicados e decodificados; cert-manager v1.21.3 emite a CA e o certificado; `curl --cacert` dá 200 e sem a CA é recusado; o Secret apagado é recriado |
| 13 | Keycloak 26.8 sobe com o realm importado; tokens por client credentials e password; JWT com `groups: ["sre"]`; `userinfo` valida o token |
| 14 | Nexus 3.99 e SonarQube 26.11 configurados pela API; Maven (3 testes) e Node (100% de cobertura) passam no Quality Gate e publicam o `.jar` e o pacote npm no Nexus |
| 15 | Rancher v2.16 sobe, login pela API, importação aplicada e agente conectado; na rede corporativa o cluster não chegou a *Active* (detalhes no módulo) |
| 16 | As 3 pastas de Terraform passam em `terraform init -backend=false` e `terraform validate` (provider AWS 6.x) |
| 17 | Imagem `app-status:1.0` (230 MB) construída atrás do proxy; as 4 variantes respondem 200 com "Parabéns"; banco parado, senha errada, NetworkPolicy e DNS errado dão 503 com tela genérica (sem nome de banco, host, usuário ou pod) e o detalhe no log pelo código de suporte; readiness em `/readyz` reproduz o 503 cru do Traefik; encerramento limpo no SIGTERM |

O apply do módulo 16 precisa de uma conta AWS.

## Validação de ponta a ponta (01/12/2026)

Rodado do zero (scripts 01, 02 e 03) num WSL2 com 6 GB de RAM, **atrás de proxy corporativo com inspeção TLS**:

- Cluster k3d com k3s v1.35.9 pronto em cerca de 1 minuto; o proxy e a CA da empresa foram detectados sozinhos.
- Argo CD instalado; as 10 aplicações automáticas ficaram **Synced / Healthy** (as duas `recall-web` têm sync manual de propósito).
- `argocd`, `helm-dev`, `helm-prd`, `kust-dev` e `kust-prd` responderam HTTP 200 em `*.localhost:8080`.
- Memória usada pelo lab inteiro: cerca de 3 GB.

Correção feita nesta validação: o `02-instalar-argocd.sh` passava as CAs da empresa ao `yq` por variável de ambiente; com um bundle grande (`LAB_CA_CERT=/etc/ssl/certs/ca-certificates.crt`, 121 certificados) dava `Argument list too long` e o Argo CD não era instalado. Agora as CAs vão por arquivo (`load_str`).
