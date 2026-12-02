# Módulo 17 — App de teste: tela de sucesso e tela de erro

**Objetivo:** subir uma aplicação de teste que, como a `app-banner` do [kustomize-env-demo](../../kustomize-env-demo/README.md), mostra uma mensagem grande na tela, mas que depende de um **banco de dados de verdade**. Depois, quebrar a integração de quatro jeitos e praticar o que o SRE faz: o usuário vê só uma mensagem genérica, e você acha a causa no log pelo **código de suporte**.

Pré-requisito: os bancos do [módulo 11](11-bancos-de-dados.md) no ar (`kubectl apply -k labs/bancos/`).

## O que a app faz

A mesma imagem (`app-status`) vira quatro apps, uma por *overlay* do Kustomize:

| Endereço | Variante | Testa |
|---|---|---|
| http://app-ok.localhost:8080 | `sem-banco` | Só se o container subiu e o Ingress entrega |
| http://app-postgres.localhost:8080 | `postgres` | Conexão e `SELECT 1` no PostgreSQL |
| http://app-mysql.localhost:8080 | `mysql` | Conexão e `SELECT 1` no MySQL |
| http://app-mongodb.localhost:8080 | `mongodb` | Conexão e `ping` no MongoDB |

A cada acesso a `/`, a app abre uma conexão com o banco, faz uma consulta mínima e fecha:

| Resultado | Tela | HTTP | O que vai para o log |
|---|---|---|---|
| Deu certo | Fundo **verde**: "Parabéns! Aplicação respondendo." e "Conexão com o banco de dados ... funcionando", com ambiente, versão e nome do pod | 200 | Uma linha `INFO` da requisição |
| Falhou | Fundo **vermelho**: "Ops! Não foi possível concluir sua solicitação. Tente novamente em alguns minutos..." e um **código de suporte** (ex.: `E18A1462`) | 503 | Uma linha `ERRO` em JSON com o mesmo código, o banco, o destino, o tipo e o detalhe do erro |

A tela de erro **não diz onde está o erro**: nada de nome do banco, host, porta, usuário, mensagem do driver ou *stack trace*, nem o nome do pod. Até o cabeçalho `Server` responde só `web`, sem versão de Python.

Outros endereços: `/healthz` (o processo está vivo; não olha o banco) e `/readyz` (olha o banco; usado no exercício 4).

### Por que esconder o erro do usuário?

- **Segurança:** uma mensagem como `Access denied for user 'app'@'10.42.0.155'` ou `connection to server at "postgres.bancos.svc" port 5432 failed` entrega ao atacante o tipo e a versão do banco, nomes internos, IPs e usuários. A OWASP trata isso como *Improper Error Handling* (CWE-209). Em cliente bancário, um pentest reprova isso.
- **Experiência:** o usuário não sabe o que é `OperationalError`. Ele precisa saber só que não é culpa dele, se deve tentar de novo e o que informar ao suporte.
- **Operação:** o **código de suporte** liga a tela ao log. O N1 recebe o código, e o N2/SRE acha a causa em segundos com `grep` (ou no Loki, Graylog ou CloudWatch). Em produção, o mesmo papel é do *correlation ID* ou *trace ID* (OpenTelemetry, seção 12 do plano).

## Subir

```bash
cd gitops-lab

# 1. Build da imagem (2 estágios: instala os drivers dos bancos e copia só o necessário)
cd labs/app-status/app
docker build -t app-status:1.0 --build-arg APP_VERSAO=1.0 .
#    Na rede da empresa (proxy + inspeção TLS), passe o proxy e a CA como build secret:
#    docker build -t app-status:1.0 --build-arg APP_VERSAO=1.0 --build-arg HTTPS_PROXY="$HTTPS_PROXY" \
#      --secret id=ca,src=/etc/ssl/certs/ca-certificates.crt .
cd ../../..

# 2. Leva a imagem para dentro do cluster (sem registry)
k3d image import app-status:1.0 -c gitops-lab

# 3. Namespace + as 4 variantes
kubectl apply -k labs/app-status/k8s/todas
kubectl -n apps-teste get deploy,svc,ingress
```

Abra os quatro endereços no navegador: os quatro devem ficar verdes. Pelo terminal:

```bash
for h in app-ok app-postgres app-mysql app-mongodb; do
  curl -s -o /dev/null -w "%{http_code} $h\n" http://$h.localhost:8080/
done
```

Memória: cerca de 30 a 50 MB por variante, mais os bancos do módulo 11 (~1 GB).

## Como o Kustomize monta as variantes

Mesma ideia do seu `kustomize-env-demo` (base + overlays por ambiente), com quatro recursos a mais:

| Recurso no overlay | O que faz aqui |
|---|---|
| `namePrefix: postgres-` | Os objetos viram `postgres-app-status`, e o Kustomize corrige sozinho as referências (o Ingress aponta para o Service certo) |
| `labels` com `includeSelectors: true` | Põe `variante: postgres` também nos *selectors*. Sem isso, os 4 Services no mesmo namespace pegariam os pods uns dos outros |
| `configMapGenerator` com `behavior: merge` | Herda da base `APP_NOME`, `AMBIENTE` e `BANCO=nenhum` e troca só o que muda (`BANCO`, `DB_HOST`, `DB_PORTA`, `DB_NOME`) |
| `secretGenerator` | Gera o Secret `app-db` com usuário e senha. O nome ganha um **hash do conteúdo** (`app-db-c7977t7hc4`): mudou a senha, muda o nome, o Deployment muda e os pods reiniciam sozinhos |

```bash
kubectl kustomize labs/app-status/k8s/overlays/postgres | less   # veja o YAML final
diff <(kubectl kustomize labs/app-status/k8s/overlays/mysql) <(kubectl kustomize labs/app-status/k8s/overlays/mongodb)
```

> **Senha no Git?** Aqui sim, porque é laboratório. Em projeto real, o `secretGenerator` lê de um arquivo fora do Git, ou o Secret vem do cofre (Vault com CSI, módulo 9; External Secrets com AWS Secrets Manager).

## Exercícios: quebre a integração

Em todos: veja a tela vermelha no navegador, anote o código e ache a causa no log.

```bash
# Acha a linha do log pelo código que o usuário informou
kubectl -n apps-teste logs deploy/postgres-app-status | grep <CODIGO> | jq .
```

### 1. Banco fora do ar

```bash
kubectl -n bancos scale statefulset postgres --replicas=0
```

Acesse http://app-postgres.localhost:8080: tela vermelha, HTTP 503. O pod da app **continua** `1/1 Running`, porque a app está viva e quem caiu foi a dependência. No log: `ConnectionTimeout` ou `OperationalError`, com o destino `postgres.bancos.svc.cluster.local:5432`.

Volte com `--replicas=1` e, quando o banco ficar pronto, a tela fica verde de novo, sem reiniciar a app.

### 2. Senha errada

```bash
kubectl -n apps-teste set env deploy/mysql-app-status DB_SENHA=senha-errada
```

A variável definida direto no Deployment vale mais que a do `envFrom` (Secret). Espere o *rollout* e acesse: tela vermelha. No log: `(1045, "Access denied for user 'app'@'10.42.x.x' (using password: YES)")`, justamente o tipo de detalhe que **não** pode ir para a tela.

Desfaça com `kubectl -n apps-teste set env deploy/mysql-app-status DB_SENHA-` (o `-` no final remove a variável).

### 3. Rede bloqueada (NetworkPolicy)

```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: { name: bloqueia-tudo, namespace: bancos }
spec:
  podSelector: { matchLabels: { app: postgres } }
  policyTypes: [Ingress]   # sem regras de entrada = ninguém entra
EOF
```

O banco está no ar, mas a app não chega nele. No log: `Connection refused`. Esse é o caso clássico de "funciona no pod do banco e não funciona na app": o problema está entre os dois (firewall, Security Group, NetworkPolicy). Desafio: escreva uma NetworkPolicy que libere **só** o namespace `apps-teste` na porta 5432. Para limpar: `kubectl -n bancos delete networkpolicy bloqueia-tudo`.

### 4. Readiness que depende do banco (o erro de desenho)

As probes da app olham `/healthz`, que não depende do banco. Veja o que acontece se a readiness olhar `/readyz`, que depende:

```bash
kubectl -n apps-teste patch deploy postgres-app-status --type=json \
  -p='[{"op":"replace","path":"/spec/template/spec/containers/0/readinessProbe/httpGet/path","value":"/readyz"}]'
kubectl -n bancos scale statefulset postgres --replicas=0
kubectl -n apps-teste get pods -l variante=postgres -w      # o pod fica 0/1
curl -i http://app-postgres.localhost:8080/                  # 503 "no available server", do Traefik
```

Com o banco fora, o pod sai do Service (EndpointSlice vazio, [F9](fundamentos/F9-endpoint.md)) e o usuário passa a ver o 503 cru do Ingress, sem tela amigável nem código de suporte. E se as **10 réplicas** dependessem do mesmo banco, todas sairiam juntas: uma dependência derruba a app inteira (falha em cascata). Regra prática:

| Probe | Deve verificar | Não deve verificar |
|---|---|---|
| **Liveness** | O processo responde (senão: reiniciar) | Banco, APIs externas: reiniciar a app não conserta o banco |
| **Readiness** | A app consegue atender (aqueceu, carregou config) | Dependências compartilhadas por todas as réplicas |
| **Monitoramento** (Prometheus, *synthetic*) | A jornada completa, com banco | — |

Desfaça: `kubectl apply -k labs/app-status/k8s/overlays/postgres` e `kubectl -n bancos scale statefulset postgres --replicas=1`.

### 5. Para pensar

1. Mude `DB_HOST` no `configMapGenerator` do overlay `mongodb` para `mongo-errado.bancos.svc.cluster.local` e aplique. Qual erro aparece no log? (Dica: DNS.) Por que o nome do ConfigMap mudou?
2. Escale `ok-app-status` para 3 réplicas e recarregue a página várias vezes: o nome do pod no rodapé muda (balanceamento do Service).
3. Por que o log é uma linha JSON e não texto livre? Num coletor como Loki, Graylog ou CloudWatch, os campos viram filtros. No Loki (seção 12 do plano), por exemplo, `{namespace="apps-teste"} | json | nivel="ERRO"` traz todos os erros de banco. Junte com o [módulo 8](08-troubleshooting.md): qual seria o seu passo a passo quando o N1 abrir um chamado com um código de suporte?

## Limpar

```bash
kubectl delete -k labs/app-status/k8s/todas
```

## Arquivos

| Arquivo | Para quê |
|---|---|
| `labs/app-status/app/app.py` | A app (Python, sem framework): telas, `/healthz`, `/readyz`, log JSON com código de suporte |
| `labs/app-status/app/Dockerfile` | Multi-stage, usuário sem root, `HEALTHCHECK`, CA corporativa como *build secret* |
| `labs/app-status/app/requirements.txt` | Drivers: `psycopg` (PostgreSQL), `PyMySQL[rsa]` (MySQL 8 precisa do `cryptography`), `pymongo` |
| `labs/app-status/k8s/base/` | Deployment (probes, `securityContext`, `envFrom`), Service, Ingress, ConfigMap base |
| `labs/app-status/k8s/overlays/` | `sem-banco`, `postgres`, `mysql`, `mongodb` |
| `labs/app-status/k8s/todas/` | Namespace + as 4 variantes de uma vez |
