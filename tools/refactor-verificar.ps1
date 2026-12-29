# Copyright: Antonio Alcazar Ruiz 2026
# Verifica un renombrado que ya aplicó la herramienta MCP refactor_seguro: compila la unidad en los dos perfiles
# (tools\compilar-unidad.ps1), ejecuta las pruebas (tools\resumen-compilacion.ps1 -Probar) y, si algo falla o no se puede
# comprobar, devuelve el archivo a su copia de seguridad. Solo deja el cambio si compila y las pruebas pasan.
#
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\refactor-verificar.ps1 -Raiz <raiz> -Unidad <unidad> -Archivo <ruta> -Respaldo <ruta.bak>
# Los argumentos los pone la herramienta, nunca el cliente: Archivo debe estar dentro de la raíz y Respaldo ser un .bak que exista.
# Sale con 0 si el cambio queda aplicado y verificado, con 1 si lo ha revertido, y con 2 si no se puede ni empezar (argumentos
# no válidos): en ese caso no toca nada.
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [Parameter(Mandatory = $true)][string]$Unidad,
    [Parameter(Mandatory = $true)][string]$Archivo,
    [Parameter(Mandatory = $true)][string]$Respaldo
)

$ErrorActionPreference = 'Continue'

if ($Unidad -notmatch '^[A-Za-z][A-Za-z0-9_.]*$') { Write-Host "Nombre de unidad no válido: $Unidad"; exit 2 }
$raizCompleta = [System.IO.Path]::GetFullPath($Raiz).TrimEnd('\')
$archivoCompleto = [System.IO.Path]::GetFullPath($Archivo)
if (-not $archivoCompleto.StartsWith($raizCompleta + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
    Write-Host "El archivo no está dentro de la raíz del trabajo: $Archivo"
    exit 2
}
if (-not (Test-Path -LiteralPath $archivoCompleto -PathType Leaf)) { Write-Host "No existe el archivo: $Archivo"; exit 2 }
if (-not (Test-Path -LiteralPath $Respaldo -PathType Leaf) -or ([System.IO.Path]::GetExtension($Respaldo) -ne '.bak')) {
    Write-Host "No hay copia de seguridad (.bak) en: $Respaldo"
    exit 2
}

function Revertir([string]$Motivo) {
    Copy-Item -LiteralPath $Respaldo -Destination $archivoCompleto -Force
    Write-Host ''
    Write-Host "REVERTIDO: $Motivo."
    Write-Host "El archivo ha vuelto a su contenido anterior (copia en $Respaldo)."
    exit 1
}

function Ejecutar([string]$Script, [string[]]$Argumentos) {
    $ruta = Join-Path $raizCompleta $Script
    if (-not (Test-Path -LiteralPath $ruta)) { return $null }
    Push-Location $raizCompleta
    try {
        & powershell -NoProfile -ExecutionPolicy Bypass -File $ruta @Argumentos 2>&1 | ForEach-Object { Write-Host $_ }
        return $LASTEXITCODE
    } finally {
        Pop-Location
    }
}

Write-Host "Verificando el cambio en $Unidad ($archivoCompleto)"
foreach ($perfil in @('completo', 'basico')) {
    Write-Host "--- Compilando en el perfil $perfil"
    # -Raiz explícito: $PSScriptRoot dentro del param de un script lanzado con -File no es fiable.
    $codigo = Ejecutar 'tools\compilar-unidad.ps1' @('-Unidad', $Unidad, '-Perfil', $perfil, '-Raiz', $raizCompleta)
    if ($null -eq $codigo) { Revertir 'no hay tools\compilar-unidad.ps1: no puedo comprobar que compila' }
    if ($codigo -ne 0) { Revertir "no compila en el perfil $perfil" }
}
Write-Host '--- Ejecutando las pruebas'
$codigo = Ejecutar 'tools\resumen-compilacion.ps1' @('-Probar')
if ($null -eq $codigo) { Revertir 'no hay tools\resumen-compilacion.ps1: sin poder ejecutar las pruebas no se confirma el cambio' }
if ($codigo -ne 0) { Revertir 'las pruebas no pasan' }

Write-Host ''
Write-Host 'APLICADO Y VERIFICADO: compila en los dos perfiles y las pruebas pasan.'
Write-Host "Copia de seguridad del archivo anterior: $Respaldo (puedes borrarla)."
exit 0