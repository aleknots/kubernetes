# F1 — YAML

**Objetivo:** ler e escrever YAML sem medo, porque 90% do trabalho em Kubernetes, Argo CD, Helm, Ansible e pipelines é YAML.

## O que é

YAML é um formato de texto para descrever **dados estruturados** de um jeito legível. Não é linguagem de programação: não executa nada, só descreve. Pense num arquivo `.ini` ou num registro do AD, só que com hierarquia.

## As 3 estruturas (é só isso)

```yaml
# 1. Chave: valor  (mapa / dicionário)
nome: srv-ad-01
cpu: 4

# 2. Lista: cada item começa com "- "
ips:
  - 10.10.1.10
  - 10.10.1.11

# 3. Aninhamento: a INDENTAÇÃO diz quem é filho de quem
servidor:
  nome: srv-ad-01
  rede:
    vlan: 10
    ips: [10.10.1.10, 10.10.1.11]   # lista em uma linha também vale
```

## Tipos de valor

| Escrito assim | Vira | Cuidado |
|---|---|---|
| `nome: DEV` | texto | — |
| `cpu: 4` | número | — |
| `ativo: true` | booleano | `yes`, `on`, `no` podem virar booleano em parsers antigos (YAML 1.1). Na dúvida, aspas. |
| `versao: 1.10` | número **1.1** | Versões sempre entre aspas: `"1.10"` |
| `porta: "8080"` | texto | Aspas forçam texto |
| `vazio: null` ou `vazio:` | nulo | — |
| `texto: \|` + linhas | texto de várias linhas | `\|` mantém as quebras; `>` junta tudo numa linha |

## As 4 regras que mais quebram YAML

1. **Só espaços, nunca TAB.** Configure o VS Code para inserir espaços.
2. **Indentação consistente** (o padrão é 2 espaços).
3. **Espaço depois dos dois-pontos:** `nome: DEV` (e não `nome:DEV`).
4. **Espaço depois do hífen:** `- item` (e não `-item`).

## Exercícios (na pasta `gitops-lab`)

**1. Leia um inventário.** Abra `exemplos/servidores.yaml` e responda: quantos servidores existem? Quais estão em produção? Qual tem dois IPs?

**2. Consulte com `yq`.** O yq é um programa de terminal que lê e **altera** arquivos YAML sem abrir um editor. Funciona como um "localizar e substituir" que entende a estrutura: `.servidores[].nome` quer dizer "o campo `nome` de cada item da lista `servidores`". É ele que, numa pipeline, escreve a versão nova da imagem no YAML (`yq -i '.image.tag = "1.4.2"' values.yaml`) para o Argo CD publicar. O que é cada ferramenta de terminal, com comparações: [ferramentas de linha de comando](https://github.com/aleknots/infra-lab/blob/main/docs/00-ferramentas-do-zero.md#9-ferramentas-de-linha-de-comando). Instale com `sudo snap install yq`:

```bash
yq '.servidores[].nome' exemplos/servidores.yaml
yq '.servidores[] | select(.em_producao) | .nome' exemplos/servidores.yaml
yq '.servidores[] | select(.cpu > 10) | .nome' exemplos/servidores.yaml
```

**3. Quebre de propósito e valide.** Copie o arquivo, troque 2 espaços por um TAB em alguma linha e rode:

```bash
cp exemplos/servidores.yaml /tmp/teste.yaml
yamllint /tmp/teste.yaml           # instale com: sudo apt install yamllint
```

Leia a mensagem: ela diz a linha e a coluna do problema.

**4. YAML válido, Kubernetes recusa.** Abra `exemplos/configmap-com-erro.yaml` e tente aplicar com o cluster ligado:

```bash
kubectl apply --dry-run=server -f exemplos/configmap-com-erro.yaml
```

O Kubernetes recusa porque `PORTA: 8080` é número e `DEBUG: true` é booleano, mas um ConfigMap só aceita texto. Corrija com aspas (`"8080"`, `"true"`) e tente de novo. Esse erro aparece **muito** na vida real.

**5. Leia um YAML de verdade.** Abra `argocd/apps/01-web-helm-dev.yaml` e desenhe num papel a árvore: `spec` → `source` → `helm` → `valueFiles`.

## Para fixar

- Indentação **é** a estrutura. Um espaço a mais muda o significado.
- Na dúvida sobre o tipo, use aspas.
- Antes de qualquer push: `yamllint`. O pipeline `yaml-lint.yml` do seu repositório faz isso automaticamente.
