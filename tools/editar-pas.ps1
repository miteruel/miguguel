# Copyright: Antonio Alcazar Ruiz 2026
# Aplica cambios de texto a un fichero fuente conservando su codificación: el BOM y el fin de línea (CRLF o LF).
# Cada texto «antes» debe aparecer exactamente una vez en el fichero. Si alguno no encaja, no se escribe nada.
# Pensado para no tener que escribir scripts ad hoc (y no romper el BOM ni el CRLF) al cambiar un .pas.
# Uso:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\editar-pas.ps1 -Archivo src\X.pas -Cambios $CLAUDE_JOB_DIR\tmp\cambios.json [-Simular]
# El fichero de cambios es un JSON con una lista de objetos: [{"antes": "...", "despues": "..."}, ...]. Los cambios se aplican en
# orden, y cada uno se comprueba sobre el texto ya cambiado por los anteriores.
# Sale con 0 si todo encaja (y se escribe, salvo con -Simular), 1 si algún cambio no encaja, 2 si falta algún fichero.
param(
    [Parameter(Mandatory = $true)][string]$Archivo,
    [Parameter(Mandatory = $true)][string]$Cambios,
    [switch]$Simular
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $Archivo)) {
    Write-Output "No existe el fichero: $Archivo"
    exit 2
}
if (-not (Test-Path -LiteralPath $Cambios)) {
    Write-Output "No existe el fichero de cambios: $Cambios"
    exit 2
}

$ruta = (Resolve-Path -LiteralPath $Archivo).Path
$bytes = [System.IO.File]::ReadAllBytes($ruta)
$tieneBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
$inicio = if ($tieneBom) { 3 } else { 0 }
$texto = [System.Text.Encoding]::UTF8.GetString($bytes, $inicio, $bytes.Length - $inicio)
$usaCrlf = $texto.Contains("`r`n")
# Se trabaja con LF y al escribir se vuelve al fin de línea original.
$texto = $texto.Replace("`r`n", "`n")

# Por tubería, PowerShell 5.1 puede entregar un array de cambios como un único objeto: se parsea a una variable y se comprueba.
$analizado = ConvertFrom-Json -InputObject (Get-Content -LiteralPath $Cambios -Raw -Encoding UTF8)
$lista = @()
if ($analizado -is [array]) { $lista = $analizado } else { $lista = @($analizado) }
$total = @($lista).Count

$numero = 0
foreach ($cambio in $lista) {
    $numero++
    $antes = ([string]$cambio.antes).Replace("`r`n", "`n")
    $despues = ([string]$cambio.despues).Replace("`r`n", "`n")
    if ($antes.Length -eq 0) {
        Write-Output "Cambio $numero : el texto «antes» está vacío. No se escribió nada."
        exit 1
    }
    $encontrados = 0
    $posicion = $texto.IndexOf($antes, [System.StringComparison]::Ordinal)
    while ($posicion -ge 0) {
        $encontrados++
        $posicion = $texto.IndexOf($antes, $posicion + $antes.Length, [System.StringComparison]::Ordinal)
    }
    if ($encontrados -ne 1) {
        Write-Output ("Cambio {0}: el texto aparece {1} veces y debe aparecer exactamente una. No se escribió nada." -f $numero, $encontrados)
        Write-Output ("  Empieza por: " + $antes.Substring(0, [Math]::Min(70, $antes.Length)))
        exit 1
    }
    $texto = $texto.Replace($antes, $despues)
}

if ($Simular) {
    Write-Output ("Simulación: los {0} cambios encajan. El fichero no se ha tocado." -f $total)
    exit 0
}

$salida = if ($usaCrlf) { $texto.Replace("`n", "`r`n") } else { $texto }
$datos = [System.Text.Encoding]::UTF8.GetBytes($salida)
if ($tieneBom) {
    $datos = [byte[]](0xEF, 0xBB, 0xBF) + $datos
}
[System.IO.File]::WriteAllBytes($ruta, $datos)

Write-Output ("Aplicados {0} cambios en {1} (BOM: {2}, fin de línea: {3})." -f $total, $Archivo,
    $(if ($tieneBom) { 'sí' } else { 'no' }), $(if ($usaCrlf) { 'CRLF' } else { 'LF' }))
exit 0
