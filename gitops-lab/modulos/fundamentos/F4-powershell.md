# F4 — Script PowerShell

**Objetivo:** usar PowerShell para automação, aproveitando o que você já sabe de Windows e AD, e saber traduzir para Bash.

## O que é

PowerShell é o shell e a linguagem de script da Microsoft. A versão moderna (**PowerShell 7**, comando `pwsh`) é open source e roda no Windows, Linux e macOS. Clientes Windows/AD/Azure usam muito.

**A grande diferença para o Bash:** no Bash, o que passa pelo pipe `|` é **texto**; no PowerShell, são **objetos** com propriedades. Por isso você filtra por nome de coluna, sem precisar recortar texto.

```powershell
# PowerShell: objetos. Filtra pela PROPRIEDADE WorkingSet.
Get-Process | Where-Object WorkingSet -gt 200MB | Select-Object Name, Id

# Bash: texto. Precisa recortar colunas com awk/sort.
ps aux --sort=-rss | awk 'NR<=5 {print $11, $2}'
```

## Instalar no Ubuntu

```bash
sudo snap install powershell --classic
pwsh
```

## Tradução Bash ↔ PowerShell

| Quero... | Bash | PowerShell |
|---|---|---|
| Variável | `nome="DEV"` | `$nome = "DEV"` |
| Variável de ambiente | `$HOME`, `export X=1` | `$env:HOME`, `$env:X = "1"` |
| Argumentos | `$1`, `$2` | `param([string]$Arquivo)` (nomeados) |
| Se | `if [[ -f a ]]; then ... fi` | `if (Test-Path a) { ... }` |
| Repetir | `for x in a b; do ... done` | `foreach ($x in 'a','b') { ... }` |
| Filtrar | `grep texto` | `Where-Object Nome -eq 'texto'` |
| Ler JSON | `jq` | `Get-Content a.json -Raw \| ConvertFrom-Json` |
| Gerar JSON | `jq -n ...` | `$obj \| ConvertTo-Json` |
| Chamar API | `curl` | `Invoke-RestMethod` (já devolve objeto) |
| Erro para tudo | `set -e` | `$ErrorActionPreference = 'Stop'` |
| Tratar erro | `cmd \|\| echo falhou` | `try { ... } catch { ... }` |
| Sair com código | `exit 1` | `exit 1` |
| Ajuda | `man curl` | `Get-Help Invoke-RestMethod -Examples` |

## Exercícios

**1. Rode o script gêmeo** e compare com o de Bash (`exemplos/verificar-urls.sh`):

```bash
pwsh exemplos/Verificar-Urls.ps1
pwsh exemplos/Verificar-Urls.ps1 -TimeoutSec 2 -ExportarJson /tmp/resultado.json
cat /tmp/resultado.json
```

Abra os dois scripts lado a lado no VS Code. Mesma lógica, sintaxes diferentes. Repare que o PowerShell lê o JSON com `ConvertFrom-Json` (sem `jq`) e gera a saída em JSON com `ConvertTo-Json`.

**2. Objetos na prática:**

```powershell
$info = Invoke-RestMethod http://helm-dev.localhost:8080/api/info   # JSON vira objeto
$info.hostname
$info | Format-List

Get-ChildItem ~ -Recurse -File -ErrorAction SilentlyContinue |
  Sort-Object Length -Descending | Select-Object -First 5 FullName, @{n='MB';e={[math]::Round($_.Length/1MB,1)}}
```

**3. Kubernetes com PowerShell:**

```powershell
$pods = (kubectl get pods -A -o json | ConvertFrom-Json).items
$pods | Group-Object { $_.metadata.namespace } | Sort-Object Count -Descending | Select-Object Name, Count
```

**4. Escreva seu primeiro script.** Crie `info-servidor.ps1` com a mesma ideia do exercício de Bash (F3), mas devolvendo um **objeto**:

```powershell
[CmdletBinding()]
param([int] $LimiteDisco = 80)

$disco = Get-PSDrive -PSProvider FileSystem | Where-Object Root -in '/', 'C:\' | Select-Object -First 1
$usoPct = [math]::Round($disco.Used / ($disco.Used + $disco.Free) * 100)

[PSCustomObject]@{
    Servidor = [System.Net.Dns]::GetHostName()
    Usuario  = [Environment]::UserName
    DiscoPct = $usoPct
    Alerta   = $usoPct -gt $LimiteDisco
}
if ($usoPct -gt $LimiteDisco) { exit 1 }
```

Rode `pwsh ./info-servidor.ps1 -LimiteDisco 50` e depois `... | ConvertTo-Json`. O mesmo script funciona no Windows e no Ubuntu.

## Quando usar cada um

- **Bash:** dentro de containers, pipelines Linux, servidores Linux. Está em todo lugar.
- **PowerShell:** Windows Server, AD, Exchange, Azure, VMware (PowerCLI) e quando você precisa manipular objetos e JSON sem ferramentas extras.
