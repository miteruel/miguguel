# Copyright: Antonio Alcazar Ruiz 2026
# Ejecuta construir.cmd (o probar.cmd con -Probar) y muestra solo lo que importa: errores, avisos de nuestro código que no
# estén en tools\avisos-conocidos.txt, y el resumen final. Oculta los avisos de vendor\MakerAi-13 (código de terceros,
# se cuentan), los avisos conocidos y las líneas de progreso de DUnitX. El código de salida es el del comando.
# Uso:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\resumen-compilacion.ps1 -Carpeta <salida> [-Perfil basico]
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\resumen-compilacion.ps1 -Probar
# -Carpeta es obligatoria al construir: compila fuera de la raíz para no tocar un MiGuguel.exe en marcha.
param(
    [string]$Carpeta = '',
    [string]$Perfil = '',
    [switch]$Probar
)

$ErrorActionPreference = 'Continue'
$raiz = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $raiz

if (-not $Probar -and $Carpeta -eq '') {
    Write-Output 'Falta -Carpeta: indica una carpeta de salida (por ejemplo $env:CLAUDE_JOB_DIR\tmp\salida-x).'
    exit 2
}

$conocidos = @()
$ficheroConocidos = Join-Path $PSScriptRoot 'avisos-conocidos.txt'
if (Test-Path -LiteralPath $ficheroConocidos) {
    $conocidos = @(Get-Content -LiteralPath $ficheroConocidos -Encoding UTF8 |
        ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' -and -not $_.StartsWith('#') })
}

if ($Probar) {
    $comando = Join-Path $raiz 'probar.cmd'
    $argumentos = @()
} else {
    $comando = Join-Path $raiz 'construir.cmd'
    $argumentos = @($Carpeta)
    if ($Perfil -ne '') { $argumentos += $Perfil }
}

# El compilador a veces imprime rutas absolutas: se pasan a relativas para que coincidan con la lista de avisos.
$lineas = @(& cmd.exe /c $comando @argumentos 2>&1 | ForEach-Object { ("$_".TrimEnd()) -replace [regex]::Escape($raiz + '\'), '' })
$codigo = $LASTEXITCODE

$ocultosVendor = 0
$ocultosConocidos = 0
$ocultosProgreso = 0
$ocultosCabecera = 0
$mostrar = New-Object System.Collections.Generic.List[string]

foreach ($linea in $lineas) {
    if ($linea -eq '') { continue }
    # Progreso de DUnitX: una línea de puntos por cada grupo de pruebas.
    if ($linea -match '^\.+$') { $ocultosProgreso++; continue }
    # Cabeceras y pancartas del compilador y de DUnitX.
    if ($linea -match '^(Embarcadero Delphi|Copyright \(c\)|\*|DUnitX)') { $ocultosCabecera++; continue }
    if ($linea -match '^(?<ruta>.+?)\(\d+\) (?<nivel>Warning|Hint|Error|Fatal): (?<codigo>[A-Z]\d+)') {
        $ruta = $Matches['ruta']
        $nivel = $Matches['nivel']
        $clave = $ruta + ' ' + $Matches['codigo']
        if ($ruta -like 'vendor\*') {
            # Un error en vendor sí es un fallo de la compilación: se muestra. Los avisos de terceros se cuentan.
            if ($nivel -eq 'Error' -or $nivel -eq 'Fatal') { $mostrar.Add($linea) } else { $ocultosVendor++ }
            continue
        }
        if ($conocidos -contains $clave) { $ocultosConocidos++; continue }
        $mostrar.Add($linea)
        continue
    }
    # Otras líneas de vendor (mensajes sin formato de aviso): se cuentan.
    if ($linea -match '^vendor\\') { $ocultosVendor++; continue }
    $mostrar.Add($linea)
}

foreach ($linea in $mostrar) { Write-Output $linea }
Write-Output ''
Write-Output ("Ocultos: {0} avisos de vendor\, {1} avisos conocidos (tools\avisos-conocidos.txt), {2} líneas de progreso, {3} cabeceras." -f `
    $ocultosVendor, $ocultosConocidos, $ocultosProgreso, $ocultosCabecera)
if ($codigo -eq 0) {
    Write-Output 'Resultado: correcto.'
} else {
    Write-Output ("Resultado: FALLO (código {0})." -f $codigo)
}
exit $codigo
