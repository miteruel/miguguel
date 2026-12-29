# Comprueba las clausulas uses de src con el propio compilador (dcc64).
#
# Para cada unidad indexada de un uses: copia la unidad sin esa entrada en dcu\usos-compilador\copias, la compila y mira
# si el compilador sigue aceptandola. Si compila, el compilador no necesita esa unidad: es un uso sin usar exacto, para lo
# que el compilador resuelve (class helpers, sobrecargas, genericos, {$IFDEF}). La busqueda por texto de usos_sin_usar
# no ve esos casos.
#
# Limites: una unidad que solo se necesita por su initialization o finalization compila sin uso; si la unidad destino tiene
# esas secciones, el veredicto es revisar_inicializacion y no sin_uso_compilador. No se comprueban las unidades de la RTL
# ni de terceros (no estan en src).
#
# Uso:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\comprobar-uses-compilador.ps1
#   ... -Unidad MiGuguel.Datos.Hallazgos       solo las clausulas de esa unidad (nombre sin extension)
#   ... -Limite 20                             como mucho 20 compilaciones (para probar)
#   ... -Informe ruta.txt                      donde escribir el resultado (por defecto dcu\usos-compilador\informe.txt)
#
# Salida: una fila por clausula con su veredicto: sin_uso_compilador, usada, revisar_inicializacion o no_analizable.
# Lo que se compila va a dcu\usos-compilador: no toca dcu\Win64\Debug ni el ejecutable en marcha.

param(
    [string]$Unidad = '',
    [int]$Limite = 0,
    [string]$Informe = ''
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $raiz

$bds = if ($env:BDS) { $env:BDS } else { 'C:\Program Files (x86)\Embarcadero\Studio\37.0' }
if (-not (Test-Path -LiteralPath (Join-Path $bds 'bin\dcc64.exe'))) {
    throw "No encuentro dcc64.exe en $bds. Define la variable BDS con la carpeta de RAD Studio."
}

$salida = Join-Path $raiz 'dcu\usos-compilador'
$copias = Join-Path $salida 'copias'
$dcuSalida = Join-Path $salida 'dcu'
$binSalida = Join-Path $salida 'bin'
New-Item -ItemType Directory -Force -Path $copias, $dcuSalida, $binSalida | Out-Null
if ($Informe -eq '') { $Informe = Join-Path $salida 'informe.txt' }

# Las mismas rutas de busqueda que construir.cmd en el perfil completo.
$carpetasSrc = @('src\Nucleo', 'src\Datos', 'src\Web', 'src\Indexador', 'src\Parsers', 'src\Busqueda', 'src\Semantica',
    'src\Adaptadores', 'src\Estructuras', 'src\Aplicacion')
$vendor = @()
$incluirVendor = @()
if (Test-Path -LiteralPath 'vendor\MakerAi-13\Source\Agents\uMakerAi.Agents.pas') {
    $vendor = @('Agents', 'Chat', 'Core', 'Design', 'Embeddings', 'MCPClient', 'MCPServer', 'Memory', 'RAG', 'Tools', 'Utils') |
        ForEach-Object { "vendor\MakerAi-13\Source\$_" }
    # MakerAI 4.1 incluye uMakerAi.Version.inc (en Source\Core) desde unidades de otras carpetas.
    $incluirVendor = @('vendor\MakerAi-13\Source\Core')
}
$busqueda = (@($carpetasSrc) + $vendor) -join ';'

# Unidades de src por nombre (sin extension): solo estas se comprueban.
$unidades = @{}
Get-ChildItem -LiteralPath (Join-Path $raiz 'src') -Recurse -Filter '*.pas' | ForEach-Object {
    $unidades[$_.BaseName.ToLowerInvariant()] = $_.FullName
}

# Un solo fichero .cmd que compila la copia; los parametros van en variables de entorno (las rutas tienen espacios).
$runner = Join-Path $salida 'compilar-copia.cmd'
@'
@echo off
call "%UC_BDS%\bin\rsvars.bat" >nul
cd /d "%UC_RAIZ%"
"%UC_BDS%\bin\dcc64.exe" -Q -DDEBUG -NU"%UC_SALIDA%\dcu" -E"%UC_SALIDA%\bin" -I"%UC_DIR%" -U"%UC_BUSQUEDA%" "%UC_COPIA%" > "%UC_LOG%" 2>&1
exit /b %errorlevel%
'@ | Set-Content -LiteralPath $runner -Encoding ASCII

function Get-Secciones([string]$texto) {
    # Cada clausula uses de interface e implementation: posicion y longitud de la clausula completa (con uses y ;).
    $res = @()
    $posInt = [regex]::Match($texto, '(?im)^\s*interface\b')
    $posImp = [regex]::Match($texto, '(?im)^\s*implementation\b')
    if (-not $posInt.Success -or -not $posImp.Success) { return , $res }
    $rangos = @(
        [pscustomobject]@{ Nombre = 'interface'; Desde = $posInt.Index; Hasta = $posImp.Index },
        [pscustomobject]@{ Nombre = 'implementation'; Desde = $posImp.Index; Hasta = $texto.Length })
    foreach ($r in $rangos) {
        $sub = $texto.Substring($r.Desde, $r.Hasta - $r.Desde)
        $m = [regex]::Match($sub, '(?is)\buses\b(?<lista>[^;]*);')
        if ($m.Success) {
            $res += [pscustomobject]@{
                Seccion = $r.Nombre
                Inicio = $r.Desde + $m.Index
                Largo = $m.Length
                Lista = $m.Groups['lista'].Value
            }
        }
    }
    return , $res
}

function Get-Entradas([string]$lista) {
    # Entradas de la lista, cada una con su texto completo (incluye «in 'ruta'»). Null si hay comentarios o directivas dentro.
    if ($lista -match '//|\{|\(\*|\$') { return $null }
    $res = @()
    foreach ($parte in ($lista -split ',')) {
        $t = $parte.Trim()
        if ($t -ne '') {
            $res += [pscustomobject]@{ Nombre = ($t -split '\s+')[0]; Texto = $t }
        }
    }
    return , $res
}

$inicializacion = @{}
function Tiene-Inicializacion([string]$ruta) {
    if (-not $inicializacion.ContainsKey($ruta)) {
        $t = [System.IO.File]::ReadAllText($ruta, [System.Text.Encoding]::UTF8)
        $inicializacion[$ruta] = [regex]::IsMatch($t, '(?im)^\s*(initialization|finalization)\b')
    }
    return $inicializacion[$ruta]
}

$enc = New-Object System.Text.UTF8Encoding $true
$resultados = New-Object System.Collections.Generic.List[object]
$compilaciones = 0
$inicio = Get-Date

$archivos = Get-ChildItem -LiteralPath (Join-Path $raiz 'src') -Recurse -Filter '*.pas' | Sort-Object FullName
foreach ($archivo in $archivos) {
    if ($Unidad -ne '' -and $archivo.BaseName -ne $Unidad) { continue }
    $texto = [System.IO.File]::ReadAllText($archivo.FullName, [System.Text.Encoding]::UTF8)
    $rel = $archivo.FullName.Substring($raiz.Length + 1)

    foreach ($sec in (Get-Secciones $texto)) {
        $entradas = Get-Entradas $sec.Lista
        if ($null -eq $entradas) {
            $resultados.Add([pscustomobject]@{ Veredicto = 'no_analizable'; Unidad = $archivo.BaseName; Seccion = $sec.Seccion; Usa = '-'; Ruta = $rel })
            continue
        }
        for ($i = 0; $i -lt $entradas.Count; $i++) {
            $clave = $entradas[$i].Nombre.ToLowerInvariant()
            if (-not $unidades.ContainsKey($clave)) { continue }   # RTL o terceros: no se comprueban
            if ($Limite -gt 0 -and $compilaciones -ge $Limite) { break }

            $quedan = @()
            for ($j = 0; $j -lt $entradas.Count; $j++) {
                if ($j -ne $i) { $quedan += $entradas[$j].Texto }
            }
            if ($quedan.Count -gt 0) {
                $reemplazo = 'uses ' + ($quedan -join ', ') + ';'
            } else {
                $reemplazo = ''
            }
            $nuevo = $texto.Substring(0, $sec.Inicio) + $reemplazo + $texto.Substring($sec.Inicio + $sec.Largo)

            $nombreUnidad = $archivo.BaseName
            $copia = Join-Path $copias ($nombreUnidad + '.pas')
            [System.IO.File]::WriteAllText($copia, $nuevo, $enc)

            $env:UC_BDS = $bds
            $env:UC_RAIZ = $raiz
            $env:UC_SALIDA = $salida
            $env:UC_DIR = (@($archivo.DirectoryName) + $incluirVendor) -join ';'
            $env:UC_BUSQUEDA = $busqueda
            $env:UC_COPIA = $copia
            $env:UC_LOG = Join-Path $salida 'ultimo.log'
            & cmd.exe /c $runner | Out-Null
            $codigo = $LASTEXITCODE
            $compilaciones++

            # La copia tiene el mismo nombre de unidad: su .dcu se borra para que ninguna otra comprobacion lo use.
            Remove-Item -LiteralPath (Join-Path $dcuSalida ($nombreUnidad + '.dcu')) -Force -ErrorAction SilentlyContinue

            if ($codigo -eq 0) {
                $objetivo = $unidades[$clave]
                if (Tiene-Inicializacion $objetivo) { $veredicto = 'revisar_inicializacion' } else { $veredicto = 'sin_uso_compilador' }
            } else {
                $veredicto = 'usada'
            }
            $resultados.Add([pscustomobject]@{ Veredicto = $veredicto; Unidad = $nombreUnidad; Seccion = $sec.Seccion; Usa = $entradas[$i].Nombre; Ruta = $rel })
        }
    }
    if ($Limite -gt 0 -and $compilaciones -ge $Limite) { break }
}

$lineas = $resultados | ForEach-Object { "$($_.Veredicto)`t$($_.Unidad)`t$($_.Seccion)`t$($_.Usa)`t$($_.Ruta)" }
[System.IO.File]::WriteAllLines($Informe, [string[]]$lineas, $enc)

$resumen = $resultados | Group-Object Veredicto | ForEach-Object { "$($_.Name): $($_.Count)" }
Write-Host "Compilaciones: $compilaciones en $([int]((Get-Date) - $inicio).TotalSeconds) s"
Write-Host ($resumen -join '  ')
Write-Host "Informe: $Informe"
