# Deployment do Docker Mailserver no Kubernetes (Oracle Cloud - OCI)

Este repositório contém o deployment completo e pronto para produção do **Docker Mailserver** (`setup.mailserver.tech`) no cluster Kubernetes da Oracle Cloud criado pelo repositório [aleknots/oci](https://github.com/aleknots/oci): **1 VM ARM Always Free** (`srv-k8s-iad-01` em Ashburn ou `srv-k8s-mad-01` em Madrid, 2 OCPUs / 12 GB) rodando **kind** com 1 control plane e 2 workers. Está configurado para um domínio customizado (ex: **`seu-dominio.com.br`**) e endereço de e-mail (ex: **`contato@seu-dominio.com.br`**).

---

## 📋 Arquitetura e Fluxo de E-mails

```mermaid
graph TD
    subgraph "Entrada (Inbound)"
        A["Remetente Externo"] -->|Envia e-mail| B["Cloudflare Email Routing"]
        B -->|Redireciona| C["Seu Gmail principal: seu-email@gmail.com"]
    end

    subgraph "Saída (Outbound)"
        D["Seu Gmail"] -->|Envia como contato@seu-dominio.com.br| E["Brevo SMTP Relay: smtp-relay.brevo.com:587"]
        E -->|Valida SPF/DKIM via Cloudflare DNS| F["Destinatário Externo"]
    end

    subgraph "Infraestrutura Kubernetes (OCI Free Tier)"
        G["Docker Mailserver K8s Pod<br/>(worker do kind)"] -->|Persistência hostPath| H["/var/lib/docker-mailserver<br/>na VM do cluster"]
        G -->|CI/CD Automatizado| I["GitHub Actions Workflows"]
    end
```

### Componentes:
- **Namespace**: `mailserver`
- **Domínio Principal**: `seu-dominio.com.br`
- **FQDN do Servidor**: `mail.seu-dominio.com.br`
- **Armazenamento**: Volume `hostPath` em `/var/lib/docker-mailserver`. No cluster kind, os workers montam esse diretório da VM (`srv-k8s-iad-01` / `srv-k8s-mad-01`) no mesmo caminho (`kind_host_mounts` do repo `oci`), então os dados sobrevivem à recriação do cluster. Usa `subPath` para organizar:
  - `mail/` (`/var/mail`): Mensagens e caixas de entrada.
  - `state/` (`/var/mail-state`): Chaves DKIM, bancos de dados e estados do serviço.
  - `config/` (`/tmp/docker-mailserver`): Contas de e-mail e aliases configurados.
- **Segurança SSL/TLS**: Configurado com `SSL_TYPE: snakeoil` para boot automático instantâneo (com suporte a certificados customizados Let's Encrypt / Cert-Manager).
- **Rede**: Service `ClusterIP` integrado com túnel ou roteamento interno.
- **Recursos**: Otimizado com `ENABLE_CLAMAV=0` para baixo consumo de RAM (~300MB), ideal para a cota **OCI Free Tier**.
- **Arquitetura**: o nó é **arm64** (Ampere A1); a imagem do Docker Mailserver precisa da variante `linux/arm64`.

---

## ⚙️ Pipeline de CI/CD (GitHub Actions)

A implantação é totalmente automatizada via GitHub Actions pelo arquivo [`.github/workflows/deploy-docker-mailserver.yml`](../.github/workflows/deploy-docker-mailserver.yml).

Toda vez que arquivos na pasta `docker-mailserver/` forem alterados e enviados via `git push origin main`, a pipeline:
1. Conecta-se ao cluster OCI via túnel SSH no Bastion Host (`-L 6443:${K8S_API_IP}:6443`, com `K8S_API_IP` padrão `10.10.2.11` em Ashburn ou `10.20.2.11` em Madrid; variable `K8S_API_IP` e secrets `KUBECONFIG`, `BASTION_HOST` e `SSH_PRIVATE_KEY`, veja o [README principal](../README.md#cluster-na-oracle-cloud-usado-pelos-deploys-automáticos)).
2. Injeta as credenciais de SMTP Relay (se configuradas nos Secrets do GitHub).
3. Aplica os manifestos via `kubectl apply -k docker-mailserver/` e valida a prontidão do Pod.

---

## 🚀 Passo a Passo de Instalação e Configuração

### 0. Ajustar Manifestos com Seus Dados (`# ⚠️ ALTERE AQUI`)

Antes de aplicar os manifestos no seu cluster, edite os seguintes arquivos com os dados da sua empresa ou domínio:
1. **`configmap.yaml`**: Altere `OVERRIDE_HOSTNAME` (`mail.seu-dominio.com.br`) e `DOMAINNAME` (`seu-dominio.com.br`).
2. **`secret.yaml`**: Insira suas credenciais de login e senha/chave API do seu provedor de SMTP Relay (`RELAY_USER` e `RELAY_PASS`).

---

### 1. Criar a Conta de E-mail (`contato@seu-dominio.com.br`)

Com o Pod em status `1/1 READY`, execute no terminal do seu servidor:

```bash
# Criar a conta contato@seu-dominio.com.br com a senha desejada
kubectl exec -it deployment/mailserver -n mailserver -- setup email add contato@seu-dominio.com.br "SuaSenhaSeguraAqui123!"

# Listar as contas criadas para confirmar
kubectl exec -it deployment/mailserver -n mailserver -- setup email list
```

---

### 2. Gerar as Chaves DKIM no Mailserver

Para garantir a entregabilidade dos e-mails e passar nas validações antispam:

```bash
# Gerar as chaves DKIM de 2048 bits
kubectl exec -it deployment/mailserver -n mailserver -- setup config dkim

# Exibir a chave pública DKIM gerada para cadastrar no Cloudflare
kubectl exec -it deployment/mailserver -n mailserver -- cat /tmp/docker-mailserver/opendkim/keys/seu-dominio.com.br/mail.txt
```

---

## ⚠️ Configuração do SMTP Relay de Saída (Brevo)

A Oracle Cloud bloqueia o tráfego de saída na porta TCP 25 em todas as instâncias por padrão. Os envios externos são repassados ao **Brevo** (plano gratuito com 300 e-mails/dia).

### 1. Cadastrar Remetente e Domínio no Brevo
1. Crie uma conta gratuita em [brevo.com](https://www.brevo.com).
2. Vá em **Senders & IP > Senders** (Remetentes) -> Clique em **Add a sender**:
   - **Nome**: `Seu Nome / Sua Empresa`
   - **E-mail**: `contato@seu-dominio.com.br`
   - Confirme o e-mail clicando no link de verificação enviado pelo Brevo (que chegará no seu Gmail via Cloudflare Email Routing).
3. Vá em **Senders & IP > Domains** (Domínios) -> Adicione `seu-dominio.com.br` para obter as chaves de verificação SPF e DKIM do Brevo.

### 2. Desativar Bloqueio de IP por Segurança
- No Brevo, acesse **Segurança > IPs autorizados**.
- No item **Chaves SMTP**, clique em **`Desativar para chaves SMTP`** (para permitir que os servidores do Gmail/OCI enviem e-mails via Brevo sem restrições de IP).

### 3. Configurar as credenciais no GitHub Secrets:
Em **SMTP & API Keys**, pegue seu login SMTP (ex: `seu-login@smtp-brevo.com`) e gere sua chave/senha de API (`xsmtpsib-...`). No GitHub (*Settings > Secrets and variables > Actions*), cadastre:
- `MAILSERVER_RELAY_USER`: Seu login SMTP do Brevo (`seu-login@smtp-brevo.com`)
- `MAILSERVER_RELAY_PASS`: Sua chave de API SMTP do Brevo

---

## 🌐 Configuração de Registros DNS Obrigatórios (Cloudflare)

No painel do **Cloudflare** para o seu domínio (`seu-dominio.com.br`) -> **DNS**:

| Tipo | Nome / Host | Valor / Destino | Proxy Status / TTL | Observação |
|---|---|---|---|---|
| **MX** | `@` | `mail.seu-dominio.com.br` (Prioridade 10) | Auto | Recebimento via Cloudflare Email Routing |
| **TXT** | `mail._domainkey` | `v=DKIM1; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOC...` | Auto | Cole a chave DKIM gerada no Mailserver |
| **TXT** | `@` | `v=spf1 mx a include:spf.brevo.com ~all` | Auto | Validação SPF para envio seguro via Brevo |
| **TXT** | `_dmarc` | `v=DMARC1; p=none; rua=mailto:contato@seu-dominio.com.br` | Auto | Política DMARC |

---

## 📩 Configuração no Gmail (Enviar e Receber como `contato@seu-dominio.com.br`)

Para enviar e receber e-mails da sua caixa customizada diretamente na interface web ou app do Gmail:

### 1. Configurar Recebimento (Cloudflare Email Routing)
- No painel do **Cloudflare** -> **Email Routing** -> **Routing rules**:
- Crie uma regra direcionando `contato@seu-dominio.com.br` para a sua conta principal do Gmail (ex: `seu-email@gmail.com`).

### 2. Configurar Envio no Gmail (via Brevo SMTP Relay)
1. No Gmail, acesse **Configurações** (engrenagem) -> **Ver todas as configurações** -> **Contas e Importação**.
2. Na seção **Enviar e-mail como**, clique em **Adicionar outro endereço de e-mail**.
3. Na primeira janela:
   - **Nome**: `Seu Nome / Sua Empresa`
   - **Endereço de e-mail**: `contato@seu-dominio.com.br`
   - Mantenha a opção **Tratar como um alias** marcada e clique em **Próxima etapa ».**
4. Na segunda janela (Servidor SMTP):
   - **Servidor SMTP**: `smtp-relay.brevo.com` *(⚠️ Importante: Digite o host do servidor Brevo, não seu e-mail!)*
   - **Porta**: `587`
   - **Nome de usuário**: `seu-login@smtp-brevo.com` *(Seu login SMTP do Brevo, ex: b8ed...)*
   - **Senha**: *(Sua Chave API / Senha SMTP gerada no Brevo)*
   - **Conexão segura**: Selecione **Conexão segura usando TLS (recomendado)**
5. Clique em **Adicionar conta »**.
6. Digite o código de confirmação recebido no seu Gmail para validar a associação.

---

## 🛠️ Solução de Problemas (Troubleshooting)

### 🔴 Erro: `Sending has been rejected because the sender you used is not valid`
- **Causa**: O e-mail `contato@seu-dominio.com.br` não foi autenticado/confirmado no Brevo.
- **Solução**: Acesse o Brevo em *Senders & IP > Senders*, adicione `contato@seu-dominio.com.br` e clique no link de validação recebido por e-mail.

### 🔴 Erro: `Erro de autenticação. Verifique seu nome de usuário e senha` no Gmail
- **Causa**: Campos trocados na janela de configuração do Gmail.
- **Solução**: Certifique-se de que o campo *Servidor SMTP* contém exatamente `smtp-relay.brevo.com` e o *Nome de usuário* contém o seu login do Brevo (ex: `seu-login@smtp-brevo.com`).

### 🔴 Erro: `0/3 nodes available: unbound immediate PersistentVolumeClaims` / Pod em `Pending`
- **Causa**: O cluster Kubernetes não possui uma StorageClass ativada.
- **Solução**: O manifesto utiliza volume do tipo `hostPath` em `/var/lib/docker-mailserver`, dispensando StorageClasses. No kind, confirme que o diretório está em `kind_host_mounts` do repo `oci` (padrão) para os dados ficarem na VM.

---

## 🔧 Comandos Úteis de Manutenção (`setup`)

- **Trocar senha de usuário**:
  ```bash
  kubectl exec -it deployment/mailserver -n mailserver -- setup email change password contato@seu-dominio.com.br "NovaSenha123!"
  ```
- **Criar Alias (redirecionamento de e-mail)**:
  ```bash
  kubectl exec -it deployment/mailserver -n mailserver -- setup alias add suporte@seu-dominio.com.br contato@seu-dominio.com.br
  ```
- **Verificar logs do mailserver em tempo real**:
  ```bash
  kubectl logs -f deployment/mailserver -n mailserver
  ```
