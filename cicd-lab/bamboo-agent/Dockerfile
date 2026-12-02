# ==============================================================================
# Agente Remoto do Atlassian Bamboo com ferramentas da esteira local:
# - Docker CLI (usa o socket do host para build/push no Sonatype Nexus)
# - Python 3 + pip + pytest (testes e cobertura da demo-app)
# - SonarScanner CLI (envio de análise estática e cobertura ao SonarQube)
# - Git, curl, jq, yq (atualização GitOps no Bitbucket)
# ==============================================================================
ARG BAMBOO_AGENT_IMAGE=atlassian/bamboo-agent-base:latest
FROM ${BAMBOO_AGENT_IMAGE}

USER root

ARG SONAR_SCANNER_VERSION=6.2.1.4610
ARG YQ_VERSION=v4.44.6

RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      git \
      jq \
      python3 \
      python3-pip \
      python3-venv \
      unzip \
      gnupg \
    && install -m 0755 -d /etc/apt/keyrings \
    && curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg \
    && chmod a+r /etc/apt/keyrings/docker.gpg \
    && . /etc/os-release \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" > /etc/apt/sources.list.d/docker.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends docker-ce-cli \
    && curl -fsSL "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_amd64" -o /usr/local/bin/yq \
    && chmod +x /usr/local/bin/yq \
    && curl -fsSL "https://binaries.sonarsource.com/Distribution/sonar-scanner-cli/sonar-scanner-cli-${SONAR_SCANNER_VERSION}-linux-x64.zip" -o /tmp/sonar-scanner.zip \
    && unzip -q /tmp/sonar-scanner.zip -d /opt \
    && mv "/opt/sonar-scanner-${SONAR_SCANNER_VERSION}-linux-x64" /opt/sonar-scanner \
    && ln -s /opt/sonar-scanner/bin/sonar-scanner /usr/local/bin/sonar-scanner \
    && rm -rf /tmp/sonar-scanner.zip /var/lib/apt/lists/*

ENV PATH="/opt/sonar-scanner/bin:${PATH}"

# Mantém o container rodando como root no lab local para acessar /var/run/docker.sock sem conflito de GID no WSL2.
# Em produção, use Docker-in-Docker rootless, Kaniko ou BuildKit em vez de montar docker.sock.
