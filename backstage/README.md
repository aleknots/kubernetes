# Backstage - SRE Developer Portal

Manifestos do Kubernetes para implantar o **Backstage** (Spotify Internal Developer Portal - IDP) integrado a um banco de dados PostgreSQL no namespace `backstage`.

Esta instância atua como o **Portal do Desenvolvedor e Catálogo de Serviços SRE**, registrando automaticamente todos os sub-projetos deste repositório:
- ✉️ **`docker-mailserver`** (Serviço de e-mail corporativo OCI)
- 🦍 **`kong-api-gateway`** (API Gateway Kong Community v3.8)
- 🎨 **`sre-portfolio`** (Frontend do Portfólio SRE)
- 🚀 **`kustomize-env-demo`** (Aplicação GitOps Multi-Ambiente)

---

## Estrutura

```text
backstage/
|-- README.md
|-- catalog-info.yaml       # Definição do Sistema 'sre-platform' e Time 'sre-team'
|-- namespace.yaml
|-- start.sh
|-- config/
|   `-- app-config.yaml     # ConfigMap com entidades e regras do Catálogo
|-- secrets/
|   |-- backstage-secrets.yaml
|   `-- postgres-secrets.yaml
|-- postgres/
|   |-- deployment.yaml
|   |-- service.yaml
|   `-- storage.yaml
`-- backstage/
    |-- deployment.yaml
    `-- service.yaml
```

## Componentes

| Caminho | Descrição |
| --- | --- |
| `namespace.yaml` | Cria o namespace `backstage`. |
| `config/app-config.yaml` | ConfigMap contendo as configurações do Backstage. |
| `secrets/postgres-secrets.yaml` | Define `POSTGRES_USER` e `POSTGRES_PASSWORD` codificados em base64. |
| `secrets/backstage-secrets.yaml` | Define `GITHUB_TOKEN` codificado em base64. |
| `postgres/storage.yaml` | Cria PV e PVC locais (`2G`) usando `hostPath` em `/mnt/data`. |
| `postgres/deployment.yaml` | Implanta o PostgreSQL `13.2-alpine`. |
| `postgres/service.yaml` | Cria o Serviço interno `postgres` na porta `5432`. |
| `backstage/deployment.yaml` | Implanta o Backstage usando a imagem `iocanel/backstage:latest`. |
| `backstage/service.yaml` | Expõe o Backstage via Serviço `NodePort` na porta `30081`. |
| `start.sh` | Aplica os manifestos em ordem e abre o port-forward local. |

## 🤖 Implantação Automatizada (Sem Acesso Direto à VM OCI)

A aplicação **NÃO exige acesso SSH nem a presença de manifestos dentro da VM OCI**. Toda a implantação é feita de 2 formas:

### 1. Automática via GitHub Actions (Recomendado)
A cada `git push origin main` na pasta `backstage/`, o workflow [`.github/workflows/deploy-backstage.yml`](../.github/workflows/deploy-backstage.yml):
1. Conecta ao cluster OCI via túnel SSH no Bastion Host (`-L 6443:${K8S_API_IP}:6443`; variable `K8S_API_IP`, padrão `10.10.2.11`). Cluster: **1 VM ARM** com **kind** (1 control plane + 2 workers) criado pelo repo [aleknots/oci](https://github.com/aleknots/oci); secrets em [README principal](../README.md#cluster-na-oracle-cloud-usado-pelos-deploys-automáticos).
2. Injeta credenciais de Secrets configurados no GitHub.
3. Aplica todos os manifestos e aguarda a prontidão dos Pods.

Também pode ser disparado manualmente em: **GitHub > Actions > Implantação do Backstage SRE Portal > Run workflow**.

### 2. Via `kubectl` Local da sua Estação de Trabalho
Caso utilize o `kubectl` configurado na sua máquina local apontando para o cluster OCI:
```bash
kubectl apply -f backstage/namespace.yaml
kubectl apply -f backstage/secrets/postgres-secrets.yaml
kubectl apply -f backstage/secrets/backstage-secrets.local.yaml   # sua cópia com valores reais (ver "Segredos")
kubectl apply -f backstage/config/
kubectl apply -f backstage/postgres/
kubectl apply -f backstage/backstage/
```

---

## Pré-requisitos

- Cluster Kubernetes ativo. No cluster da OCI (arm64), as imagens precisam ter variante `linux/arm64`: confira a do Backstage (`iocanel/backstage:latest`) e, se não houver, use uma imagem própria multi-arch.
- No kind da OCI, `/mnt/data` (PV do PostgreSQL) é um diretório da VM montado nos workers: os dados sobrevivem à recriação do cluster.
- `kubectl` configurado apontando para o cluster alvo.
- Permissões para criar `Namespace`, `PersistentVolume`, `PersistentVolumeClaim`, `Deployment`, `Service`, `ConfigMap` e `Secret`.
- Caminho `/mnt/data` disponível no nó que executará o PostgreSQL.

## Configuração Automatizada via Script

Execute a partir deste diretório:

```bash
chmod +x start.sh
./start.sh
```

O script realiza as seguintes etapas:

1. Cria o namespace.
2. Aplica secrets e o ConfigMap.
3. Provisiona armazenamento, Deployment e Serviço para o PostgreSQL.
4. Provisiona Deployment e Serviço para o Backstage.
5. Aguarda o pod do Backstage ficar pronto.
6. Abre o port-forward para `http://localhost:8081`.

## Configuração Manual

Execute a partir deste diretório:

```bash
kubectl apply -f namespace.yaml
```

Aplicar segredos e configurações:

```bash
kubectl apply -f secrets/postgres-secrets.yaml
kubectl apply -f secrets/backstage-secrets.yaml
kubectl apply -f config/app-config.yaml
```

Implantar o PostgreSQL:

```bash
kubectl apply -f postgres/storage.yaml
kubectl apply -f postgres/deployment.yaml
kubectl apply -f postgres/service.yaml
```

Implantar o Backstage:

```bash
kubectl apply -f backstage/deployment.yaml
kubectl apply -f backstage/service.yaml
```

Aguardar o Backstage ficar pronto:

```bash
kubectl wait --for=condition=ready pod -l app=backstage -n backstage --timeout=120s
```

Abrir acesso local:

```bash
kubectl port-forward svc/backstage 8081:8081 -n backstage
```

Acessar via navegador:

```text
http://localhost:8081
```

Ou via NodePort:

```text
http://localhost:30081
```

---

## 🌐 Exposição Pública via Cloudflare Tunnel (`backstage.seu-dominio.cloud`)

Para expor a aplicação com SSL/HTTPS automático e sem abrir portas públicas no firewall do servidor:

1. No painel do **Cloudflare Zero Trust** > **Networks** > **Tunnels** > Selecione seu Túnel > **Public Hostnames**.
2. Clique em **Add a public hostname**:
   - **Subdomain**: `backstage`
   - **Domain**: `seu-dominio.cloud` (ou seu domínio configurado no Cloudflare)
   - **Path**: *(Deixar em branco)*
   - **Type**: `HTTP`
   - **URL**: `backstage.backstage:8081` (Serviço interno do Kubernetes)
3. Salve a rota. O registro CNAME será criado automaticamente no Cloudflare DNS.

> 💡 **Se aparecer o erro "A DNS record with this name already exists"**:
> 1. No menu principal do Cloudflare (fora do Zero Trust), acesse **Cloudflare > lab.example.com > DNS > Records**.
> 2. Encontre o registro CNAME ou A com o nome `backstage` e clique em **Delete**.
> 3. Volte ao **Zero Trust > Tunnels > Public Hostnames** e clique em **Save hostname** novamente.

---

## Verificação

Listar recursos do namespace:

```bash
kubectl get all -n backstage
```

Verificar pods:

```bash
kubectl get pods -n backstage
```

Visualizar logs do Backstage:

```bash
kubectl logs -n backstage deployment/backstage
```

Visualizar logs do PostgreSQL:

```bash
kubectl logs -n backstage deployment/postgres
```

## Segredos (Secrets)

> **Nunca commite valores reais.** Os arquivos em `secrets/` contêm apenas **placeholders**.
>
> - **CI (GitHub Actions):** cadastre em *Settings > Secrets and variables > Actions* os secrets
>   `BACKSTAGE_GITHUB_TOKEN`, `BACKSTAGE_AUTH_GITHUB_CLIENT_ID`, `BACKSTAGE_AUTH_GITHUB_CLIENT_SECRET`,
>   `POSTGRES_USER` e `POSTGRES_PASSWORD`. O workflow troca os placeholders na hora do deploy.
> - **Local:** copie `secrets/backstage-secrets.yaml` para `secrets/backstage-secrets.local.yaml`
>   (ignorado pelo Git) e coloque os valores reais lá. O `start.sh` usa o `.local.yaml` quando existir.
> - O gitleaks (`.gitleaks.toml`, workflow `gitleaks.yml` e `pre-commit install`) barra commits com segredos.

Segredos codificados em base64:

- `POSTGRES_USER`: `backstage`
- `POSTGRES_PASSWORD`: `hunter2`
- `GITHUB_TOKEN`: token utilizado pela aplicação Backstage

Para atualizar um valor, gere a codificação em base64:

```bash
echo -n 'novo-valor' | base64
```

Edite o arquivo alvo e aplique novamente:

```bash
kubectl apply -f secrets/postgres-secrets.yaml
kubectl apply -f secrets/backstage-secrets.yaml
kubectl rollout restart deployment/backstage -n backstage
```

## Configuração

O `config/app-config.yaml` define:

- `app.baseUrl`: `http://localhost:8081`
- `backend.baseUrl`: `http://localhost:8081`
- `backend.listen.port`: `7007`
- `backend.cors.origin`: `http://localhost:8081`
- `organization.name`: `Spotify`

## Limpeza

Deletar recursos do namespace:

```bash
kubectl delete namespace backstage
```

Nota: Como o PersistentVolume utiliza `persistentVolumeReclaimPolicy: Retain`, os dados em `/mnt/data` podem permanecer no nó após a exclusão do namespace.
