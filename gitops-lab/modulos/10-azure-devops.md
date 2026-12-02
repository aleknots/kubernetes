# Módulo 10 — Azure DevOps

**Objetivo:** entender o Azure DevOps, compará-lo com o que você já viu (Bamboo, Jira, Bitbucket, Nexus) e trocar o "Bamboo simulado" do módulo 9 por um pipeline de verdade no Azure DevOps, com aprovação antes de produção.

## O que é

Azure DevOps é a plataforma de DevOps da Microsoft. Faz em um só produto o que a Atlassian divide em vários:

| Serviço do Azure DevOps | Para quê | Equivalente Atlassian / outros |
|---|---|---|
| **Boards** | Backlog, histórias, sprints, bugs | Jira |
| **Repos** | Repositórios Git | Bitbucket, GitHub |
| **Pipelines** | CI/CD em YAML | Bamboo, Jenkins, GitHub Actions |
| **Artifacts** | Repositório de pacotes (Maven, npm, NuGet, Python) | Nexus, Artifactory |
| **Test Plans** | Gestão de testes manuais | Zephyr, Xray (plugins do Jira) |

Existem duas versões:

- **Azure DevOps Services** (nuvem, `dev.azure.com`). O plano gratuito inclui 5 usuários, 1 job paralelo na infraestrutura da Microsoft com 1.800 minutos por mês e **1 job paralelo em agente próprio com minutos ilimitados** ([preços](https://azure.microsoft.com/en-us/pricing/details/devops/azure-devops-services/)). Em organizações novas, o uso dos agentes da Microsoft pode exigir um pedido de liberação; o agente próprio não.
- **Azure DevOps Server** (on-premises): a nova versão, sem ano no nome, segue a política de ciclo de vida moderna ([fonte](https://visualstudiomagazine.com/Articles/2025/12/09/On-Premises-Azure-DevOps-Server-Reaches-GA.aspx)). Relevante para clientes que precisam sair do Jira e do Bamboo **Data Center**, cujo fim de vida é em março de 2029, e que não podem ir para a nuvem.

## Bamboo x Azure Pipelines x GitHub Actions

| Conceito | Bamboo | Azure Pipelines | GitHub Actions |
|---|---|---|---|
| Definição | Plano (interface ou Bamboo Specs) | `azure-pipelines.yml` | `.github/workflows/*.yml` |
| Etapas | Stages → Jobs → Tasks | `stages` → `jobs` → `steps` | `jobs` → `steps` |
| Máquina que executa | Agente remoto | Agente (Microsoft ou próprio) | Runner (GitHub ou próprio) |
| Número do build | `${bamboo.buildNumber}` | `$(Build.BuildId)` | `${{ github.run_number }}` |
| Segredos | Variáveis com senha | Variáveis secretas / Library / Key Vault | Secrets |
| Deploy com aprovação | Deployment project + aprovações | `deployment` job + **Environment** com aprovação | Environments com revisores |

## Como ele se encaixa no lab

O arquivo [`ci-azure/azure-pipelines.yml`](../ci-azure/azure-pipelines.yml) faz o mesmo que o Bamboo simulado, em três estágios:

```mermaid
flowchart LR
    PUSH[Push na main<br/>app-site/ ou chart] --> V[Validar<br/>yamllint + helm lint]
    V --> B[Build_Preview<br/>docker build/push<br/>commit da tag em preview]
    B --> AP{Aprovação<br/>Environment<br/>recall-web-prod}
    AP -->|aprovado| P[Promover_Prod<br/>mesma tag na main]
    B -.-> ARGO1[Argo CD: recall-web-preview<br/>OutOfSync → SYNC manual]
    P -.-> ARGO2[Argo CD: recall-web-prod<br/>OutOfSync → SYNC manual]
```

Ele roda num **agente próprio no seu Ubuntu**. Assim é grátis e consegue enviar imagens para o registry do k3d (`localhost:5001`), que só existe no seu notebook. O pipeline reaproveita o `scripts/bamboo-simulado.sh`, mudando o nome do CI e usando o número do build do Azure. Os commits passam a aparecer no Argo CD como *Updated by Azure Pipelines deployment: preview-1042*.

## Montando (uma vez)

**1. Crie a organização e o projeto**
1. Acesse https://dev.azure.com com uma conta Microsoft pessoal e crie uma organização.
2. Crie um projeto `gitops-lab` (privado).

**2. Instale o agente no seu Ubuntu**
1. No Azure DevOps: *Organization settings → Agent pools → Default → New agent → Linux*. A tela mostra o link de download e os comandos.
2. Crie um **Personal Access Token** (ícone do usuário → *Personal access tokens*) com escopo *Agent Pools (Read & manage)*.
3. No Ubuntu, na pasta onde extraiu o agente:
   ```bash
   ./config.sh --url https://dev.azure.com/<sua-organizacao> --auth pat --token <PAT> --pool Default --agent notebook-ubuntu
   sudo ./svc.sh install "$USER" && sudo ./svc.sh start
   ```
4. O agente usa as ferramentas do seu Ubuntu: `docker`, `helm`, `yq`, `yamllint` (o `00-instalar-ferramentas.sh` já instala). Seu usuário precisa estar no grupo `docker`.
5. Em *Agent pools → Default → Agents*, o `notebook-ubuntu` deve aparecer **Online**.

**3. Crie o token do GitHub para o pipeline escrever no repositório**

No GitHub: *Settings → Developer settings → Fine-grained tokens*, acesso só ao repositório `kubernetes`, permissão *Contents: Read and write*. É o equivalente à conta de serviço que o Bamboo do cliente usa para fazer commit.

**4. Crie o pipeline**
1. *Pipelines → New pipeline → GitHub* → autorize → escolha `aleknots/kubernetes`.
2. *Existing Azure Pipelines YAML file* → `/gitops-lab/ci-azure/azure-pipelines.yml`.
3. Antes de rodar: *Variables → New variable* → nome `GITHUB_TOKEN`, valor = o token do passo 3, marque **Keep this value secret**.
4. *Save* (ainda não rode).

**5. Configure a aprovação de produção (antes da primeira execução)**

*Pipelines → Environments → New environment* → nome `recall-web-prod`, recurso *None* → *Create*. Depois, no ambiente: ⋮ → *Approvals and checks* → *Approvals* → adicione você como aprovador.

Faça isso **antes** de rodar: se o ambiente não existir, o Azure DevOps cria sozinho na primeira execução, sem aprovação, e a promoção para prod passa direto.

## Exercícios

**1. Primeira execução.** Com o cluster ligado, clique em *Run pipeline*. Acompanhe os estágios. Quando parar em *Promover_Prod*, **não aprove ainda**.

**2. Deploy em preview.** No Argo CD, `recall-web-preview` está OutOfSync com o commit *Updated by Azure Pipelines deployment: preview-<BuildId>*. Faça DIFF e SYNC. A página http://recall-preview.localhost:8080 mostra a versão nova.

**3. Aprovação.** Volte ao Azure DevOps, revise e **aprove**. O estágio *Promover_Prod* atualiza a main. Sincronize `recall-web-prod` no Argo CD.

**4. CI de verdade disparado por código.** Mude a `MENSAGEM` padrão em `gitops-lab/app-site/Dockerfile`, faça commit e push na main. O pipeline dispara sozinho (veja o `trigger:` com `paths:`). Mude só um README: não dispara.

**5. Quebre o build.** Coloque um erro de indentação em `charts/recall-web/values-preview.yaml` e faça push. O estágio *Validar* fica vermelho e nada chega ao Git de deploy nem ao cluster: o CI protegeu o CD.

**6. Segredo de verdade.** Abra o log do passo *Build, push e commit da tag*: o token aparece como `***`. Agora abra o YAML e repare no `env: GITHUB_TOKEN: $(GITHUB_TOKEN)`. Variáveis secretas só chegam ao script se forem mapeadas explicitamente.

**7. API do Azure DevOps** (liga com o módulo F8). Crie um PAT com escopo *Build (Read)* e liste os últimos builds:

```bash
ORG=<sua-organizacao>; PAT=<token>
curl -s -u ":$PAT" "https://dev.azure.com/$ORG/gitops-lab/_apis/build/builds?\$top=5&api-version=7.1" \
  | jq -r '.value[] | "\(.buildNumber)  \(.status)  \(.result)"'
```

A autenticação é Basic, com usuário vazio e o PAT como senha.

## Para fixar

- Azure DevOps = Jira + Bitbucket + Bamboo + Nexus num só produto da Microsoft.
- Pipeline em YAML no Git: `stages` → `jobs` → `steps`, com `$(Build.BuildId)` como número do build.
- Aprovação de produção = `deployment` job + **Environment** com *Approvals*.
- No GitOps, o CI (Azure Pipelines ou Bamboo) **não** faz `kubectl apply`: ele atualiza o Git, e o Argo CD faz o deploy.
