# Módulo 6 — HTTP, payload, CORS e CSP na prática

**Objetivo:** gerar cada erro HTTP de propósito e ver os cabeçalhos de segurança funcionando.

A app de exemplo (podinfo) tem endpoints feitos para estudo:

| Endpoint | O que faz |
|---|---|
| `/api/info` | Informações do pod em JSON |
| `/status/<código>` | Responde com o código HTTP que você pedir |
| `/delay/<segundos>` | Demora para responder |
| `/headers` | Devolve os cabeçalhos que chegaram ao pod |
| `/api/echo` | Devolve o payload que você enviar |

## 1. Códigos HTTP

```bash
curl -i http://helm-dev.localhost:8080/api/info        # 200 OK
curl -i http://helm-dev.localhost:8080/status/401      # 401: falta autenticação
curl -i http://helm-dev.localhost:8080/status/403      # 403: autenticado, sem permissão
curl -i http://helm-dev.localhost:8080/nao-existe      # 404: rota inexistente
curl -i http://helm-dev.localhost:8080/status/500      # 500: erro da aplicação
curl -i http://nao-existe.localhost:8080/              # 404 do Traefik: nenhum Ingress com esse host
```

**Produza um 503 "de verdade"** (sem pods para atender):

```bash
argocd app set web-helm-dev --sync-policy none          # pausa o GitOps nesta app
kubectl -n web-helm-dev scale deploy web-helm-dev --replicas=0
curl -i http://helm-dev.localhost:8080/                 # 503: o Service não tem nenhum pod
argocd app set web-helm-dev --sync-policy automated --self-heal --auto-prune   # o Argo CD restaura
```

**Produza um 504 (timeout):** peça uma resposta lenta com limite curto do lado do cliente:

```bash
curl -i --max-time 2 http://helm-dev.localhost:8080/delay/5   # o cliente desiste: "Operation timed out"
```

Num load balancer real (ALB, Traefik, Nginx) com timeout de 2 s, o cliente receberia **504 Gateway Timeout**.

**Erros intermitentes (SRE):** em `values-dev.yaml` coloque `app.randomError: true`, push, e rode:

```bash
for i in $(seq 1 30); do curl -s -o /dev/null -w "%{http_code}\n" http://helm-dev.localhost:8080/; done | sort | uniq -c
```

Cerca de 1/3 falha. Se o SLO fosse 99,9% de sucesso, quanto do error budget teria sido gasto? Volte para `false` depois.

## 2. Payload

```bash
curl -i -X POST http://helm-dev.localhost:8080/api/echo \
  -H 'Content-Type: application/json' \
  -d '{"usuario": "joao", "valor": 100}'
```

O corpo (`-d`) é o **payload**: o dado que realmente interessa, aquilo que a aplicação vai usar. As linhas `-H` são os **cabeçalhos**, metadados que só servem para entregar o payload (formato, autenticação, tamanho). Com `-i` o curl mostra a resposta separada do mesmo jeito: primeiro os cabeçalhos, depois uma linha em branco, depois o payload de volta.

Teste os limites:

- Mande um JSON quebrado (tire uma aspa) e veja o código de erro: payload errado é problema do **cliente** (4xx).
- Repare que o `Content-Length` da resposta é o tamanho do payload em bytes, não da mensagem inteira.

## 3. CSP (Content Security Policy)

PRD tem cabeçalhos de segurança injetados pelo Traefik (Middleware). Compare:

```bash
curl -sI http://helm-dev.localhost:8080/ | grep -iE 'content-security|x-frame|nosniff'   # nada
curl -sI http://helm-prd.localhost:8080/ | grep -iE 'content-security|x-frame|nosniff'   # 3 cabeçalhos
```

**Quebre a página de propósito:** em `values-prd.yaml`, dentro de `securityHeaders:`, adicione:

```yaml
  contentSecurityPolicy: "default-src 'self'"
```

Push e abra http://helm-prd.localhost:8080 com o DevTools aberto (F12 → *Console*). A página fica sem estilo e sem conteúdo: o navegador bloqueou os scripts do `cdn.jsdelivr.net` e as fontes do Google, e o console diz *"Refused to load the script... because it violates the following Content Security Policy directive"*. Remova a linha (ou `git revert`) e tudo volta.

**Lição:** CSP mal feita derruba o site, e o erro só aparece no navegador. Sempre teste com o DevTools aberto.

## 4. CORS

1. Abra http://helm-dev.localhost:8080, F12 → *Console*, e rode:
   ```js
   fetch('http://helm-prd.localhost:8080/api/info').then(r => r.json()).then(console.log)
   ```
   Erro: *"blocked by CORS policy: No 'Access-Control-Allow-Origin' header"*. O site DEV (uma origem) tentou ler a API do PRD (outra origem) e o navegador bloqueou.
2. Libere a origem DEV em `values-prd.yaml`:
   ```yaml
   securityHeaders:
     enabled: true
     corsAllowOrigins:
       - http://helm-dev.localhost:8080
   ```
3. Push, espere sincronizar, rode o `fetch` de novo: agora funciona.

**Lição:** CORS se corrige **no servidor que recebe a chamada** (aqui, o Ingress do PRD), nunca no navegador. E `curl` ignora CORS: CORS é uma regra do navegador.
