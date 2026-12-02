# Módulo 3 — Helm

**Objetivo:** entender um chart por dentro e usar o mesmo chart em vários ambientes.

## O que é

Helm é o "gerenciador de pacotes" do Kubernetes, como um MSI com parâmetros. Um **chart** é uma pasta com:

```text
charts/web-app/
├── Chart.yaml           # nome e versão do pacote
├── values.yaml          # parâmetros padrão
├── values-dev.yaml      # só o que muda em DEV
├── values-prd.yaml      # só o que muda em PRD
└── templates/           # YAML com "lacunas" {{ .Values.xxx }}
    ├── _helpers.tpl     # funções reutilizáveis (nome, labels)
    ├── deployment.yaml
    ├── service.yaml
    ├── ingress.yaml
    ├── middleware.yaml  # só é criado se securityHeaders.enabled = true
    └── NOTES.txt        # mensagem exibida depois do helm install
```

O Argo CD faz o equivalente a `helm template` (renderiza) e aplica o resultado. Ele não usa `helm install`, por isso `helm list` não mostra as apps gerenciadas pelo Argo CD.

## Exercícios

**1. Renderize sem instalar** (na pasta `gitops-lab`)

```bash
helm template web-helm-dev charts/web-app -f charts/web-app/values-dev.yaml
helm template web-helm-prd charts/web-app -f charts/web-app/values-prd.yaml
```

Compare as duas saídas: PRD tem `replicas: 2` e um recurso `Middleware` a mais. Mesmo chart, valores diferentes.

**2. Valide o chart**

```bash
helm lint charts/web-app -f charts/web-app/values-prd.yaml
```

O mesmo comando roda no GitHub Actions a cada push (`.github/workflows/gitops-lab-validate.yml`). Isso é a parte "CI" que vem antes do "CD" do Argo CD.

**3. Adicione um parâmetro novo ao chart**

Objetivo: permitir mudar o nível de log (`--level=info`) por ambiente.

1. Em `values.yaml`, dentro de `app:`, adicione `logLevel: info`.
2. Em `templates/deployment.yaml`, troque `- --level=info` por `- --level={{ .Values.app.logLevel }}`.
3. Em `values-dev.yaml`, coloque `logLevel: debug` dentro de `app:`.
4. Suba `version` no `Chart.yaml` para `0.2.0`.
5. Rode `helm template` e confira; depois commit e push.
6. Veja os logs mais detalhados: `kubectl -n web-helm-dev logs deploy/web-helm-dev`.

**4. Chart de terceiros: o KEDA**

Abra `argocd/apps/00-keda.yaml`. O chart do KEDA não está no nosso Git: a Application aponta para o repositório Helm oficial e só passa valores. Para ver todos os parâmetros possíveis:

```bash
helm repo add kedacore https://kedacore.github.io/charts
helm show values kedacore/keda --version 2.21.0 | less
```

É assim que instalamos Prometheus, Nginx, cert-manager etc. no mundo real: chart de terceiros + nossos valores no Git.

## Pontos de atenção do Helm

- Erro de indentação nos templates é o problema mais comum. `nindent` e `toYaml` existem para isso.
- `helm template` e `helm lint` antes de todo push evitam 90% dos problemas.
- Muita lógica (`if`, `range`) deixa o chart difícil de ler. Esse é o principal argumento de quem prefere Kustomize.
