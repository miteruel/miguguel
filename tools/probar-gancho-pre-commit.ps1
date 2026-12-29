# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo del gancho pre-commit (tools\gancho-pre-commit.ps1 e instalar-gancho-pre-commit.ps1) sobre una copia
# aislada de MiGuguel (puerto 8167 por defecto; nunca el 8080) y un repositorio git temporal con dos .pas:
#  - con todo bien, el commit pasa y el gancho dice PASA;
#  - con un .pas con acentos sin BOM, git para el commit (NO PASA); con --no-verify pasa;
#  - con el servidor sin responder, el commit pasa con un aviso, y con -Estricto se para;
#  - el instalador no pisa un pre-commit ajeno, y -Quitar quita el suyo.
# Sale con 0 si todo sale como se espera y con 1 si no. Para la copia y borra lo temporal al acabar.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-gancho-pre-commit.ps1 -Ejecutable <MiGuguel.exe>
#        [-Puerto 8167]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8167
)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$instalar = Join-Path $PSScriptRoot 'instalar-gancho-pre-commit.ps1'

$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
# git commit en el repositorio de prueba; devuelve el codigo de salida y la salida (la del gancho incluida).
function Confirmar([string]$Mensaje, [switch]$SinGancho) {
    $argumentos = @('-C', $repo, '-c', 'user.name=prueba', '-c', 'user.email=prueba@example.invalid', 'commit', '-a', '-m', $Mensaje)
    if ($SinGancho) { $argumentos += '--no-verify' }
    $anterior = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $salida = (& git @argumentos 2>&1 | ForEach-Object { "$_" }) -join "`n"
    $codigo = $LASTEXITCODE
    $ErrorActionPreference = $anterior
    return @{ Codigo = $codigo; Salida = $salida }
}
function Instalar([string[]]$Extra) {
    $anterior = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $salida = (& powershell -NoProfile -ExecutionPolicy Bypass -File $instalar -Repositorio $repo @Extra 2>&1 | ForEach-Object { "$_" }) -join "`n"
    $codigo = $LASTEXITCODE
    $ErrorActionPreference = $anterior
    return @{ Codigo = $codigo; Salida = $salida }
}
$conBom = New-Object System.Text.UTF8Encoding $true
$sinBom = New-Object System.Text.UTF8Encoding $false
# Comentario con acentos escrito con escapes: el script sigue siendo ASCII.
$acentos = "// canci$([char]0xF3)n y ma$([char]0xF1)ana"

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-gancho-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$repo = Join-Path $base 'repo'
$copia = $null
try {
    New-Item -ItemType Directory -Force -Path $repo | Out-Null
    [IO.File]::WriteAllText((Join-Path $repo 'Uno.pas'), "unit Uno;`r`ninterface`r`nimplementation`r`nend.`r`n", $sinBom)
    [IO.File]::WriteAllText((Join-Path $repo 'Dos.pas'), "unit Dos;`r`n$acentos`r`ninterface`r`nimplementation`r`nend.`r`n", $conBom)
    & git -C $repo init -q
    & git -C $repo add -A
    & git -C $repo -c user.name=prueba -c user.email=prueba@example.invalid commit -q -m inicio --no-verify

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'gancho' -Raiz $repo -Extensiones 'pas'
    $url = "http://127.0.0.1:$Puerto/mcp"

    $r = Instalar @('-Trabajo', 'gancho', '-Url', $url)
    Comprobar 'el instalador escribe el gancho' (($r.Codigo -eq 0) -and (Test-Path -LiteralPath (Join-Path $repo '.git\hooks\pre-commit'))) $r.Salida

    # Con todo bien.
    [IO.File]::AppendAllText((Join-Path $repo 'Uno.pas'), "// otra linea`r`n", $sinBom)
    $r = Confirmar 'cambio limpio'
    Comprobar 'con todo bien el commit pasa y el gancho dice PASA' (($r.Codigo -eq 0) -and ($r.Salida -match 'MiGuguel: PASA')) $r.Salida

    # Un .pas con acentos sin BOM.
    [IO.File]::WriteAllText((Join-Path $repo 'Dos.pas'), "unit Dos;`r`n$acentos`r`ninterface`r`nimplementation`r`nend.`r`n// sin BOM`r`n", $sinBom)
    $r = Confirmar 'sin bom'
    Comprobar 'con un .pas con acentos sin BOM git para el commit' (($r.Codigo -ne 0) -and ($r.Salida -match 'NO PASA')) $r.Salida
    $r = Confirmar 'sin bom, a sabiendas' -SinGancho
    Comprobar 'con --no-verify pasa' ($r.Codigo -eq 0) $r.Salida

    # Sin servidor: un puerto en el que no escucha nadie.
    $libre = $Puerto + 40
    $r = Instalar @('-Trabajo', 'gancho', '-Url', "http://127.0.0.1:$libre/mcp")
    [IO.File]::AppendAllText((Join-Path $repo 'Uno.pas'), "// y otra`r`n", $sinBom)
    $r = Confirmar 'sin servidor'
    Comprobar 'sin servidor el commit pasa con un aviso' (($r.Codigo -eq 0) -and ($r.Salida -match 'no responde')) $r.Salida
    $r = Instalar @('-Trabajo', 'gancho', '-Url', "http://127.0.0.1:$libre/mcp", '-Estricto')
    [IO.File]::AppendAllText((Join-Path $repo 'Uno.pas'), "// y otra mas`r`n", $sinBom)
    $r = Confirmar 'sin servidor, estricto'
    Comprobar 'sin servidor y con -Estricto git para el commit' (($r.Codigo -ne 0) -and ($r.Salida -match 'Estricto')) $r.Salida

    # Quitar y no pisar uno ajeno.
    $r = Instalar @('-Quitar')
    Comprobar '-Quitar quita el gancho' (($r.Codigo -eq 0) -and -not (Test-Path -LiteralPath (Join-Path $repo '.git\hooks\pre-commit'))) $r.Salida
    [IO.File]::WriteAllText((Join-Path $repo '.git\hooks\pre-commit'), "#!/bin/sh`nexit 0`n", $sinBom)
    $r = Instalar @('-Trabajo', 'gancho', '-Url', $url)
    $ajeno = [IO.File]::ReadAllText((Join-Path $repo '.git\hooks\pre-commit'))
    Comprobar 'no pisa un pre-commit ajeno' (($r.Codigo -ne 0) -and ($ajeno -notmatch 'MiGuguel')) $r.Salida
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
