# Copyright: Antonio Alcazar Ruiz 2026
# Comprueba que el registro del proyecto está completo:
#  1. Cada ruta web (TRutaWeb) aparece en el enum, en DefinicionesRutas (Definir) y en el despacho (Despachar).
#  2. Cada .pas de src\ está en MiGuguel.dpr y en MiGuguel.dproj.
#  3. Cada test de tests\ está en tests\MiGuguel.Tests.dpr.
# Uso: powershell -ExecutionPolicy Bypass -File tools\comprobar-registro.ps1
# Sale con código 1 si falta algo.
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot))

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$problemas = @()

# 1. Rutas web -------------------------------------------------------------
# El enum vive en Rutas.pas; Definir y los casos de despacho, en el enrutador y en las unidades de grupo.
$enrutador = [System.IO.File]::ReadAllText((Join-Path $Raiz 'src\Web\MiGuguel.Web.Enrutador.pas'), $utf8)
$rutas = [System.IO.File]::ReadAllText((Join-Path $Raiz 'src\Web\MiGuguel.Web.Rutas.pas'), $utf8)
# Cada grupo tiene su unidad de rutas: MiGuguel.Web.Rutas.<grupo>.pas.
$grupos = (Get-ChildItem (Join-Path $Raiz 'src\Web') -Filter 'MiGuguel.Web.Rutas.*.pas' | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName, $utf8) }) -join "`n"
$enrutador = $enrutador + "`n" + $grupos
# rwNoEncontrada es la ruta por defecto: no tiene Definir ni despacho.
$excluidas = @('rwNoEncontrada')
# Rutas de los servidores mínimos de los proyectos que genera TuGuguel (Web.Custom.* y Web.Minimo). No se registran
# en el enrutador principal: se definen en su propio servidor.
$excluidas += @('rwCustomBuscar', 'rwMinimoEstado', 'rwMinimoInicio', 'rwUtilidades', 'rwUtilidadesIndexar')

$enum = [regex]::Match($rutas, 'TRutaWeb\s*=\s*\((.*?)\);', 'Singleline').Groups[1].Value
$enumRutas = [regex]::Matches($enum, '\brw\w+') | ForEach-Object { $_.Value } | Where-Object { $excluidas -notcontains $_ } | Sort-Object -Unique

$definidas = [regex]::Matches($enrutador, "Definir\('[A-Z]+',\s*'[^']*',\s*(rw\w+)\)") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
# Un caso del despacho puede agrupar varias rutas: «rwA, rwB: …».
$despachadas = [regex]::Matches($enrutador, '(?m)^\s*((?:rw\w+\s*,\s*)*rw\w+)\s*:') |
    ForEach-Object { $_.Groups[1].Value -split '\s*,\s*' } | Sort-Object -Unique

foreach ($ruta in $enumRutas) {
    if ($definidas -notcontains $ruta) { $problemas += "Ruta $ruta sin Definir en DefinicionesRutas" }
    if ($despachadas -notcontains $ruta) { $problemas += "Ruta $ruta sin caso en Despachar" }
}
foreach ($ruta in $definidas) {
    if ($enumRutas -notcontains $ruta) { $problemas += "Definir usa $ruta, que no está en TRutaWeb" }
}

# 2. Unidades de src en el proyecto ------------------------------------------
$dpr = [System.IO.File]::ReadAllText((Join-Path $Raiz 'MiGuguel.dpr'), $utf8)
$dproj = [System.IO.File]::ReadAllText((Join-Path $Raiz 'MiGuguel.dproj'), $utf8)
$enDpr = [regex]::Matches($dpr, "in 'src\\([^']+)'") | ForEach-Object { $_.Groups[1].Value.ToLower() }
$enDproj = [regex]::Matches($dproj, 'DCCReference Include="src\\([^"]+)"') | ForEach-Object { $_.Groups[1].Value.ToLower() }

$fuentes = Get-ChildItem -Path (Join-Path $Raiz 'src') -Filter *.pas -Recurse
# Unidades de soporte de los proyectos que genera TuGuguel: no son del build principal, y algunas se registran solas
# en su initialization (rutas o arranque del servidor mínimo), así que no van en MiGuguel.dpr.
$soporteTuGuguel = @(
    'nucleo\miguguel.nucleo.configuracionminima.pas',
    'web\miguguel.web.custom.arranque.pas',
    'web\miguguel.web.custom.busqueda.pas',
    'web\miguguel.web.custom.utilidades.pas')
foreach ($f in $fuentes) {
    $relativa = $f.FullName.Substring((Join-Path $Raiz 'src').Length + 1)
    $clave = $relativa.ToLower()
    if ($soporteTuGuguel -contains $clave) { continue }
    if ($enDpr -notcontains $clave) { $problemas += "src\$relativa no está en MiGuguel.dpr" }
    if ($enDproj -notcontains $clave) { $problemas += "src\$relativa no está en MiGuguel.dproj" }
}

# 3. Tests ------------------------------------------------------------------
$dprTests = [System.IO.File]::ReadAllText((Join-Path $Raiz 'tests\MiGuguel.Tests.dpr'), $utf8)
$enDprTests = [regex]::Matches($dprTests, "(MiGuguel\.Tests\.\w+) in '") | ForEach-Object { $_.Groups[1].Value.ToLower() }
$pruebas = Get-ChildItem -Path (Join-Path $Raiz 'tests') -Filter 'MiGuguel.Tests.*.pas'
foreach ($p in $pruebas) {
    $unidad = [System.IO.Path]::GetFileNameWithoutExtension($p.Name).ToLower()
    if ($enDprTests -notcontains $unidad) { $problemas += "tests\$($p.Name) no está en tests\MiGuguel.Tests.dpr" }
}

Write-Output ("Rutas web: {0} · unidades src: {1} · pruebas: {2}" -f $enumRutas.Count, $fuentes.Count, $pruebas.Count)
if ($problemas.Count -eq 0) {
    Write-Output 'Registro completo.'
    exit 0
}
Write-Output ("Problemas ({0}):" -f $problemas.Count)
$problemas | ForEach-Object { Write-Output ("  " + $_) }
exit 1
