# Copyright: Antonio Alcazar Ruiz 2026
# Comprueba que la especificación OpenAPI (estaticos\swagger\openapi.json) documenta cada ruta /api/..., /mcp y /a2a
# que define el enrutador, y que no documenta rutas que ya no existen. Solo mira la lista de rutas y métodos.
# Uso: powershell -ExecutionPolicy Bypass -File tools\comprobar-swagger.ps1
# Sale con código 1 si algo no coincide.
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot))

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$fuente = [IO.File]::ReadAllText((Join-Path $Raiz 'src\Web\MiGuguel.Web.Enrutador.pas'), $utf8)
$definidas = @([regex]::Matches($fuente, "Definir\('(?<m>[A-Z]+)',\s*'(?<r>(/api(/[^']*)?|/mcp|/a2a|/\.well-known/agent-card\.json))',\s*rw") |
    ForEach-Object { ($_.Groups['m'].Value.ToLower() + ' ' + $_.Groups['r'].Value) } | Sort-Object -Unique)

$json = [IO.File]::ReadAllText((Join-Path $Raiz 'estaticos\swagger\openapi.json'), $utf8) | ConvertFrom-Json
$documentadas = @()
foreach ($p in $json.paths.PSObject.Properties) {
    foreach ($m in $p.Value.PSObject.Properties) { $documentadas += ($m.Name + ' ' + $p.Name) }
}
$documentadas = @($documentadas | Sort-Object -Unique)

$faltan = @($definidas | Where-Object { $documentadas -notcontains $_ })
$sobran = @($documentadas | Where-Object { $definidas -notcontains $_ })
foreach ($f in $faltan) { Write-Host "Sin documentar en openapi.json: $f" -ForegroundColor Red }
foreach ($f in $sobran) { Write-Host "En openapi.json pero no en el enrutador: $f" -ForegroundColor Red }
if ($faltan.Count -or $sobran.Count) { exit 1 }
Write-Host ("OpenAPI al día: {0} rutas documentadas." -f $documentadas.Count)