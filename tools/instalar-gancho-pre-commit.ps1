# Copyright: Antonio Alcazar Ruiz 2026
# Instala (o quita, con -Quitar) el gancho pre-commit de git que consulta puerta_de_commit de MiGuguel antes de cada
# commit (tools\gancho-pre-commit.ps1). Vale para cualquier repositorio cuyo codigo este indexado en MiGuguel.
# Escribe el gancho donde git lo busca (.git\hooks o core.hooksPath). No pisa un pre-commit que no sea suyo: si ya hay
# otro, para y lo dice. Solo instala si se pide: nada lo instala solo.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\instalar-gancho-pre-commit.ps1
#        [-Repositorio <carpeta>] [-Trabajo <nombre en MiGuguel>] [-Url http://127.0.0.1:8080/mcp] [-Estricto] [-Quitar]
# -Repositorio: carpeta del repositorio (por defecto, la actual). -Trabajo: por defecto, el nombre de la carpeta raiz del
# repositorio en minusculas. -Estricto: el gancho tambien para el commit si MiGuguel no responde.
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Repositorio = '',
    [string]$Trabajo = '',
    [string]$Url = 'http://127.0.0.1:8080/mcp',
    [switch]$Estricto,
    [switch]$Quitar
)
$ErrorActionPreference = 'Stop'
$Marca = '# MiGuguel: puerta_de_commit'
if (-not $Repositorio) { $Repositorio = (Get-Location).Path }
$raiz = (& git -C $Repositorio rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $raiz) { throw "$Repositorio no es un repositorio git." }
$raiz = [IO.Path]::GetFullPath($raiz)
$ganchos = (& git -C $raiz rev-parse --git-path hooks)
if (-not [IO.Path]::IsPathRooted($ganchos)) { $ganchos = Join-Path $raiz $ganchos }
$ganchos = [IO.Path]::GetFullPath($ganchos)
$destino = Join-Path $ganchos 'pre-commit'
$existe = Test-Path -LiteralPath $destino
$esNuestro = $existe -and ([IO.File]::ReadAllText($destino) -match [regex]::Escape($Marca))

if ($Quitar) {
    if (-not $existe) { Write-Host "No hay gancho pre-commit en $destino."; exit 0 }
    if (-not $esNuestro) { throw "El pre-commit de $destino no es de MiGuguel: no se toca." }
    Remove-Item -LiteralPath $destino -Force
    Write-Host "Quitado: $destino"
    exit 0
}

if ($existe -and -not $esNuestro) {
    throw "Ya hay un pre-commit en $destino que no es de MiGuguel. No se pisa: anade a mano una llamada a tools\gancho-pre-commit.ps1 o quitalo antes."
}
if (-not $Trabajo) { $Trabajo = (Split-Path -Leaf $raiz).ToLower() }
if ($Trabajo -notmatch '^[\w .-]+$') { throw "Nombre de trabajo no valido: $Trabajo" }
if ($Url -notmatch '^https?://[\w.:\[\]-]+/[\w/?=&.-]*$') { throw "URL no valida: $Url" }
$script = (Join-Path $PSScriptRoot 'gancho-pre-commit.ps1') -replace '\\', '/'
$extra = if ($Estricto) { ' -Estricto' } else { '' }
# git para Windows ejecuta los ganchos con su sh: el gancho es un script de sh que llama a PowerShell.
$contenido = "#!/bin/sh`n$Marca (tools/instalar-gancho-pre-commit.ps1; quitalo con -Quitar)`n" +
    "exec powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$script`" -Trabajo `"$Trabajo`" -Url `"$Url`"$extra`n"
New-Item -ItemType Directory -Force -Path $ganchos | Out-Null
[IO.File]::WriteAllText($destino, $contenido, (New-Object System.Text.UTF8Encoding $false))
Write-Host "Instalado: $destino (trabajo $Trabajo, $Url$extra)"
