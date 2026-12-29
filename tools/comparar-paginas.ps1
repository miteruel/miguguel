# Copyright: Antonio Alcazar Ruiz 2026
# Comprueba que un refactor no cambia lo que sale en las páginas: compila una referencia de git (HEAD por defecto) en una carpeta
# aparte, levanta esa versión y la actual en dos copias aisladas (ejecutable, base y puerto propios; nunca el 8080), les hace indexar
# lo mismo, pide las mismas URLs a las dos y compara el HTML una vez normalizado lo que cambia por naturaleza (rutas de la copia,
# puertos, fechas y tiempos). Sirve sobre todo para mover SQL de un controlador a Datos o Busqueda sin tocar la salida.
#
# Hace falta el ejecutable actual ya compilado (tools\resumen-compilacion.ps1 -Carpeta dcu\ayuda-herramienta\completo). La referencia
# se compila aquí (unos 25 s) a partir de git archive, con vendor\ enlazado, y la carpeta temporal se borra al final.
# Uso: powershell -File tools\comparar-paginas.ps1 -Urls '/errores','/perfil','/archivo/ver?id=1' [-Ref HEAD] [-Indexar <carpeta>]
#      [-Extensiones pas,csv] [-Mcp 'search_code','find_usages {"name":"X"}']
# Sale con 0 si todas las páginas coinciden y con 1 si alguna difiere o falla.
param(
    [Parameter(Mandatory = $true)][string[]]$Urls,
    [string]$Ref = 'HEAD',
    [string]$ExeNuevo = '',
    # Carpeta que indexan las dos copias (un trabajo llamado mg). Por defecto, src\Busqueda: pequeña y con código de verdad.
    [string]$Indexar = '',
    # Extensiones que se indexan de esa carpeta, separadas por comas (por ejemplo pas,dfm,csv).
    [string]$Extensiones = 'pas',
    [int]$PuertoBase = 8101,
    [int]$PuertoNuevo = 8102,
    # Segundos de espera tras indexar: /estado guarda sus recuentos 30 s.
    [int]$EsperaCache = 35,
    # Expresiones regulares de lo que varía de una ejecución a otra y no es lo que se comprueba (tamaños de disco, tiempos medidos...).
    # Lo que casan se sustituye por «X» antes de comparar. Ejemplo: '\d+,\d+ MB', '(?<=<td>)\d+,\d+(?=</td>)'.
    [string[]]$Ignorar = @(),
    # Llamadas MCP que se hacen a las dos copias antes de pedir las páginas, para que tengan datos (/uso-mcp, por ejemplo).
    # Cada una es el nombre de la herramienta y, si lleva argumentos, un espacio y su JSON. El trabajo de las copias se llama mg.
    [string[]]$Mcp = @()
)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
if (-not $ExeNuevo) { $ExeNuevo = Join-Path $raiz 'dcu\ayuda-herramienta\completo\MiGuguel.exe' }
if (-not (Test-Path -LiteralPath $ExeNuevo)) { throw "No existe ${ExeNuevo}: compila antes." }
if (-not $Indexar) { $Indexar = Join-Path $raiz 'src\Busqueda' }
if (@($PuertoBase, $PuertoNuevo) -contains 8080) { throw 'El 8080 es el servidor del usuario.' }
# Con -File, PowerShell entrega una lista separada por comas como una sola cadena: se separa por las comas que preceden a otra ruta.
$Urls = @($Urls | ForEach-Object { $_ -split ',(?=/)' } | Where-Object { $_ })

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-cmp-' + (Get-Date -Format 'yyyyMMddHHmmss'))
$base = Join-Path $tmp 'base'
$copiaA = $null; $copiaB = $null
$fallos = 0
try {
    New-Item -ItemType Directory -Path $base | Out-Null
    Write-Host "Compilando la referencia $Ref ..."
    # git archive: lo que había en la referencia, sin lo que el trabajo en curso haya cambiado
    $zip = Join-Path $tmp 'ref.tar'
    Push-Location $raiz
    try { & git archive --format=tar --output $zip $Ref src MiGuguel.dpr construir.cmd; if ($LASTEXITCODE -ne 0) { throw 'git archive falló.' } } finally { Pop-Location }
    & tar -xf $zip -C $base
    foreach ($f in 'MiGuguel.res', 'sqlite3.dll', 'vec0.dll') { Copy-Item (Join-Path $raiz $f) $base }
    foreach ($d in 'plantillas', 'estaticos', 'idioma') { Copy-Item -Recurse (Join-Path $raiz $d) $base }
    & cmd /c mklink /J (Join-Path $base 'vendor') (Join-Path $raiz 'vendor') | Out-Null
    & cmd /c ('"' + (Join-Path $base 'construir.cmd') + '" "' + (Join-Path $base 'out') + '"') | Out-Null
    $exeBase = Join-Path $base 'out\MiGuguel.exe'
    if (-not (Test-Path $exeBase)) { throw 'La referencia no compiló.' }

    $copiaA = Iniciar-CopiaEnVivo -Carpeta (Join-Path $tmp 'a') -Ejecutable $exeBase -Puerto $PuertoBase
    $copiaB = Iniciar-CopiaEnVivo -Carpeta (Join-Path $tmp 'b') -Ejecutable $ExeNuevo -Puerto $PuertoNuevo
    foreach ($c in $copiaA, $copiaB) { Nuevo-TrabajoEnCopia -Copia $c -Nombre mg -Raiz $Indexar -Extensiones $Extensiones -SegundosDeEspera 180 }
    foreach ($llamada in $Mcp) {
        $nombre, $json = $llamada -split ' ', 2
        foreach ($c in $copiaA, $copiaB) {
            $argumentos = @{}
            if ($json) { ($json | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $argumentos[$_.Name] = $_.Value } }
            Llamar-Mcp -Copia $c -Herramienta $nombre -Argumentos $argumentos | Out-Null
        }
    }
    Start-Sleep -Seconds $EsperaCache

    $normalizar = { param($t)
        $t = $t -replace 'miguguel-cmp-\d+\\[ab]', 'COPIA' -replace '\b810[0-9]\b', 'PUERTO'
        $t = $t -replace '\d{2}/\d{2}/\d{4} \d{2}:\d{2}:\d{2}', 'FECHA' -replace '\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}:\d{2}(\.\d+)?', 'FECHA'
        $t = $t -replace '\b\d+ ?(ms|s)\b', 'T'
        foreach ($patron in $Ignorar) { $t = [regex]::Replace($t, $patron, 'X') }
        $t }
    foreach ($u in $Urls) {
        $r = @()
        foreach ($p in $PuertoBase, $PuertoNuevo) {
            try { $resp = Invoke-WebRequest "http://127.0.0.1:$p$u" -UseBasicParsing -TimeoutSec 60; $r += "$($resp.StatusCode)`n" + $resp.Content }
            catch { $r += 'ERROR ' + $_.Exception.Message }
        }
        $x = & $normalizar $r[0]; $y = & $normalizar $r[1]
        # Una página que falla (o no existe) en las dos versiones no demuestra nada: es un fallo de la comprobación.
        if (-not $r[0].StartsWith("200`n") -or -not $r[1].StartsWith("200`n")) {
            $fallos++
            Write-Host ('  NO RESPONDE 200 {0}  (antes: {1}; ahora: {2})' -f $u, $r[0].Split("`n")[0], $r[1].Split("`n")[0]) -ForegroundColor Red
            continue
        }
        if ($x -ceq $y) { Write-Host ("  igual     {0}  ({1} caracteres)" -f $u, $x.Length) }
        else {
            $fallos++
            $i = 0; while ($i -lt [Math]::Min($x.Length, $y.Length) -and $x[$i] -ceq $y[$i]) { $i++ }
            $desde = [Math]::Max(0, $i - 70)
            Write-Host ("  DIFERENTE {0}  (primera diferencia en {1})" -f $u, $i) -ForegroundColor Red
            Write-Host ('     antes: ...' + $x.Substring($desde, [Math]::Min(160, $x.Length - $desde)))
            Write-Host ('     ahora: ...' + $y.Substring($desde, [Math]::Min(160, $y.Length - $desde)))
        }
    }
}
finally {
    if ($copiaA) { Parar-CopiaEnVivo -Copia $copiaA }
    if ($copiaB) { Parar-CopiaEnVivo -Copia $copiaB }
    # El enlace a vendor\ se quita antes de borrar, para no arrastrar el vendor de verdad.
    if (Test-Path (Join-Path $base 'vendor')) { & cmd /c rmdir (Join-Path $base 'vendor') | Out-Null }
    if ((Test-Path $tmp) -and -not (Test-Path (Join-Path $base 'vendor'))) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
if ($fallos) { Write-Host "$fallos página(s) distinta(s)." -ForegroundColor Red; exit 1 }
Write-Host 'Todas las páginas coinciden.'