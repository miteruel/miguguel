# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de los encargos a los agentes sobre una copia aislada de MiGuguel (puerto 8169 por defecto; nunca el 8080):
# el hook de verdad (tools\hook-encargo.ps1) con los eventos que manda Claude Code, un repositorio git temporal y las paginas
# /encargos y /encargo. Comprueba que:
#  - la peticion y el final quedan en el mismo encargo, con acentos, y el hook no dice nada;
#  - salen los archivos cambiados sin que ningun hook de edicion los haya visto, y los que ya estaban cambiados no;
#  - el commit hecho dentro sale con su asunto;
#  - un aviso interno de Claude Code (tarea en segundo plano) no abre otro encargo: sigue el mismo;
#  - las lineas que cambiaron salen en color, y solo de los archivos del encargo;
#  - el secreto de la peticion no llega a la pagina, y el HTML de la respuesta sale escapado;
#  - los tokens salen del archivo de la sesion y de sus subagentes, sin contar dos veces una respuesta, y con su coste;
#  - se busca, y se borra de verdad;
#  - una carpeta sin autorizar no deja nada, y con EncargosTrabajos vacio tampoco;
#  - sin servidor, el hook sale enseguida, con 0 y callado;
#  - un POST desde otro origen recibe 403.
# Sale con 0 si todo sale como se espera y con 1 si no. Para la copia y borra lo temporal al acabar.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-encargos.ps1 -Ejecutable <MiGuguel.exe> [-Puerto 8169]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8169
)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$hook = Join-Path $PSScriptRoot 'hook-encargo.ps1'
$url = "http://127.0.0.1:$Puerto"

$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Hook([string]$Evento, [string]$Sesion, [string]$Peticion, [string]$Texto, [string]$Carpeta, [string]$Base = $url, [string]$Transcripcion = '') {
    $datos = @{ hook_event_name = $Evento; session_id = $Sesion; prompt_id = $Peticion; cwd = $Carpeta; transcript_path = $Transcripcion }
    if ($Evento -eq 'Stop') { $datos.last_assistant_message = $Texto } else { $datos.prompt = $Texto }
    $archivo = Join-Path $script:base ('evento-' + [guid]::NewGuid().ToString('N') + '.json')
    [IO.File]::WriteAllText($archivo, ($datos | ConvertTo-Json), (New-Object System.Text.UTF8Encoding $false))
    $salida = (& powershell -NoProfile -ExecutionPolicy Bypass -File $hook -Url $Base -Entrada $archivo 2>&1 | ForEach-Object { "$_" }) -join "`n"
    return @{ Codigo = $LASTEXITCODE; Salida = $salida }
}
function Pagina([string]$Ruta) {
    $r = Invoke-WebRequest -Uri ($url + $Ruta) -UseBasicParsing -TimeoutSec 60
    return [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
}
function Ids([string]$Html) { return @([regex]::Matches($Html, '/encargo\?id=(\d+)') | ForEach-Object { $_.Groups[1].Value }) }

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-encargos-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$repo = Join-Path $base 'repo'
$copia = $null
try {
    New-Item -ItemType Directory -Force -Path $repo | Out-Null
    foreach ($n in 'Uno', 'Dos') { [IO.File]::WriteAllText((Join-Path $repo "$n.pas"), "unit $n;`r`ninterface`r`nimplementation`r`nend.`r`n") }
    $ErrorActionPreference = 'Continue'
    git -C $repo init -q; git -C $repo config user.name prueba; git -C $repo config user.email prueba@example.com
    git -C $repo config core.autocrlf false; git -C $repo add -A; git -C $repo commit -q -m Primero
    $ErrorActionPreference = 'Stop'
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('EncargosTrabajos=repo', 'PreciosTokens=claude-x=4/5/8/0.20/20')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'repo' -Raiz $repo -Extensiones 'pas'

    $enie = [string][char]0xF1; $o = [string][char]0xF3
    [IO.File]::AppendAllText((Join-Path $repo 'Dos.pas'), '// de antes')
    $r = Hook 'UserPromptSubmit' 's1' 'p1' "A${enie}ade una funci${o}n; usa API_KEY=secretisimo123 si hace falta" $repo
    Comprobar 'el hook de la peticion sale con 0 y callado' (($r.Codigo -eq 0) -and -not $r.Salida.Trim()) $r.Salida
    [IO.File]::AppendAllText((Join-Path $repo 'Uno.pas'), '// cambiado')
    [IO.File]::WriteAllText((Join-Path $repo 'Tres.pas'), "unit Tres;`r`ninterface`r`nimplementation`r`nend.`r`n")
    $ErrorActionPreference = 'Continue'
    git -C $repo add Uno.pas Tres.pas; git -C $repo commit -q -m 'Hecho en el encargo'
    $ErrorActionPreference = 'Stop'
    $reloj = [Diagnostics.Stopwatch]::StartNew()
    # Lo que deja Claude Code: una respuesta en dos lineas con las mismas cifras, otra de un aviso interno y un subagente.
    $sesion = Join-Path $base 'sesion.jsonl'
    $agentes = Join-Path $base 'sesion\subagents'
    New-Item -ItemType Directory -Force -Path $agentes | Out-Null
    function Usuario([string]$P, [string]$T) { return '{"promptId":"' + $P + '","type":"user","message":{"role":"user","content":"' + $T + '"}}' }
    function Respuesta([string]$Id, [string]$Modelo, [int]$Salida, [string]$Fin) {
        return '{"type":"assistant","message":{"id":"' + $Id + '","model":"' + $Modelo + '","stop_reason":"' + $Fin + '","content":[{"type":"text","text":"zzsecretozz \"usage\":{"}],"usage":{"input_tokens":1000000,"cache_creation_input_tokens":3000000,"cache_read_input_tokens":10000000,"output_tokens":' + $Salida + ',"cache_creation":{"ephemeral_1h_input_tokens":1000000,"ephemeral_5m_input_tokens":2000000}}}}'
    }
    [IO.File]::WriteAllLines($sesion, @((Usuario 'p1' 'hola'), (Respuesta 'm1' 'claude-x' 500000 'tool_use'), (Respuesta 'm1' 'claude-x' 500000 'tool_use'),
        (Usuario 'p1' 'resultado'), (Respuesta 'm2' '<synthetic>' 7 'end_turn')))
    [IO.File]::WriteAllLines((Join-Path $agentes 'agent-a.jsonl'), @((Usuario 'p1' 'subagente'), (Respuesta 'm3' 'claude-y' 1234 'end_turn')))
    $r = Hook 'Stop' 's1' 'p1' 'Listo <script>alert(1)</script>' $repo $url $sesion
    Write-Host ("      el hook del final tardo {0:N1} s" -f $reloj.Elapsed.TotalSeconds)
    Comprobar 'el hook del final sale con 0 y callado' (($r.Codigo -eq 0) -and -not $r.Salida.Trim()) $r.Salida

    $lista = Pagina '/encargos'
    $ids = Ids $lista
    Comprobar 'un solo encargo, con acentos' (($ids.Count -eq 1) -and $lista.Contains("A${enie}ade una funci${o}n")) "ids: $ids"
    $detalle = Pagina "/encargo?id=$($ids[0])"
    Comprobar 'salen los dos archivos cambiados, con enlace el indexado' (($detalle -match 'Uno\.pas</a></td><td>modificado') -and ($detalle -match 'Tres\.pas(</a>)?</td><td>nuevo'))
    # 4 + 10 + 8 + 2 + 10 dolares; claude-y no tiene precio.
    Comprobar 'los tokens de cada modelo, una vez, con su coste' (($detalle -match '<code>claude-x</code></td><td>1,0 M</td><td>3,0 M</td><td>10,0 M</td><td>500 k</td><td>US\$ 34,00') -and
        ($detalle -match '<code>claude-y</code>.*<td>1,2 k</td><td>sin precio') -and -not $detalle.Contains('synthetic')) ([regex]::Match($detalle, '(?s)<h3 id="tokens">.{0,1500}').Value)
    Comprobar 'Mi dia suma los tokens' ((Pagina '/mi-dia') -match 'Tokens: 28,0 M de entrada \(20,0 M le[^)]*\) y 501,2 k de salida[^<]*US\$ 34,00[^<]*sin precio: claude-y')
    Comprobar 'el que ya estaba cambiado no sale' (-not ($detalle -match 'Dos\.pas'))
    Comprobar 'sale el commit' $detalle.Contains('Hecho en el encargo')
    Comprobar 'el recuento, el formato y el texto original' ($detalle.Contains('recuento-encargo') -and $detalle.Contains('respuesta-agente') -and $detalle.Contains('class="peligro"'))
    $enlace = [Net.WebUtility]::HtmlDecode([regex]::Match($detalle, 'hx-get="(/encargo/cambios[^"]*Uno\.pas)"').Groups[1].Value)
    $lineas = if ($enlace) { Pagina $enlace } else { '' }
    Comprobar 'las lineas de Uno.pas, en color y con su commit' (($lineas -match 'class="anadida"') -and $lineas.Contains('// cambiado') -and $lineas.Contains('Hecho en el encargo'))
    $codigo = 200
    try { $null = Pagina "/encargo/cambios?id=$($ids[0])&ruta=C%3A%5CWindows%5Cwin.ini" } catch { if ($_.Exception.Response) { $codigo = [int]$_.Exception.Response.StatusCode } }
    Comprobar 'una ruta que no es del encargo da 404' ($codigo -eq 404) "codigo $codigo"
    Comprobar 'el secreto no llega' (-not $detalle.Contains('secretisimo123'))
    Comprobar 'la respuesta sale escapada' ($detalle.Contains('&lt;script&gt;alert(1)') -and -not $detalle.Contains('<script>alert(1)'))
    Comprobar 'se encuentra por archivo y no por lo que no esta' (((Ids (Pagina '/encargos?q=tres.pas')).Count -eq 1) -and ((Ids (Pagina '/encargos?q=nadadeesto')).Count -eq 0))

    $null = Hook 'UserPromptSubmit' 's1' 'p1b' "<task-notification>`n<task-id>b1</task-id>`n</task-notification>" $repo
    [IO.File]::WriteAllText((Join-Path $repo 'Cuatro.pas'), "unit Cuatro;`r`ninterface`r`nimplementation`r`nend.`r`n")
    [IO.File]::AppendAllText($sesion, (Usuario 'p1b' '<task-notification>') + "`r`n" + (Respuesta 'm4' 'claude-x' 500000 'end_turn') + "`r`n")
    $null = Hook 'Stop' 's1' 'p1b' 'Ya ha terminado' $repo $url $sesion
    $detalle = Pagina "/encargo?id=$($ids[0])"
    Comprobar 'un aviso interno sigue el mismo encargo, con lo que cambia despues' (((Ids (Pagina '/encargos')).Count -eq 1) -and ($detalle -match 'Cuatro\.pas') -and $detalle.Contains('Ya ha terminado') -and -not $detalle.Contains('task-notification'))

    Comprobar 'lo que gasta el aviso se suma a su encargo' ($detalle -match '<code>claude-x</code></td><td>2,0 M</td><td>6,0 M</td><td>20,0 M</td><td>1,0 M</td>') ([regex]::Match($detalle, '(?s)<h3 id="tokens">.{0,1500}').Value)
    $null = Hook 'UserPromptSubmit' 's2' 'p2' 'No me guardes' ([IO.Path]::GetTempPath() + 'otra')
    Comprobar 'una carpeta sin autorizar no deja nada' ((Ids (Pagina '/encargos')).Count -eq 1)
    $codigo = 200
    try {
        $null = Invoke-WebRequest -Uri "$url/encargos/borrar" -Method Post -Body "id=$($ids[0])" -Headers @{ Origin = 'http://otro.example' } -UseBasicParsing -TimeoutSec 30
    } catch { if ($_.Exception.Response) { $codigo = [int]$_.Exception.Response.StatusCode } }
    Comprobar 'borrar desde otro origen recibe 403' ($codigo -eq 403) "codigo $codigo"
    $null = Invoke-WebRequest -Uri "$url/encargos/borrar" -Method Post -Body "id=$($ids[0])" -UseBasicParsing -TimeoutSec 30
    Comprobar 'borrado: ya no esta' ((Ids (Pagina '/encargos')).Count -eq 0)

    $reloj = [Diagnostics.Stopwatch]::StartNew()
    $r = Hook 'Stop' 's1' 'p1' 'x' $repo "http://127.0.0.1:$($Puerto + 40)"
    Comprobar 'sin servidor sale con 0, callado y en menos de 10 s' (($r.Codigo -eq 0) -and -not $r.Salida.Trim() -and ($reloj.Elapsed.TotalSeconds -lt 10))
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
}
# Con la clave vacia (lo que trae de fabrica), nada.
$copia = $null
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia2') -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'repo' -Raiz $repo -Extensiones 'pas'
    $null = Hook 'UserPromptSubmit' 's1' 'p1' 'No me guardes' $repo
    $lista = Pagina '/encargos?dias=3650'
    Comprobar 'de fabrica no se guarda nada, y la pagina lo dice' (((Ids $lista).Count -eq 0) -and $lista.Contains('EncargosTrabajos'))
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
