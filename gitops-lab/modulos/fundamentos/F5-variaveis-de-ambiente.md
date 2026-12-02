# F5 — Variáveis de ambiente

**Objetivo:** entender como a mesma aplicação (a mesma imagem) se comporta diferente em DEV e PRD sem mudar uma linha de código.

## O que é

Uma variável de ambiente é um par `NOME=valor` que o sistema operacional entrega a cada programa quando ele inicia. O programa lê e se configura. Você já usa: `PATH` (onde procurar executáveis), `HOME`/`USERPROFILE` (pasta do usuário), `TEMP`.

**Por que isso é central em DevOps:** a regra de ouro (*12-Factor App*) é **"construa uma vez, configure por ambiente"**. A imagem é a mesma em DEV e PRD; o que muda são as variáveis: endereço do banco, nível de log, cor da página, URL de API.

## Onde as variáveis aparecem

| Lugar | Como definir | Como ler |
|---|---|---|
| Terminal Linux (só nesta sessão) | `export AMBIENTE=DEV` | `echo "$AMBIENTE"`, `env`, `printenv AMBIENTE` |
| Só para um comando | `AMBIENTE=DEV ./script.sh` | — |
| Permanente no Linux | linha `export ...` no `~/.bashrc` ou `~/.zshrc` | — |
| PowerShell (sessão) | `$env:AMBIENTE = "DEV"` | `$env:AMBIENTE`, `Get-ChildItem env:` |
| Permanente no Windows | `[Environment]::SetEnvironmentVariable("AMBIENTE","DEV","User")` | — |
| Arquivo `.env` | `AMBIENTE=DEV` (uma por linha) | `set -a; source .env; set +a` |
| Dockerfile | `ENV AMBIENTE=LOCAL` (valor padrão da imagem) | — |
| `docker run` | `-e AMBIENTE=DEV` ou `--env-file .env` | `docker exec <id> env` |
| Kubernetes | `env:` no Deployment, ou `envFrom:` ConfigMap/Secret | `kubectl exec ... -- env` |
| Pipeline (GitHub Actions, Bamboo) | Variáveis e *secrets* do projeto | `$NOME` no script |

## Exercícios

**1. No terminal** (Bash):

```bash
echo "$HOME" ; echo "$PATH" | tr ':' '\n'      # cada pasta onde o Linux procura comandos
export AMBIENTE=DEV
bash -c 'echo "o processo filho vê: $AMBIENTE"'   # export = herdado pelos filhos
NOME_TEMP=oi bash -c 'echo $NOME_TEMP'          # só para aquele comando
echo "e aqui fora: ${NOME_TEMP:-vazio}"
```

O mesmo no PowerShell:

```powershell
$env:AMBIENTE = "DEV"
pwsh -c 'Write-Host "o processo filho vê: $env:AMBIENTE"'
Get-ChildItem env: | Sort-Object Name | Select-Object -First 10
```

**2. Uma variável muda o comportamento de um script.** O `exemplos/verificar-urls.sh` lê `TIMEOUT`:

```bash
TIMEOUT=1 bash exemplos/verificar-urls.sh
```

**3. Container: mesma imagem, ambientes diferentes** (faça o módulo F6 antes para ter a imagem `site-estudo:1.0`):

```bash
docker run -d --name dev -p 8081:80 -e AMBIENTE=DEV -e COR_FUNDO="#1565c0" site-estudo:1.0
docker run -d --name prd -p 8082:80 -e AMBIENTE=PRD -e COR_FUNDO="#2e7d32" -e MENSAGEM="Produção" site-estudo:1.0
docker exec prd env | sort
docker rm -f dev prd
```

Abra http://localhost:8081 e http://localhost:8082: **mesma imagem**, duas aplicações diferentes.

**4. No lab GitOps:** abra `charts/web-app/templates/deployment.yaml` e encontre `PODINFO_UI_COLOR`. A cor que você muda em `values-dev.yaml` vira uma variável de ambiente do container. Confira:

```bash
kubectl -n web-helm-dev exec deploy/web-helm-dev -- env | grep PODINFO
```

**5. ConfigMap e Secret** (cluster ligado e imagem do F6 importada):

```bash
kubectl apply -f app-site/k8s/site-estudo.yaml
kubectl -n site-estudo exec deploy/site-estudo -- env | grep -E 'AMBIENTE|COR|TOKEN'
kubectl -n site-estudo get secret site-estudo-secret -o jsonpath='{.data.TOKEN_API}' | base64 -d; echo
```

O último comando revela o "segredo": **base64 não é criptografia**. Agora mude `COR_FUNDO` no ConfigMap, aplique de novo e reinicie os pods:

```bash
kubectl -n site-estudo rollout restart deploy/site-estudo
```

Variável de ambiente só é lida quando o processo **inicia**; por isso o restart.

## Segurança

- Senhas e tokens **nunca** no Git, nem no Dockerfile (`ENV SENHA=...` fica gravado na imagem para sempre).
- No `.gitignore` do seu repositório já existem `.env` e `.env.*`: arquivos de variáveis locais não vão para o Git.
- Em produção: cofre de segredos (AWS Secrets Manager, HashiCorp Vault, CyberArk) com **rotação de senhas**, injetados como variáveis no momento da execução.
