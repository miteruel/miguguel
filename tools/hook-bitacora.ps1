# Copyright: Antonio Alcazar Ruiz 2026
# Hook PostToolUse y PostToolUseFailure de Claude Code, y PostToolUse de Codex (-Cliente codex): anota en la bitacora de MiGuguel lo que el agente HIZO (no lo que
# dice que hizo): cada edicion (Edit, Write, MultiEdit, NotebookEdit, apply_patch) y cada comando (Bash, PowerShell), con si acabo bien
# o fallo. Lo manda a POST /bitacora/evento; MiGuguel lo clasifica (compilacion, prueba, commit...), quita los secretos,
# averigua el trabajo por la ruta y lo cruza con lo que el agente declara con registrar_accion. Se ve en /bitacora.
# Solo manda lo necesario: la ruta del archivo (no su contenido), el comando y su descripcion, y el final de la salida o del
# error (como mucho 1500 caracteres). Tras un git commit que acaba bien, los commits que
# dejo ese comando (los de su salida y, si se sabe cuanto duro, los del registro de git desde que empezo).
# Codex no manda el codigo de salida de un comando (visto con una sesion real el 2026-12-27): se busca en el archivo de la
# sesion (transcript_path), en la linea de ese comando (su id es tool_use_id), y de ahi solo se saca ese numero. Codex no
# documenta ese formato: si no se encuentra, se manda sin_resultado y la bitacora lo deja como desconocido, no como ok.
# Nunca bloquea ni dice nada: sale con 0 y sin salida ante cualquier fallo (sin servidor, tiempo agotado, JSON raro).
# Parametros: -Url del servidor (sin /mcp), -Cliente (quien es el agente) y -Entrada (archivo con el JSON, para probarlo sin Claude Code).
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Url = 'http://127.0.0.1:8080',
    [string]$Cliente = 'claude-code',
    [string]$Entrada = ''
)

$ErrorActionPreference = 'Stop'
$MaxSalida = 1500

function Final([string]$Texto, [int]$Maximo) {
    if (-not $Texto) { return '' }
    $Texto = $Texto.Trim()
    if ($Texto.Length -le $Maximo) { return $Texto }
    return $Texto.Substring($Texto.Length - $Maximo)
}

# Los commits que dejo un comando, del mas antiguo al mas reciente. Nunca pone uno que no pueda atribuirle.
function Commits([string]$Carpeta, [string]$Salida, $DuracionMs) {
    $lista = @()
    # git commit dice "[rama abc1234] asunto" (o "[rama (root-commit) abc1234]").
    foreach ($m in [regex]::Matches($Salida, '(?m)^\s*\[[^\]\r\n]*\s([0-9a-f]{7,40})\]')) { $lista += $m.Groups[1].Value }
    if (-not (Test-Path -LiteralPath $Carpeta)) { return $lista }
    # Con -q, o si la salida se corto, no sale ahi: el registro de HEAD (reflog) los tiene con su hora.
    if ($null -ne $DuracionMs) {
        # Desde que arranco este proceso, no desde ahora: PowerShell puede tardar mas de un segundo en llegar aqui.
        $arranque = ([DateTimeOffset](Get-Process -Id $PID).StartTime).ToUnixTimeSeconds()
        $desde = $arranque - [Math]::Ceiling([double]$DuracionMs / 1000) - 1
        $registro = @(& git -C $Carpeta reflog -n 60 --date=unix '--format=%h|%gd|%gs' 2>$null)
        if ($LASTEXITCODE -eq 0) {
            $nuevos = @()
            foreach ($linea in $registro) {
                if ($linea -match '^([0-9a-f]+)\|.*@\{(\d+)\}\|commit\b' -and [long]$Matches[2] -ge $desde) { $nuevos = @($Matches[1]) + $nuevos }
            }
            foreach ($c in $lista) { if (-not ($nuevos | Where-Object { $_.StartsWith($c) -or $c.StartsWith($_) })) { $nuevos += $c } }
            return $nuevos
        }
    }
    if ($lista.Count -eq 0) {
        # Sin duracion ni salida solo se conoce HEAD.
        $cabeza = (& git -C $Carpeta rev-parse --short HEAD 2>$null)
        if ($LASTEXITCODE -eq 0 -and $cabeza) { $lista = @([string]$cabeza) }
    }
    return $lista
}

# El codigo de salida que Codex apunto para un comando en el archivo de su sesion, o $null. Espera un poco: el hook puede
# llegar antes que la linea. Solo mira el final del archivo, que puede ser muy grande.
function CodigoDeCodex([string]$Archivo, [string]$Id) {
    if (-not $Archivo -or -not $Id -or -not (Test-Path -LiteralPath $Archivo -PathType Leaf)) { return $null }
    $reloj = [Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        # Codex lo tiene abierto para escribir: hay que compartirlo.
        $flujo = New-Object IO.FileStream($Archivo, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]'ReadWrite, Delete'))
        try {
            $null = $flujo.Seek(-[Math]::Min($flujo.Length, 4MB), [IO.SeekOrigin]::End)
            $lineas = (New-Object IO.StreamReader($flujo, (New-Object Text.UTF8Encoding $false))).ReadToEnd() -split "`n"
        } finally { $flujo.Dispose() }
        foreach ($linea in $lineas) {
            if (-not ($linea.Contains('CommandExecution') -and $linea.Contains($Id))) { continue }
            # La ultima linea puede estar a medio escribir.
            try { $item = ($linea | ConvertFrom-Json).payload.item } catch { continue }
            if ($item.type -eq 'CommandExecution' -and $item.id -eq $Id -and $null -ne $item.exit_code) { return [int]$item.exit_code }
        }
        if ($reloj.ElapsedMilliseconds -ge 3000) { return $null }
        Start-Sleep -Milliseconds 300
    }
}

# Con el servidor parado, una peticion tarda mas de 2 s en rendirse; esto, medio segundo como mucho.
function Escucha([string]$Direccion) {
    $uri = [Uri]$Direccion
    $cliente = New-Object Net.Sockets.TcpClient
    try { return $cliente.ConnectAsync($uri.Host, $uri.Port).Wait(500) } catch { return $false } finally { $cliente.Close() }
}
# Lo que lleva en marcha este proceso: MiGuguel lo descuenta, porque en segundo plano el evento puede llegar tarde.
function HaceMs { return [int]((Get-Date) - (Get-Process -Id $PID).StartTime).TotalMilliseconds }

try {
    if ($Entrada) {
        $json = [IO.File]::ReadAllText($Entrada, [Text.Encoding]::UTF8)
    } else {
        [Console]::InputEncoding = [System.Text.Encoding]::UTF8
        $json = [Console]::In.ReadToEnd()
    }
    $hook = $json | ConvertFrom-Json

    $herramienta = [string]$hook.tool_name
    if ($herramienta -notmatch '^(Edit|Write|MultiEdit|NotebookEdit|apply_patch|Bash|PowerShell)$') { exit 0 }
    if (-not (Escucha $Url)) { exit 0 }
    $datos = $hook.tool_input
    $respuesta = $hook.tool_response
    $evento = @{
        evento = [string]$hook.hook_event_name
        sesion = [string]$hook.session_id
        carpeta = [string]$hook.cwd
        herramienta = $herramienta
        cliente = $Cliente
    }

    # Codex: la respuesta es la salida del comando, sin su codigo. Por si otra version lo lleva en el texto, tambien se mira ahi.
    $textoCodex = ''
    if ($Cliente -eq 'codex') {
        if ($respuesta -is [string]) { $textoCodex = $respuesta }
        elseif ($respuesta -and $respuesta.output) { $textoCodex = [string]$respuesta.output }
        elseif ($respuesta) { $textoCodex = $respuesta | ConvertTo-Json -Compress -Depth 5 }
        $codigo = $null
        if ($herramienta -ne 'apply_patch') {
            try { $codigo = CodigoDeCodex ([string]$hook.transcript_path) ([string]$hook.tool_use_id) } catch { }
        }
        if ($null -ne $codigo) {
            # Un comando puede fallar sin decir nada: el codigo va siempre, o pasaria por bueno.
            if ($codigo -ne 0) { $evento.error = Final "$textoCodex`nExit code: $codigo" $MaxSalida }
        } elseif ($textoCodex -match '(?im)^\s*(?:exit code:|process exited with code)\s*(-?\d+)' -or $textoCodex -match '"exit_code"\s*:\s*(-?\d+)') {
            if ([int]$Matches[1] -ne 0) { $evento.error = Final $textoCodex $MaxSalida }
        } elseif (-not ($herramienta -eq 'apply_patch' -and $textoCodex -match '(?m)^\s*Success\b')) {
            $evento.sin_resultado = 'true'
        }
    }

    if ($herramienta -match '^(Bash|PowerShell)$') {
        $evento.comando = (@($datos.command) -join ' ')
        $evento.descripcion = [string]$datos.description
        # El error de un PostToolUseFailure puede venir arriba o dentro de la respuesta, segun la version.
        $fallo = ''
        if ($hook.error) { $fallo = [string]$hook.error }
        elseif ($respuesta -and $respuesta.error) { $fallo = [string]$respuesta.error }
        elseif ($evento.error) { $fallo = $evento.error }
        if ($fallo) { $evento.error = Final $fallo $MaxSalida }
        $salida = ''
        if ($textoCodex) { $salida = $textoCodex }
        elseif ($respuesta -is [string]) { $salida = $respuesta }
        elseif ($respuesta) { $salida = ([string]$respuesta.stdout) + "`n" + ([string]$respuesta.stderr) }
        $evento.salida = Final $salida $MaxSalida
        if ($respuesta -and $respuesta.interrupted) { $evento.interrumpido = 'true' }
        # En segundo plano (pedido asi, o pasado a el al tardar) este evento llega al lanzarlo: aun no se sabe como acaba.
        $segundoPlano = [bool]($datos.run_in_background -or ($respuesta -and $respuesta.backgroundTaskId))
        if ($segundoPlano) { $evento.segundo_plano = 'true' }
        # Tras un commit que acaba bien, los que dejo. Rapido y solo de lectura.
        if (-not $fallo -and -not $segundoPlano -and $evento.carpeta -and
            $evento.comando -match '\bgit(\s+(-C\s+\S+|-c\s+\S+|--\S+))*\s+commit\b') {
            # Sin Stop aqui: en PowerShell 5.1 cualquier linea de git en stderr se volveria una excepcion y no se anotaria nada.
            $ErrorActionPreference = 'Continue'
            $commits = @(Commits $evento.carpeta $salida $hook.duration_ms)
            $ErrorActionPreference = 'Stop'
            if ($commits.Count -gt 0) { $evento.commit = $commits -join ', ' }
        }
    } elseif ($herramienta -eq 'apply_patch') {
        # El parche nombra cada archivo en una linea propia; las rutas son relativas a la carpeta de la sesion.
        $rutas = @()
        foreach ($m in [regex]::Matches((@($datos.command) -join "`n"), '(?m)^\*\*\* (?:(?:Add|Update|Delete) File|Move to): (.+?)\s*$')) {
            $una = $m.Groups[1].Value
            if (-not [IO.Path]::IsPathRooted($una) -and $evento.carpeta) { $una = Join-Path $evento.carpeta $una }
            $rutas += $una.Replace('/', '\')
        }
        $evento.ruta = $rutas -join "`n"
    } else {
        $ruta = [string]$datos.file_path
        if (-not $ruta) { $ruta = [string]$datos.notebook_path }
        $evento.ruta = $ruta
        if ($hook.error) { $evento.error = Final ([string]$hook.error) $MaxSalida }
    }

    $evento.hace_ms = HaceMs
    $cuerpo = $evento | ConvertTo-Json -Compress -Depth 3
    $null = Invoke-RestMethod -Uri ($Url.TrimEnd('/') + '/bitacora/evento') -Method Post `
        -Body ([Text.Encoding]::UTF8.GetBytes($cuerpo)) -ContentType 'application/json; charset=utf-8' -TimeoutSec 3
} catch {
    # Anotar nunca debe molestar al agente.
}
exit 0
