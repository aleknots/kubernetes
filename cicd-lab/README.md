# cicd-lab — Esteira CI/CD Completa no WSL2

![WSL2](https://img.shields.io/badge/WSL2-Ubuntu-E95420?logo=ubuntu&logoColor=white)
![Bitbucket](https://img.shields.io/badge/Bitbucket-Git-0052CC?logo=bitbucket&logoColor=white)
![Bamboo](https://img.shields.io/badge/Bamboo-CI%2FCD-0052CC?logo=bamboo&logoColor=white)
![SonarQube](https://img.shields.io/badge/SonarQube-Quality-4E9BCD?logo=sonarqube&logoColor=white)
![Sonatype Nexus](https://img.shields.io/badge/Sonatype%20Nexus-Registry-1B1F23)
![Argo CD](https://img.shields.io/badge/Argo%20CD-GitOps-EF6C00?logo=argo&logoColor=white)

Laboratório local no **WSL2** para simular uma esteira corporativa completa de entrega de aplicação: **Bitbucket → Bamboo → SonarQube → Sonatype Nexus → Argo CD (k3d)**.

## Arquitetura

Os 4 serviços de engenharia (Bitbucket, Bamboo, SonarQube e Sonatype Nexus) + um **PostgreSQL 16 compartilhado** rodam via **Docker Compose** na rede `cicd-net`. O cluster **k3d** (`cicd-lab`) entra na **mesma rede `cicd-net`**, permitindo que:
- o **Argo CD** clone diretamente de `http://bitbucket:7990`;
- o **k3d / containerd** baixe imagens Docker direto do **Sonatype Nexus** (`http://nexus:5000`);
- o **Bamboo Remote Agent** execute `pytest`, envie cobertura para `http://sonarqube:9000`, publique a imagem no Nexus (`localhost:5000`) e faça commit da nova tag GitOps no Bitbucket.

```mermaid
flowchart LR
    DEV[Dev / Push] -->|git push| BB[(Bitbucket<br/>:7990)]
    BB -->|dispara build| BAM[Bamboo Server + Agent<br/>:8085]
    BAM -->|pytest + coverage.xml| SQ[SonarQube<br/>:9000]
    BAM -->|docker push<br/>localhost:5000/demo-app| NX[(Sonatype Nexus 3<br/>UI :8081 / Reg :5000)]
    BAM -->|atualiza newTag<br/>gitops/.../dev| BB
    BB -->|reconcilia a cada 30s| ARGO[Argo CD<br/>k3d cicd-lab :8090]
    NX -.->|docker pull<br/>via cicd-net| K8S[Pods demo-app<br/>DEV auto / PRD manual]
    ARGO --> K8S
```

## Requisitos e Memória no WSL2

As ferramentas JVM da stack (Bitbucket, Bamboo, SonarQube e Nexus) + cluster k3d/Argo CD consomem juntas cerca de **7 a 10 GB de RAM** mesmo otimizadas.

### Ajuste recomendado do `.wslconfig` (Windows)

Se o seu WSL2 tiver menos de 10 GB alocados (verifique com `free -h`), crie ou edite `C:\Users\<seu-usuario>\.wslconfig` no Windows:

```ini
[wsl2]
memory=10GB
swap=4GB
processors=4
```

Depois reinicie o WSL no PowerShell do Windows:

```powershell
wsl --shutdown
```

> **Pouca RAM disponível no notebook?** Você não precisa subir os 5 serviços ao mesmo tempo. O script `scripts/01-subir-stack.sh` aceita nomes individuais de serviços (ex.: `bash scripts/01-subir-stack.sh bitbucket nexus`), subindo automaticamente o `postgres` quando necessário.

### Pré-requisitos no WSL2

- `docker` + `docker compose`
- `k3d`, `kubectl`, `helm`
- `curl`, `git`

> **Dica de performance no WSL2**: o projeto fica versionado em `C:\Users\<voce>\GitHub\kubernetes\cicd-lab` (acessível no WSL2 em `/mnt/c/Users/.../kubernetes/cicd-lab`). Os bancos de dados e dados pesados ficam em **volumes Docker nativos do Linux** (não no `/mnt/c`), garantindo boa performance mesmo executando os scripts a partir dessa pasta.

## Endereços Locais

| Serviço | URL no Navegador | Porta Interna (`cicd-net`) | Observações |
|---|---|---|---|
| **Bitbucket** | http://localhost:7990 | `bitbucket:7990` (SSH `7999`) | Exige chave trial gratuita Atlassian na 1ª tela |
| **Bamboo** | http://localhost:8085 | `bamboo:8085` (JMS `54663`) | Exige chave trial gratuita Atlassian na 1ª tela |
| **SonarQube** | http://localhost:9000 | `sonarqube:9000` | Login inicial: `admin` / `admin` |
| **Sonatype Nexus** | http://localhost:8081 | `nexus:8081` | Docker Registry em `localhost:5000` (`nexus:5000`) |
| **Argo CD** | http://argocd.localhost:8090 | Traefik k3d | Usuário `admin` (senha exibida no script 03) |
| **Demo App (DEV)** | http://demo-app-dev.localhost:8090 | `demo-app-dev` | Auto-sync + selfHeal via Argo CD |
| **Demo App (PRD)** | http://demo-app-prd.localhost:8090 | `demo-app-prd` | 2 réplicas, sync **manual** (aprovação) |

> As portas `8090`, `8444` e `6551` foram escolhidas para **não conflitar** com o `gitops-lab` (`8080`, `8443`, `6550`).

## Passo a Passo (Início Rápido)

> **Quer aprender fazendo à mão?** O [passo a passo manual](PASSO-A-PASSO-MANUAL.md) sobe o mesmo lab sem os scripts: cada comando do Docker Compose, k3d, Helm e Git, e as telas do Nexus, Bitbucket e Argo CD, com a esteira rodada etapa por etapa.

Entre na pasta do projeto no WSL2:

```bash
cd "/mnt/c/Users/<voce>/GitHub/kubernetes/cicd-lab"
```

### 1. Subir os containers da esteira (Compose)

```bash
bash scripts/01-subir-stack.sh
# ou via Makefile: make up
```

O script cria o `.env` a partir de `.env.example`, valida memória e `vm.max_map_count`, e sobe `postgres`, `bitbucket`, `bamboo`, `sonarqube` e `nexus`.

### 2. Criar o cluster k3d e instalar o Argo CD

```bash
bash scripts/02-criar-cluster.sh
bash scripts/03-instalar-argocd.sh
```

Anote a senha inicial do `admin` do Argo CD exibida ao final do script 03 e acesse http://argocd.localhost:8090.

### 3. Configurar o Docker Registry no Sonatype Nexus

```bash
bash scripts/04-configurar-nexus.sh
```

Este script configura automaticamente via API REST do Nexus:
- altera a senha inicial para `NEXUS_ADMIN_PASSWORD` do `.env` (padrão `admin123`);
- ativa o **Docker Bearer Token Realm**;
- habilita leitura anônima para o k3d puxar imagens sem precisar de `imagePullSecret`;
- cria o repositório Docker Hosted `docker-local` na porta `5000`.

### 4. Finalizar os wizards iniciais (1ª execução)

Como **Bitbucket** e **Bamboo** usam imagens oficiais da Atlassian, na primeira execução é necessário completar o assistente web (os dados ficam salvos nos volumes Docker):

> **Licença de avaliação:** a Atlassian parou de vender licenças Data Center para novos clientes em 30/03/2026. Se o my.atlassian.com não oferecer mais a *Evaluation License* de Bitbucket ou Bamboo Data Center para a sua conta, use uma licença de desenvolvedor da sua empresa, ou siga o mesmo roteiro com o Bamboo simulado do `gitops-lab` (módulo 9) e o Azure DevOps (módulo 10).

1. **Bitbucket** (`http://localhost:7990`):
   - O banco PostgreSQL (`postgres:5432/bitbucket`) já vai pré-configurado via variáveis de ambiente.
   - Gere uma **Evaluation License** gratuita (30 dias) em [my.atlassian.com](https://my.atlassian.com/) (link direto no próprio wizard).
   - Crie o usuário administrador `admin` com a mesma senha definida em `BITBUCKET_PASSWORD` no `.env` (padrão `admin123`).

2. **Bamboo** (`http://localhost:8085`):
   - Cole sua **Evaluation License** gratuita do Bamboo.
   - Escolha **Custom Installation** → **External database: PostgreSQL**:
     - Host: `postgres` | Port: `5432` | Database: `bamboo`
     - User: `bamboo` | Password: `bamboo_lab_pass` (ou conforme `.env`).
   - Crie o usuário administrador.
   - Depois de finalizar o wizard, suba o agente remoto com Docker/Python/SonarScanner:
     ```bash
     bash scripts/01-subir-stack.sh --with-agent bamboo-agent
     ```
   - No Bamboo, vá em **Administration → Agents** e aprove/habilite o agente `bamboo-agent` (se a aprovação manual estiver ligada).

3. **SonarQube** (`http://localhost:9000`):
   - Entre com `admin` / `admin` e troque a senha.
   - Vá em **My Account → Security → Generate Tokens**, gere um **Global Analysis Token** (ou User Token) e cole em `SONAR_TOKEN=` no arquivo `.env`.

### 5. Publicar o repositório no Bitbucket e ligar o Argo CD

```bash
bash scripts/05-bootstrap-gitops.sh --init-repo
```

Isso cria o projeto `DEMO` e o repositório `demo-app` no Bitbucket, envia `app/`, `gitops/` e `bamboo-specs/` para a branch `main`, registra a credencial do Bitbucket no Argo CD e aplica as Applications `demo-app-dev` e `demo-app-prd`.

## Executando a Esteira Ponta a Ponta

Você pode rodar a esteira de duas formas:

### Forma A — Direto pelo Bamboo (esteira real)

1. No Bamboo, conecte o repositório `http://bitbucket:7990/scm/demo/demo-app.git` em **Linked Repositories** e habilite **Bamboo Specs** (ou importe `bamboo-specs/bamboo.yaml`).
2. Configure as **Plan Variables** no plano `DEMO-APP`:
   - `SONAR_TOKEN`: token gerado no SonarQube
   - `NEXUS_USER`: `admin`
   - `NEXUS_PASSWORD`: `admin123` (ou senha do `.env`)
   - `BITBUCKET_USER`: `admin`
   - `BITBUCKET_PASS`: `admin123` (ou senha do `.env`)
3. Faça um push em `app/` no Bitbucket (ou clique em **Run Plan**):
   - **Stage 1**: `pytest` com cobertura XML + `sonar-scanner` enviando métricas ao SonarQube;
   - **Stage 2**: `docker build` + `docker push localhost:5000/demo-app:v1.0.<build>`;
   - **Stage 3**: `yq` atualiza `gitops/demo-app/overlays/dev/kustomization.yaml` e faz push no Bitbucket;
   - **Argo CD**: detecta o commit em até 30s e atualiza http://demo-app-dev.localhost:8090 automaticamente!

### Forma B — Simulação imediata pelo script CLI (útil para testar antes/sem o Bamboo)

```bash
# 1. Roda pytest -> SonarQube -> Docker build/push no Nexus -> commit GitOps DEV no Bitbucket
bash scripts/06-simular-esteira.sh v1.0.1

# 2. Valide DEV no navegador: http://demo-app-dev.localhost:8090
# 3. Promova a mesma imagem validada para PRD:
bash scripts/06-simular-esteira.sh v1.0.1 --env prd
```

Em PRD, o Argo CD marcará `demo-app-prd` como **OutOfSync** (sem aplicar sozinho), simulando a aprovação manual antes de subir em http://demo-app-prd.localhost:8090.

## Comandos Úteis

```bash
bash scripts/status.sh               # painel de containers, RAM, k3d e Argo CD
bash scripts/destruir-lab.sh         # para tudo mantendo volumes de dados
bash scripts/destruir-lab.sh --volumes  # remove tudo inclusive dados/licenças
```

Ou usando `make`:

```bash
make help
make status
make simulate TAG=v1.0.2
make promote TAG=v1.0.2
```

## Estrutura do Projeto

```text
cicd-lab/
├── docker-compose.yml              # Postgres 16, Bitbucket, Bamboo, Bamboo Agent, SonarQube, Nexus 3
├── PASSO-A-PASSO-MANUAL.md         # O mesmo lab sem scripts, comando por comando
├── .env.example                    # Portas, senhas e tuning JVM
├── Makefile                        # Atalhos de operação
├── postgres/init-dbs.sql           # Cria bancos bitbucket, bamboo e sonarqube
├── bamboo-agent/Dockerfile         # Agente Bamboo com Docker CLI, Python, SonarScanner e yq
├── bamboo-specs/bamboo.yaml        # Pipeline Bamboo Specs (Test+Sonar -> Build+Nexus -> GitOps)
├── cluster/k3d-cicd-lab.yaml       # Cluster k3d na rede cicd-net com mirror para nexus:5000
├── argocd/                         # Helm values, AppProject e Applications DEV/PRD
├── app/                            # Aplicação FastAPI + pytest + Dockerfile + sonar-project.properties
├── gitops/demo-app/                # Manifestos Kustomize (base + overlays dev e prd)
└── scripts/                        # Automação ponta a ponta (01 a 06, status e destruir)
```

## Troubleshooting

- **Container reiniciando com Exit Code 137 (OOMKilled)**: aumente `memory` no `.wslconfig` ou reduza `*_JVM_MAX` no `.env` e suba apenas os serviços necessários no momento.
- **SonarQube falha no boot com erro de Elasticsearch `max virtual memory areas`**: confira `sysctl vm.max_map_count`; se for menor que `262144`, rode `sudo sysctl -w vm.max_map_count=262144` no WSL2 (para fixar, use um arquivo em `/etc/sysctl.d/`).
- **`ImagePullBackOff` no k3d ao baixar `localhost:5000/demo-app`**: confirme que `bash scripts/04-configurar-nexus.sh` foi executado (leitura anônima ativa e repo `docker-local` na porta `5000`) e que `cicd-nexus` está na rede `cicd-net`.
- **Argo CD mostra erro ao clonar Bitbucket**: verifique se o container `cicd-bitbucket` está `healthy`, se a URL interna é `http://bitbucket:7990/scm/demo/demo-app.git` e rode novamente `bash scripts/05-bootstrap-gitops.sh`.
- **Erro de DNS (`Temporary failure in name resolution`) dentro de containers Docker no WSL2**: quando o WSL2 usa DNS tunneling (`nameserver 10.255.255.254`), containers podem falhar ao resolver `pypi.org` ou `apt`. Configure `"dns": ["1.1.1.1", "8.8.8.8"]` (ou o DNS corporativo) em `/etc/docker/daemon.json` no WSL2 e reinicie o serviço Docker (`sudo service docker restart`).
