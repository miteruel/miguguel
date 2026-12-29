# Copyright: Antonio Alcazar Ruiz 2026
# Hook UserPromptSubmit y Stop de Claude Code y de Codex (-Cliente codex): manda a MiGuguel lo que la persona pide y, al terminar, lo que el agente
# contesta (POST /encargos/evento). MiGuguel mira que archivos cambiaron entre medias comparando git; el agente no hace nada.
# Solo se guarda en los trabajos de la clave EncargosTrabajos de MiGuguel.ini (vacia por defecto: no se guarda nada) y con los
# secretos conocidos quitados. Se ve, se busca y se borra en /encargos.
# UserPromptSubmit va en segundo plano (async) para no retrasar al agente. Stop, no: en segundo plano se pierde si la sesion
# se cierra al acabar (claude -p), comprobado el 2026-12-22.
# Al terminar, en Claude Code, cuenta tambien los tokens de la sesion. El evento no los trae: estan en el archivo de la sesion
# (transcript_path) y en los de sus subagentes. De ahi salen solo cifras, nombres de modelo e ids de peticion, nunca texto. Una
# respuesta ocupa varias lineas con las mismas cifras: se cuenta una vez, por su id. Es un formato interno que puede cambiar: si
# no se entiende, no se manda nada y MiGuguel dice que no se sabe. Codex: sin comprobar, asi que no se cuenta.
# En Codex la peticion se reconoce por turn_id (no hay prompt_id), y su Stop pide un JSON en la salida: se le da {}.
# Nunca bloquea ni dice nada: sale con 0 y sin salida (o {}) ante cualquier fallo (sin servidor, tiempo agotado, JSON raro).
# Parametros: -Url del servidor (sin /mcp), -Cliente (quien es el agente) y -Entrada (archivo con el JSON, para probarlo).
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Url = 'http://127.0.0.1:8080',
    [string]$Cliente = 'claude-code',
    [string]$Entrada = ''
)

$ErrorActionPreference = 'Stop'
$MaxTexto = 200000
$MaxPeticiones = 200
$nombre = ''

# Con el servidor parado, una peticion tarda mas de 2 s en rendirse; esto, medio segundo como mucho.
function Escucha([string]$Direccion) {
    $uri = [Uri]$Direccion
    $cliente = New-Object Net.Sockets.TcpClient
    try { return $cliente.ConnectAsync($uri.Host, $uri.Port).Wait(500) } catch { return $false } finally { $cliente.Close() }
}
# Lo que lleva en marcha este proceso: MiGuguel lo descuenta, porque en segundo plano el evento puede llegar tarde.
function HaceMs { return [int]((Get-Date) - (Get-Process -Id $PID).StartTime).TotalMilliseconds }

# Lee un archivo de sesion y suma en $cuentas[peticion][modelo]. $orden lleva las peticiones, con si son un aviso interno.
# Devuelve si lo ultimo es una respuesta acabada: al llegar el evento, la ultima puede no estar escrita todavia.
function LeerSesion([string]$Archivo, $Json, $Orden, $Cuentas) {
    $vistas = @{}
    $peticion = ''
    $acabada = $false
    $flujo = New-Object IO.FileStream($Archivo, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    $lector = New-Object IO.StreamReader($flujo, [Text.Encoding]::UTF8)
    try {
        while ($null -ne ($linea = $lector.ReadLine())) {
            if (($linea.IndexOf('"type":"assistant"', [StringComparison]::Ordinal) -ge 0) -and ($linea.IndexOf('"usage":{', [StringComparison]::Ordinal) -ge 0)) {
                # Una linea a medio escribir no se entiende: se deja, y se vuelve a leer.
                try { $m = $Json.DeserializeObject($linea)['message'] } catch { $acabada = $false; continue }
                $acabada = [string]$m['stop_reason'] -and ($m['stop_reason'] -ne 'tool_use')
                if (-not $peticion -or -not $m['id'] -or ($m['model'] -eq '<synthetic>')) { continue }
                # Vale la ultima linea de cada respuesta.
                $vistas[[string]$m['id']] = @($peticion, $m['model'], $m['usage'])
            } elseif ($linea.IndexOf('"type":"user"', [StringComparison]::Ordinal) -ge 0) {
                $acabada = $false
                $i = $linea.IndexOf('"promptId":"', [StringComparison]::Ordinal)
                if ($i -lt 0) { continue }
                $i += 12
                $peticion = $linea.Substring($i, $linea.IndexOf('"', $i) - $i)
                if (-not $Orden.Contains($peticion)) { $Orden[$peticion] = $linea -match '"(content|text)":"<(task-notification>|agent-message )' }
            }
        }
    } finally { $lector.Dispose() }
    foreach ($v in $vistas.Values) {
        $u = $v[2]
        $modelo = [string]$v[1]
        # El modo rapido tiene otro precio.
        if ($u['speed'] -eq 'fast') { $modelo += '-fast' }
        if (-not $Cuentas.ContainsKey($v[0])) { $Cuentas[$v[0]] = @{} }
        if (-not $Cuentas[$v[0]].ContainsKey($modelo)) { $Cuentas[$v[0]][$modelo] = [long[]](0, 0, 0, 0, 0) }
        $c = $Cuentas[$v[0]][$modelo]
        $larga = [long]0
        if ($u['cache_creation']) { $larga = [long]$u['cache_creation']['ephemeral_1h_input_tokens'] }
        $c[0] += [long]$u['input_tokens']
        $c[1] += [long]$u['cache_creation_input_tokens'] - $larga
        $c[2] += $larga
        $c[3] += [long]$u['cache_read_input_tokens']
        $c[4] += [long]$u['output_tokens']
    }
    return $acabada
}

# Las cifras de las ultimas peticiones de la sesion, en orden: MiGuguel pone cada una en su encargo.
function ContarTokens([string]$Archivo) {
    if (-not $Archivo -or -not (Test-Path -LiteralPath $Archivo -PathType Leaf)) { return @() }
    Add-Type -AssemblyName System.Web.Extensions
    $json = New-Object Web.Script.Serialization.JavaScriptSerializer
    $json.MaxJsonLength = [int]::MaxValue
    for ($intento = 1; ; $intento++) {
        $orden = New-Object Collections.Specialized.OrderedDictionary
        $cuentas = @{}
        if ((LeerSesion $Archivo $json $orden $cuentas) -or ($intento -ge 3)) { break }
        Start-Sleep -Milliseconds 300
    }
    $carpeta = Join-Path ([IO.Path]::ChangeExtension($Archivo, $null).TrimEnd('.')) 'subagents'
    if (Test-Path -LiteralPath $carpeta) {
        foreach ($a in Get-ChildItem -LiteralPath $carpeta -Recurse -File -Filter 'agent-*.jsonl') {
            $null = LeerSesion $a.FullName $json (New-Object Collections.Specialized.OrderedDictionary) $cuentas
        }
    }
    $lista = @()
    foreach ($p in @($orden.Keys) | Select-Object -Last $MaxPeticiones) {
        if (-not $cuentas.ContainsKey($p)) { $lista += @{ p = $p; i = $orden[$p]; m = '' }; continue }
        foreach ($modelo in $cuentas[$p].Keys) {
            $c = $cuentas[$p][$modelo]
            $lista += @{ p = $p; i = $orden[$p]; m = $modelo; e = $c[0]; c5 = $c[1]; c1 = $c[2]; l = $c[3]; s = $c[4] }
        }
    }
    return $lista
}

try {
    if ($Entrada) {
        $json = [IO.File]::ReadAllText($Entrada, [Text.Encoding]::UTF8)
    } else {
        # Por el flujo y no por [Console]::In: asi el UTF-8 no depende de la consola.
        $json = (New-Object IO.StreamReader([Console]::OpenStandardInput(), (New-Object Text.UTF8Encoding $false))).ReadToEnd()
    }
    $hook = $json | ConvertFrom-Json
    $nombre = [string]$hook.hook_event_name
    if ($nombre -eq 'UserPromptSubmit') { $texto = [string]$hook.prompt }
    elseif ($nombre -eq 'Stop') { $texto = [string]$hook.last_assistant_message }
    else { exit 0 }
    if ($texto.Length -gt $MaxTexto) { $texto = $texto.Substring(0, $MaxTexto) }

    if (-not (Escucha $Url)) { throw 'sin servidor' }
    $peticion = [string]$hook.prompt_id
    if (-not $peticion) { $peticion = [string]$hook.turn_id }
    $datos = @{
        evento = $nombre
        sesion = [string]$hook.session_id
        carpeta = [string]$hook.cwd
        peticion_id = $peticion
        cliente = $Cliente
        texto = $texto
    }
    if (($nombre -eq 'Stop') -and ($Cliente -ne 'codex')) {
        # Sin las cifras, el encargo se guarda igual.
        try { $datos.tokens = @(ContarTokens ([string]$hook.transcript_path)) } catch { }
    }
    $datos.hace_ms = HaceMs
    $cuerpo = $datos | ConvertTo-Json -Compress -Depth 4
    $null = Invoke-RestMethod -Uri ($Url.TrimEnd('/') + '/encargos/evento') -Method Post `
        -Body ([Text.Encoding]::UTF8.GetBytes($cuerpo)) -ContentType 'application/json; charset=utf-8' -TimeoutSec 8
} catch {
    # Anotar nunca debe molestar al agente.
}
if ($Cliente -eq 'codex' -and $nombre -eq 'Stop') { Write-Output '{}' }
exit 0
