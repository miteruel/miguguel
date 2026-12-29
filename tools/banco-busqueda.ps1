# Copyright: Antonio Alcazar Ruiz 2026
# Banco de consultas de la búsqueda: cada consulta de tools\banco-busqueda.json debe devolver su archivo esperado entre
# los primeros resultados. Solo lee: hace peticiones GET a /buscar y no escribe en la base.
# Uso: powershell -ExecutionPolicy Bypass -File tools\banco-busqueda.ps1 [-Url http://127.0.0.1:8080] [-Trabajo miguguel] [-Top 10]
# -Trabajo es el nombre del trabajo (el filtro «raíz» de la búsqueda usa el nombre, no la ruta).
# Muestra por consulta el puesto del archivo esperado (0 si no sale en los primeros -Top), y al final el acierto en el
# puesto 1, en los 5 primeros y el MRR (media de 1/puesto). Por defecto solo informa (-Minimo 0); con -Minimo 0.8, por ejemplo,
# sale con 1 si el acierto en los 5 primeros baja del 80 %.
param(
    [string]$Url = 'http://127.0.0.1:8080',
    [string]$Trabajo = 'miguguel',
    [int]$Top = 10,
    [double]$Minimo = 0
)

$ErrorActionPreference = 'Stop'
$bancoPath = Join-Path $PSScriptRoot 'banco-busqueda.json'
$banco = Get-Content -LiteralPath $bancoPath -Raw -Encoding UTF8 | ConvertFrom-Json

$filas = @()
foreach ($caso in $banco) {
    $consulta = [uri]::EscapeDataString($caso.consulta)
    $trabajoCodificado = [uri]::EscapeDataString($Trabajo)
    $html = (Invoke-WebRequest -Uri "$Url/buscar?q=$consulta&raiz=$trabajoCodificado" -UseBasicParsing -TimeoutSec 60).Content
    # Cada resultado trae el nombre de su archivo en un <h3>. Se cuenta cada archivo una sola vez, en orden de aparición.
    $archivos = @()
    # El nombre puede llevar etiquetas dentro (el término resaltado en <mark>): se quitan antes de comparar.
    foreach ($m in [regex]::Matches($html, 'class="resultado"><h3>(.*?)</h3>', 'Singleline')) {
        $nombre = ([regex]::Replace($m.Groups[1].Value, '<[^>]+>', '')).Trim()
        if ($archivos -notcontains $nombre) { $archivos += $nombre }
        if ($archivos.Count -ge $Top) { break }
    }
    $posicion = [array]::IndexOf($archivos, $caso.esperado) + 1
    $filas += [pscustomobject]@{ Consulta = $caso.consulta; Esperado = $caso.esperado; Puesto = $posicion; Primero = if ($archivos.Count) { $archivos[0] } else { '(ninguno)' } }
}

$filas | ForEach-Object {
    $marca = if ($_.Puesto -eq 0) { 'FALLA' } elseif ($_.Puesto -eq 1) { 'ok   ' } else { 'ok ' + $_.Puesto }
    "{0,-6} {1,-45} esperado {2} | primero: {3}" -f $marca, $_.Consulta, $_.Esperado, $_.Primero
}

$n = $filas.Count
$acierto1 = @($filas | Where-Object { $_.Puesto -eq 1 }).Count / $n
$acierto5 = @($filas | Where-Object { $_.Puesto -ge 1 -and $_.Puesto -le 5 }).Count / $n
$mrr = (($filas | ForEach-Object { if ($_.Puesto -ge 1) { 1 / $_.Puesto } else { 0 } }) | Measure-Object -Sum).Sum / $n
"`nConsultas: $n | acierto en 1: {0:P0} | en 5: {1:P0} | MRR: {2:N2}" -f $acierto1, $acierto5, $mrr

if ($acierto5 -lt $Minimo) { Write-Host "FALLO: el acierto en los 5 primeros ($([math]::Round($acierto5*100))%) baja del mínimo ($([math]::Round($Minimo*100))%)."; exit 1 }
exit 0
