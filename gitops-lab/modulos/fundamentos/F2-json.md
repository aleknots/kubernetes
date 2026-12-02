# F2 — JSON

**Objetivo:** entender JSON, o formato em que APIs, ferramentas de nuvem (AWS CLI, Azure CLI) e o próprio Kubernetes conversam.

## O que é

JSON também descreve dados estruturados, como o YAML, mas com chaves `{}`, colchetes `[]` e aspas. É mais "verboso" para humanos e mais fácil para programas.

```json
{
  "nome": "srv-ad-01",
  "cpu": 4,
  "em_producao": true,
  "ips": ["10.10.1.10", "10.10.1.11"],
  "rede": { "vlan": 10 }
}
```

## YAML x JSON

| | YAML | JSON |
|---|---|---|
| Estrutura | Indentação | `{ }` e `[ ]` |
| Texto | Aspas opcionais | Aspas **duplas** obrigatórias |
| Comentários | `# sim` | **Não existem** |
| Vírgula no fim do último item | Não se aplica | **Proibida** (erro clássico) |
| Uso típico | Arquivos que humanos editam (K8s, Ansible, CI) | APIs, respostas de comandos, payloads |

Curiosidade: todo JSON válido também é YAML válido. O Kubernetes aceita os dois formatos.

## Exercícios (na pasta `gitops-lab`)

**1. Mesmos dados, dois formatos.** Abra lado a lado `exemplos/servidores.yaml` e `exemplos/servidores.json`. Os dados são idênticos. Prove:

```bash
yq -o=json '.' exemplos/servidores.yaml     # converte YAML -> JSON
```

**2. Consulte com `jq`.** O jq lê um JSON e devolve só o pedaço que você pediu, como um filtro de Excel. No filtro, `.` é o documento inteiro, `.servidores` é um campo, `[]` percorre todos os itens de uma lista e `select(...)` fica só com os que atendem à condição. O que é cada ferramenta de terminal, com comparações: [ferramentas de linha de comando](https://github.com/aleknots/infra-lab/blob/main/docs/00-ferramentas-do-zero.md#9-ferramentas-de-linha-de-comando).

```bash
jq '.servidores[].nome' exemplos/servidores.json
jq '.servidores[] | select(.em_producao == false) | .nome' exemplos/servidores.json
jq '[.servidores[].memoria_gb] | add' exemplos/servidores.json        # soma da memória
jq -r '.servidores[] | "\(.nome) -> \(.ips | join(", "))"' exemplos/servidores.json
```

**3. JSON de uma API real** (cluster ligado):

```bash
curl -s http://helm-dev.localhost:8080/api/info | jq .
curl -s http://helm-dev.localhost:8080/api/info | jq -r '.hostname'
```

`/api/info` devolve um JSON. É assim que um sistema conversa com outro: API + JSON.

**4. O Kubernetes por dentro é JSON.**

```bash
kubectl -n web-helm-dev get deploy web-helm-dev -o json | jq '.spec.replicas'
kubectl get pods -A -o json | jq -r '.items[] | "\(.metadata.namespace)/\(.metadata.name) \(.status.phase)"'
argocd app list -o json | jq -r '.[] | "\(.metadata.name): \(.status.sync.status)"'
```

**5. Payload.** Payload é o dado útil de uma mensagem, sem os metadados (cabeçalhos, endereço, autenticação) que só servem para transportá-lo. Numa API ele quase sempre é um JSON. Envie um e veja a resposta (o servidor devolve o que recebeu):

```bash
curl -s -X POST http://helm-dev.localhost:8080/api/echo \
  -H 'Content-Type: application/json' \
  -d '{"usuario": "joao", "valor": 100}'
```

**6. Quebre de propósito.** Edite uma cópia de `servidores.json`, coloque uma vírgula depois do último item de uma lista e rode `jq . arquivo.json`. Leia o erro.

## Para fixar

- APIs falam JSON; humanos editam YAML; `yq` e `jq` convertem e consultam os dois.
- JSON não aceita comentário nem vírgula sobrando.
- `-o json | jq` é o jeito mais rápido de extrair qualquer informação do `kubectl`, `aws` ou `az`.
