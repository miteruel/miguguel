# Copyright: Antonio Alcazar Ruiz 2026
# Comprobación completa antes de un commit: pruebas, compilación sin avisos y BOM de los .pas con acentos.
# Uso: powershell -ExecutionPolicy Bypass -File tools\comprobar-todo.ps1
# Sale con código 0 si todo pasa, y 1 si alguna comprobación falla.
# -SoloVerificar: no modifica ningún archivo del proyecto. El paso 5 compara la documentación MCP con una versión recién
# generada en una carpeta temporal, y si difieren falla diciendo cómo regenerarla. Es lo que usa la herramienta MCP
# comprobar_proyecto. Sin él, el paso 5 regenera la documentación (como siempre).
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot), [switch]$SoloVerificar)

$ErrorActionPreference = 'Continue'
$fallos = @()
$carpetaTemporal = Join-Path $env:TEMP ('miguguel-comprobar-' + [guid]::NewGuid().ToString())

# Cuando la lanza MiGuguel (comprobar_proyecto o la página /comprobaciones), MIGUGUEL_PROGRESO es la ruta de un archivo
# donde se deja lo que se está haciendo en cada momento; la página lo enseña como «Ahora». El ejecutable de pruebas
# escribe ahí la prueba en curso. Sin la variable (en una consola) no se escribe nada.
function Avance([string]$Texto) {
    if (-not $env:MIGUGUEL_PROGRESO) { return }
    try { [IO.File]::WriteAllText($env:MIGUGUEL_PROGRESO, $Texto) } catch { }
}

Write-Host '1/7 Pruebas (probar.cmd)...'
Avance 'compilando las pruebas (probar.cmd); después, la prueba en curso'
$salidaPruebas = & (Join-Path $Raiz 'probar.cmd') 2>&1
$codigoPruebas = $LASTEXITCODE
# El resumen de DUnitX («Tests Found: ...») se deja en la salida para quien lea el log.
$salidaPruebas | Where-Object { "$_" -match '^Tests (Found|Passed|Failed|Errored)\s*:' } | ForEach-Object { Write-Host "  $("$_".Trim())" }
# Con el nombre y el mensaje de las que fallan: una que falla a ratos no se encuentra repitiéndolas.
if ($codigoPruebas -ne 0) {
    $desde = 0
    while ($desde -lt $salidaPruebas.Count -and "$($salidaPruebas[$desde])" -notmatch '^\s*(Failing Tests|Tests With Errors)') { $desde++ }
    $salidaPruebas | Select-Object -Skip $desde -First 40 | Where-Object { "$_".Trim() } | ForEach-Object { Write-Host "  $_" }
    $fallos += 'pruebas: probar.cmd ha fallado'; Write-Host '  FALLA'
} else { Write-Host '  ok' }

# Pruebas de TuGuguel (su propio ejecutable, sin base de datos ni red).
Avance 'compilando y ejecutando las pruebas de TuGuguel (probar-tuguguel.cmd)'
$salidaTuGuguel = & (Join-Path $Raiz 'probar-tuguguel.cmd') 2>&1
$codigoTuGuguel = $LASTEXITCODE
$salidaTuGuguel | Where-Object { "$_" -match '^Tests (Found|Passed|Failed|Errored)\s*:' } | ForEach-Object { Write-Host "  TuGuguel $("$_".Trim())" }
if ($codigoTuGuguel -ne 0) { $fallos += 'pruebas de TuGuguel: probar-tuguguel.cmd ha fallado'; Write-Host '  FALLA (TuGuguel)' } else { Write-Host '  ok (TuGuguel)' }

Write-Host '2/7 Compilación sin avisos (perfil completo y básico)...'
foreach ($perfil in @('', 'basico')) {
    $nombre = if ($perfil -eq '') { 'completo' } else { $perfil }
    Avance "compilando el perfil $nombre (construir.cmd)"
    $salida = & (Join-Path $Raiz 'construir.cmd') (Join-Path $carpetaTemporal $nombre) $perfil 2>&1
    if ($LASTEXITCODE -ne 0) {
        $fallos += "compilación ($nombre): construir.cmd ha fallado"
        Write-Host "  ${nombre}: FALLA (error de compilación)"
        continue
    }
    # Los avisos de vendor\MakerAi-13 son de código de terceros que no editamos: se cuentan aparte, no fallan.
    $todos = @($salida | Select-String -Pattern ' (Warning|Hint): ')
    $avisos = @($todos | Where-Object { $_.Line -notmatch 'MakerAi' })
    $deTerceros = $todos.Count - $avisos.Count
    if ($deTerceros -gt 0) { Write-Host "  ${nombre}: $deTerceros aviso(s) de vendor\MakerAi-13 (terceros, no cuentan)" }
    if ($avisos.Count -gt 0) {
        $fallos += "compilación ($nombre): $($avisos.Count) aviso(s) o pista(s)"
        Write-Host "  ${nombre}: FALLA, $($avisos.Count) aviso(s) o pista(s)"
        $avisos | Select-Object -First 5 | ForEach-Object { Write-Host "    $($_.Line)" }
    } else {
        Write-Host "  ${nombre}: ok, sin avisos"
    }
}

Avance 'compilando la extensión de Delphi (ide\compilar.cmd)'
$salida = & (Join-Path $Raiz 'ide\compilar.cmd') (Join-Path $carpetaTemporal 'ide') 2>&1
$codigoIde = $LASTEXITCODE
$avisos = @($salida | Select-String -Pattern ' (Warning|Hint|Error|Fatal): ')
if ($codigoIde -ne 0 -or $avisos.Count -gt 0) {
    $fallos += 'extensión de Delphi: ide\compilar.cmd falla o da avisos'
    Write-Host '  extensión de Delphi: FALLA'
    $avisos | Select-Object -First 5 | ForEach-Object { Write-Host "    $($_.Line)" }
} else { Write-Host '  extensión de Delphi: ok, sin avisos' }

Write-Host '3/7 BOM de los .pas con acentos (comprobar-bom.ps1)...'
Avance 'BOM de los .pas con acentos (comprobar-bom.ps1)'
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'comprobar-bom.ps1') -Raiz $Raiz | Out-Null
if ($LASTEXITCODE -ne 0) { $fallos += 'BOM: hay .pas con acentos sin BOM'; Write-Host '  FALLA' } else { Write-Host '  ok' }

Write-Host '4/7 Rutas web cableadas (comprobar-rutas.ps1)...'
Avance 'rutas web cableadas (comprobar-rutas.ps1)'
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'comprobar-rutas.ps1') -Raiz $Raiz | Out-Null
if ($LASTEXITCODE -ne 0) { $fallos += 'rutas: hay rutas sin definir, sin despacho o fuera del enum'; Write-Host '  FALLA' } else { Write-Host '  ok' }

Write-Host '4b/7 OpenAPI al día (comprobar-swagger.ps1)...'
Avance 'OpenAPI al día (comprobar-swagger.ps1)'
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'comprobar-swagger.ps1') -Raiz $Raiz | Out-Null
if ($LASTEXITCODE -ne 0) { $fallos += 'swagger: openapi.json no coincide con las rutas de la API'; Write-Host '  FALLA' } else { Write-Host '  ok' }

Write-Host '4c/7 Capas (comprobar-capas.ps1)...'
Avance 'capas (comprobar-capas.ps1)'
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'comprobar-capas.ps1') -Probar | Out-Null
if ($LASTEXITCODE -ne 0) { $fallos += 'capas: el detector de SQL falla sus casos (tools\comprobar-capas.ps1 -Probar)' }
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'comprobar-capas.ps1') -Raiz $Raiz | Out-Null
if ($LASTEXITCODE -ne 0) { $fallos += 'capas: dependencia hacia arriba o SQL en Web nueva (o línea base desactualizada: tools\comprobar-capas.ps1)'; Write-Host '  FALLA' } else { Write-Host '  ok' }

Write-Host '4d/7 Catálogos de idioma al día (extraer-textos.py --comprobar)...'
Avance 'catálogos de idioma (extraer-textos.py)'
& python -I (Join-Path $PSScriptRoot 'extraer-textos.py') --comprobar | Out-Null
if ($LASTEXITCODE -ne 0) { $fallos += 'idioma: a un catálogo de idioma\ le faltan textos del código, o un Tr no lleva un literal (python tools\extraer-textos.py)'; Write-Host '  FALLA' } else { Write-Host '  ok' }

Write-Host '5/7 Documentación MCP al día (generar-herramientas-mcp.ps1)...'
Avance 'generando la documentación MCP para compararla (generar-herramientas-mcp.ps1)'
$docMcp = Join-Path $Raiz 'docs\HERRAMIENTAS_MCP.md'
$antes = [IO.File]::ReadAllBytes($docMcp)
if ($SoloVerificar) {
    # Se genera aparte y se compara: el proyecto no cambia.
    New-Item -ItemType Directory -Force -Path $carpetaTemporal | Out-Null
    $docNueva = Join-Path $carpetaTemporal 'HERRAMIENTAS_MCP.md'
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'generar-herramientas-mcp.ps1') -Raiz $Raiz -Salida $docNueva | Out-Null
    $despues = if (Test-Path -LiteralPath $docNueva) { [IO.File]::ReadAllBytes($docNueva) } else { $null }
    if ($null -eq $despues -or [Convert]::ToBase64String($antes) -ne [Convert]::ToBase64String($despues)) {
        $fallos += 'documentación MCP: docs\HERRAMIENTAS_MCP.md está desactualizado (regenéralo con tools\generar-herramientas-mcp.ps1)'
        Write-Host '  FALLA: desactualizado (no se ha tocado; regenéralo con tools\generar-herramientas-mcp.ps1)'
    } else {
        Write-Host '  ok'
    }
} else {
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'generar-herramientas-mcp.ps1') -Raiz $Raiz | Out-Null
    $despues = [IO.File]::ReadAllBytes($docMcp)
    if ([Convert]::ToBase64String($antes) -ne [Convert]::ToBase64String($despues)) {
        # El generador ya ha escrito la versión nueva: basta con revisarla y confirmarla.
        $fallos += 'documentación MCP: docs\HERRAMIENTAS_MCP.md estaba desactualizado (ya regenerado; revísalo y confírmalo)'
        Write-Host '  FALLA: estaba desactualizado (ya regenerado)'
    } else {
        Write-Host '  ok'
    }
}

Write-Host '6/7 Ciclos de dependencias entre unidades (comprobar-ciclos.ps1)...'
Avance 'ciclos de dependencias entre unidades (comprobar-ciclos.ps1)'
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'comprobar-ciclos.ps1') -Raiz $Raiz
if ($LASTEXITCODE -ne 0) { $fallos += 'ciclos: hay unidades que se usan entre si (ver la lista de arriba)'; Write-Host '  FALLA' } else { Write-Host '  ok' }

Write-Host '7/7 Manuales al día (comprobar-manuales.ps1)...'
Avance 'manuales al día (comprobar-manuales.ps1)'
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'comprobar-manuales.ps1') -Raiz $Raiz
if ($LASTEXITCODE -ne 0) { $fallos += 'manuales: hay herramientas sin documentar o cifras desfasadas (ver arriba)'; Write-Host '  FALLA' } else { Write-Host '  ok' }

if (Test-Path $carpetaTemporal) { Remove-Item -Recurse -Force $carpetaTemporal -ErrorAction SilentlyContinue }
Avance 'terminada'

$marca = Join-Path $Raiz 'dcu\comprobar-todo.ok'
if ($fallos.Count -eq 0) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $marca) | Out-Null
    Set-Content -LiteralPath $marca -Value (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') -Encoding ASCII
    Write-Host 'Todo correcto: se puede hacer commit.'
    exit 0
}
# Una marca de una comprobación anterior que pasó ya no vale: si quedara, el recordatorio no avisaría.
if (Test-Path -LiteralPath $marca) { Remove-Item -LiteralPath $marca -Force -ErrorAction SilentlyContinue }
Write-Host 'Fallos:'
$fallos | ForEach-Object { Write-Host "  - $_" }
exit 1
