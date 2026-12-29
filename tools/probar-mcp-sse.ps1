# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo del prototipo SSE de /mcp (MiGuguel.Web.Mcp.Flujo) sobre una copia aislada, nunca el 8080.
# Uso:
#   .\tools\probar-mcp-sse.ps1 -Ejecutable <MiGuguel.exe compilado aparte> [-Puerto 8108]
# Comprueba: sin ?sse=1 la respuesta sigue siendo JSON; con ?sse=1 y Accept de SSE llega text/event-stream con la
# respuesta como evento; una herramienta larga con progressToken manda notifications/progress mientras dura; GET con
# ?sse=1 abre un flujo con latido; GET sin ?sse=1 sigue en 405; un Origin de fuera da 403; initialize por SSE anuncia
# listChanged (y sin SSE no); encender pastree desde /estado manda notifications/tools/list_changed por el GET abierto y
# quita la nota de apagado de sus herramientas; y al pararse el servidor (fin de la entrada estándar, como al pulsar
# Intro) con un GET abierto, el flujo se cierra y el proceso termina. Sale con 1 si algo falla.
param(
    [Parameter(Mandatory = $true)][string]$Ejecutable,
    [int]$Puerto = 8108
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$raiz = Split-Path -Parent $PSScriptRoot
$base = Join-Path ([IO.Path]::GetTempPath()) ('mg-sse-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$fallos = @()
function Comprobar([bool]$Condicion, [string]$Texto) {
    if ($Condicion) { Write-Host "  ok   $Texto" } else { Write-Host "  FALLA $Texto"; $script:fallos += $Texto }
}
# curl con el cuerpo en un archivo: así las comillas del JSON no pasan por la línea de órdenes.
function Pedir([string]$Url, [string]$Cuerpo = '', [string[]]$Cabeceras = @(), [int]$Segundos = 60) {
    $argumentos = @('-s', '-i', '-N', '--max-time', $Segundos)
    foreach ($c in $Cabeceras) { $argumentos += @('-H', $c) }
    if ($Cuerpo) {
        $archivo = Join-Path $base ('cuerpo-' + [guid]::NewGuid().ToString('N') + '.json')
        [IO.File]::WriteAllText($archivo, $Cuerpo, (New-Object Text.UTF8Encoding($false)))
        $argumentos += @('-X', 'POST', '-H', 'Content-Type: application/json', '--data-binary', "@$archivo")
    }
    $salida = & curl.exe @argumentos $Url
    return ($salida -join "`n")
}
# Un GET con ?sse=1 en segundo plano que escribe en un archivo; devuelve el proceso de curl.
# Start-Process junta los argumentos con espacios sin entrecomillar: los que llevan espacios van con comillas.
function Abrir-Flujo([string]$Url, [string]$Archivo, [int]$Segundos) {
    return Start-Process -FilePath curl.exe -ArgumentList @('-s', '-N', '--max-time', $Segundos, '-H', '"Accept: text/event-stream"', "`"$Url`"") `
        -RedirectStandardOutput $Archivo -WindowStyle Hidden -PassThru
}
function Leer-Compartido([string]$Archivo) {
    if (-not (Test-Path -LiteralPath $Archivo)) { return '' }
    $f = [IO.File]::Open($Archivo, 'Open', 'Read', 'ReadWrite')
    try { return (New-Object IO.StreamReader($f)).ReadToEnd() } finally { $f.Close() }
}

$copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
try {
    $url = "http://127.0.0.1:$Puerto/mcp"
    $lista = '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
    $sse = 'Accept: application/json, text/event-stream'

    Write-Host 'POST sin ?sse=1 (lo de siempre):'
    $r = Pedir $url $lista @($sse)
    Comprobar ($r -match 'Content-Type: application/json') 'sigue respondiendo JSON aunque el Accept admita SSE'

    Write-Host 'POST con ?sse=1:'
    $r = Pedir "$url`?sse=1" $lista @($sse)
    Comprobar ($r -match 'Content-Type: text/event-stream') 'responde text/event-stream'
    Comprobar ($r -notmatch 'Content-Length') 'sin Content-Length (el flujo acaba al cerrar)'
    Comprobar ($r -match "event: message`ndata: \{`"jsonrpc`":`"2.0`",`"id`":1,`"result`":\{`"tools`"") 'la respuesta llega como evento message'

    Write-Host 'Herramienta larga con progressToken (estado_indice esperando a un indexado en marcha):'
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'fuente' -Raiz (Join-Path $raiz 'src') -SinEsperar
    $larga = '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"estado_indice","arguments":{"root":"fuente","esperar":"14"},"_meta":{"progressToken":"p1"}}}'
    $r = Pedir "$url`?sse=1" $larga @($sse) 90
    $progresos = ([regex]::Matches($r, 'notifications/progress')).Count
    Write-Host "  ($progresos avisos de progreso)"
    Comprobar ($progresos -ge 1) 'llega al menos un notifications/progress mientras espera'
    Comprobar ($r -match '"progressToken":"p1"') 'el aviso lleva el progressToken de la petición'
    Comprobar ($r -match '"id":2,"result"') 'y al final la respuesta'

    Write-Host 'GET con ?sse=1 (flujo largo con latido):'
    $r = Pedir "$url`?sse=1" '' @('Accept: text/event-stream') 18
    Comprobar ($r -match 'Content-Type: text/event-stream') 'abre el flujo'
    Comprobar ($r -match ': latido') 'manda el latido antes de 18 s'

    Write-Host 'initialize:'
    $inicio = '{"jsonrpc":"2.0","id":3,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"prueba","version":"1"}}}'
    $r = Pedir "$url`?sse=1" $inicio @($sse)
    Comprobar ($r -match '"tools":\{"listChanged":true\}') 'con ?sse=1 anuncia tools.listChanged'
    $r = Pedir $url $inicio @($sse)
    Comprobar ($r -notmatch 'listChanged') 'sin ?sse=1 no lo anuncia (no tiene por dónde recibirlo)'

    Write-Host 'Encender pastree desde /estado con un GET abierto:'
    $r = Pedir $url $lista
    $antes = ([regex]::Matches($r, 'AHORA EST\S{1,6} APAGADO')).Count
    Write-Host "  ($antes herramientas con la nota de apagado)"
    Comprobar ($antes -ge 2) 'apagados, pastree y Atlas lo dicen en su descripción'
    $archivoFlujo = Join-Path $base 'flujo-aviso.txt'
    $curl = Abrir-Flujo "$url`?sse=1" $archivoFlujo 12
    Start-Sleep -Seconds 2
    $null = & curl.exe -s -X POST --data 'clave=pastree&valor=1' "http://127.0.0.1:$Puerto/estado/ajuste"
    $null = $curl.WaitForExit(15000)
    Comprobar ((Leer-Compartido $archivoFlujo) -match 'data: \{"jsonrpc":"2.0","method":"notifications/tools/list_changed"\}') 'llega notifications/tools/list_changed por el GET'
    $r = Pedir $url $lista
    $despues = ([regex]::Matches($r, 'AHORA EST\S{1,6} APAGADO')).Count
    Comprobar ($despues -eq $antes - 4) "la lista cambia de verdad: pastree ya no lleva la nota ($antes -> $despues)"

    Write-Host 'GET sin ?sse=1:'
    $r = Pedir $url '' @('Accept: text/event-stream') 10
    Comprobar ($r -match '^HTTP/1.1 405') 'sigue en 405'

    Write-Host 'Origin de fuera:'
    $r = Pedir "$url`?sse=1" $lista @($sse, 'Origin: http://ejemplo.com') 10
    Comprobar ($r -match '^HTTP/1.1 403') 'se rechaza con 403, igual que sin SSE'

    Write-Host 'Parar el servidor con un GET abierto:'
    $archivoParada = Join-Path $base 'flujo-parada.txt'
    $curl = Abrir-Flujo "$url`?sse=1" $archivoParada 120
    Start-Sleep -Seconds 2
    $servidor = Get-Process -Name MiGuguel -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$($copia.Carpeta)*" } | Select-Object -First 1
    # El lanzador es «ping -t | MiGuguel.exe»: matar solo el ping cierra la entrada estándar, y el servidor se para
    # como al pulsar Intro (Detener), no a la fuerza.
    $procesos = @(Get-CimInstance Win32_Process)
    $lanzador = Join-Path $copia.Carpeta 'lanzar.cmd'
    $familia = @($procesos | Where-Object { $_.CommandLine -and $_.CommandLine -like "*$lanzador*" } | ForEach-Object { $_.ProcessId })
    $nuevos = $familia
    while ($nuevos.Count -gt 0) {
        $nuevos = @($procesos | Where-Object { $nuevos -contains $_.ParentProcessId } | ForEach-Object { $_.ProcessId })
        $familia += $nuevos
    }
    $ping = @($procesos | Where-Object { $_.Name -eq 'PING.EXE' -and $familia -contains $_.ProcessId })
    Comprobar ($ping.Count -eq 1 -and $servidor) 'encuentra el ping del lanzador y el servidor de la copia'
    $reloj = [Diagnostics.Stopwatch]::StartNew()
    foreach ($p in $ping) { Stop-Process -Id $p.ProcessId -Force }
    $cerrado = $curl.WaitForExit(15000)
    $segundosFlujo = [math]::Round($reloj.Elapsed.TotalSeconds, 1)
    $terminado = $servidor -and $servidor.WaitForExit(30000)
    $segundosServidor = [math]::Round($reloj.Elapsed.TotalSeconds, 1)
    Comprobar $cerrado "el flujo GET se cierra ($segundosFlujo s)"
    Comprobar $terminado "el servidor termina solo ($segundosServidor s), sin esperar a que el cliente cuelgue"
    if (-not $cerrado) { Stop-Process -Id $curl.Id -Force -ErrorAction SilentlyContinue }
} finally {
    Parar-CopiaEnVivo -Copia $copia
    Remove-Item -Recurse -Force -LiteralPath $base -ErrorAction SilentlyContinue
}
if ($fallos.Count -gt 0) { Write-Host "$($fallos.Count) comprobaciones fallan."; exit 1 }
Write-Host 'Todo correcto.'
