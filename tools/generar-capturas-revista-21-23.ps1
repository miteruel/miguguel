# Copyright: Antonio Alcazar Ruiz 2026
# Capturas de la revista Lupa, numeros 21 a 23, sobre una copia aislada (puerto 8215; nunca el 8080) con src\Nucleo indexado:
#  - perfil.png: /perfil, lo que mas tarda, despues de unas cuantas visitas;
#  - movil.png: /calidad a 390 puntos de ancho;
#  - cierre.png: /estado despues de matar la copia (solo la suya) y volver a arrancarla: la sesion anterior no se cerro limpia.
# Para la copia y borra lo temporal al acabar. ASCII a proposito: PowerShell 5.1 lee mal el UTF-8 sin BOM.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\generar-capturas-revista-21-23.ps1 -Salida <carpeta>
param([Parameter(Mandatory = $true)][string]$Salida, [string]$Ejecutable = '', [int]$Puerto = 8215)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$base = Join-Path $env:TEMP ('miguguel-revista-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") |
    Where-Object { Test-Path $_ } | Select-Object -First 1
New-Item -ItemType Directory -Force -Path $base, $Salida | Out-Null
$url = "http://127.0.0.1:$Puerto"
$copia = $null

function Captura([string]$Nombre, [string]$Ruta, [int]$Ancho, [int]$Alto) {
    $png = Join-Path $Salida "$Nombre.png"
    Start-Process -FilePath $edge -Wait -ArgumentList @('--headless', '--disable-gpu', '--hide-scrollbars', '--no-first-run',
        "--user-data-dir=$base\edge-$Nombre", '--virtual-time-budget=5000', "--window-size=$Ancho,$Alto", "--screenshot=$png", "$url$Ruta")
    if (Test-Path $png) { "OK    $Nombre" } else { "FALLO $Nombre" }
}

try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'MiGuguel') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('Idioma=es')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre nucleo -Raiz (Join-Path $proyecto 'src\Nucleo') -Extensiones 'pas'
    foreach ($r in '/semantica?trabajo=1', '/buscar?q=begin', '/buscar?q=TRutas', '/calidad?trabajo=1', '/dependencias?trabajo=1', '/buscar?q=Idioma', '/semantica?trabajo=1') {
        try { $null = Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 "$url$r" } catch { "aviso: $r" }
    }
    Captura 'perfil' '/perfil' 1100 1300
    Captura 'movil' '/calidad?trabajo=1' 500 1100
    # El cuelgue: se mata la copia sin cerrarla y se vuelve a arrancar con su misma carpeta.
    Parar-CopiaEnVivo -Copia $copia -ConservarCarpeta
    Start-Process -FilePath cmd.exe -ArgumentList '/c', "`"$($copia.Carpeta)\lanzar.cmd`"" -WorkingDirectory $copia.Carpeta -WindowStyle Hidden
    for ($i = 0; $i -lt 20; $i++) {
        Start-Sleep -Seconds 1
        try { $null = Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 "$url/estado"; break } catch { }
    }
    Captura 'cierre' '/estado' 1100 1300
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Start-Sleep -Milliseconds 500
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
