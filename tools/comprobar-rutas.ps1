# Copyright: Antonio Alcazar Ruiz 2026
# Comprueba que cada ruta web está cableada en sus tres sitios: el enum TRutaWeb, la definición (Definir) y el
# despacho (un caso «rwNombre:» en algún controlador). No comprueba las respuestas HTTP: solo el cableado.
# Uso: powershell -ExecutionPolicy Bypass -File tools\comprobar-rutas.ps1
# Sale con código 1 si alguna ruta está incompleta.
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot))

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$carpetaWeb = Join-Path $Raiz 'src\Web'
$enumFuente = [IO.File]::ReadAllText((Join-Path $carpetaWeb 'MiGuguel.Web.Rutas.pas'), $utf8)

$bloque = [regex]::Match($enumFuente, 'TRutaWeb\s*=\s*\((?<cuerpo>.*?)\);', 'Singleline').Groups['cuerpo'].Value
$enEnum = @([regex]::Matches($bloque, 'rw[A-Za-z0-9_]+') | ForEach-Object { $_.Value } | Sort-Object -Unique)

$texto = (Get-ChildItem $carpetaWeb -Filter '*.pas' | ForEach-Object { [IO.File]::ReadAllText($_.FullName, $utf8) }) -join "`n"

# Definir('GET', '/ruta', rwNombre)
$definidas = @([regex]::Matches($texto, "Definir\('[A-Z]+',\s*'[^']*',\s*(?<r>rw[A-Za-z0-9_]+)\)") |
    ForEach-Object { $_.Groups['r'].Value } | Sort-Object -Unique)

# Casos de despacho: «rwA: ...» o «rwA, rwB: ...» al principio de línea
$despachadas = @()
foreach ($linea in ($texto -split "`n")) {
    $m = [regex]::Match($linea, '^\s*((?:rw[A-Za-z0-9_]+\s*,\s*)*rw[A-Za-z0-9_]+)\s*:(?!=)')
    if ($m.Success) {
        $despachadas += @($m.Groups[1].Value -split '\s*,\s*')
    }
}
$despachadas = @($despachadas | Sort-Object -Unique)

$fallos = @()
$sinDefinir = @($enEnum | Where-Object { $_ -ne 'rwNoEncontrada' -and $definidas -notcontains $_ })
$sinDespacho = @($definidas | Where-Object { $despachadas -notcontains $_ })
$desconocidas = @($definidas | Where-Object { $enEnum -notcontains $_ })

if ($sinDefinir.Count -gt 0) { $fallos += "en el enum pero sin Definir: $($sinDefinir -join ', ')" }
if ($sinDespacho.Count -gt 0) { $fallos += "definidas pero sin caso de despacho: $($sinDespacho -join ', ')" }
if ($desconocidas.Count -gt 0) { $fallos += "definidas pero fuera del enum TRutaWeb: $($desconocidas -join ', ')" }

Write-Host "Rutas en el enum: $($enEnum.Count); definidas: $($definidas.Count); con despacho: $($despachadas.Count)"
if ($fallos.Count -eq 0) {
    Write-Host 'Todas las rutas están cableadas.'
    exit 0
}
$fallos | ForEach-Object { Write-Host "FALLO: $_" }
exit 1
