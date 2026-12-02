# Módulo 14 — A esteira na prática: Maven, Node, Nexus e SonarQube

**Objetivo:** fazer, no notebook, o caminho que o código percorre na empresa: **build** (Maven/Node) → **testes** → **análise de qualidade** (SonarQube, Quality Gate) → **artefato publicado** no repositório (Nexus). E entender como Jira, Bitbucket e Bamboo entram nessa história e como instalá-los localmente.

## Quem faz o quê

| Ferramenta | Papel na esteira | Arquivo que manda | Analogia |
|---|---|---|---|
| **Maven** | Build de Java: baixa dependências, compila, testa, empacota `.jar` | `pom.xml` | O "instalador + compilador" do Java |
| **Node.js / npm** | Roda JavaScript; o `npm` baixa dependências, testa e publica pacotes | `package.json` | O mesmo papel do Maven, para JS |
| **Sonatype Nexus Repository** | Guarda os artefatos da empresa (`.jar`, pacotes npm, imagens Docker) e faz cache da internet | repositórios *hosted*, *proxy* e *group* | Um WSUS para pacotes |
| **SonarQube** | Analisa o código: bugs, vulnerabilidades, *code smells*, duplicação e **cobertura de testes**; o **Quality Gate** aprova ou barra | `sonar-project.properties` ou `-Dsonar.*` | Um scanner de vulnerabilidade do código |
| **Bamboo / Jenkins / Azure Pipelines** | Executa as etapas acima a cada commit | `bamboo-specs`, `Jenkinsfile`, `azure-pipelines.yml` | O agendador que roda tudo |

```mermaid
flowchart LR
    G[git push] --> B[Build + testes<br/>mvn verify / npm test]
    B --> S{SonarQube<br/>Quality Gate}
    S -->|Passed| N[Publica o artefato<br/>mvn deploy / npm publish → Nexus]
    S -->|Failed| X[Volta para o dev]
    N --> D[Deploy<br/>Argo CD / Bamboo Deploy]
```

## Subir Nexus e SonarQube

Os dois juntos usam cerca de 3 GB. Num notebook de 8 GB, pare o cluster antes: `k3d cluster stop gitops-lab`.

```bash
cd gitops-lab/labs/esteira-local
bash scripts/01-subir.sh        # docker compose up + espera ficarem saudáveis (~3-5 min)
bash scripts/02-configurar.sh   # senhas de lab, repositório npm-hosted, token do SonarQube (tudo via API REST)
bash scripts/03-pipeline.sh     # a esteira: Java e Node
```

| Ferramenta | Endereço | Login de LAB |
|---|---|---|
| Nexus | http://localhost:8081 | `admin` / `Lab-Nexus-123` |
| SonarQube | http://localhost:9000 | `admin` / `Lab-Sonar-123!` |

O `02-configurar.sh` mostra como automatizar ferramenta pela **API** (módulo F8): é assim que se configura Nexus e SonarQube em escala, sem clicar.

## O que o 03-pipeline.sh faz

**Java (`app-java/`):**

1. `mvn versions:set` → versão nova a cada execução (o `maven-releases` não aceita sobrescrever uma versão já publicada, igual em produção).
2. `mvn deploy` → compila, roda os 3 testes JUnit, gera a cobertura (JaCoCo) e publica o `.jar` no **maven-releases** do Nexus. O destino está no `distributionManagement` do `pom.xml`; a senha fica no `settings.xml` (id `nexus`), **nunca no pom**.
3. `sonar-scanner` → envia código, testes e cobertura ao SonarQube e espera o **Quality Gate** (`sonar.qualitygate.wait=true`): se reprovar, a esteira para.

**Node (`app-node/`):**

1. `npm run test:cov` → testes com o runner nativo do Node e cobertura no formato `lcov`.
2. `npm publish` → publica `@lab/status-api` no **npm-hosted** do Nexus (destino em `publishConfig`, autenticação num `.npmrc` temporário).
3. `sonar-scanner` com `sonar.javascript.lcov.reportPaths`.

No fim, o script lista os artefatos no Nexus e o status do Quality Gate de cada projeto.

## Exercícios

1. **Quebre o Quality Gate:** em `app-node/status.js`, adicione uma função grande sem teste. Rode `bash scripts/03-pipeline.sh node` e veja a cobertura cair. Em **Quality Gates** no SonarQube, crie um gate com "Coverage on New Code < 80% = falha" e associe ao projeto.
2. **Nexus como proxy (o padrão de bancos, sem internet nos servidores):** crie um repositório *maven2 (proxy)* apontando para `https://repo1.maven.org/maven2/` e um *npm (proxy)* para `https://registry.npmjs.org`. Configure o Maven com um `<mirror>` e o npm com `registry=` apontando para o Nexus, e veja os pacotes aparecerem no cache. Atrás de proxy corporativo, o Nexus precisa do proxy em **Settings → System → HTTP**.
3. **Imagem Docker no Nexus:** crie um repositório *docker (hosted)* com porta HTTP 5000 (mapeie no `compose.yaml`) e faça `docker login`, `docker tag` e `docker push` (seção 4 do plano de estudos).
4. Publique de novo com a mesma versão (`VERSAO=1.0.1 bash scripts/03-pipeline.sh java`, duas vezes). Leia o erro `400`: *write policy* `ALLOW_ONCE`.

## Jira, Bitbucket e Bamboo locais (instância própria)

Dá para instalar os três em instância própria (versão **Data Center**), com imagens oficiais da Atlassian. A esteira completa com Bitbucket + Bamboo + SonarQube + Nexus + k3d está no **[cicd-lab](../../cicd-lab/README.md)** deste repositório (pede 10-12 GB de RAM). Para o Jira, um comando basta:

```bash
docker run -d --name jira -p 8082:8080 -v jira-data:/var/atlassian/application-data/jira atlassian/jira-software:latest
# http://localhost:8082 → wizard → banco embutido (só lab) → licença de avaliação
```

Atenção ao licenciamento: a Atlassian encerrou a venda de licenças Data Center para novos clientes em 30/03/2026 e o Jira e o Bamboo Data Center ficam somente leitura em 28/03/2029; o Bitbucket Data Center continua. A licença de avaliação pode não estar mais disponível para a sua conta: use uma licença de desenvolvedor da empresa ou o Bamboo simulado (módulo 9) e o Azure DevOps (módulo 10).

## Limpar

```bash
bash scripts/04-destruir.sh             # para os containers, mantém os dados
bash scripts/04-destruir.sh --volumes   # apaga tudo
```
