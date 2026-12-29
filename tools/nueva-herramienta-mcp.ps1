# Copyright: Antonio Alcazar Ruiz 2026
# Crea el esqueleto de una herramienta MCP nueva en MiGuguel.Web.Mcp.Calidad.pas (manejador, registro y despacho) y su
# ficha en MiGuguel.Nucleo.Herramientas.pas (grupo calidad, sin rasgos). No toca el resto del proyecto: al final indica
# lo que falta (lógica, rasgos, prueba, y el manual si hace falta).
# Uso: powershell -ExecutionPolicy Bypass -File tools\nueva-herramienta-mcp.ps1 -Nombre mi_herramienta -Descripcion "Qué hace"
param(
    [Parameter(Mandatory = $true)][string]$Nombre,
    [Parameter(Mandatory = $true)][string]$Descripcion,
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($true)
$fuente = Join-Path $Raiz 'src\Web\MiGuguel.Web.Mcp.Calidad.pas'
$catalogo = Join-Path $Raiz 'src\Nucleo\MiGuguel.Nucleo.Herramientas.pas'

if ($Nombre -notmatch '^[a-z][a-z_0-9]*$') {
    throw "El nombre debe ir en minúsculas, con letras, números o guion bajo (por ejemplo mi_herramienta)."
}
if ($Descripcion -match "'") {
    throw "La descripción no puede llevar comillas simples: escríbela sin ellas."
}

$texto = [System.IO.File]::ReadAllText($fuente, $utf8)
$nl = if ($texto.Contains("`r`n")) { "`r`n" } else { "`n" }
$textoCatalogo = [System.IO.File]::ReadAllText($catalogo, $utf8)
$nlCatalogo = if ($textoCatalogo.Contains("`r`n")) { "`r`n" } else { "`n" }

if ($texto.Contains("Herramienta('$Nombre',")) {
    throw "Ya existe una herramienta llamada '$Nombre' en MiGuguel.Web.Mcp.Calidad.pas."
}
if ($textoCatalogo.Contains("Ficha('$Nombre',")) {
    throw "Ya hay una ficha '$Nombre' en MiGuguel.Nucleo.Herramientas.pas."
}

# Nombre de función en PascalCase: mi_herramienta → HerramientaMiHerramienta.
$partes = $Nombre.Split('_') | ForEach-Object { if ($_.Length -gt 0) { $_.Substring(0, 1).ToUpper() + $_.Substring(1) } }
$funcion = 'Herramienta' + ($partes -join '')

$ancla_funcion = 'function HerramientaUsoHerramientas(AArgumentos: TJSONObject; AListaHerramientas: TFunc<TJSONObject>): TJSONObject;'
$ancla_registro = "  ALista.AddElement(Herramienta('uso_herramientas',"
$ancla_despacho = "  else if ANombre = 'uso_herramientas' then"
$ancla_ficha = "  Ficha('uso_herramientas', 'calidad', "
foreach ($ancla in @($ancla_funcion, $ancla_registro, $ancla_despacho)) {
    if (-not $texto.Contains($ancla)) {
        throw "No encuentro el punto de inserción: $ancla"
    }
}
if (-not $textoCatalogo.Contains($ancla_ficha)) {
    throw "No encuentro el punto de inserción del catálogo: $ancla_ficha"
}

$manejador = @(
    "function $funcion(AArgumentos: TJSONObject): TJSONObject;",
    "var",
    "  LTrabajo: TTrabajo;",
    "begin",
    "  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);",
    "  if Result = nil then",
    "    Result := ResultadoTexto('TODO: implementar $Nombre', False);",
    "end;",
    ""
) -join $nl

$registro = @(
    "  ALista.AddElement(Herramienta('$Nombre',",
    "    '$Descripcion',",
    "    Esquema([",
    "      'root|string|Nombre del trabajo.'], ['root'])));"
) -join $nl

$despacho = "  else if ANombre = '$Nombre' then$nl    Result := $funcion(AArgumentos)$nl"
$ficha = "  Ficha('$Nombre', 'calidad', [],$nlCatalogo    rrLow, cfNinguna, 'indice:leer');$nlCatalogo"

$texto = $texto.Replace($ancla_funcion, $manejador + $ancla_funcion)
$texto = $texto.Replace($ancla_registro, $registro + $nl + $ancla_registro)
$texto = $texto.Replace($ancla_despacho, $despacho + $ancla_despacho)
$textoCatalogo = $textoCatalogo.Replace($ancla_ficha, $ficha + $ancla_ficha)

[System.IO.File]::WriteAllText($fuente, $texto, $utf8)
[System.IO.File]::WriteAllText($catalogo, $textoCatalogo, $utf8)

Write-Output "Herramienta '$Nombre' añadida en MiGuguel.Web.Mcp.Calidad.pas (función $funcion) y su ficha en MiGuguel.Nucleo.Herramientas.pas."
Write-Output 'Falta a mano:'
Write-Output '  1. Sustituir el TODO por la lógica (la unidad de búsqueda, si la hay).'
Write-Output '  2. Revisar la ficha: grupo (calidad por defecto) y rasgos (rhEscribe si cambia algo, rhRed si llama a la red...).'
Write-Output '  3. Si la lógica va en una unidad nueva: registrarla en MiGuguel.dpr, MiGuguel.dproj y tests\MiGuguel.Tests.dpr.'
Write-Output '  4. Compilar con construir.cmd y ejecutar probar.cmd.'
Write-Output '  5. Regenerar la tabla: tools\generar-herramientas-mcp.ps1.'
