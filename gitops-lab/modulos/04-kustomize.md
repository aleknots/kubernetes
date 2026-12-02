# Módulo 4 — Kustomize (e Helm x Kustomize)

**Objetivo:** fazer a mesma coisa do módulo 3 sem templates, e decidir quando usar cada um.

## O que é

Kustomize usa YAML puro. Você tem uma **base** e, por ambiente, um **overlay** com "remendos" (patches). Já vem dentro do `kubectl`.

```text
kustomize/web-app/
├── base/                         # YAML comum, sem variáveis
│   ├── kustomization.yaml
│   ├── deployment.yaml
│   ├── service.yaml
│   └── ingress.yaml
└── overlays/
    ├── dev/                      # patch de env + patch JSON do host
    └── prd/                      # réplicas, patches e um Middleware extra
```

## Exercícios

**1. Renderize**

```bash
kubectl kustomize kustomize/web-app/overlays/dev
kubectl kustomize kustomize/web-app/overlays/prd
```

**2. Compare os três tipos de mudança usados no lab**

| Onde | Técnica | Quando usar |
|---|---|---|
| `overlays/*/patch-deployment.yaml` | *Strategic merge patch*: escreve só o trecho que muda | Mudanças "naturais" (env, recursos, imagem) |
| `patch:` com `op: replace` | *JSON 6902 patch*: operação num caminho exato | Itens de lista, valores profundos |
| `replicas:` no `kustomization.yaml` | Atalho embutido | Réplicas, imagens (`images:`), namespace |

**3. Mude só DEV**

Edite `overlays/dev/patch-deployment.yaml` (mensagem e cor), commit e push. Confira que http://kust-prd.localhost:8080 **não mudou**. Isolamento de ambientes.

**4. Troque a imagem só em PRD com o atalho `images:`**

Adicione em `overlays/prd/kustomization.yaml`:

```yaml
images:
  - name: ghcr.io/stefanprodan/podinfo
    newTag: "6.16.0"
```

Push, e em http://kust-prd.localhost:8080 a versão exibida muda. Depois remova (ou `git revert`).

## Helm x Kustomize, lado a lado neste lab

| Pergunta | Helm (`charts/web-app`) | Kustomize (`kustomize/web-app`) |
|---|---|---|
| Como varia por ambiente? | Arquivo de valores | Patches no overlay |
| Precisa aprender template? | Sim (Go template) | Não, é YAML puro |
| Recurso só em PRD | `{{- if .Values.securityHeaders.enabled }}` | Listar o arquivo extra no overlay |
| Distribuir para outras equipes | Excelente (versão, repositório de charts) | Fraco |
| Ler o que vai ser aplicado | `helm template` | `kubectl kustomize` |
| Melhor para | Software de terceiros, apps parametrizáveis | Ajustes por ambiente da sua própria app |

**Na prática dá para combinar:** o Kustomize consegue usar um chart Helm como base (`helmCharts:`) e aplicar patches por cima.
