# Módulo 9 — Simulando um ambiente corporativo (CI Bamboo + Argo CD manual + cofre)

**Objetivo:** reproduzir no notebook o fluxo de deploy que aparece no Argo CD de clientes grandes, e praticar o dia a dia de operação: sync manual, diff, rollback, promoção e rotação de segredo.

> **Confidencialidade:** este repositório é público. Use nomes genéricos (como `recall-web`) e nunca coloque aqui nomes de sistemas, URLs, IPs ou prints de clientes.

## O que um painel típico de cliente mostra, e onde isso está no lab

| No Argo CD do cliente | Significado | No lab |
|---|---|---|
| `Synced to preview (7ea1dd2)` | O ambiente acompanha uma **branch** (`preview`) | `argocd/apps/08-recall-web-preview.yaml` → `targetRevision: preview` |
| `Auto sync is not enabled` | Deploy **manual**: alguém revisa e clica em SYNC | As apps `recall-web-*` não têm `automated:` |
| `Author: Atlassian Bamboo` · `Updated by Bamboo deployment: preview-32` | O **CI faz commit no Git** trocando a tag da imagem | `scripts/bamboo-simulado.sh` |
| `deploy rev:23` e vários `rs` (rev:16 a 23) | Cada deploy cria um ReplicaSet; os antigos ficam para rollback | `revisionHistoryLimit: 10` no chart |
| Pod `2/2` | Dois containers: app + **sidecar** | Container `observador-de-segredo` |
| Pod antigo `completed 0/2` | Pod da versão anterior encerrando durante o rolling update | Acontece a cada novo deploy |
| `sa` | ServiceAccount: a identidade do pod | `templates/serviceaccount.yaml` |
| `secretproviderclasspodstatus` | Secrets Store CSI Driver buscou segredos num **cofre externo** para aquele pod | Vault + `templates/secretproviderclass.yaml` |
| `secret ...-secrets` | Secret do Kubernetes sincronizado a partir do cofre | `secretObjects` → `recall-web-secrets` |

## O fluxo completo

```mermaid
flowchart LR
    DEV[Dev faz commit<br/>no código] --> BAMBOO[Bamboo: build #N<br/>docker build + push]
    BAMBOO --> REG[(Registry<br/>recall-web:preview-N)]
    BAMBOO -->|commit 'Updated by Bamboo<br/>deployment: preview-N'| GIT[(Git<br/>branch preview)]
    GIT --> ARGO{Argo CD<br/>OutOfSync}
    ARGO -->|operador revisa DIFF<br/>e clica SYNC| K8S[Pods novos<br/>puxam a imagem]
    REG --> K8S
    VAULT[(Cofre<br/>Vault / Secrets Manager)] -->|CSI Driver| K8S
    GIT -.->|promoção:<br/>mesma tag| MAIN[(Git<br/>branch main = prod)]
```

## Componentes que este módulo adiciona

| Componente | Papel | Equivalente no cliente (AWS) |
|---|---|---|
| Registry `registry.localhost:5001` | Guarda as imagens geradas pelo CI | ECR, Nexus, Artifactory |
| `bamboo-simulado.sh` | Build, push e commit da tag | Atlassian Bamboo |
| Vault (modo dev) | Cofre de segredos | AWS Secrets Manager |
| Secrets Store CSI Driver + provider Vault | Monta os segredos do cofre no pod | CSI Driver + provider AWS (ASCP) |
| Role do Vault por ambiente | Pod de preview só lê segredos de preview | IAM Role por ServiceAccount (IRSA / Pod Identity) |

## Preparação

O registry precisa ser criado junto com o cluster. Se o seu cluster foi criado **antes** deste módulo, recrie-o (nada se perde: está tudo no Git):

```bash
k3d cluster delete gitops-lab
bash scripts/01-criar-cluster.sh && bash scripts/02-instalar-argocd.sh && bash scripts/03-bootstrap-gitops.sh
```

Espere a plataforma ficar saudável (2 a 4 minutos):

```bash
kubectl -n argocd get applications secrets-store-csi-driver vault vault-config
kubectl -n vault get pods       # vault-0 e vault-csi-provider-xxxxx em Running
```

As apps `recall-web-preview` e `recall-web-prod` aparecem como **OutOfSync / Missing**. Isso é esperado: ninguém fez deploy ainda, e o sync é manual.

## Exercícios

**1. Primeiro build do "Bamboo"**

```bash
bash gitops-lab/scripts/bamboo-simulado.sh build preview
```

Ele gera a imagem `recall-web:preview-1`, envia ao registry, cria a branch `preview` (só na primeira vez) e faz um commit nela como "Atlassian Bamboo (lab)". Veja no GitHub: a branch `preview` tem um commit com a mesma mensagem do print do cliente.

**2. Revise e faça o deploy (sync manual)**

1. Abra http://argocd.localhost:8080 → `recall-web-preview`. Status: **OutOfSync**.
2. Clique em **DIFF**: você vê exatamente o que vai mudar (a tag da imagem).
3. Clique em **SYNC** → **SYNCHRONIZE**.
4. Observe a árvore: `deploy`, `rs`, `pod` (2/2), `sa`, `secretproviderclasspodstatus`, `secret recall-web-secrets`. É o mesmo desenho do painel do cliente.
5. No topo: *Synced to preview (hash)*, *Author: Atlassian Bamboo (lab)*, *Comment: Updated by Bamboo deployment: preview-1*.
6. Abra http://recall-preview.localhost:8080: a página mostra `VERSAO preview-1` e o commit do build.

**3. Vários deploys = vários ReplicaSets**

Rode o build mais 3 vezes, sincronizando depois de cada um:

```bash
bash gitops-lab/scripts/bamboo-simulado.sh build preview && argocd app sync recall-web-preview
kubectl -n recall-web-preview get rs                  # um ReplicaSet por versão
kubectl -n recall-web-preview rollout history deploy/recall-web
```

Durante cada sync, repare no pod antigo terminando enquanto o novo sobe (o `completed 0/2` do print).

**4. Rollback pelo Argo CD**

1. Em `recall-web-preview`, clique em **HISTORY AND ROLLBACK**.
2. Escolha uma versão anterior → **Rollback**. A página volta para a versão antiga.
3. Note: agora o app está **OutOfSync**, porque o Git ainda aponta para a versão nova. O rollback pela interface é um "socorro rápido"; a correção definitiva é no Git (reverter o commit do Bamboo ou rodar um novo build).
4. O botão de rollback só funciona porque o auto sync está desligado. Com `selfHeal`, o Argo CD desfaria o rollback em segundos. Esse é um dos motivos de clientes usarem sync manual em ambientes críticos.

**5. Promover para produção (mesma imagem)**

```bash
bash gitops-lab/scripts/bamboo-simulado.sh promover prod
git pull                                          # sua main local recebeu o commit do "Bamboo"
argocd app diff recall-web-prod
argocd app sync recall-web-prod
```

http://recall-prod.localhost:8080 mostra a **mesma** `VERSAO` de preview. Build uma vez, promova o mesmo artefato (módulo F7).

**6. O segredo veio do cofre**

```bash
kubectl -n recall-web-preview get secretproviderclass,secretproviderclasspodstatus
kubectl -n recall-web-preview exec deploy/recall-web -c web -- ls /mnt/secrets-store
kubectl -n recall-web-preview exec deploy/recall-web -c web -- cat /mnt/secrets-store/db-password; echo
kubectl -n recall-web-preview exec deploy/recall-web -c web -- printenv DB_PASSWORD
```

Os segredos não estão no Git nem na imagem: vêm do Vault no momento em que o pod sobe.

**7. Isolamento entre ambientes**

Abra `plataforma/vault-config/bootstrap.sh`: a role `recall-web-preview` só aceita a ServiceAccount `recall-web` do namespace `recall-web-preview` e só lê `secret/data/recall-web/preview`. Teste: em `values-preview.yaml` da branch `preview`, troque `vault.path` para o caminho de prod, faça push e sincronize. O pod novo fica preso em `ContainerCreating`; `kubectl -n recall-web-preview describe pod <pod-novo>` mostra *permission denied*. Desfaça com `git revert`.

**8. Rotação de senha**

```bash
# Em um terminal, acompanhe o sidecar:
kubectl -n recall-web-preview logs deploy/recall-web -c observador-de-segredo -f

# Em outro, troque a senha no cofre (como faria uma rotação automática):
kubectl -n vault exec vault-0 -- sh -c 'VAULT_TOKEN=root vault kv put secret/recall-web/preview db-password=nova-senha-$(date +%s) api-key=chave-preview-exemplo'
```

Em até cerca de 1 minuto o sidecar mostra um hash novo: o **arquivo** montado foi atualizado sem reiniciar nada. Agora compare:

```bash
kubectl -n recall-web-preview exec deploy/recall-web -c web -- cat /mnt/secrets-store/db-password; echo   # nova
kubectl -n recall-web-preview exec deploy/recall-web -c web -- printenv DB_PASSWORD                        # ANTIGA
kubectl -n recall-web-preview rollout restart deploy/recall-web                                           # agora a variável também muda
```

Lição: apps que leem a senha de **arquivo** acompanham a rotação; apps que leem de **variável de ambiente** precisam reiniciar. Essa é uma pergunta comum em projetos de rotação de senhas.

**9. Simule um deploy quebrado**

Na branch `preview`, troque à mão `image.tag` para `preview-999` (não existe), faça push e sincronize. Resultado: `ImagePullBackOff` no pod novo, mas o antigo continua atendendo (rolling update). Resolva com **HISTORY AND ROLLBACK** e depois corrija o Git.

## Diferenças honestas em relação ao cliente

- O Bamboo real roda num servidor, com agentes, aprovações e permissões; aqui é um script no seu notebook.
- O Vault em modo dev perde tudo ao reiniciar (o CronJob `vault-bootstrap` reconfigura a cada 2 minutos). Na AWS, o Secrets Manager é gerenciado e persistente.
- Com uma branch por ambiente, mudanças no chart feitas na `main` não chegam sozinhas à `preview`: é preciso fazer merge (`git checkout preview && git merge main && git push`). Muitas empresas preferem uma pasta por ambiente na mesma branch justamente por isso. Vale discutir com o time qual padrão o cliente usa e por quê.
