# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de los botones "Ventana" y "Consola" de /parejas sobre una copia aislada (puerto 8204 por defecto; nunca el 8080):
#  - apagados de fabrica: ni botones ni rutas (403);
#  - encendidos: los ajustes se guardan, lo que no vale se rechaza, 403 desde otro origen, el ingles;
#  - ninguna herramienta MCP lo ofrece.
# No abre ventanas, salvo con -Abrir: lanza la consola contra un puerto cerrado de este equipo y la cierra.
# Necesita python (mete una pareja de mentira en la base de la copia). Sale con 0 si todo sale como se espera y con 1 si no.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-conexion-parejas.ps1 -Ejecutable <MiGuguel.exe> [-Abrir]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param([string]$Ejecutable = '', [int]$Puerto = 8204, [switch]$Abrir)
$ErrorActionPreference = 'Stop'
if (-not $Ejecutable) { $Ejecutable = Join-Path (Split-Path -Parent $PSScriptRoot) 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Pedir([string]$Ruta, $Cuerpo = $null, [hashtable]$Cabeceras = @{}) {
    $p = @{ Uri = $url + $Ruta; UseBasicParsing = $true; TimeoutSec = 60; Headers = $Cabeceras }
    if ($Cuerpo) { $p.Method = 'Post'; $p.Body = $Cuerpo }
    try {
        $r = Invoke-WebRequest @p
        return @{ Codigo = [int]$r.StatusCode; Texto = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) }
    } catch [System.Net.WebException] {
        if (-not $_.Exception.Response) { throw }
        $s = $_.Exception.Response.GetResponseStream(); $s.Position = 0
        $l = New-Object IO.StreamReader($s, [Text.Encoding]::UTF8)
        return @{ Codigo = [int]$_.Exception.Response.StatusCode; Texto = $l.ReadToEnd() }
    }
}
function Meter-Parejas($Copia) {
    $guion = "import sqlite3,sys; c=sqlite3.connect(sys.argv[1],timeout=10); c.executemany('INSERT INTO parejas (id,nombre,url,secreto,creado) VALUES (?,?,?,?,?)',[(1,'casa','http://127.0.0.1:8081','x','2026-01-01'),(2,'rara','http://a&b:8081','x','2026-01-01')]); c.commit()"
    & python -I -c $guion (Join-Path $Copia.Carpeta 'datos\copia.db')
    if ($LASTEXITCODE) { throw 'No se pudieron meter las parejas de prueba.' }
}
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-conexion-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = $null
try {
    New-Item -ItemType Directory -Path $base | Out-Null
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'apagada') -Ejecutable $Ejecutable -Puerto $Puerto
    Meter-Parejas $copia
    $x = (Pedir '/parejas').Texto
    Comprobar 'apagado de fabrica: la pareja sale sin los botones' ($x.Contains('casa') -and -not $x.Contains('/parejas/conectar'))
    Comprobar 'apagado: conectar y ajustes dan 403' ((Pedir '/parejas/conectar' @{ id = 1; modo = 'consola' }).Codigo -eq 403 -and (Pedir '/parejas/ajustes?id=1').Codigo -eq 403)
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'encendida') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('ParejasConexion=1', 'McpHerramientas=todas', 'Idioma=auto')
    Meter-Parejas $copia
    $x = (Pedir '/parejas').Texto
    Comprobar 'encendido: Ventana, Consola y Ajustes en cada pareja' (([regex]::Matches($x, '/parejas/conectar')).Count -eq 4 -and $x.Contains('/parejas/ajustes?id=1'))
    $x = (Pedir '/parejas/ajustes?id=1').Texto
    Comprobar 'los ajustes empiezan con los puertos habituales' ($x.Contains('value="3389"') -and $x.Contains('value="22"')) $x
    $r = Pedir '/parejas/ajustes' @{ id = 1; usuario = 'CASA\ana'; ventana = '3390'; consola = '1' }
    Comprobar 'se guardan' ($r.Texto.Contains('aviso-ok')) $r.Texto
    $x = (Pedir '/parejas/ajustes?id=1').Texto
    Comprobar 'y se vuelven a leer' ($x.Contains('value="CASA\ana"') -and $x.Contains('value="3390"') -and $x.Contains('value="1"')) $x
    foreach ($malo in @(@{ usuario = 'a" & calc'; consola = '22' }, @{ usuario = '-oProxyCommand=calc'; consola = '22' }, @{ usuario = 'ana'; consola = '70000' })) {
        $r = Pedir '/parejas/ajustes' (@{ id = 1; ventana = '3389' } + $malo)
        Comprobar "se rechaza $($malo.usuario) / $($malo.consola)" ($r.Texto.Contains('class="aviso"')) $r.Texto
    }
    Comprobar 'lo rechazado no cambia nada' ((Pedir '/parejas/ajustes?id=1').Texto.Contains('value="CASA\ana"'))
    $r = Pedir '/parejas/conectar' @{ id = 2; modo = 'consola' }
    Comprobar 'una direccion rara no se abre' ($r.Texto.Contains('class="aviso"') -and $r.Texto.Contains('a&amp;b')) $r.Texto
    Comprobar 'una pareja que no existe da 404 y otro modo 400' ((Pedir '/parejas/conectar' @{ id = 99; modo = 'consola' }).Codigo -eq 404 -and (Pedir '/parejas/conectar' @{ id = 1; modo = 'otro' }).Codigo -eq 400)
    Comprobar 'desde otro origen, 403' ((Pedir '/parejas/conectar' @{ id = 1; modo = 'consola' } @{ Origin = 'http://malo.example' }).Codigo -eq 403)
    Comprobar 'en ingles' ((Pedir '/parejas' $null @{ 'Accept-Language' = 'en' }).Texto.Contains('>Console</button>'))
    # tools/list va por paginas.
    $lista = ''; $cursor = ''; $paginas = 0
    do {
        $params = @{}; if ($cursor) { $params.cursor = $cursor }
        $cuerpo = @{ jsonrpc = '2.0'; id = 1; method = 'tools/list'; params = $params } | ConvertTo-Json -Compress
        $pagina = (Invoke-WebRequest -Uri "$url/mcp" -Method Post -ContentType 'application/json' -UseBasicParsing -Body $cuerpo).Content
        $lista += $pagina; $cursor = ($pagina | ConvertFrom-Json).result.nextCursor; $paginas++
    } while ($cursor -and $paginas -lt 50)
    Comprobar 'ninguna herramienta MCP lo ofrece' ($lista -match '"name":\s*"parejas"' -and -not ($lista -match 'mstsc|ParejasConexion|parejas/conectar'))
    Comprobar 'sin RdcManagerXExe no se ofrece ni se abre' (-not (Pedir '/parejas').Texto.Contains('/parejas/rdcmanagerx') -and (Pedir '/parejas/rdcmanagerx' @{ rehacer = '' }).Codigo -eq 403)
    if ($Abrir) {
        $antes = Get-Date
        $r = Pedir '/parejas/conectar' @{ id = 1; modo = 'consola' }
        $mia = $null
        for ($i = 0; $i -lt 20 -and -not $mia; $i++) {
            Start-Sleep -Milliseconds 250
            $mia = Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" | Where-Object { $_.CreationDate -ge $antes -and $_.CommandLine -like '*OpenSSH\ssh.exe" -p 1 -l "CASA\ana" 127.0.0.1 *' } | Select-Object -First 1
        }
        Comprobar 'la consola se abre y espera a que se lea' ($r.Texto.Contains('aviso-ok') -and $null -ne $mia) $r.Texto
        if ($mia) { Stop-Process -Id $mia.ProcessId -Force }
    }
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    # Un RDCManagerX.exe de mentira que solo apunta lo que recibe: prueba lo que hace MiGuguel, no el programa de verdad.
    $falso = Join-Path $base 'RDCManagerX.exe'; $apunte = Join-Path $base 'recibido.txt'
    Add-Type -OutputType WindowsApplication -OutputAssembly $falso -TypeDefinition ('class P { static void Main(string[] a) { System.IO.File.WriteAllText(@"' + $apunte + '", string.Join("|", a)); } }')
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'con-rdc') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('ParejasConexion=1', "RdcManagerXExe=$falso")
    Meter-Parejas $copia
    $lista = Join-Path $copia.Carpeta 'datos\parejas-copia.rdcx'
    Comprobar 'con RdcManagerXExe sale el boton' ((Pedir '/parejas').Texto.Contains('/parejas/rdcmanagerx'))
    $r = Pedir '/parejas/rdcmanagerx' @{ rehacer = '' }
    for ($i = 0; $i -lt 40 -and -not (Test-Path -LiteralPath $apunte); $i++) { Start-Sleep -Milliseconds 250 }
    Comprobar 'lo abre con la lista' ($r.Texto.Contains('aviso-ok') -and (Test-Path -LiteralPath $apunte) -and [IO.File]::ReadAllText($apunte) -eq $lista) $r.Texto
    $j = [IO.File]::ReadAllText($lista) | ConvertFrom-Json
    Comprobar 'la lista lleva la pareja que vale, con ventana y consola' (@($j.root.children).Count -eq 1 -and $j.root.children[0].children[0].properties.name -eq '127.0.0.1' -and $j.root.children[0].children[1].settings.rdcmxProtocol.protocol -eq 'SSH')
    [IO.File]::WriteAllText($lista, 'cambiada')
    $r = Pedir '/parejas/rdcmanagerx' @{ rehacer = '' }
    Comprobar 'cambiada por la persona, no se pisa' ($r.Texto.Contains('rehacer') -and [IO.File]::ReadAllText($lista) -eq 'cambiada') $r.Texto
    $null = Pedir '/parejas/rdcmanagerx' @{ rehacer = '1' }
    Comprobar 'rehacerla guarda la suya aparte' ([IO.File]::ReadAllText($lista).Contains('formatVersion') -and @(Get-ChildItem (Join-Path $copia.Carpeta 'datos') -Filter '*.rdcx').Count -eq 2)
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    if (Test-Path -LiteralPath $base) { Remove-Item -Recurse -Force -LiteralPath $base -ErrorAction SilentlyContinue }
}
if ($fallos) { Write-Host "$fallos comprobaciones fallan."; exit 1 }
Write-Host 'Todo como se espera.'
