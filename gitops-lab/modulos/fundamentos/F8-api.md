# F8 — API

**Objetivo:** entender o que é uma API, ler a documentação de uma e chamá-la com `curl` e PowerShell, incluindo autenticação com token.

## O que é

**API** (*Application Programming Interface*) é a "porta de serviço" de um sistema: um jeito combinado de um programa pedir coisas a outro. Quando o Bamboo avisa o Argo CD, quando o monitoramento abre um chamado sozinho, quando o `kubectl` cria um pod, tudo isso é chamada de API.

A maioria das APIs modernas é **REST sobre HTTP**, com **JSON** (módulo F2). Analogia: um balcão de atendimento com formulários padronizados. Você entrega o formulário certo (requisição), no guichê certo (endpoint), e recebe uma resposta com um código de status (módulo 6).

## Anatomia de uma chamada

```text
POST https://api.exemplo.com/v1/chamados?prioridade=alta     <- MÉTODO + URL (endpoint + parâmetros)
Authorization: Bearer eyJhbGciOi...                          <- CABEÇALHOS (quem sou, formato)
Content-Type: application/json

{"titulo": "Servidor fora", "servidor": "srv-web-01"}       <- CORPO (payload)

HTTP/1.1 201 Created                                         <- RESPOSTA: código de status
{"id": 4521, "status": "aberto"}                             <-          + corpo JSON
```

## Os métodos (verbos)

| Método | Para quê | Exemplo |
|---|---|---|
| `GET` | Ler | Listar pods, consultar um chamado |
| `POST` | Criar | Abrir um chamado, gerar um token |
| `PUT` | Substituir por inteiro | Reescrever uma configuração |
| `PATCH` | Alterar uma parte | Mudar só o status do chamado |
| `DELETE` | Apagar | Remover um recurso |

## Autenticação: como a API sabe quem você é

| Tipo | Como vai na requisição | Onde você vai ver |
|---|---|---|
| Nenhuma | — | APIs públicas (com limite de uso) |
| API key | Cabeçalho tipo `X-API-Key: abc123` | Serviços SaaS, APIs internas simples |
| Basic | `Authorization: Basic <usuário:senha em base64>` | Sistemas legados, Jira/Bitbucket com token |
| **Bearer token** | `Authorization: Bearer <token>` | Kubernetes, Argo CD, GitHub, Azure DevOps |
| OAuth2 / OpenID Connect | Você obtém o Bearer token num servidor de identidade | **Keycloak**, Azure AD (Entra ID) |

Um **JWT** é um formato comum de Bearer token: três partes em base64 separadas por ponto, com quem é você, quem emitiu e **quando expira**.

## Documentação: OpenAPI (Swagger)

APIs sérias publicam um contrato **OpenAPI** (antigo Swagger): a lista de endpoints, parâmetros e respostas. Muitas vêm com uma página interativa onde dá para testar.

## Exercícios (cluster ligado)

**1. Leia a documentação de uma API.** Abra http://helm-dev.localhost:8080/swagger/index.html. É a documentação interativa do podinfo. Expanda `GET /api/info` e clique em *Try it out*.

**2. Veja uma chamada inteira com `-v`:**

```bash
curl -v http://helm-dev.localhost:8080/api/info
```

As linhas com `>` são o que você enviou (método, URL, cabeçalhos); as com `<` são a resposta (status, cabeçalhos). Depois o corpo em JSON.

**3. Autenticação com token (JWT) e expiração:**

```bash
# Sem token: 401
curl -i http://helm-dev.localhost:8080/token/validate

# Gera um token (válido por 1 minuto)
TOKEN=$(curl -s -X POST -d 'aleon' http://helm-dev.localhost:8080/token | jq -r .token)
echo "$TOKEN" | cut -d. -f2 | tr '_-' '/+' | base64 -d 2>/dev/null; echo   # o "miolo" do JWT: usuário e expiração

# Com token: 200
curl -s -H "Authorization: Bearer $TOKEN" http://helm-dev.localhost:8080/token/validate | jq .

# Espere 70 segundos e repita: 401 de novo, porque o token expirou
```

O mesmo no PowerShell:

```powershell
$token = (Invoke-RestMethod -Method Post -Uri http://helm-dev.localhost:8080/token -Body 'aleon').token
Invoke-RestMethod -Uri http://helm-dev.localhost:8080/token/validate -Headers @{ Authorization = "Bearer $token" }
```

**4. CRUD numa API de verdade: a do Kubernetes.** O `kubectl` é só um cliente da API do Kubernetes. Fale com ela diretamente:

```bash
kubectl proxy --port=8001 &            # abre um túnel autenticado para a API em localhost:8001
API=http://localhost:8001/api/v1/namespaces/default/configmaps

# POST = criar
curl -s -X POST $API -H 'Content-Type: application/json' \
  -d '{"metadata":{"name":"teste-api"},"data":{"ambiente":"DEV"}}' | jq .metadata.name

# GET = ler
curl -s $API/teste-api | jq .data

# PATCH = alterar só um campo
curl -s -X PATCH $API/teste-api -H 'Content-Type: application/merge-patch+json' \
  -d '{"data":{"ambiente":"PRD"}}' | jq .data

# DELETE = apagar
curl -s -X DELETE $API/teste-api | jq .status
kill %1                                 # fecha o kubectl proxy
```

Confira com `kubectl get configmap teste-api` entre os passos. Tudo que o `kubectl` faz, ele faz assim.

**5. A API do Argo CD (login e Bearer token):**

```bash
SENHA=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)
ARGO_TOKEN=$(curl -s http://argocd.localhost:8080/api/v1/session \
  -d "{\"username\":\"admin\",\"password\":\"$SENHA\"}" | jq -r .token)
curl -s -H "Authorization: Bearer $ARGO_TOKEN" http://argocd.localhost:8080/api/v1/applications \
  | jq -r '.items[] | "\(.metadata.name): \(.status.sync.status) / \(.status.health.status)"'
```

É assim que ferramentas como o Bamboo, o Backstage ou um bot de chat consultam e disparam deploys no Argo CD.

**6. API pública e limite de uso (rate limit):**

```bash
curl -s https://api.github.com/repos/aleknots/kubernetes | jq '{nome: .full_name, estrelas: .stargazers_count, atualizado: .pushed_at}'
curl -sI https://api.github.com/repos/aleknots/kubernetes | grep -i x-ratelimit
```

Sem autenticação, o GitHub permite poucas chamadas por hora (veja `x-ratelimit-remaining`). Estourou? Resposta `403` ou `429`.

## Para fixar

- API = contrato entre sistemas: método + URL + cabeçalhos + corpo → status + corpo.
- O token vai no cabeçalho `Authorization: Bearer ...` e **expira**.
- Antes de integrar com qualquer sistema (Jira, Azure DevOps, AWS), procure a documentação OpenAPI dele.
- Um **API Gateway** (como o Kong dos seus outros labs) fica na frente das APIs cuidando de autenticação, limite de uso e roteamento.
