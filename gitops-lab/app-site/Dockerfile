# syntax=docker/dockerfile:1
# =============================================================================
# Dockerfile do "site-estudo" (módulo F6). Cada instrução cria uma CAMADA da imagem.
#
# Build (a partir da pasta gitops-lab/app-site):
#   docker build -t site-estudo:1.0 --build-arg VERSAO=1.0 --build-arg GIT_COMMIT=$(git rev-parse --short HEAD) .
# Executar:
#   docker run --rm -p 8081:80 -e AMBIENTE=DEV -e COR_FUNDO="#1565c0" site-estudo:1.0
#   -> http://localhost:8081
# =============================================================================

# -----------------------------------------------------------------------------
# ESTÁGIO 1: "build" — prepara os arquivos. Nada daqui vai para a imagem final,
# a não ser o que copiarmos explicitamente no estágio 2 (multi-stage build).
# Em Java seria aqui o "mvn package"; em Node, o "npm run build".
# -----------------------------------------------------------------------------
FROM alpine:3.22 AS build

# ARG = variável que só existe DURANTE o build (docker build --build-arg ...).
ARG VERSAO=dev
ARG GIT_COMMIT=desconhecido

WORKDIR /build
COPY site/ ./site/

# Gera um arquivo com metadados do build (versão, commit e data em UTC).
# É o "carimbo" que permite saber, em produção, de qual build veio a imagem.
RUN mkdir -p out \
 && cp site/* out/ \
 && printf '{\n  "versao": "%s",\n  "commit": "%s",\n  "data_build": "%s"\n}\n' \
      "$VERSAO" "$GIT_COMMIT" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > out/build-info.json

# -----------------------------------------------------------------------------
# ESTÁGIO 2: imagem final (runtime). Só o necessário para RODAR: nginx + arquivos.
# -----------------------------------------------------------------------------
FROM nginx:1.30-alpine

ARG VERSAO=dev

# Metadados da imagem (aparecem em "docker inspect").
LABEL org.opencontainers.image.title="site-estudo" \
      org.opencontainers.image.description="Site de estudo do gitops-lab" \
      org.opencontainers.image.version="${VERSAO}"

# ENV = variável de ambiente que fica DENTRO da imagem e existe quando o container roda.
# São valores PADRÃO: "docker run -e AMBIENTE=PRD" ou o Kubernetes sobrescrevem.
ENV AMBIENTE=LOCAL \
    COR_FUNDO="#455a64" \
    MENSAGEM="Olá! Esta página foi gerada a partir de variáveis de ambiente." \
    VERSAO=${VERSAO}

# Copia SÓ o resultado do estágio 1.
COPY --from=build /build/out/ /usr/share/nginx/html/

# A imagem oficial do nginx executa, ao iniciar, todo script .sh executável em
# /docker-entrypoint.d/. O nosso troca ${AMBIENTE}, ${COR_FUNDO}... no HTML.
COPY --chmod=755 docker-entrypoint.d/40-gerar-pagina.sh /docker-entrypoint.d/

# Documenta a porta que o container escuta (não publica nada sozinho: isso é o -p).
EXPOSE 80

# O Docker testa a saúde do container a cada 30s ("docker ps" mostra healthy/unhealthy).
# No Kubernetes, quem faz esse papel são as probes (readinessProbe/livenessProbe).
HEALTHCHECK --interval=30s --timeout=3s CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1/"]

# Não definimos CMD/ENTRYPOINT: herdamos os da imagem nginx (que roda os scripts acima e depois o nginx).
