# F6 — Dockerfile

**Objetivo:** escrever um Dockerfile, gerar uma imagem, rodar como container e levar para o Kubernetes.

## Conceitos (com a sua base de VMware)

| Docker | VMware | O que é |
|---|---|---|
| **Dockerfile** | Roteiro de criação de um template | Receita em texto: "parta desta base, copie isto, rode aquilo" |
| **Imagem** | Template (.ovf) | Resultado do build: pacote imutável com app + dependências |
| **Container** | VM ligada a partir do template | Imagem em execução (um processo isolado) |
| **Registry** (Docker Hub, GHCR, Nexus, ECR) | Biblioteca de conteúdo | Onde as imagens ficam guardadas e versionadas |
| **Tag** (`site-estudo:1.0`) | Versão do template | Nome + versão da imagem |
| **Camada (layer)** | — | Cada instrução gera uma camada; camadas iguais são reaproveitadas (cache) |

Diferença essencial: o container **não tem sistema operacional próprio**. Ele usa o kernel do host. Por isso sobe em milissegundos e ocupa megabytes, não gigabytes.

## As instruções principais

Abra `app-site/Dockerfile`, que é todo comentado:

| Instrução | Para quê |
|---|---|
| `FROM nginx:1.30-alpine` | Imagem base de onde partir |
| `ARG VERSAO=dev` | Variável **só durante o build** (`--build-arg`) |
| `ENV AMBIENTE=LOCAL` | Variável de ambiente **dentro do container** (padrão; pode ser sobrescrita) |
| `WORKDIR /build` | "cd" para uma pasta (cria se não existir) |
| `COPY site/ ./site/` | Copia arquivos do seu computador para a imagem |
| `RUN comando` | Executa um comando **durante o build** (instalar pacote, gerar arquivo) |
| `EXPOSE 80` | Documenta a porta (não publica nada) |
| `HEALTHCHECK` | Como o Docker testa se o container está saudável |
| `CMD` / `ENTRYPOINT` | O que roda quando o container **inicia** |
| `FROM ... AS build` + `COPY --from=build` | **Multi-stage:** constrói num estágio, leva só o resultado para a imagem final |

**RUN x CMD**, a confusão mais comum: `RUN` acontece **uma vez, no build**. `CMD` acontece **toda vez que o container inicia**.

## Exercícios (na pasta `gitops-lab/app-site`)

**1. Build**

```bash
cd app-site
docker build -t site-estudo:1.0 --build-arg VERSAO=1.0 --build-arg GIT_COMMIT="$(git rev-parse --short HEAD)" .
docker images site-estudo
docker history site-estudo:1.0          # as camadas e o tamanho de cada uma
```

**2. Run**

```bash
docker run -d --name site -p 8081:80 site-estudo:1.0
docker ps                                # repare na coluna STATUS: (healthy)
docker logs site                         # veja a linha do nosso script 40-gerar-pagina.sh
curl -s http://localhost:8081/build-info.json
```

Abra http://localhost:8081. A página mostra a versão, o commit e a data do build.

**3. Entre no container**

```bash
docker exec -it site sh
  ls /usr/share/nginx/html
  cat /docker-entrypoint.d/40-gerar-pagina.sh
  env | sort
  exit
docker rm -f site
```

**4. Cache de camadas.** Rode o mesmo `docker build` de novo: termina em segundos (`CACHED`). Agora mude uma palavra em `site/index.html.tmpl` e rode outra vez: só as camadas a partir do `COPY` são refeitas. Por isso a ordem das instruções importa (o que muda pouco vem primeiro).

**5. Leve para o Kubernetes** (cluster k3d ligado):

```bash
k3d image import site-estudo:1.0 -c gitops-lab      # copia a imagem para dentro do cluster
kubectl apply -f k8s/site-estudo.yaml
kubectl -n site-estudo get pods
```

Abra http://site.localhost:8080. Note o `HOSTNAME` mudando entre os 2 pods ao recarregar.

Na vida real não existe `k3d image import`: o pipeline faz `docker push` para um registry (Nexus, ECR, GHCR) e o Kubernetes baixa de lá. O seu `kustomize-env-demo` já faz isso com o GHCR.

**6. Desafio.** Crie a versão `1.1` com outra `MENSAGEM` padrão no Dockerfile, faça o build, importe no k3d e troque a tag no `k8s/site-estudo.yaml`. Observe o rolling update: `kubectl -n site-estudo get pods -w`.

## Boas práticas (o que o hadolint cobra)

- Tag fixa na base (`nginx:1.30-alpine`), nunca `latest`: builds reproduzíveis.
- Imagens pequenas (`alpine`, `slim`, `distroless`) = menos vulnerabilidades e downloads mais rápidos.
- Multi-stage: compiladores e ferramentas de build não vão para produção.
- Nada de senha em `ENV` ou `ARG`: fica gravado nas camadas.
- `.dockerignore` para não mandar lixo (ou segredos) para o build.
- Valide: `docker run --rm -i hadolint/hadolint < Dockerfile`.
