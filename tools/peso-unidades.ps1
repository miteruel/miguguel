# Copyright: Antonio Alcazar Ruiz 2026
# Muestra qué unidades pesan más en el ejecutable y cuáles desaparecen en el perfil básico.
# Compila los dos perfiles en carpetas temporales limpias (sin .dcu antiguos) y compara el tamaño de los .dcu.
# El tamaño del .dcu es una aproximación del peso en el ejecutable, no el tamaño exacto.
# Uso: powershell -ExecutionPolicy Bypass -File tools\peso-unidades.ps1 [-Top 20]
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [int]$Top = 20,
    [string]$BDS = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
)

$ErrorActionPreference = 'Stop'
$temporal = Join-Path $env:TEMP ('miguguel-peso-' + [guid]::NewGuid().ToString())
$fuentes = '-Usrc\Nucleo;src\Datos;src\Web;src\Indexador;src\Parsers;src\Busqueda;src\Semantica;src\Adaptadores'
$defBasico = '-DSIN_REVISION -DSIN_CALIDAD -DSIN_EQUIPO -DSIN_COORDINACION -DSIN_IA -DSIN_DOCUMENTACION -DSIN_GUGULLM -DSIN_PASTREE -DSIN_ATLAS -DSIN_API'

function Compilar([string]$Nombre, [string]$Definiciones) {
    $dcu = Join-Path $temporal "$Nombre-dcu"
    $bin = Join-Path $temporal "$Nombre-bin"
    New-Item -ItemType Directory -Force -Path $dcu, $bin | Out-Null
    $orden = "call `"$BDS\bin\rsvars.bat`" && cd /d `"$Raiz`" && `"$BDS\bin\dcc64.exe`" -B -Q -DDEBUG $Definiciones -NU`"$dcu`" -E`"$bin`" $fuentes MiGuguel.dpr"
    cmd /c $orden | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "La compilación del perfil $Nombre ha fallado." }
    return $dcu
}

try {
    Write-Host 'Compilando perfil completo y básico en carpetas temporales...'
    $dcuCompleto = Compilar 'completo' ''
    $dcuBasico = Compilar 'basico' $defBasico

    $tamanos = @{}
    foreach ($f in Get-ChildItem $dcuCompleto -Filter '*.dcu') { $tamanos[$f.BaseName] = $f.Length }
    $basico = @{}
    foreach ($f in Get-ChildItem $dcuBasico -Filter '*.dcu') { $basico[$f.BaseName] = $f.Length }

    $total = ($tamanos.Values | Measure-Object -Sum).Sum
    $soloCompleto = $tamanos.Keys | Where-Object { -not $basico.ContainsKey($_) } | Sort-Object { -$tamanos[$_] }

    Write-Host ''
    Write-Host ("Unidades: completo {0}, básico {1}. Tamaño total de los .dcu del completo: {2:N0} KB." -f $tamanos.Count, $basico.Count, ($total / 1KB))
    Write-Host ''
    Write-Host 'Unidades que el perfil básico no incluye (su peso sale del binario básico):'
    $suma = 0
    foreach ($u in $soloCompleto) {
        $suma += $tamanos[$u]
        Write-Host ('  {0,10:N0} KB  {1}' -f ($tamanos[$u] / 1KB), $u)
    }
    Write-Host ('  Total que el básico no trae: {0:N0} KB' -f ($suma / 1KB))
    Write-Host ''
    Write-Host "Las $Top unidades más grandes del perfil completo:"
    foreach ($u in ($tamanos.Keys | Sort-Object { -$tamanos[$_] } | Select-Object -First $Top)) {
        Write-Host ('  {0,10:N0} KB  {1}' -f ($tamanos[$u] / 1KB), $u)
    }
}
finally {
    if (Test-Path $temporal) { Remove-Item -Recurse -Force $temporal -ErrorAction SilentlyContinue }
}
