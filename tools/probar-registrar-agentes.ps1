# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de /registrar-agentes sobre una copia aislada de MiGuguel (puerto 8175 por defecto; nunca el 8080), con carpetas
# temporales. Comprueba que:
#  - la lista de trabajos enlaza la pagina, y salen la raiz y el proyecto de dentro;
#  - con ScriptsDesdeWeb=0 no hay botones, sale la orden para copiar y un POST no escribe nada;
#  - con ScriptsDesdeWeb=1, la vista previa no escribe, la confirmacion si, y quitar los quita; en Claude Code y en Codex;
#  - no se sale del trabajo, no se escribe en uno de solo lectura, y un POST desde otro origen recibe 403.
# Sale con 0 si todo sale como se espera y con 1 si no. Para las copias y borra lo temporal al acabar.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-registrar-agentes.ps1 -Ejecutable <MiGuguel.exe> [-Puerto 8175]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8175
)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Texto($R) { return [Text.Encoding]::UTF8.GetString($R.RawContentStream.ToArray()) }
function Pagina([string]$Ruta) { return Texto (Invoke-WebRequest -Uri ($url + $Ruta) -UseBasicParsing -TimeoutSec 60) }
function Hacer([string]$Agente, [string]$Accion, [string]$Carpeta, [bool]$Confirmar) {
    $cuerpo = @{ trabajo = '1'; carpeta = $Carpeta; agente = $Agente; accion = $Accion }
    if ($Confirmar) { $cuerpo.confirmar = '1' }
    return Texto (Invoke-WebRequest -Uri "$url/registrar-agentes/hacer" -Method Post -Body $cuerpo -UseBasicParsing -TimeoutSec 60)
}
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-registrar-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$raiz = Join-Path $base 'todo'
$dentro = Join-Path $raiz 'uno\mi proyecto'
$claude = Join-Path $dentro '.claude\settings.local.json'
$codex = Join-Path $dentro '.codex\hooks.json'
$rel = 'uno\mi proyecto'
$copia = $null
try {
    New-Item -ItemType Directory -Force -Path (Join-Path $dentro '.git'), (Join-Path $base 'fuera') | Out-Null
    [IO.File]::WriteAllText((Join-Path $raiz 'Uno.pas'), "unit Uno;`r`ninterface`r`nimplementation`r`nend.`r`n")

    # De fabrica: informa, pero no escribe.
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'todo' -Raiz $raiz -Extensiones 'pas'
    Comprobar 'la lista de trabajos enlaza la pagina' ((Pagina '/trabajos/lista').Contains('/registrar-agentes?trabajo=1'))
    $p = Pagina '/registrar-agentes?trabajo=1&carpeta=uno%5Cmi%20proyecto'
    Comprobar 'sin permiso: la orden para copiar, y sin botones' ($p.Contains('instalar-hooks-claude.ps1') -and -not $p.Contains('/registrar-agentes/hacer'))
    Comprobar 'dice que falta en EncargosTrabajos' ($p.Contains('EncargosTrabajos=todo'))
    Comprobar 'sale el proyecto de dentro' ($p.Contains("$dentro</a>"))
    $null = Hacer 'claude' 'poner' $rel $true
    Comprobar 'sin permiso, un POST no escribe' (-not (Test-Path -LiteralPath $claude))
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    # Con permiso.
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia2') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('ScriptsDesdeWeb=1', 'EncargosTrabajos=todo')
    New-Item -ItemType Directory -Force -Path (Join-Path $base 'copia2\tools') | Out-Null
    Copy-Item -Path (Join-Path $PSScriptRoot '*hook*.ps1') -Destination (Join-Path $base 'copia2\tools')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'todo' -Raiz $raiz -Extensiones 'pas'
    foreach ($a in @(@('claude', $claude), @('codex', $codex))) {
        $r = Hacer $a[0] 'poner' $rel $false
        Comprobar "$($a[0]): la vista previa ensena las ordenes y no escribe" ($r.Contains('hook-encargo.ps1') -and $r.Contains('hook-bitacora.ps1') -and $r.Contains($url) -and -not (Test-Path -LiteralPath $a[1])) $r
        $null = Hacer $a[0] 'poner' $rel $true
        Comprobar "$($a[0]): confirmar los pone" ((Test-Path -LiteralPath $a[1]) -and [IO.File]::ReadAllText($a[1]).Contains('hook-encargo.ps1'))
    }
    $p = Pagina '/registrar-agentes?trabajo=1&carpeta=uno%5Cmi%20proyecto'
    Comprobar 'la pagina dice que estan puestos' ($p.Contains('settings.local.json') -and $p.Contains('hooks.json'))
    foreach ($a in @(@('claude', $claude), @('codex', $codex))) {
        $antes = [IO.File]::ReadAllText($a[1])
        $null = Hacer $a[0] 'quitar' $rel $false
        $igual = [IO.File]::ReadAllText($a[1]) -eq $antes
        $null = Hacer $a[0] 'quitar' $rel $true
        Comprobar "$($a[0]): quitar pide confirmacion y los quita" ($igual -and -not ((Test-Path -LiteralPath $a[1]) -and [IO.File]::ReadAllText($a[1]).Contains('hook-encargo.ps1')))
    }
    $null = Hacer 'claude' 'poner' '..\fuera' $true
    Comprobar 'no se sale del trabajo' (-not (Test-Path -LiteralPath (Join-Path $base 'fuera\.claude')))
    $codigo = 0
    try { $null = Invoke-WebRequest -Uri "$url/registrar-agentes/hacer" -Method Post -Body @{ trabajo = '1' } -Headers @{ Origin = 'http://malo.example' } -UseBasicParsing -TimeoutSec 60 } catch [Net.WebException] { $codigo = [int]$_.Exception.Response.StatusCode }
    Comprobar 'desde otro origen, 403' ($codigo -eq 403) "codigo $codigo"
    $null = Invoke-WebRequest -Uri "$url/trabajos/1/solo-lectura?valor=1" -Method Post -UseBasicParsing -TimeoutSec 60
    try { $null = Hacer 'codex' 'poner' $rel $true } catch [Net.WebException] { }
    Comprobar 'en solo lectura no escribe' (-not (Test-Path -LiteralPath $codex))
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    foreach ($c in @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Filter 'miguguel-hooks-*.json' -File)) {
        if ([IO.File]::ReadAllText($c.FullName).Contains("-Url $url")) { Remove-Item -LiteralPath $c.FullName -Force -ErrorAction SilentlyContinue }
    }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
