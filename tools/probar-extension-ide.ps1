# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de lo que usa la extension de Delphi (carpeta ide\) sobre una copia aislada (puerto 8205 por defecto; nunca el 8080):
#  - apagado de fabrica: 403;
#  - la ficha de un archivo indexado, 404 si no lo esta, el token de la API, otro origen, el ingles;
#  - "Abrir en el IDE": lo recoge quien pregunta, con su linea;
#  - usos, busqueda, cambios desde el ultimo commit, el dia, quien ha tocado el archivo, y guardar notas y marcar hallazgos;
#  - ninguna herramienta MCP lo ofrece.
# No abre Delphi. No comprueba la ventana dentro del IDE.
# Sale con 0 si todo sale como se espera y con 1 si no.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-extension-ide.ps1 -Ejecutable <MiGuguel.exe>
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param([string]$Ejecutable = '', [int]$Puerto = 8205)
$ErrorActionPreference = 'Stop'
if (-not $Ejecutable) { $Ejecutable = Join-Path (Split-Path -Parent $PSScriptRoot) 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Pedir([string]$Ruta, [string]$Metodo = 'Get', [hashtable]$Cabeceras = @{}, [string]$Cuerpo = '') {
    $p = @{ Uri = $url + $Ruta; UseBasicParsing = $true; TimeoutSec = 60; Headers = $Cabeceras; Method = $Metodo; MaximumRedirection = 0; ErrorAction = 'SilentlyContinue' }
    if ($Metodo -eq 'Post') { $p.Body = $Cuerpo }
    try {
        $r = Invoke-WebRequest @p
        return @{ Codigo = [int]$r.StatusCode; Texto = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()); Destino = $r.Headers['Location'] }
    } catch [System.Net.WebException] {
        if (-not $_.Exception.Response) { throw }
        $s = $_.Exception.Response.GetResponseStream(); $s.Position = 0
        $l = New-Object IO.StreamReader($s, [Text.Encoding]::UTF8)
        return @{ Codigo = [int]$_.Exception.Response.StatusCode; Texto = $l.ReadToEnd() }
    }
}
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-ide-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = $null
try {
    New-Item -ItemType Directory -Path (Join-Path $base 'codigo & mas') | Out-Null
    $unidad = Join-Path $base 'codigo & mas\uUna.pas'
    [IO.File]::WriteAllText($unidad, "unit uUna;`r`n`r`ninterface`r`n`r`nprocedure Hola;`r`n`r`nimplementation`r`n`r`nprocedure Hola;`r`nbegin`r`nend;`r`n`r`nend.`r`n")
    [IO.File]::WriteAllText((Join-Path $base 'codigo & mas\uOtra.pas'), "unit uOtra;`r`n`r`ninterface`r`n`r`nuses`r`n  uUna;`r`n`r`nimplementation`r`n`r`nend.`r`n")
    $repo = Join-Path $base 'codigo & mas'
    foreach ($orden in @(@('init', '-q'), @('add', '.'), @('-c', 'user.name=prueba', '-c', 'user.email=prueba@example.invalid', 'commit', '-q', '-m', 'primero'))) { & git -C $repo $orden }
    $ruta = '?ruta=' + [Uri]::EscapeDataString($unidad)

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'apagada') -Ejecutable $Ejecutable -Puerto $Puerto
    Comprobar 'apagado de fabrica: 403' ((Pedir "/ide/unidad$ruta").Codigo -eq 403 -and (Pedir '/ide/recoger' 'Post').Codigo -eq 403 -and (Pedir "/ide/ver$ruta").Codigo -eq 403)
    Comprobar 'apagado, tampoco se guarda nada' ((Pedir '/ide/nota' 'Post').Codigo -eq 403 -and (Pedir '/ide/hallazgo' 'Post').Codigo -eq 403 -and (Pedir '/ide/hoy').Codigo -eq 403)
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'encendida') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('ExtensionIde=1', 'McpHerramientas=todas', 'Idioma=auto', 'EncargosTrabajos=prueba')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre prueba -Raiz (Join-Path $base 'codigo & mas')
    $null = Llamar-Mcp -Copia $copia -Herramienta registrar_decision -Argumentos @{ path = $unidad; text = 'se queda asi por la prueba' }
    $r = Pedir "/ide/unidad$ruta" 'Get' @{ 'Accept-Language' = 'es' }
    $f = $r.Texto | ConvertFrom-Json
    Comprobar 'la ficha del archivo abierto' ($r.Codigo -eq 200 -and $f.titulo -eq 'uUna.pas' -and $f.subtitulo -eq 'prueba') $r.Texto
    Comprobar 'con la decision y quien la usa' ($r.Texto.Contains('se queda asi por la prueba') -and $r.Texto.Contains('uOtra.pas')) $r.Texto
    Comprobar 'en mayusculas, el mismo' ((Pedir ('/ide/unidad?ruta=' + [Uri]::EscapeDataString($unidad.ToUpper()))).Codigo -eq 200)
    Comprobar 'en ingles' ((Pedir "/ide/unidad$ruta" 'Get' @{ 'Accept-Language' = 'en' }).Texto.Contains('Decisions'))
    Comprobar 'un archivo que existe y no esta indexado, 404' ((Pedir ('/ide/unidad?ruta=' + [Uri]::EscapeDataString("$env:WINDIR\win.ini"))).Codigo -eq 404)
    Comprobar 'sin ruta, 400' ((Pedir '/ide/unidad').Codigo -eq 400)
    $r = Pedir "/ide/ver$ruta"
    Comprobar 'ver lleva al visor' ($r.Codigo -eq 302 -and $r.Destino -eq $f.url) "$($r.Codigo) $($r.Destino)"
    Comprobar 'desde otro origen, 403' ((Pedir "/ide/unidad$ruta" 'Get' @{ Origin = 'http://malo.example' }).Codigo -eq 403 -and (Pedir '/ide/recoger' 'Post' @{ Origin = 'http://malo.example' }).Codigo -eq 403)
    Comprobar 'nada que abrir' ((Pedir '/ide/recoger' 'Post').Texto -eq '{"abrir":null}')

    $es = @{ 'Accept-Language' = 'es' }
    $r = Pedir "/ide/usos?nombre=uUna&ruta=$([Uri]::EscapeDataString($unidad))" 'Get' $es
    $u = $r.Texto | ConvertFrom-Json
    Comprobar 'usos, con su linea' ($r.Codigo -eq 200 -and $u.grupos[0].elementos[0].ruta -like '*uOtra.pas' -and $u.grupos[0].elementos[0].linea -eq 6) $r.Texto
    Comprobar 'lo que no es un nombre, 400' ((Pedir '/ide/usos?nombre=a%20b').Codigo -eq 400 -and (Pedir '/ide/usos').Codigo -eq 400)
    $b = (Pedir '/ide/buscar?q=%22procedure%20Hola%22' 'Get' $es).Texto | ConvertFrom-Json
    Comprobar 'buscar una frase' ($b.grupos[0].elementos[0].ruta -eq $unidad -and $b.url -like '/buscar?q=*') ($b | ConvertTo-Json -Depth 5)
    Comprobar 'buscar nada, 400' ((Pedir '/ide/buscar').Codigo -eq 400)
    $c = (Pedir "/ide/cambios$ruta" 'Get' $es).Texto | ConvertFrom-Json
    Comprobar 'sin cambios desde el commit' ($c.grupos.Count -eq 0 -and $c.subtitulo -match 'igual') ($c | ConvertTo-Json -Depth 5)
    [IO.File]::WriteAllText($unidad, [IO.File]::ReadAllText($unidad).Replace("begin`r`nend;", "begin`r`n  Beep;`r`nend;"))
    $c = (Pedir "/ide/cambios$ruta" 'Get' $es).Texto | ConvertFrom-Json
    Comprobar 'la linea cambiada, en su sitio' ($c.grupos.Count -eq 1 -and $c.grupos[0].elementos[0].texto -match 'Beep' -and $c.grupos[0].elementos[0].linea -eq 11) ($c | ConvertTo-Json -Depth 5)
    Comprobar 'los de un archivo sin indexar, 404' ((Pedir ('/ide/cambios?ruta=' + [Uri]::EscapeDataString("$env:WINDIR\win.ini"))).Codigo -eq 404)

    Comprobar 'nadie lo ha tocado' ((Pedir "/ide/toque$ruta").Texto -eq '{"toque":null}')
    $evento = @{ evento = 'PostToolUse'; sesion = 's1'; carpeta = $repo; herramienta = 'Edit'; ruta = $unidad; cliente = 'claude-code' } | ConvertTo-Json
    $null = Invoke-RestMethod -Uri "$url/bitacora/evento" -Method Post -ContentType 'application/json' -Body $evento -TimeoutSec 30
    $q = ((Pedir "/ide/toque$ruta" 'Get' $es).Texto | ConvertFrom-Json).toque
    Comprobar 'lo ha tocado un agente' ($q.texto -match '^claude-code' -and $q.clave -match '^a\d+$') ($q | ConvertTo-Json)
    $r = Pedir '/ide/hoy' 'Get' $es
    Comprobar 'el dia, sin encargos' ($r.Codigo -eq 200 -and ($r.Texto | ConvertFrom-Json).titulo -eq 'Hoy') $r.Texto

    $forma = @{ 'Content-Type' = 'application/x-www-form-urlencoded' }
    $campo = 'ruta=' + [Uri]::EscapeDataString($unidad)
    $r = Pedir '/ide/nota' 'Post' $forma ($campo + '&tipo=nota&texto=una%20nota%20%2B%20ni%C3%B1o%0Aotra')
    Comprobar 'guardar una nota' ($r.Codigo -eq 200 -and ((Pedir "/ide/unidad$ruta").Texto | ConvertFrom-Json | ConvertTo-Json -Depth 6) -match 'una nota \+ ni.o otra') $r.Texto
    Comprobar 'guardar una decision' ((Pedir '/ide/nota' 'Post' $forma ($campo + '&tipo=decision&texto=asi%20se%20queda')).Codigo -eq 200 -and (Pedir "/ide/unidad$ruta").Texto.Contains('asi se queda'))
    Comprobar 'ni vacia, ni de otro tipo, ni de otro archivo' ((Pedir '/ide/nota' 'Post' $forma ($campo + '&tipo=nota&texto=')).Codigo -eq 400 -and (Pedir '/ide/nota' 'Post' $forma ($campo + '&tipo=x&texto=a')).Codigo -eq 400 -and (Pedir '/ide/nota' 'Post' $forma 'ruta=C%3A%5Cno.pas&tipo=nota&texto=a').Codigo -eq 404)
    Comprobar 'nada se guarda desde otro origen' ((Pedir '/ide/nota' 'Post' @{ Origin = 'http://malo.example' } ($campo + '&tipo=nota&texto=mala')).Codigo -eq 403)
    Comprobar 'un hallazgo que no existe, 400' ((Pedir '/ide/hallazgo' 'Post' $forma 'id=999&estado=confirmado').Codigo -eq 400)

    # Pulsar "Abrir en el IDE" en el navegador mientras la extension pregunta.
    $editar = '/archivo/editar?linea=9&id=' + ($f.url -replace '^.*id=', '')
    $trabajo = Start-Job -ScriptBlock { param($u) (Invoke-WebRequest -Uri $u -Method Post -Body '' -UseBasicParsing -TimeoutSec 30).StatusCode } -ArgumentList ($url + $editar)
    $pedido = $null
    for ($i = 0; $i -lt 60 -and -not $pedido; $i++) { Start-Sleep -Milliseconds 300; $pedido = ((Pedir '/ide/recoger' 'Post').Texto | ConvertFrom-Json).abrir }
    $codigo = $trabajo | Wait-Job -Timeout 30 | Receive-Job; Remove-Job $trabajo -Force
    Comprobar 'abrir en el IDE llega con su linea' ($pedido.ruta -eq $unidad -and $pedido.linea -eq 9 -and $codigo -eq 204) "$($pedido.ruta) $($pedido.linea) $codigo"

    $lista = ''; $cursor = ''; $paginas = 0
    do {
        $params = @{}; if ($cursor) { $params.cursor = $cursor }
        $cuerpo = @{ jsonrpc = '2.0'; id = 1; method = 'tools/list'; params = $params } | ConvertTo-Json -Compress
        $pagina = (Invoke-WebRequest -Uri "$url/mcp" -Method Post -ContentType 'application/json' -UseBasicParsing -Body $cuerpo).Content
        $lista += $pagina; $cursor = ($pagina | ConvertFrom-Json).result.nextCursor; $paginas++
    } while ($cursor -and $paginas -lt 50)
    Comprobar 'ninguna herramienta MCP lo ofrece' ($lista.Contains('"search_code"') -and -not ($lista -match '/ide/|ExtensionIde'))
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'con-token') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('ExtensionIde=1', 'ApiToken=secreto-de-prueba')
    Comprobar 'con ApiToken hace falta el token' ((Pedir '/ide/recoger' 'Post').Codigo -eq 401 -and (Pedir "/ide/unidad$ruta").Codigo -eq 401 -and (Pedir '/ide/recoger' 'Post' @{ 'X-Api-Token' = 'secreto-de-prueba' }).Codigo -eq 200)
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    if (Test-Path -LiteralPath $base) { Remove-Item -Recurse -Force -LiteralPath $base -ErrorAction SilentlyContinue }
}
if ($fallos) { Write-Host "$fallos comprobaciones fallan."; exit 1 }
Write-Host 'Todo como se espera.'
