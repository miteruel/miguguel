# Copyright: Antonio Alcazar Ruiz 2026
# Genera docs\HERRAMIENTAS_MCP.md a partir de los registros de herramientas de MiGuguel.Web.Mcp.pas.
# Así la tabla siempre coincide con el código: no hay que mantenerla a mano.
# Uso: powershell -ExecutionPolicy Bypass -File tools\generar-herramientas-mcp.ps1
# -Salida: escribe el resultado en otra ruta en vez de docs\HERRAMIENTAS_MCP.md (para comparar sin tocar el proyecto).
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot), [string]$Salida = '')

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$fuente = Join-Path $Raiz 'src\Web\MiGuguel.Web.Mcp.pas'
$salida = if ($Salida -ne '') { $Salida } else { Join-Path $Raiz 'docs\HERRAMIENTAS_MCP.md' }

# Las herramientas están repartidas en varias unidades por grupo: se leen todas.
# Cada grupo tiene su unidad de herramientas: MiGuguel.Web.Mcp.<grupo>.pas.
$fuentes = @($fuente) + @(Get-ChildItem (Join-Path $Raiz 'src\Web') -Filter 'MiGuguel.Web.Mcp.*.pas' | ForEach-Object { $_.FullName })
$texto = ($fuentes | ForEach-Object { [System.IO.File]::ReadAllText($_, $utf8) }) -join "`n"

# Cada registro es Herramienta('nombre', Tr('descripción' + 'partes…'), Esquema(...)); antes de la fase 5 del plan
# multilingüe, sin el Tr. La tabla sale del texto en español, que es la clave del catálogo.
# La descripción puede repartirse en varias cadenas unidas con +, y acabar en una función (NotaApagado en los plugins,
# que añade el estado en marcha): esa parte no entra en la tabla.
$patron = "Herramienta\('(?<nombre>[a-z_0-9]+)',\s*(?:Tr\(\s*)?(?<desc>(?:'(?:[^']|'')*'\s*(?:\+\s*)?)+)\)?\s*(?:\+\s*)?(?:[A-Za-z]\w*\s*)?,"
$coincidencias = [regex]::Matches($texto, $patron, [System.Text.RegularExpressions.RegexOptions]::Singleline)

$filas = @()
foreach ($c in $coincidencias) {
    $partes = [regex]::Matches($c.Groups['desc'].Value, "'((?:[^']|'')*)'")
    $descripcion = ''
    foreach ($p in $partes) {
        $descripcion += $p.Groups[1].Value.Replace("''", "'")
    }
    $filas += [pscustomobject]@{ Nombre = $c.Groups['nombre'].Value; Descripcion = $descripcion.Trim() }
}

# Riesgo, confirmación y permisos de cada herramienta salen de su ficha (MiGuguel.Nucleo.Herramientas.pas).
$catalogo = [System.IO.File]::ReadAllText((Join-Path $Raiz 'src\Nucleo\MiGuguel.Nucleo.Herramientas.pas'), $utf8)
$patronFicha = "Ficha\('(?<n>[a-z_0-9]+)', '(?<g>[a-z]+)', \[[^\]]*\],\s*rr(?<riesgo>\w+), cf(?<conf>\w+), '(?<perm>[^']*)'\);"
$fichas = @{}
foreach ($m in [regex]::Matches($catalogo, $patronFicha)) {
    $conf = switch ($m.Groups['conf'].Value) { 'Ninguna' { 'ninguna' } 'Parametro' { 'confirmar=1' } 'Humana' { 'humana' } default { $m.Groups['conf'].Value } }
    $fichas[$m.Groups['n'].Value] = [pscustomobject]@{ Riesgo = $m.Groups['riesgo'].Value.ToLowerInvariant(); Confirmacion = $conf; Permisos = $m.Groups['perm'].Value.Replace(',', ', ') }
}

$lineas = @()
$lineas += '# Herramientas MCP de MiGuguel'
$lineas += ''
$lineas += ('Generado desde `src\Web\MiGuguel.Web.Mcp.pas` por `tools\generar-herramientas-mcp.ps1`. No editar a mano.')
$lineas += ''
$lineas += ('Total: {0} herramientas.' -f $filas.Count)
$lineas += ''
$lineas += 'Riesgo, confirmación y permisos salen de la ficha de cada herramienta (`src\Nucleo\MiGuguel.Nucleo.Herramientas.pas`) y viajan en el campo `_meta` de `tools/list`. Riesgo: `low` lee, `medium` escribe en el índice o en los datos de MiGuguel, `high` cambia cosas difíciles de deshacer, `critical` ejecuta código, actúa sobre otra máquina, comunica hacia fuera, da acceso o actúa en bloque sobre archivos. Confirmación: `ninguna`, `confirmar=1` (una vista previa que el propio agente confirma, no una persona) o `humana` (una persona aprueba en otro sitio). Las de riesgo alto o crítico sin confirmación son una deuda conocida que vigila una prueba.'
$lineas += ''
$lineas += '| Herramienta | Riesgo | Confirmación | Permisos | Qué hace |'
$lineas += '|---|---|---|---|---|'
foreach ($f in ($filas | Sort-Object Nombre)) {
    $ficha = $fichas[$f.Nombre]
    if ($null -eq $ficha) { $ficha = [pscustomobject]@{ Riesgo = '?'; Confirmacion = '?'; Permisos = '?' } }
    $lineas += ('| `{0}` | {1} | {2} | {3} | {4} |' -f $f.Nombre, $ficha.Riesgo, $ficha.Confirmacion, $ficha.Permisos, $f.Descripcion.Replace('|', '\|'))
}

[System.IO.File]::WriteAllText($salida, ($lineas -join "`r`n") + "`r`n", $utf8)
Write-Output ("Escritas {0} herramientas en {1}" -f $filas.Count, $salida)
