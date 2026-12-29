# Copyright: Antonio Alcazar Ruiz 2026
# Mide la herramienta MCP donde_va_esto: indexa el src\ de este proyecto en una copia aislada y, para cada descripción de
# evaluacion\donde-va-esto.json (una unidad real descrita en una frase; campo conjunto: diagnostico las que se usaron para mejorar la
# herramienta, reserva las escritas después, sin mirar el resultado), mira si propone su capa y si la unidad aparece entre las
# parecidas. La propuesta de la herramienta pide acertar la capa en 8 de cada 10.
#
# Uso:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\evaluar-donde-va-esto.ps1 [-Ejecutable <MiGuguel.exe>] [-Puerto 8093]
# Por defecto usa dcu\ayuda-herramienta\completo\MiGuguel.exe (lo deja tools\herramienta-ayuda.ps1, función Construir).
# No toca el servidor del usuario: usa una copia con puerto, base y carpeta propios (tools\copia-en-vivo.ps1).
#
# Las muestras las escribe una persona sin mirar el algoritmo. Si se añaden o se cambian para que la medida suba, deja de
# servir: añade muestras nuevas, no las retoques.

param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8093,
    [string]$Muestras = ''
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
if ($Ejecutable -eq '') { $Ejecutable = Join-Path $raiz 'dcu\ayuda-herramienta\completo\MiGuguel.exe' }
if ($Muestras -eq '') { $Muestras = Join-Path $raiz 'evaluacion\donde-va-esto.json' }
if (-not (Test-Path -LiteralPath $Ejecutable)) { throw "No existe $Ejecutable. Compila antes (herramienta-ayuda.ps1, Construir) o pasa -Ejecutable." }

$lista = Get-Content -LiteralPath $Muestras -Raw -Encoding UTF8 | ConvertFrom-Json
$carpeta = Join-Path $env:TEMP ('copia-dve-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = Iniciar-CopiaEnVivo -Carpeta $carpeta -Ejecutable $Ejecutable -Puerto $Puerto
try {
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'src' -Raiz (Join-Path $raiz 'src') -SegundosDeEspera 300
    $resumen = [ordered]@{}
    foreach ($m in $lista) {
        $texto = Llamar-Mcp -Copia $copia -Herramienta 'donde_va_esto' -Argumentos @{ root = 'src'; descripcion = $m.descripcion }
        $capa = ''
        if ($texto -match 'Capa más probable: (\w+)') { $capa = $Matches[1] }
        $capaBien = ($capa -eq $m.capa)
        $unidadBien = $texto.Contains($m.unidad)
        $conjunto = if ($m.conjunto) { [string]$m.conjunto } else { 'general' }
        if (-not $resumen.Contains($conjunto)) { $resumen[$conjunto] = @{ n = 0; capa = 0; unidad = 0 } }
        $resumen[$conjunto].n++
        if ($capaBien) { $resumen[$conjunto].capa++ }
        if ($unidadBien) { $resumen[$conjunto].unidad++ }
        '{0,-11} {1,-8} propuesta {2,-9} unidad {3,-3} {4}' -f $conjunto, $(if ($capaBien) { 'ACIERTA' } else { 'FALLA' }), $capa, $(if ($unidadBien) { 'sí' } else { 'no' }), $m.unidad
    }
    foreach ($c in $resumen.Keys) {
        "Conjunto ${c}: capa acertada $($resumen[$c].capa) de $($resumen[$c].n); unidad entre las parecidas $($resumen[$c].unidad) de $($resumen[$c].n)."
    }
} finally {
    Parar-CopiaEnVivo -Copia $copia
}