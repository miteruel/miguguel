# Copyright: Antonio Alcazar Ruiz 2026
# Aplica un renombrado planificado por pastree-mcp (rename_plan): cambia un símbolo de Delphi con sus usos resueltos por identidad
# (no por texto) en todos los archivos del proyecto. Por defecto solo ENSEÑA lo que haría; con -Aplicar escribe.
#
# Qué garantiza:
#   - Todo o nada: antes de escribir nada comprueba que cada posición del plan tiene, en esa línea y columna, el nombre antiguo
#     (sin distinguir mayúsculas, como Pascal). Si una sola no coincide, no toca ningún archivo.
#   - Respeta la codificación (BOM UTF-8) y los saltos de línea de cada archivo; si un archivo no es UTF-8 válido, se niega.
#   - Con -Aplicar exige que los archivos afectados no tengan cambios sin confirmar en git (para que el renombrado salga solo en
#     el diff), salvo -Forzar.
# Qué NO hace (lo dice pastree y este script lo repite): no renombra comentarios, no comprueba colisiones con otros nombres y no
# toca archivos fuera del índice que escriban el nombre (los lista para que los cambies a mano o los añadas a pastree-mcp.json).
# Después de aplicar, compila y pasa las pruebas. Una unidad (renombrar el archivo) no se aplica aquí: se niega.
#
# Uso:
#   .\tools\pastree-aplicar-renombrado.ps1 -Exe <pastree-mcp.exe> -Proyecto <X.dproj> -Simbolo TFabricaConexiones.BloquearLectura -NuevoNombre BloquearParaLeer
#   ... -Aplicar            # escribe de verdad
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [Parameter(Mandatory = $true)][string]$Proyecto,
    [Parameter(Mandatory = $true)][string]$Simbolo,
    [Parameter(Mandatory = $true)][string]$NuevoNombre,
    [string]$Tipo = '',
    [switch]$Aplicar,
    [switch]$Forzar,
    [int]$Segundos = 300
)
$ErrorActionPreference = 'Stop'
$llamar = Join-Path $PSScriptRoot 'pastree-llamar.ps1'
$carpeta = Split-Path -Parent (Resolve-Path -LiteralPath $Proyecto).Path
$antiguo = ($Simbolo -split '\.')[-1]
if ($NuevoNombre -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { throw "«$NuevoNombre» no es un identificador (un renombrado de unidad con puntos se hace en el IDE)." }
$argumentos = @{ symbol = $Simbolo; new_name = $NuevoNombre; limit = 20000 }
if ($Tipo) { $argumentos.kind = $Tipo }
$texto = & $llamar -Exe $Exe -Proyecto $Proyecto -Herramienta rename_plan -Argumentos $argumentos -Segundos $Segundos
$lineas = $texto -split "`n"
if ($lineas[0] -notmatch '^rename ') { throw ("pastree no planificó el renombrado:`n" + ($lineas | Select-Object -First 8 | Out-String)) }
Write-Host $lineas[0]

$ediciones = New-Object System.Collections.Generic.List[object]
$actual = $null; $fueraDelIndice = New-Object System.Collections.Generic.List[string]; $enFuera = $false
foreach ($l in $lineas) {
    if ($l -match '^not counted above') { $actual = $null; $enFuera = $true; $fueraDelIndice.Add($l.TrimEnd()); continue }
    if ($enFuera) { if ($l.Trim()) { $fueraDelIndice.Add($l.TrimEnd()) }; continue }
    if ($l -match '^(\S.*\.(pas|dpr|dproj|dfm|fmx|inc|lpr))\s*$') { $actual = $Matches[1]; continue }
    if ($actual -and $l -match '^\s{2}(\d+):(\d+)\s') { $ediciones.Add([pscustomobject]@{ F = $actual; L = [int]$Matches[1]; C = [int]$Matches[2] }) }
}
if ($ediciones.Count -eq 0) { throw 'El plan no trae ninguna edición.' }
if ($lineas -match 'rename the file|file name it needs|needs the file') { throw 'El plan renombra un archivo (una unidad): hazlo en el IDE.' }
$grupos = $ediciones | Group-Object F

# 1. Comprobación de TODAS las posiciones antes de escribir nada. Se trabaja sobre el texto entero con posiciones absolutas
#    (línea y columna del plan -> desplazamiento), así cada salto de línea del archivo queda como estaba.
$utf8estricto = New-Object System.Text.UTF8Encoding($false, $true)
$trabajo = @()
foreach ($g in $grupos) {
    $ruta = Join-Path $carpeta $g.Name
    if (-not (Test-Path -LiteralPath $ruta)) { throw "El plan nombra un archivo que no existe: $ruta" }
    $bytes = [IO.File]::ReadAllBytes($ruta)
    $bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $inicio = if ($bom) { 3 } else { 0 }
    try { $texto = $utf8estricto.GetString($bytes, $inicio, $bytes.Length - $inicio) }
    catch { throw "$($g.Name) no es UTF-8 válido: no se toca (renómbralo con el IDE o conviértelo antes)." }
    # Desplazamiento donde empieza cada línea (1-based en el plan).
    $comienzos = New-Object System.Collections.Generic.List[int]; $comienzos.Add(0)
    for ($k = 0; $k -lt $texto.Length; $k++) { if ($texto[$k] -eq "`n") { $comienzos.Add($k + 1) } }
    $posiciones = @()
    foreach ($e in $g.Group) {
        if ($e.L -gt $comienzos.Count) { throw "El plan no coincide con el archivo en $($g.Name):$($e.L):$($e.C) (no tiene tantas líneas). No se ha tocado nada." }
        $desde = $comienzos[$e.L - 1] + $e.C - 1
        $finLinea = if ($e.L -lt $comienzos.Count) { $comienzos[$e.L] } else { $texto.Length }
        if ($desde + $antiguo.Length -gt $finLinea -or
            -not $texto.Substring($desde, $antiguo.Length).Equals($antiguo, [StringComparison]::OrdinalIgnoreCase)) {
            throw "El plan no coincide con el archivo en $($g.Name):$($e.L):$($e.C) (¿cambió desde el análisis?). No se ha tocado nada."
        }
        $posiciones += $desde
    }
    $trabajo += [pscustomobject]@{ Ruta = $ruta; Nombre = $g.Name; Bom = $bom; Texto = $texto; Posiciones = $posiciones; Ediciones = $g.Group }
}Write-Host ("Plan válido: {0} ediciones en {1} archivos; el nombre antiguo está en cada posición." -f $ediciones.Count, $grupos.Count)
foreach ($t in $trabajo | Select-Object -First 12) { Write-Host ("  {0,3}  {1}" -f $t.Ediciones.Count, $t.Nombre) }
if ($trabajo.Count -gt 12) { Write-Host "  ... y $($trabajo.Count - 12) archivos más" }
if ($fueraDelIndice.Count) { Write-Host ''; Write-Host 'Fuera del índice (no se tocan; cámbialos a mano o añádelos a pastree-mcp.json):' -ForegroundColor Yellow; $fueraDelIndice | ForEach-Object { Write-Host "  $_" } }

if (-not $Aplicar) { Write-Host ''; Write-Host 'Simulación: no se ha escrito nada. Añade -Aplicar para aplicarlo.'; return }

# 2. Los archivos afectados no deben tener cambios sin confirmar (salvo -Forzar).
if (-not $Forzar -and (Test-Path (Join-Path $carpeta '.git'))) {
    $sucios = @(& git -C $carpeta status --porcelain -- ($trabajo | ForEach-Object { $_.Nombre }) 2>$null | Where-Object { $_ })
    if ($sucios.Count) { throw ("Hay cambios sin confirmar en archivos del plan; confírmalos o usa -Forzar:`n" + (($sucios | Select-Object -First 8) -join "`n")) }
}

# 3. Escritura. De la última posición a la primera, para que los desplazamientos no se muevan.
foreach ($t in $trabajo) {
    $sb = New-Object System.Text.StringBuilder $t.Texto
    foreach ($desde in ($t.Posiciones | Sort-Object -Descending)) {
        [void]$sb.Remove($desde, $antiguo.Length).Insert($desde, $NuevoNombre)
    }
    [IO.File]::WriteAllText($t.Ruta, $sb.ToString(), (New-Object System.Text.UTF8Encoding($t.Bom)))
}
Write-Host ("Aplicado: {0} ediciones en {1} archivos. Compila y pasa las pruebas." -f $ediciones.Count, $trabajo.Count) -ForegroundColor Green