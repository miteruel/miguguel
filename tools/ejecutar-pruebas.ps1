# Copyright: Antonio Alcazar Ruiz 2026
# Ejecuta solo algunas fixtures de DUnitX con el ejecutable de pruebas YA compilado (tests\*Tests.exe). No compila nada.
# Lo lanza la herramienta MCP pruebas_de: los nombres de las fixtures salen del propio proyecto, nunca del cliente.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\ejecutar-pruebas.ps1 -Raiz <raiz> -Filtro "Unidad.Clase,Unidad.Clase"
# Sale con el código del ejecutable (0 si pasan todas), o con 2 si el filtro no es válido o falta el ejecutable.
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [Parameter(Mandatory = $true)][string]$Filtro
)

$ErrorActionPreference = 'Continue'

# Solo nombres de DUnitX: letras, cifras, guion bajo, puntos y comas. Nada más llega a la línea de comandos.
if ($Filtro -notmatch '^[A-Za-z0-9_.,]+$') {
    Write-Host "El filtro no es válido: $Filtro"
    exit 2
}

$carpeta = Join-Path $Raiz 'tests'
$ejecutable = Get-ChildItem -LiteralPath $carpeta -Filter '*Tests.exe' -File -ErrorAction SilentlyContinue |
    Sort-Object -Property Name | Select-Object -First 1
if ($null -eq $ejecutable) {
    Write-Host "No hay ningún *Tests.exe en $carpeta. Compila las pruebas antes (probar.cmd)."
    exit 2
}

Write-Host "Ejecutable: $($ejecutable.FullName) (compilado el $($ejecutable.LastWriteTime.ToString('yyyy-MM-dd HH:mm')))"
Write-Host "Fixtures: $Filtro"
# El ejecutable busca sus DLL (vec0.dll...) junto a él: se ejecuta desde su carpeta.
Push-Location $carpeta
try {
    & $ejecutable.FullName "--run:$Filtro" -b 2>&1 | ForEach-Object { Write-Host $_ }
    $codigo = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $codigo
