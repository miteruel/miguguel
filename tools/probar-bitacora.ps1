# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de la bitacora de los agentes sobre una copia aislada de MiGuguel (puerto 8168 por defecto; nunca el 8080):
# el hook de verdad (tools\hook-bitacora.ps1) con eventos de Claude Code de ejemplo, registrar_accion y bitacora por MCP,
# la pagina /bitacora y su exportacion. Comprueba que:
#  - una edicion y dos comandos (pruebas que fallan, comprobacion que pasa) quedan como observados, con su trabajo y tipo;
#  - una lectura no se anota, y sin servidor el hook sale enseguida, con 0 y sin decir nada;
#  - el secreto de un comando no llega a la base;
#  - lo declarado se contrasta con lo observado (respaldada y sin respaldo);
#  - un comando en segundo plano queda como desconocido, no como ok;
#  - de un comando con varios commits constan todos (por la salida o por el registro de git), y sin commit nuevo, ninguno;
#  - lo de Codex (-Cliente codex): un apply_patch con sus archivos, un comando que falla y uno del que no se sabe el resultado,
#    y el codigo de salida que solo esta en el archivo de su sesion (bien, mal, sin salida, y escrito despues del hook);
#  - registrar_accion se anuncia entre las esenciales;
#  - un POST a /bitacora/evento desde otro origen recibe 403;
#  - sin acciones, la exportacion es un JSONL vacio.
# Sale con 0 si todo sale como se espera y con 1 si no. Para la copia y borra lo temporal al acabar.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-bitacora.ps1 -Ejecutable <MiGuguel.exe> [-Puerto 8168]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8168
)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$hook = Join-Path $PSScriptRoot 'hook-bitacora.ps1'

$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
# Lanza el hook como lo lanza Claude Code (el JSON por un archivo) y devuelve su salida y su codigo.
function Hook([hashtable]$Evento, [string]$Base, [string]$Cliente = 'claude-code') {
    $archivo = Join-Path $script:base ('evento-' + [guid]::NewGuid().ToString('N') + '.json')
    [IO.File]::WriteAllText($archivo, ($Evento | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding $false))
    $salida = (& powershell -NoProfile -ExecutionPolicy Bypass -File $hook -Url $Base -Cliente $Cliente -Entrada $archivo 2>&1 | ForEach-Object { "$_" }) -join "`n"
    return @{ Codigo = $LASTEXITCODE; Salida = $salida }
}
function Exportado {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto/bitacora/exportar?dias=1" -UseBasicParsing -TimeoutSec 60
    return @(([Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) -split "`n") | Where-Object { $_.Trim() } |
        ForEach-Object { $_ | ConvertFrom-Json })
}

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-bitacora-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$repo = Join-Path $base 'repo'
$copia = $null
try {
    New-Item -ItemType Directory -Force -Path $repo | Out-Null
    [IO.File]::WriteAllText((Join-Path $repo 'Uno.pas'), "unit Uno;`r`ninterface`r`nimplementation`r`nend.`r`n")
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'repo' -Raiz $repo -Extensiones 'pas'
    $url = "http://127.0.0.1:$Puerto"
    $sesion = 'sesion-de-prueba-1'

    # Sin acciones, la exportacion es un JSONL vacio (no la pagina "200 OK" que Indy pone a un cuerpo vacio).
    $vacio = Invoke-WebRequest -Uri "$url/bitacora/exportar?dias=1" -UseBasicParsing -TimeoutSec 60
    Comprobar 'sin acciones, la exportacion va vacia' ($vacio.RawContentStream.Length -eq 0) ([Text.Encoding]::UTF8.GetString($vacio.RawContentStream.ToArray()))

    # Lo observado.
    $r = Hook @{ hook_event_name = 'PostToolUse'; session_id = $sesion; cwd = $repo; tool_name = 'Edit'
        tool_input = @{ file_path = (Join-Path $repo 'Uno.pas'); old_string = 'a'; new_string = 'b' }; tool_response = @{} } $url
    Comprobar 'el hook sale con 0 y sin decir nada' (($r.Codigo -eq 0) -and -not $r.Salida.Trim()) $r.Salida
    $null = Hook @{ hook_event_name = 'PostToolUseFailure'; session_id = $sesion; cwd = $repo; tool_name = 'Bash'
        tool_input = @{ command = 'cmd /c probar.cmd'; description = 'Corre las pruebas' }; error = 'Tests Failed : 2' } $url
    $null = Hook @{ hook_event_name = 'PostToolUse'; session_id = $sesion; cwd = $repo; tool_name = 'Bash'
        tool_input = @{ command = 'powershell -File tools\comprobar-todo.ps1 -Token secretisimo123'; description = '' }
        tool_response = @{ stdout = 'Tests Passed : 12'; stderr = ''; interrupted = $false } } $url
    $null = Hook @{ hook_event_name = 'PostToolUse'; session_id = $sesion; cwd = $repo; tool_name = 'Read'
        tool_input = @{ file_path = (Join-Path $repo 'Uno.pas') }; tool_response = @{} } $url
    $acciones = Exportado
    Comprobar 'tres acciones observadas (la lectura no se anota)' ($acciones.Count -eq 3) "hay $($acciones.Count)"
    $edicion = $acciones | Where-Object { $_.tipo -eq 'edicion' } | Select-Object -First 1
    Comprobar 'la edicion, con su trabajo y su archivo' ($edicion -and $edicion.trabajo -eq 'repo' -and $edicion.resumen -eq 'Edit Uno.pas' -and $edicion.origen -eq 'observado')
    $pruebas = @($acciones | Where-Object { $_.tipo -eq 'prueba' })
    Comprobar 'las pruebas que fallan y la comprobacion que pasa' ((@($pruebas | Where-Object { $_.resultado -eq 'fallo' }).Count -eq 1) -and
        (@($pruebas | Where-Object { $_.resultado -eq 'ok' }).Count -eq 1)) ($pruebas | ConvertTo-Json -Compress)
    Comprobar 'el secreto del comando no llega a la base' (-not (($acciones | ConvertTo-Json -Depth 4) -match 'secretisimo123'))

    # En segundo plano: Claude Code avisa al lanzarlo, con el id de la tarea en la respuesta.
    $null = Hook @{ hook_event_name = 'PostToolUse'; session_id = $sesion; cwd = $repo; tool_name = 'Bash'
        tool_input = @{ command = 'npm install'; description = 'Va en segundo plano' }
        tool_response = @{ stdout = ''; stderr = ''; interrupted = $false; backgroundTaskId = 'b1' } } $url
    $fondo = Exportado | Where-Object { $_.resumen -eq 'Va en segundo plano' } | Select-Object -First 1
    Comprobar 'un comando en segundo plano no se da por bueno' ($fondo -and $fondo.resultado -eq 'desconocido') ($fondo | ConvertTo-Json -Compress)

    # Varios commits en un comando. Con -q la salida no los dice: salen del registro de git, por lo que duro el comando.
    $ErrorActionPreference = 'Continue'
    git -C $repo init -q; git -C $repo config user.name prueba; git -C $repo config user.email prueba@example.com
    git -C $repo config core.autocrlf false; git -C $repo add -A; git -C $repo commit -q -m Primero
    Start-Sleep -Seconds 4
    $salida = ''
    foreach ($n in 1, 2, 3) {
        [IO.File]::AppendAllText((Join-Path $repo 'Uno.pas'), "// $n`r`n")
        $salida += ((git -C $repo commit -a -m "Cambio $n") -join "`n") + "`n"
    }
    $tres = @(git -C $repo log -n 3 --reverse --format=%h)
    $ErrorActionPreference = 'Stop'
    function Commit([string]$Titulo, [string]$Salida, $Duracion) {
        $e = @{ hook_event_name = 'PostToolUse'; session_id = $sesion; cwd = $repo; tool_name = 'Bash'
            tool_input = @{ command = 'git commit -am x'; description = $Titulo }; tool_response = @{ stdout = $Salida; stderr = ''; interrupted = $false } }
        if ($null -ne $Duracion) { $e.duration_ms = $Duracion }
        $null = Hook $e $url
        return [string](Exportado | Where-Object { $_.resumen -eq $Titulo } | Select-Object -First 1).commit
    }
    $c = Commit 'Por la salida' $salida $null
    Comprobar 'constan los tres commits que dice la salida' ($c -eq ($tres -join ', ')) "$c / $($tres -join ', ')"
    $c = Commit 'Sin salida ni duracion' '' $null
    Comprobar 'sin nada mas, el de HEAD' ($c -eq $tres[2]) $c
    # Los tres se hicieron despues de los 4 s de espera; el primero, antes.
    $hace = [int]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long](git -C $repo log -1 --format=%ct $tres[0])) * 1000
    $c = Commit 'Por el registro' '' $hace
    Comprobar 'con -q, los tres del registro de git y no el de antes' ($c -eq ($tres -join ', ')) "$c / $($tres -join ', ')"
    Start-Sleep -Seconds 3
    $c = Commit 'No habia nada que confirmar' 'nothing to commit' 0
    Comprobar 'si no hubo commit nuevo, no se inventa' (-not $c) $c

    # Codex.
    $parche = "*** Begin Patch`n*** Update File: Uno.pas`n@@`n-a`n+b`n*** Add File: sub/Dos.pas`n+x`n*** End Patch"
    $null = Hook @{ hook_event_name = 'PostToolUse'; session_id = 'cx'; turn_id = 't1'; cwd = $repo; tool_name = 'apply_patch'
        tool_input = @{ command = $parche }; tool_response = "Success. Updated the following files:`nM Uno.pas" } $url 'codex'
    $null = Hook @{ hook_event_name = 'PostToolUse'; session_id = 'cx'; turn_id = 't1'; cwd = $repo; tool_name = 'Bash'
        tool_input = @{ command = 'npm run nada' }; tool_response = "Exit code: 1`nWall time: 2 seconds`nOutput:`nmal" } $url 'codex'
    $null = Hook @{ hook_event_name = 'PostToolUse'; session_id = 'cx'; turn_id = 't1'; cwd = $repo; tool_name = 'Bash'
        tool_input = @{ command = 'ls' }; tool_response = 'Uno.pas' } $url 'codex'
    $codex = @(Exportado | Where-Object { $_.sesion -eq 'cx' })
    $e = $codex | Where-Object { $_.tipo -eq 'edicion' } | Select-Object -First 1
    Comprobar 'Codex: el parche, con sus dos archivos' ($e -and $e.resultado -eq 'ok' -and $e.cliente -eq 'codex (hook)' -and $e.trabajo -eq 'repo' -and
        $e.archivos.Contains((Join-Path $repo 'Uno.pas')) -and $e.archivos.Contains((Join-Path $repo 'sub\Dos.pas'))) ($e | ConvertTo-Json -Compress)
    Comprobar 'Codex: un comando que falla' (@($codex | Where-Object { $_.detalle -match '^npm' -and $_.resultado -eq 'fallo' }).Count -eq 1) ($codex | ConvertTo-Json -Compress)
    Comprobar 'Codex: sin codigo de salida, desconocido y no ok' (@($codex | Where-Object { $_.detalle -eq 'ls' -and $_.resultado -eq 'desconocido' }).Count -eq 1)

    # El evento real de Codex (2026-12-27) no lleva el codigo de salida: esta en el archivo de la sesion.
    $rollout = Join-Path $base 'rollout.jsonl'
    function Apuntar([string]$Id, $Codigo) {
        $l = @{ type = 'event_msg'; payload = @{ type = 'item_completed'; item = @{ type = 'CommandExecution'; id = $Id; exit_code = $Codigo } } } | ConvertTo-Json -Compress -Depth 5
        [IO.File]::AppendAllText($rollout, $l + "`n")
    }
    function ComandoCodex([string]$Id, [string]$Comando, [string]$Salida) {
        $null = Hook @{ hook_event_name = 'PostToolUse'; session_id = 'cx2'; turn_id = 't2'; cwd = $repo; tool_name = 'Bash'; transcript_path = $rollout
            tool_use_id = $Id; tool_input = @{ command = $Comando }; tool_response = $Salida } $url 'codex'
        return [string](Exportado | Where-Object { $_.sesion -eq 'cx2' -and $_.detalle -match [regex]::Escape($Comando) } | Select-Object -First 1).resultado
    }
    Apuntar 'exec-1' 1; Apuntar 'exec-2' 0; Apuntar 'exec-3' 2
    # Como lo tiene Codex: abierto para escribir.
    $abierto = New-Object IO.FileStream($rollout, [IO.FileMode]::Open, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
    try {
        $x = ComandoCodex 'exec-1' 'git show esto-no-existe' "fatal: ambiguous argument 'esto-no-existe'"
        Comprobar 'Codex: el fallo que solo consta en la sesion' ($x -eq 'fallo') $x
        $x = ComandoCodex 'exec-2' 'git log -1' 'Exit code: 9'
        Comprobar 'Codex: el que va bien, diga lo que diga su salida' ($x -eq 'ok') $x
        $x = ComandoCodex 'exec-3' 'findstr nada Uno.pas' ''
        Comprobar 'Codex: un fallo sin salida no pasa por bueno' ($x -eq 'fallo') $x
    } finally { $abierto.Dispose() }
    $x = ComandoCodex 'exec-nadie' 'whoami' 'yo'
    Comprobar 'Codex: si la sesion no lo dice, desconocido' ($x -eq 'desconocido') $x
    # La linea llega cuando el hook ya esta esperando: se escribe al ver su evento, 1,5 s despues.
    $tarde = Start-Job -ArgumentList $rollout, $base {
        param($r, $b)
        while (-not (Select-String -Path (Join-Path $b 'evento-*.json') -Pattern 'exec-tarde' -Quiet)) { Start-Sleep -Milliseconds 100 }
        Start-Sleep -Milliseconds 1500
        [IO.File]::AppendAllText($r, '{"payload":{"item":{"type":"CommandExecution","id":"exec-tarde","exit_code":1}}}' + "`n")
    }
    $x = ComandoCodex 'exec-tarde' 'hostname' 'pc'
    Comprobar 'Codex: espera a que la sesion lo apunte' ($x -eq 'fallo') $x
    $tarde | Stop-Job -PassThru | Remove-Job -Force

    # La pagina: 50 por pagina, por sesiones, y solo los fallos.
    foreach ($n in 1..52) {
        $null = Invoke-RestMethod -Uri "$url/bitacora/evento" -Method Post -ContentType 'application/json' -TimeoutSec 30 -Body (
            @{ evento = 'PostToolUse'; sesion = 'larga'; carpeta = $repo; herramienta = 'Bash'; comando = "orden-$n"; cliente = 'claude-code' } | ConvertTo-Json)
    }
    function Pagina([string]$Consulta) { return (Invoke-WebRequest -Uri "$url/bitacora?$Consulta" -UseBasicParsing -TimeoutSec 60).Content }
    $una = Pagina 'sesion=larga'; $dos = Pagina 'sesion=larga&pagina=2'; $lejos = Pagina 'sesion=larga&pagina=999'
    Comprobar 'la pagina 1 lleva 50 y un enlace a la siguiente' ([regex]::Matches($una, '<tr><td>').Count -eq 50 -and $una.Contains('pagina=2') -and $una.Contains('52 acci'))
    Comprobar 'la pagina 2, las otras dos, y una que no existe, la ultima' ([regex]::Matches($dos, '<tr><td>').Count -eq 2 -and [regex]::Matches($lejos, '<tr><td>').Count -eq 2)
    $x = Pagina 'resultado=fallo'
    Comprobar 'solo fallos, por sesiones' ($x.Contains('class="grupo-sesion"') -and $x.Contains('>fallo</td>') -and -not $x.Contains('>ok</td>'))

    # Sin servidor: un puerto en el que no escucha nadie.
    $reloj = [Diagnostics.Stopwatch]::StartNew()
    $r = Hook @{ hook_event_name = 'PostToolUse'; session_id = $sesion; cwd = $repo; tool_name = 'Bash'
        tool_input = @{ command = 'ls' }; tool_response = @{ stdout = '' } } "http://127.0.0.1:$($Puerto + 40)"
    Comprobar 'sin servidor el hook sale con 0, callado y en menos de 2 s' (($r.Codigo -eq 0) -and -not $r.Salida.Trim() -and
        ($reloj.Elapsed.TotalSeconds -lt 2)) "$($reloj.Elapsed.TotalSeconds) s"

    # Lo declarado y el contraste.
    $null = Llamar-Mcp -Copia $copia -Herramienta 'registrar_accion' -Argumentos @{ tipo = 'prueba'; resultado = 'ok'
        resumen = 'Pasan las 12 pruebas'; root = 'repo' }
    $null = Llamar-Mcp -Copia $copia -Herramienta 'registrar_accion' -Argumentos @{ tipo = 'compilacion'; resultado = 'ok'
        resumen = 'Compila sin avisos'; root = 'repo' }
    $texto = Llamar-Mcp -Copia $copia -Herramienta 'bitacora' -Argumentos @{ root = 'repo' }
    Comprobar 'bitacora: la prueba declarada esta respaldada' ($texto -match 'Pasan las 12 pruebas\s+contraste: respaldada') $texto
    Comprobar 'bitacora: la compilacion declarada no tiene respaldo' ($texto -match 'Compila sin avisos\s+contraste: sin respaldo') $texto
    $pagina = (Pagina 'origen=declarado') + (Pagina 'tipo=edicion&origen=observado')
    Comprobar '/bitacora muestra lo declarado y lo observado' (($pagina -match 'Pasan las 12 pruebas') -and ($pagina -match 'Edit Uno.pas'))

    # Esenciales y origen.
    $lista = Invoke-RestMethod -Uri "$url/mcp" -Method Post -Body '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' -ContentType 'application/json'
    Comprobar 'registrar_accion se anuncia entre las esenciales' (@($lista.result.tools | Where-Object { $_.name -eq 'registrar_accion' }).Count -eq 1)
    $codigo = 0
    try {
        $null = Invoke-WebRequest -Uri "$url/bitacora/evento" -Method Post -Body '{"sesion":"x","herramienta":"Bash","comando":"ls"}' `
            -ContentType 'application/json' -Headers @{ Origin = 'http://otro.example' } -UseBasicParsing -TimeoutSec 30
        $codigo = 200
    } catch {
        if ($_.Exception.Response) { $codigo = [int]$_.Exception.Response.StatusCode }
    }
    Comprobar 'un POST a /bitacora/evento desde otro origen recibe 403' ($codigo -eq 403) "codigo $codigo"
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
