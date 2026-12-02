.PHONY: help up up-agent k3d argocd nexus gitops gitops-init simulate promote status down destroy

TAG ?= v1.0.0

help:
	@echo "Comandos disponíveis no cicd-lab:"
	@echo "  make up              Sobe PostgreSQL, Bitbucket, Bamboo, SonarQube e Nexus"
	@echo "  make up-agent        Sobe também o Bamboo Remote Agent (após wizard do Bamboo)"
	@echo "  make k3d             Cria o cluster k3d 'cicd-lab' na rede cicd-net"
	@echo "  make argocd          Instala o Argo CD no k3d (http://argocd.localhost:8090)"
	@echo "  make nexus           Configura o Docker Registry (:5000) no Nexus via API"
	@echo "  make gitops-init     Cria projeto/repo no Bitbucket, faz push inicial e aplica Argo CD"
	@echo "  make gitops          Apenas registra repo e aplica Applications no Argo CD"
	@echo "  make simulate TAG=v1.0.1   Simula esteira completa (pytest -> Sonar -> Nexus -> Bitbucket DEV)"
	@echo "  make promote TAG=v1.0.1    Promove tag para PRD no Bitbucket (sync manual no Argo CD)"
	@echo "  make status          Exibe saúde da stack, k3d, Argo CD e uso de RAM"
	@echo "  make down            Para containers e remove k3d mantendo volumes"
	@echo "  make destroy         Remove tudo, incluindo volumes de dados"

up:
	bash scripts/01-subir-stack.sh

up-agent:
	bash scripts/01-subir-stack.sh --with-agent bamboo-agent

k3d:
	bash scripts/02-criar-cluster.sh

argocd:
	bash scripts/03-instalar-argocd.sh

nexus:
	bash scripts/04-configurar-nexus.sh

gitops-init:
	bash scripts/05-bootstrap-gitops.sh --init-repo

gitops:
	bash scripts/05-bootstrap-gitops.sh

simulate:
	bash scripts/06-simular-esteira.sh $(TAG)

promote:
	bash scripts/06-simular-esteira.sh $(TAG) --env prd

status:
	bash scripts/status.sh

down:
	bash scripts/destruir-lab.sh

destroy:
	bash scripts/destruir-lab.sh --volumes
