# F3 — Script Bash

**Objetivo:** ler e escrever scripts Bash simples, porque todo pipeline, container e servidor Linux usa Bash.

## O que é

Bash é o shell padrão do Linux: o programa que interpreta os comandos que você digita. Um **script** é só uma lista desses comandos num arquivo, com um pouco de lógica (se, repetir, funções). Pense no `.bat` ou `.cmd` do Windows, só que bem mais poderoso.

## Anatomia de um script (use `exemplos/verificar-urls.sh` como referência)

```bash
#!/usr/bin/env bash          # 1. "shebang": diz qual interpretador roda o arquivo
set -euo pipefail            # 2. modo estrito: para no primeiro erro

TIMEOUT="${TIMEOUT:-5}"      # 3. variável com valor padrão (ou vinda do ambiente)
ARQUIVO="${1:-urls.json}"    #    $1 = primeiro argumento do script

verde() { printf '\033[32m%s\033[0m' "$*"; }   # 4. função

if [[ ! -f "$ARQUIVO" ]]; then                  # 5. condição
  echo "Arquivo não encontrado" >&2             #    >&2 = mensagem de erro
  exit 2                                        # 6. código de saída
fi

for i in 1 2 3; do echo "item $i"; done         # 7. repetição
```

## Cola rápida

| Quero... | Bash |
|---|---|
| Variável | `nome="DEV"` (sem espaço no `=`) e uso com `"$nome"` |
| Resultado de um comando | `agora="$(date +%H:%M)"` |
| Argumentos do script | `$1`, `$2`; todos: `"$@"`; quantos: `$#` |
| Se arquivo existe | `if [[ -f arquivo ]]; then ...; fi` |
| Comparar texto / número | `[[ "$a" == "$b" ]]` / `(( a > 5 ))` |
| Repetir | `for x in a b c; do ...; done` |
| Ler linhas | `while read -r linha; do ...; done < arquivo` |
| Código de saída do último comando | `$?` (0 = sucesso; qualquer outro = falha) |
| Encadear | `cmd1 && cmd2` (só se o 1 deu certo); `cmd1 \|\| cmd2` (se falhou) |
| Pipe | `cmd1 \| cmd2` (saída de um vira entrada do outro) |

## Exercícios (na pasta `gitops-lab`)

**1. Rode o script de exemplo** (cluster ligado):

```bash
bash exemplos/verificar-urls.sh
echo "código de saída: $?"
```

Agora pare o cluster (`k3d cluster stop gitops-lab`), rode de novo e veja o código mudar para `1`. É esse número que um pipeline (Bamboo, GitHub Actions) ou um monitoramento lê para saber se deu certo.

**2. Leia os scripts do lab.** Abra `scripts/01-criar-cluster.sh` e identifique: shebang, `set -euo pipefail`, uma variável, um `if`, um laço `until`.

**3. Escreva seu primeiro script.** Crie `~/info-servidor.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
echo "Servidor: $(hostname)"
echo "Usuário:  $USER"
echo "Uptime:   $(uptime -p)"
echo "Memória livre: $(free -h | awk '/^Mem:/ {print $7}')"
echo "Disco /:  $(df -h / | awk 'NR==2 {print $5}') usado"
```

Rode com `bash ~/info-servidor.sh`. Depois torne executável e rode direto:

```bash
chmod +x ~/info-servidor.sh
~/info-servidor.sh
```

**4. Desafio.** Altere `info-servidor.sh` para receber um limite de disco como argumento (`$1`, padrão 80) e terminar com `exit 1` se o uso do disco passar dele. Dica: `uso=$(df / | awk 'NR==2 {print $5}' | tr -d '%')`.

**5. Valide.** Instale o `shellcheck` (`sudo apt install shellcheck`) e rode `shellcheck ~/info-servidor.sh`. Ele aponta erros comuns antes que virem incidente.

## Para fixar

- Sempre `set -euo pipefail` no topo.
- Sempre aspas em volta de variáveis: `"$var"`.
- O código de saída (`exit 0` / `exit 1`) é a "resposta" do script para quem o chamou.
