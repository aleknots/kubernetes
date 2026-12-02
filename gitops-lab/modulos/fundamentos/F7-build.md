# F7 — O que é "build" (em todos os sentidos)

**Objetivo:** entender por que a palavra "build" aparece em tanto lugar e o que ela significa em cada um.

## A ideia comum

**Build = transformar código-fonte (o que humanos escrevem) em um artefato (o que máquinas executam ou instalam), de forma automática e repetível.**

Repetível é a palavra-chave: o mesmo código, buildado duas vezes, deve gerar o mesmo resultado. Por isso builds rodam em servidores de CI, nunca "na máquina do fulano".

## Os vários "builds" do dia a dia

| Quando alguém diz... | Significa | Entrada → Saída | Ferramentas |
|---|---|---|---|
| "**Compilar** / buildar o código" | Traduzir código para executável | `.java` → `.jar` / `.war` | Maven, Gradle |
| "Buildar o front" | Empacotar e otimizar JS/CSS | `src/` → `dist/` | Node + npm (`npm run build`) |
| "**Buildar a imagem**" | Gerar imagem de container | `Dockerfile` + arquivos → imagem | `docker build`, Buildah, Kaniko |
| "**O build quebrou**" / "build #152" | Uma **execução** da pipeline de CI | commit → relatório verde/vermelho | Bamboo, Jenkins, GitHub Actions |
| "Qual o número do build?" | Identificador único de uma execução | — | `152`, ou a versão `1.4.0+152` |
| "Pegar o **artefato** do build" | O arquivo gerado, guardado para o deploy | `.jar`, imagem, `.tgz` | Nexus, Artifactory, ECR, GHCR |
| "Renderizar / empacotar o chart" | Gerar YAML final ou pacote Helm | chart → YAML / `.tgz` | `helm template`, `helm package`, `kubectl kustomize` |
| "Build da infra" (menos comum) | Gerar e aplicar infraestrutura como código | `.tf` → plano → recursos | Terraform (`plan` / `apply`) |
| "Build de imagem de VM" | Template de VM automatizado | script → AMI / template vSphere | Packer |

## O fluxo completo: onde o build se encaixa

```mermaid
flowchart LR
    A[Commit no Bitbucket/GitHub] --> B[CI dispara<br/>build #152]
    B --> C[Compilar<br/>Maven / npm]
    C --> D[Testes<br/>+ SonarQube]
    D --> E[Build da imagem<br/>docker build]
    E --> F[Publicar artefato<br/>Nexus / registry]
    F --> G[Atualizar a tag<br/>no Git de deploy]
    G --> H[Argo CD faz o deploy<br/>CD / GitOps]
```

**CI (Integração Contínua)** = do commit até o artefato publicado (passos B a F). É o "build" no sentido amplo.
**CD (Entrega/Deploy Contínuo)** = do artefato até o ambiente (passos G e H). No GitOps, quem faz é o Argo CD.

**Build uma vez, deploy em vários ambientes:** a mesma imagem `site-estudo:1.0` vai para DEV, HML e PRD. O que muda entre eles são as variáveis de ambiente (módulo F5). Se você builda de novo para PRD, não tem garantia de que é o mesmo binário testado em DEV.

## Versionando builds

- **SemVer** (`MAJOR.MINOR.PATCH`, ex.: `1.4.2`): MAJOR quebra compatibilidade, MINOR adiciona recurso, PATCH corrige bug.
- **Commit SHA** (`abc1234`): rastreia exatamente qual código gerou o artefato. O `build-info.json` do F6 grava isso.
- Nunca reutilize uma tag para conteúdo diferente: `1.0` deve ser sempre o mesmo artefato.

## Exercícios

**1. Build de código (Java com Maven), sem instalar Java** — usando um container como "servidor de build":

```bash
mkdir -p ~/build-java/src/main/java && cd ~/build-java
cat > src/main/java/Ola.java <<'EOF'
public class Ola { public static void main(String[] a) { System.out.println("Olá do build!"); } }
EOF
cat > pom.xml <<'EOF'
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>br.estudo</groupId><artifactId>ola</artifactId><version>1.0.0</version>
  <properties><maven.compiler.release>21</maven.compiler.release></properties>
</project>
EOF
docker run --rm -v "$PWD":/app -w /app maven:3-eclipse-temurin-21 mvn -q package
ls target/*.jar                                       # o ARTEFATO
docker run --rm -v "$PWD":/app eclipse-temurin:21-jre java -cp /app/target/ola-1.0.0.jar Ola
```

Repare: o `mvn package` baixou dependências (de um repositório Maven; numa empresa, do **Nexus**), compilou e gerou o `.jar`. Em Bamboo ou GitHub Actions acontece exatamente isso, num servidor.

**2. Build de imagem:** refaça o exercício 1 do F6 e identifique na saída do `docker build` os dois estágios (`build` e o final).

**3. "Build" de manifesto:** renderize e empacote o chart do lab:

```bash
cd ~/kubernetes/gitops-lab
helm template web-helm-dev charts/web-app -f charts/web-app/values-dev.yaml > /tmp/render.yaml
helm package charts/web-app -d /tmp        # gera web-app-0.1.0.tgz: o "artefato" de um chart
```

**4. Build de CI:** depois de copiar os workflows (`gitops-lab/ci/LEIA-ME.md`) e dar push, abra a aba **Actions** do seu repositório no GitHub. Cada execução tem número, log, duração e status: é o "build #N". Quebre um YAML de propósito, faça push e veja o build ficar vermelho.

## Para fixar

- "Build" sempre gera um **artefato** a partir de **código**, de forma **repetível**.
- Build no CI, artefato no repositório (Nexus/registry), deploy pelo CD (Argo CD).
- Uma imagem, vários ambientes; configuração por variável de ambiente.
