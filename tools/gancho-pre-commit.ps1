# Copyright: Antonio Alcazar Ruiz 2026
# Gancho pre-commit de git: pregunta a MiGuguel por puerta_de_commit del trabajo y para el commit si responde NO PASA.
# Lo instala tools\instalar-gancho-pre-commit.ps1 en .git\hooks\pre-commit (o en core.hooksPath); no se lanza a mano.
# La puerta mira los archivos con cambios sin commit y los cambiados desde la ultima indexacion (errores de
# comprobar_cambio y .pas con acentos sin BOM). No compila ni corre pruebas.
# Si MiGuguel no responde, el trabajo no existe o la puerta no contesta a tiempo, avisa y deja pasar el commit: un
# servidor apagado no debe impedir trabajar. Con -Estricto, en esos casos tambien para el commit.
# Para saltarlo en un commit concreto: git commit --no-verify.
# Sale con 0 (el commit sigue) o con 1 (git lo para). Solo lee: una llamada MCP de solo lectura.
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [Parameter(Mandatory = $true)][string]$Trabajo,
    [string]$Url = 'http://127.0.0.1:8080/mcp',
    [int]$Segundos = 120,
    [switch]$Estricto
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

function Sin-Respuesta([string]$Motivo) {
    if ($Estricto) {
        Write-Host "MiGuguel: $Motivo. Commit parado (-Estricto). Para saltarlo: git commit --no-verify."
        exit 1
    }
    Write-Host "MiGuguel: $Motivo. La puerta de commit no se ha comprobado; el commit sigue."
    exit 0
}

$cuerpo = @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = 'puerta_de_commit'; arguments = @{ root = $Trabajo } } } |
    ConvertTo-Json -Depth 6 -Compress
try {
    $r = Invoke-RestMethod -Uri $Url -Method Post -Body ([Text.Encoding]::UTF8.GetBytes($cuerpo)) `
        -ContentType 'application/json; charset=utf-8' -TimeoutSec $Segundos
} catch {
    Sin-Respuesta "no responde en $Url ($($_.Exception.Message))"
}
if ($r.error) { Sin-Respuesta "error MCP: $($r.error.message)" }
$texto = [string]$r.result.content[0].text
if ($r.result.isError) {
    $primera = ($texto -split "`r?`n")[0]
    Sin-Respuesta "puerta_de_commit no ha podido responder: $primera"
}
$primera = ($texto -split "`r?`n")[0]
if ($primera -match '^NO PASA\b') {
    Write-Host $texto.TrimEnd()
    Write-Host ''
    Write-Host 'MiGuguel: commit parado por la puerta de commit. Corrige lo de arriba o, si sabes lo que haces, git commit --no-verify.'
    exit 1
}
if ($primera -match '^PASA\b') {
    Write-Host "MiGuguel: $primera"
    exit 0
}
Sin-Respuesta "respuesta inesperada de puerta_de_commit: $primera"
