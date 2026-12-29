# Copyright: Antonio Alcazar Ruiz 2026
# Prepara Codex para que lo que hace en una carpeta quede en MiGuguel, como lo de Claude Code: escribe
# <Carpeta>\.codex\hooks.json con tres hooks que llaman a los scripts de esta carpeta con -Cliente codex:
#  - UserPromptSubmit y Stop: hook-encargo.ps1 (la peticion y la respuesta; se guardan solo en los trabajos de EncargosTrabajos);
#  - PostToolUse: hook-bitacora.ps1 (cada comando y cada apply_patch).
# Con -Freno pone ademas un PreToolUse que si bloquea: hook-freno.ps1 impide git push, git reset --hard y git clean en <Carpeta>, y
# parar el servidor de MiGuguel. Una vez puesto, se conserva al volver a ejecutar esto sin -Freno; para quitarlo, -Quitar y otra vez.
# Codex no los ejecuta hasta que la persona los revisa y los acepta (aplicacion: Settings > Hooks; terminal: /hooks). No toca la configuracion general de Codex
# (%USERPROFILE%\.codex). Si ya hay un hooks.json que no es de MiGuguel, no lo cambia y lo dice.
# El formato es el de https://learn.chatgpt.com/docs/hooks (antes developers.openai.com/codex/hooks), consultado el 2026-12-27.
# Parametros: -Carpeta donde se abre Codex (por defecto, la raiz de este proyecto), -Url del servidor, -Freno, -Quitar,
# -Ver (dice que haria y no escribe nada) y -Utf8 (la salida en UTF-8, para la pagina /registrar-agentes).
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\instalar-hooks-codex.ps1 -Carpeta E:\mi\proyecto
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Carpeta = '',
    [string]$Url = 'http://127.0.0.1:8080',
    [switch]$Freno,
    [switch]$Quitar,
    [switch]$Ver,
    [switch]$Utf8
)
$ErrorActionPreference = 'Stop'
if ($Utf8) { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false }
if (-not $Carpeta) { $Carpeta = Split-Path -Parent $PSScriptRoot }
if (-not (Test-Path -LiteralPath $Carpeta -PathType Container)) { Write-Host "No existe la carpeta $Carpeta"; exit 1 }
$archivo = Join-Path (Resolve-Path -LiteralPath $Carpeta).ProviderPath '.codex\hooks.json'
$marca = 'Hooks de MiGuguel'

if (Test-Path -LiteralPath $archivo) {
    $actual = [IO.File]::ReadAllText($archivo, [Text.Encoding]::UTF8)
    if (-not $actual.Contains($marca)) {
        Write-Host "Ya hay un $archivo que no es de MiGuguel: no se toca. Anade a mano los hooks que faltan."
        exit 1
    }
    if ($actual.Contains('hook-freno.ps1')) { $Freno = $true }
}
if ($Quitar) {
    if ($Ver -and (Test-Path -LiteralPath $archivo)) { Write-Host "Se borraria $archivo"; exit 0 }
    if (Test-Path -LiteralPath $archivo) { Remove-Item -LiteralPath $archivo; Write-Host "Quitado $archivo" } else { Write-Host 'No estaba puesto.' }
    exit 0
}

function Orden([string]$Script) {
    return 'powershell -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $PSScriptRoot $Script) + '" -Cliente codex -Url ' + $Url
}
$hooks = [ordered]@{
    description = "$marca (tools\instalar-hooks-codex.ps1): anotan lo que hace Codex" + $(if ($Freno) { ' y frenan git push, reset --hard y clean.' } else { '; no bloquean ni cambian nada.' })
    hooks = [ordered]@{
        UserPromptSubmit = @(@{ hooks = @([ordered]@{ type = 'command'; command = (Orden 'hook-encargo.ps1'); async = $true; timeout = 15 }) })
        PostToolUse = @([ordered]@{ matcher = '^(Bash|apply_patch)$'; hooks = @([ordered]@{ type = 'command'; command = (Orden 'hook-bitacora.ps1'); async = $true; timeout = 10 }) })
        Stop = @(@{ hooks = @([ordered]@{ type = 'command'; command = (Orden 'hook-encargo.ps1'); timeout = 15 }) })
    }
}
if ($Freno) {
    if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'hook-freno.ps1'))) { Write-Host "Falta hook-freno.ps1 en ${PSScriptRoot}: sin el no hay freno. No se ha escrito nada."; exit 1 }
    # Sin async: en segundo plano no puede bloquear.
    $orden = 'powershell -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $PSScriptRoot 'hook-freno.ps1') + '" -Cliente codex -Puerto ' +
        ([Uri]$Url).Port + ' -Raiz "' + (Resolve-Path -LiteralPath $Carpeta).ProviderPath.TrimEnd('\') + '"'
    $hooks.hooks['PreToolUse'] = @([ordered]@{ matcher = '^Bash$'; hooks = @([ordered]@{ type = 'command'; command = $orden; timeout = 15 }) })
}
if ($Ver) {
    Write-Host "Se escribiria ${archivo}:"
    foreach ($e in $hooks.hooks.Keys) { Write-Host "  ${e}: $($hooks.hooks[$e][0].hooks[0].command)" }
    exit 0
}
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $archivo) | Out-Null
[IO.File]::WriteAllText($archivo, ($hooks | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding $false))
Write-Host "Escrito $archivo"
Write-Host 'Falta un paso tuyo: abre Codex en esa carpeta, revisalos y aceptalos (en la aplicacion, Settings > Hooks; en la terminal, /hooks).'
exit 0
