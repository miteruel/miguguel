# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de /asistente sobre una copia aislada de MiGuguel (puerto 8179 por defecto; nunca el 8080) y un Ollama de
# mentira (puerto 8180) que solo contesta la lista de modelos. Comprueba que:
#  - Herramientas y Estado lo enlazan, y verlo no escribe nada ni llama a Ollama sin pedirlo;
#  - con Ollama, lo recomendado sale marcado y los modelos de la nube no se proponen; sin el, la IA no se puede encender;
#  - lo elegido llega al ultimo paso, volver atras no lo pierde, y solo se escribe lo confirmado, con copia .bak;
#  - una clave que no es del asistente no se escribe, un valor malo se rechaza y un POST de otro origen recibe 403;
#  - al reiniciar, MiGuguel arranca con lo guardado.
# Sale con 0 si todo sale como se espera y con 1 si no. Para las copias y borra lo temporal al acabar.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-asistente.ps1 -Ejecutable <MiGuguel.exe> [-Capturas <carpeta>]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8179,
    [int]$PuertoOllama = 8180,
    [string]$Capturas = ''
)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Texto($R) { return [Text.Encoding]::UTF8.GetString($R.RawContentStream.ToArray()) }
function Pagina([string]$Ruta) { return Texto (Invoke-WebRequest -Uri ($url + $Ruta) -UseBasicParsing -TimeoutSec 60) }
function Guardar([hashtable]$Cuerpo, [hashtable]$Cabeceras = @{}) {
    try {
        $r = Invoke-WebRequest -Uri "$url/asistente/guardar" -Method Post -Body $Cuerpo -Headers $Cabeceras -UseBasicParsing -TimeoutSec 60
        return @{ Codigo = [int]$r.StatusCode; Texto = (Texto $r) }
    } catch [System.Net.WebException] {
        if (-not $_.Exception.Response) { throw }
        return @{ Codigo = [int]$_.Exception.Response.StatusCode; Texto = '' }
    }
}
# Lo que enviaria el navegador: los campos de la pagina, con las casillas marcadas.
function Campos([string]$Html) {
    $pares = @()
    foreach ($m in [regex]::Matches($Html, '<input[^>]*>|<select name="([^"]*)">.*?</select>')) {
        $t = $m.Value
        if ($t.StartsWith('<select')) {
            $v = [regex]::Match($t, 'value="([^"]*)" selected').Groups[1].Value
            $pares += @{ N = $m.Groups[1].Value; V = $v }; continue
        }
        if ($t.Contains('type="checkbox"') -and -not $t.Contains(' checked')) { continue }
        $n = [regex]::Match($t, 'name="([^"]*)"').Groups[1].Value
        if ($n) { $pares += @{ N = $n; V = [Net.WebUtility]::HtmlDecode([regex]::Match($t, 'value="([^"]*)"').Groups[1].Value) } }
    }
    return $pares
}
function Consulta($Pares, [string]$Paso) {
    $todo = @($Pares | ForEach-Object { [uri]::EscapeDataString($_.N) + '=' + [uri]::EscapeDataString($_.V) }) + "paso=$Paso"
    return '/asistente?' + ($todo -join '&')
}
function Marcada([string]$Html, [string]$Clave) { return $Html -match ('type="checkbox" name="' + $Clave + '" value="1" checked') }
function Foto([string]$Nombre, [string]$Ruta) {
    if (-not $Capturas) { return }
    New-Item -ItemType Directory -Force -Path $Capturas | Out-Null
    $edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
    $p = Start-Process $edge -PassThru -WindowStyle Hidden -ArgumentList @('--headless', '--disable-gpu', '--hide-scrollbars', '--virtual-time-budget=6000',
        "--user-data-dir=$script:base\edge", '--window-size=1100,1700', "--screenshot=$Capturas\$Nombre.png", "`"$url$Ruta`"")
    if (-not $p.WaitForExit(30000)) { $p.Kill() }
}

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-asistente-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$raiz = Join-Path $base 'proyecto'
$carpetaCopia = Join-Path $base 'copia'
$ini = Join-Path $carpetaCopia 'MiGuguel.ini'
$peticiones = Join-Path $base 'ollama.txt'
$copia = $null; $ollama = $null
try {
    New-Item -ItemType Directory -Force -Path $raiz | Out-Null
    [IO.File]::WriteAllText((Join-Path $raiz 'Uno.pas'), "unit Uno;`r`ninterface`r`nimplementation`r`nend.`r`n")
    [IO.File]::WriteAllText((Join-Path $base 'ollama.py'), @'
import http.server, json, sys
class M(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        open(sys.argv[2], 'a').write(self.path + '\n')
        nombres = ['nomic-embed-text:latest', 'gemma4:e4b', 'gpt-oss:120b-cloud', 'd1:3b']
        c = json.dumps({'models': [{'name': n, 'model': n} for n in nombres]}).encode()
        self.send_response(200); self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(c))); self.end_headers(); self.wfile.write(c)
    def log_message(self, *a): pass
http.server.HTTPServer(('127.0.0.1', int(sys.argv[1])), M).serve_forever()
'@)
    $copia = Iniciar-CopiaEnVivo -Carpeta $carpetaCopia -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @("OllamaUrl=http://127.0.0.1:$PuertoOllama", 'McpHerramientas=todas')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'proyecto' -Raiz $raiz -Extensiones 'pas'
    $antes = [IO.File]::ReadAllText($ini)
    Comprobar 'Herramientas lo enlaza' ((Pagina '/herramientas').Contains('href="/asistente"'))
    Comprobar 'Estado lo enlaza' ((Pagina '/estado').Contains('href="/asistente"'))

    # Sin Ollama.
    $p = Pagina '/asistente?paso=2'
    Comprobar 'sin pedirlo, no dice que Ollama falle: ofrece buscarlo' ($p.Contains('Buscar Ollama') -and -not $p.Contains('Ollama no responde'))
    $p = Pagina '/asistente?paso=2&ollama=1'
    Comprobar 'sin Ollama: dice como instalarlo y no deja encender la IA' ($p.Contains('ollama pull nomic-embed-text') -and -not $p.Contains('name="SemanticaActiva"'))
    Comprobar 'lo que no usa modelo si sale marcado' (Marcada $p 'HallazgosAlIndexar')

    # Con Ollama.
    $ollama = Start-Process python -PassThru -WindowStyle Hidden -ArgumentList "`"$base\ollama.py`"", $PuertoOllama, "`"$peticiones`""
    for ($i = 0; $i -lt 20; $i++) { try { $null = Invoke-WebRequest "http://127.0.0.1:$PuertoOllama/listo" -UseBasicParsing -TimeoutSec 2; break } catch { Start-Sleep -Milliseconds 300 } }
    [IO.File]::WriteAllText($peticiones, '')
    $null = Pagina '/asistente'; $null = Pagina '/asistente?paso=2'
    Comprobar 'no llama a Ollama sin pedirlo' ([IO.File]::ReadAllText($peticiones) -eq '')
    Foto 'paso1' '/asistente'
    $ia = Pagina '/asistente?paso=2&ollama=1'
    Foto 'paso2' '/asistente?paso=2&ollama=1'
    $faltan = @('SemanticaActiva', 'ResumenesActivos', 'EntidadesActivas', 'DecisionActiva') | Where-Object { -not (Marcada $ia $_) }
    Comprobar 'con Ollama, la IA sale marcada' (-not $faltan) "$faltan"
    Comprobar 'el modelo de chat instalado sale elegido' ($ia.Contains('value="gemma4:e4b" selected'))
    Comprobar 'el de la nube no se propone' (-not $ia.Contains('value="gpt-oss:120b-cloud"'))

    # De paso en paso, como el navegador.
    $mcp = Pagina (Consulta (Campos $ia) 3)
    Foto 'paso3' (Consulta (Campos $ia) 3)
    Comprobar 'paso MCP: ordenes para conectar los dos agentes' ($mcp.Contains("miguguel http://127.0.0.1:$Puerto/mcp") -and $mcp.Contains('[mcp_servers.miguguel]'))
    $reg = Pagina (Consulta (Campos $mcp) 4)
    Foto 'paso4' (Consulta (Campos $mcp) 4)
    Comprobar 'paso registro: el trabajo sale marcado, con enlace a sus hooks' ((Marcada $reg 'enc_1') -and $reg.Contains('/registrar-agentes?trabajo=1'))
    $cui = Pagina (Consulta (Campos $reg) 5)
    Foto 'paso5' (Consulta (Campos $reg) 5)
    Comprobar 'lo arriesgado no sale marcado' (-not ((Marcada $cui 'ScriptsDesdeWeb') -or (Marcada $cui 'GuguLlm') -or (Marcada $cui 'McpRegistro')))
    $rev = Pagina (Consulta (Campos $cui) 6)
    Foto 'paso6' (Consulta (Campos $cui) 6)
    $campos = Campos ($rev -split '<form method="get"')[0]
    $aplicar = @($campos | Where-Object { $_.N -like 'aplicar_*' } | ForEach-Object { $_.N.Substring(8) } | Sort-Object)
    $espero = @('BuzonTokens', 'DecisionActiva', 'EncargosTrabajos', 'EntidadesActivas', 'HallazgosAlIndexar', 'McpHerramientas', 'McpMaxCaracteres', 'OllamaModeloChat', 'ResumenesActivos', 'SemanticaActiva')
    Comprobar 'la revision ensena justo lo que cambia' (("$aplicar" -replace ' DecisionModelo', '') -eq "$espero") "$aplicar"
    $sin = @(Campos $ia | Where-Object { -not ($_.N -eq 'ResumenesActivos' -and $_.V -eq '1') })
    $vuelta = Pagina (Consulta (Campos (Pagina (Consulta $sin 3))) 2)
    Comprobar 'volver atras no pierde lo desmarcado' (-not (Marcada $vuelta 'ResumenesActivos') -and (Marcada $vuelta 'SemanticaActiva'))
    $p = Pagina '/asistente?paso=6&SemanticaActiva=0&ResumenesActivos=1'
    Comprobar 'sin busqueda por significado no enciende los resumenes' (-not $p.Contains('aplicar_ResumenesActivos'))
    $p = Pagina '/asistente?paso=6&McpMaxCaracteres=%22%3E%3Cscript%3Ex&McpHerramientas=%3Cb%3E'
    Comprobar 'un valor raro no llega a la pagina sin escapar' (-not $p.Contains('<script>x') -and -not $p.Contains('<b>'))
    Comprobar 'recorrerlo no ha escrito nada' ([IO.File]::ReadAllText($ini) -eq $antes)

    # Guardar.
    $r = Guardar @{ aplicar_McpRegistro = '1'; McpRegistro = '1' } @{ Origin = 'http://otro.example' }
    Comprobar 'otro origen: 403' ($r.Codigo -eq 403)
    $r = Guardar @{ aplicar_McpMaxCaracteres = '1'; McpMaxCaracteres = 'x'; aplicar_BuzonTokens = '1'; BuzonTokens = '1' }
    Comprobar 'un valor malo: 400 y no escribe ninguno' ($r.Codigo -eq 400 -and [IO.File]::ReadAllText($ini) -eq $antes)
    $r = Guardar @{ aplicar_PermitirEjecucion = '1'; PermitirEjecucion = '1'; aplicar_Puerto = '1'; Puerto = '9999' }
    Comprobar 'una clave que no es suya no se escribe' ($r.Codigo -eq 200 -and [IO.File]::ReadAllText($ini) -eq $antes)
    $cuerpo = @{}
    foreach ($c in $campos) { $cuerpo[$c.N] = $c.V }
    $cuerpo.Remove('aplicar_EntidadesActivas')
    $r = Guardar $cuerpo
    $despues = [IO.File]::ReadAllText($ini)
    Comprobar 'guarda lo confirmado' ($r.Codigo -eq 200 -and $despues -match '(?m)^SemanticaActiva=1' -and $despues -match '(?m)^EncargosTrabajos=proyecto' -and
        $despues -match '(?m)^OllamaModeloChat=gemma4:e4b' -and $despues -match '(?m)^McpHerramientas=esenciales') $despues
    Comprobar 'lo desmarcado en la revision no se guarda' ($despues -notmatch '(?m)^EntidadesActivas=1')
    Comprobar 'lo demas sigue igual' ($despues -match "(?m)^Puerto=$Puerto" -and $despues -match '(?m)^GuguPuerto=0')
    Comprobar 'deja la copia .bak' ([IO.File]::ReadAllText("$ini.bak") -eq $antes)
    Comprobar 'dice que hay que reiniciar' ((Pagina '/asistente').Contains('se aplican al reiniciar'))
    $p = Pagina (Consulta (Campos $cui) 6)
    Comprobar 'otra vez: solo queda lo que no se confirmo' (@(Campos $p | Where-Object { $_.N -like 'aplicar_*' }).Count -eq 1)
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    # Con ese .ini, arranca (Cargar valida todas las claves).
    $lineas = @($despues -split "`r?`n" | Where-Object { $_ -match '=' -and $_ -notmatch '^(Puerto|RutaBaseDatos|TuGuguelCarpeta)=' })
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia2') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni ($lineas + 'Idioma=en')
    Comprobar 'MiGuguel arranca con lo guardado, y en ingles sale traducido' ((Pagina '/asistente').Contains('Setup assistant'))
}
finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    if ($ollama -and -not $ollama.HasExited) { $ollama.Kill() }
    Start-Sleep -Milliseconds 500
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ''
if ($fallos -gt 0) { Write-Host "RESULTADO: $fallos fallo(s)."; exit 1 }
Write-Host 'RESULTADO: todo bien.'
exit 0
