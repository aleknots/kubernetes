<#
.SYNOPSIS
    Testa uma lista de URLs e compara com o código HTTP esperado.

.DESCRIPTION
    Script "gêmeo" de verificar-urls.sh: mesma lógica, em PowerShell. Compare os dois!
    Roda no Windows (PowerShell 7) e no Ubuntu (pwsh).

    Código de saída: 0 = tudo como esperado | 1 = alguma falha | 2 = erro de uso

.EXAMPLE
    pwsh exemplos/Verificar-Urls.ps1
.EXAMPLE
    pwsh exemplos/Verificar-Urls.ps1 -Arquivo outro.json -TimeoutSec 2
.EXAMPLE
    pwsh exemplos/Verificar-Urls.ps1 -ExportarJson resultado.json
#>
[CmdletBinding()]
param(
    # Parâmetros nomeados, com valor padrão. Em Bash isso seria $1, $2...
    [string] $Arquivo = (Join-Path $PSScriptRoot 'urls.json'),

    # Variável de ambiente TIMEOUT (se existir) ou 5 segundos.
    [int] $TimeoutSec = $(if ($env:TIMEOUT) { [int]$env:TIMEOUT } else { 5 }),

    # Opcional: salva o resultado em JSON (útil para outro sistema consumir).
    [string] $ExportarJson
)

# Equivalente ao "set -e" do Bash: qualquer erro interrompe o script.
$ErrorActionPreference = 'Stop'

# --- Funções -----------------------------------------------------------------
function Get-CodigoHttp {
    param([string] $Url)
    try {
        # -SkipHttpErrorCheck: não trata 4xx/5xx como exceção; só queremos o código.
        $resposta = Invoke-WebRequest -Uri $Url -TimeoutSec $TimeoutSec -SkipHttpErrorCheck
        return [int] $resposta.StatusCode
    }
    catch {
        return 0 # não conectou (DNS, recusado, timeout)
    }
}

# --- Validações --------------------------------------------------------------
if (-not (Test-Path $Arquivo)) {
    Write-Error "Arquivo não encontrado: $Arquivo" -ErrorAction Continue
    exit 2
}

# --- Programa principal ------------------------------------------------------
# ConvertFrom-Json transforma o texto em OBJETOS. Não precisa de jq.
$config = Get-Content $Arquivo -Raw | ConvertFrom-Json

Write-Host "Verificando URLs de $Arquivo (timeout ${TimeoutSec}s)"

# Diferença central do PowerShell: o pipeline carrega objetos, não texto.
# Cada item vira um [PSCustomObject] com propriedades (colunas).
$resultados = foreach ($item in $config.urls) {
    $recebido = Get-CodigoHttp -Url $item.url
    [PSCustomObject]@{
        Nome      = $item.nome
        Esperado  = $item.esperado
        Recebido  = $recebido
        Resultado = if ($recebido -eq $item.esperado) { 'OK' } else { 'FALHOU' }
    }
}

# Out-String garante que a tabela apareça também fora de um terminal interativo (ex.: num pipeline de CI).
$resultados | Format-Table -AutoSize | Out-String -Width 120 | Write-Host

# Filtrar objetos: Where-Object é o "grep" do PowerShell, mas por propriedade.
$falhas = @($resultados | Where-Object Resultado -eq 'FALHOU')
Write-Host "Total: $($resultados.Count) | Falhas: $($falhas.Count)"

if ($ExportarJson) {
    $resultados | ConvertTo-Json | Set-Content -Path $ExportarJson -Encoding utf8
    Write-Host "Resultado salvo em $ExportarJson"
}

if ($falhas.Count -gt 0) { exit 1 }
exit 0
