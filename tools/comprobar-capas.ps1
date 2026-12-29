# Copyright: Antonio Alcazar Ruiz 2026
# Guardarraíl de capas. Comprueba dos cosas sobre las unidades de src\ y las compara con una línea base (tools\capas-conocidas.txt):
#   1. Dirección de las dependencias. La capa es el segundo segmento del nombre (MiGuguel.<Capa>.<Nombre>) y cada una solo debe
#      usar capas de su nivel o inferiores: Nucleo(0) < Datos(1) < Parsers, Adaptadores(2) < Indexador, Semantica(3) < Busqueda,
#      Estructuras(4) < Aplicacion(5) < Web(6). Una unidad que usa otra de una capa superior es una dependencia «hacia arriba».
#   2. SQL dentro de la capa Web. Las unidades de Web no deben llevar consultas escritas (SELECT, INSERT, UPDATE, DELETE): eso
#      va en Datos o en Busqueda y Web lo llama. Es el trabajo de «sacar el SQL de los controladores». Cuenta la forma de una
#      consulta dentro de una cadena, no la palabra sola: SELECT ... FROM (la consulta puede seguir en las líneas siguientes),
#      SELECT f(), INSERT INTO, UPDATE <tabla> SET, DELETE FROM y WITH <nombre> AS (. Así un texto de interfaz como «UPDATE o DELETE…»
#      no es SQL. Se prueba con -Probar.
# La línea base lista lo que ya existía cuando se puso el guardarraíl. Es un trinquete: falla si aparece algo NUEVO y
# también si algo de la lista ya no ocurre (hay que quitarlo de la lista: así solo puede ir a menos). -ActualizarBase reescribe
# la lista con lo que hay ahora; úsalo a propósito, después de arreglar algo, y revisa el diff.
# Uso: powershell -ExecutionPolicy Bypass -File tools\comprobar-capas.ps1 [-ActualizarBase]
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot), [switch]$ActualizarBase, [switch]$Probar)

# Una cadena de Pascal que abre una consulta. El SELECT busca su FROM en los 600 caracteres siguientes, porque las consultas
# largas se parten en varias líneas concatenadas. Sin FROM solo cuenta la llamada a una función sin argumentos (SELECT changes()).
$patronSql = "'\s*(SELECT\s.{0,600}?\bFROM\s|SELECT\s+\w+\s*\(\s*\)|INSERT\s+(OR\s+\w+\s+)?INTO\s|UPDATE\s+[\w\.""]+\s+SET\s|DELETE\s+FROM\s|WITH\s+\w+\s+AS\s*\()"
function TieneSql([string]$texto) { [regex]::IsMatch($texto, $patronSql, 'IgnoreCase, Singleline') }

if ($Probar) {
    $casos = @(
        @{ T = "Q := 'SELECT id, nombre ' +`r`n  'FROM trabajos WHERE id = :id';"; E = $true },
        @{ T = "Q := 'INSERT INTO notas (texto) VALUES (:t)';"; E = $true },
        @{ T = "Q.Open('SELECT sqlite_version()');"; E = $true },
        @{ T = "Q := 'INSERT OR REPLACE INTO notas (texto) VALUES (:t)';"; E = $true },
        @{ T = "Q := 'UPDATE trabajos SET nombre = :n';"; E = $true },
        @{ T = "Q := 'DELETE FROM notas WHERE id = :id';"; E = $true },
        @{ T = "Q := 'WITH ult AS (SELECT 1) SELECT * FROM ult';"; E = $true },
        @{ T = "Aviso := 'UPDATE o DELETE sin WHERE: revisa la consulta';"; E = $false },
        @{ T = "Texto := 'Select una carpeta para empezar';"; E = $false },
        @{ T = "Texto := 'Delete: borra la nota';"; E = $false })
    $fallos = 0
    foreach ($c in $casos) {
        $r = TieneSql $c.T
        if ($r -ne $c.E) { $fallos++; Write-Host ("FALLA ({0} en vez de {1}): {2}" -f $r, $c.E, $c.T) -ForegroundColor Red }
    }
    if ($fallos) { exit 1 }
    Write-Host ("Detector de SQL: {0} casos correctos." -f $casos.Count)
    exit 0
}

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$nivel = @{ Nucleo = 0; Datos = 1; Parsers = 2; Adaptadores = 2; Indexador = 3; Semantica = 3; Busqueda = 4; Estructuras = 4; Aplicacion = 5; Web = 6 }

$ficheros = Get-ChildItem (Join-Path $Raiz 'src') -Recurse -Filter '*.pas' |
    Where-Object { $_.FullName -notmatch '\\(__recovery|__history)\\' }
$unidades = @{}
foreach ($f in $ficheros) {
    $texto = [IO.File]::ReadAllText($f.FullName, $utf8)
    $nombre = [regex]::Match($texto, '(?im)^\s*unit\s+([\w\.]+)\s*;').Groups[1].Value
    if ($nombre) { $unidades[$nombre] = $texto }
}
function Capa([string]$unidad) { $p = $unidad.Split('.'); if ($p.Count -gt 1 -and $p[0] -eq 'MiGuguel') { $p[1] } else { '' } }

$actual = New-Object System.Collections.Generic.List[string]
foreach ($nombre in $unidades.Keys) {
    $capa = Capa $nombre
    if (-not $nivel.ContainsKey($capa)) { continue }
    $texto = $unidades[$nombre]
    # 1. Dependencias hacia arriba
    $usos = [regex]::Matches($texto, '(?is)\buses\b(.*?);') | ForEach-Object { $_.Groups[1].Value }
    $destinos = [regex]::Matches(($usos -join ' '), 'MiGuguel\.[\w\.]+') | ForEach-Object { $_.Value } | Select-Object -Unique
    foreach ($d in $destinos) {
        if (-not $unidades.ContainsKey($d)) { continue }
        $capaD = Capa $d
        if ($nivel.ContainsKey($capaD) -and $nivel[$capaD] -gt $nivel[$capa]) { $actual.Add("dep $nombre -> $d") }
    }
    # 2. SQL escrita dentro de Web
    if ($capa -eq 'Web' -and (TieneSql $texto)) { $actual.Add("sql $nombre") }
}
$actual = @($actual | Sort-Object -Unique)

$rutaBase = Join-Path $PSScriptRoot 'capas-conocidas.txt'
if ($ActualizarBase) {
    $cabecera = @(
        '# Línea base del guardarraíl de capas (tools\comprobar-capas.ps1). Cada línea es algo que ya existía al ponerlo.',
        '#   dep A -> B : la unidad A usa B, de una capa superior.',
        '#   sql U      : la unidad de Web U lleva SQL escrita dentro.',
        '# Solo puede ir a menos: si arreglas algo, quita su línea (o ejecuta el script con -ActualizarBase y revisa el diff).')
    [IO.File]::WriteAllLines($rutaBase, ($cabecera + $actual), (New-Object System.Text.UTF8Encoding($true)))
    Write-Host ("Línea base escrita: {0} dependencias hacia arriba y {1} unidades de Web con SQL." -f @($actual | Where-Object { $_ -like 'dep *' }).Count, @($actual | Where-Object { $_ -like 'sql *' }).Count)
    exit 0
}

$base = @()
if (Test-Path $rutaBase) { $base = @([IO.File]::ReadAllLines($rutaBase, $utf8) | Where-Object { $_ -and -not $_.StartsWith('#') }) }
$nuevas = @($actual | Where-Object { $base -notcontains $_ })
$viejas = @($base | Where-Object { $actual -notcontains $_ })
foreach ($n in $nuevas) { Write-Host "NUEVA: $n" -ForegroundColor Red }
foreach ($v in $viejas) { Write-Host "YA NO OCURRE (quítala de tools\capas-conocidas.txt): $v" -ForegroundColor Yellow }
if ($nuevas.Count) {
    Write-Host 'Una capa baja no debe usar una alta, y Web no debe llevar SQL: mueve el código a la capa que le toca.' -ForegroundColor Red
}
if ($nuevas.Count -or $viejas.Count) { exit 1 }
Write-Host ("Capas al día: {0} dependencias hacia arriba y {1} unidades de Web con SQL, todas en la línea base." -f @($actual | Where-Object { $_ -like 'dep *' }).Count, @($actual | Where-Object { $_ -like 'sql *' }).Count)