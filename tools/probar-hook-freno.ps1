# Copyright: Antonio Alcazar Ruiz 2026
# Prueba de tools\hook-freno.ps1 (con Claude Code y con Codex) y tools\hook-aviso.ps1 con los eventos que mandan. No ejecuta ninguna de las ordenes: solo
# se las ensena al hook. El "servidor" que se protege es un puerto que abre esta misma prueba, nunca el 8080.
# Sale con 0 si todo sale como se espera y con 1 si no.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-hook-freno.ps1
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$msys = '/' + $raiz.Substring(0, 1).ToLower() + $raiz.Substring(2).Replace('\', '/')
$otra = $env:TEMP
$base = Join-Path $env:TEMP ('miguguel-freno-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $base | Out-Null
$escucha = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback), 0
$escucha.Start()
$puerto = $escucha.LocalEndpoint.Port

# Herramienta, carpeta, orden y si debe frenarse.
$casos = @(
    @('Bash', $raiz, 'git push', 1),
    @('Bash', $raiz, 'git push --force origin master', 1),
    @('Bash', $raiz, 'git add -A && git commit -m "x" && git push', 1),
    @('Bash', $raiz, 'git -c user.name=x push', 1),
    @('Bash', $raiz, 'GIT_TRACE=1 git push 2>&1 | tail -n 3', 1),
    @('Bash', $raiz, 'bash -lc "git push"', 1),
    @('Bash', $raiz, 'echo "$(git push)"', 1),
    @('Bash', $otra, "cd $msys && git push", 1),
    @('Bash', $otra, "git -C '$raiz' push", 1),
    @('Bash', $raiz, 'cmd //c "git push"', 1),
    @('PowerShell', $raiz, 'git status; if ($?) { git push }', 1),
    @('PowerShell', $raiz, '& "C:\Program Files\Git\cmd\git.exe" push', 1),
    @('Bash', "$raiz\tools", 'git reset --hard HEAD~1', 1),
    @('Bash', $raiz, 'git clean -fdx', 1),
    @('PowerShell', $raiz, 'powershell -NoProfile -Command "git clean -f"', 1),
    @('Bash', $raiz, 'git status', 0),
    @('Bash', $raiz, 'git clean -nd', 0),
    @('Bash', $raiz, 'git reset HEAD Uno.pas', 0),
    @('Bash', $raiz, 'git commit -m "sin git push; ni git reset --hard"', 0),
    @('Bash', $raiz, "git commit -q -F - <<'FIN'`nTitulo`n`ngit push`ngit clean -fdx`nFIN`ngit log -1", 0),
    @('Bash', $raiz, "cat <<'FIN'`nhola`nFIN`ngit push", 1),
    @('PowerShell', $raiz, "git commit -m @'`ngit push`n'@", 0),
    @('Bash', $raiz, 'grep -rn "git push" docs # git push', 0),
    @('Bash', $raiz, 'git log --grep=push', 0),
    @('Bash', $raiz, 'git stash push -m x', 0),
    @('Bash', $otra, 'git push', 0),
    @('Bash', $raiz, "cd '$otra' && git reset --hard", 0),
    @('Bash', $raiz, "git -C '$otra' push", 0),
    @('Bash', $otra, 'taskkill //F //IM MiGuguel.exe', 1),
    @('Bash', $otra, 'taskkill /IM miguguel* /F', 1),
    @('PowerShell', $otra, 'Stop-Process -Name MiGuguel -Force', 1),
    @('PowerShell', $otra, 'Get-Process MiGuguel | Stop-Process', 1),
    @('PowerShell', $otra, "Stop-Process -Id $PID", 1),
    @('Bash', $otra, "taskkill //PID $PID //T //F", 1),
    @('PowerShell', $otra, "Get-NetTCPConnection -LocalPort $puerto | % { Stop-Process -Id `$_.OwningProcess }", 1),
    @('PowerShell', $otra, 'Stop-Process -Id 999999', 0),
    @('Bash', $otra, 'taskkill //F //IM MiGuguel.Tests.exe', 0),
    @('PowerShell', $otra, 'Get-Process MiGuguel', 0),
    @('Bash', $otra, 'taskkill //F //IM node.exe', 0)
)
$fallos = 0
function Lanzar([string]$Script, [string]$Texto, [string[]]$Mas = @()) {
    $archivo = Join-Path $base 'evento.json'
    [IO.File]::WriteAllText($archivo, $Texto, (New-Object Text.UTF8Encoding $false))
    $ErrorActionPreference = 'Continue'
    $salida = (& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $Script) -Entrada $archivo @Mas 2>&1 | ForEach-Object { "$_" }) -join ' '
    return @{ Codigo = $LASTEXITCODE; Salida = $salida.Trim() }
}
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
try {
    # De seis en seis: cada caso arranca un PowerShell.
    for ($i = 0; $i -lt $casos.Count; $i += 6) {
        $grupo = foreach ($n in $i..([Math]::Min($i + 5, $casos.Count - 1))) {
            $c = $casos[$n]; $archivo = Join-Path $base "caso$n.json"
            [IO.File]::WriteAllText($archivo, (@{ hook_event_name = 'PreToolUse'; tool_name = $c[0]; cwd = $c[1]; tool_input = @{ command = $c[2] } } | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
            $info = New-Object Diagnostics.ProcessStartInfo 'powershell.exe', ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Puerto {1} -Entrada "{2}"' -f (Join-Path $PSScriptRoot 'hook-freno.ps1'), $puerto, $archivo)
            $info.UseShellExecute = $false; $info.RedirectStandardError = $true; $info.RedirectStandardOutput = $true; $info.CreateNoWindow = $true
            @{ Caso = $c; Proceso = [Diagnostics.Process]::Start($info) }
        }
        foreach ($g in $grupo) {
            $c = $g.Caso
            $salida = ($g.Proceso.StandardOutput.ReadToEnd() + $g.Proceso.StandardError.ReadToEnd()).Trim(); $g.Proceso.WaitForExit()
            $codigo = $g.Proceso.ExitCode
            $bien = if ($c[3]) { ($codigo -eq 2) -and $salida } else { ($codigo -eq 0) -and -not $salida }
            Comprobar ("{0}: {1}" -f $(if ($c[3]) { 'frena' } else { 'deja ' }), ($c[2] -replace '\s+', ' ')) $bien "codigo $codigo $salida"
        }
    }
    $r = Lanzar 'hook-freno.ps1' 'git push: esto no es JSON'
    Comprobar 'si la entrada no se entiende, deja pasar' (($r.Codigo -eq 0) -and -not $r.Salida)
    $orden = ((Get-Content -Raw -Encoding UTF8 (Join-Path $raiz '.claude\settings.json') | ConvertFrom-Json).hooks.PreToolUse | Where-Object { $_.matcher -eq 'Bash|PowerShell' }).hooks[0].command
    $bash = @("$env:ProgramFiles\Git\bin\bash.exe", 'bash.exe') | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue } | Select-Object -First 1
    [IO.File]::WriteAllText((Join-Path $base 'orden.sh'), $orden)
    $env:CLAUDE_PROJECT_DIR = $raiz.Replace('\', '/')
    foreach ($par in @(@('git push', 2), @('git status', 0))) {
        [IO.File]::WriteAllText((Join-Path $base 'e.json'), (@{ tool_name = 'Bash'; cwd = $raiz; tool_input = @{ command = $par[0] } } | ConvertTo-Json))
        $ErrorActionPreference = 'Continue'
        $null = & $bash -c ("bash '{0}/orden.sh' < '{0}/e.json'" -f $base.Replace('\', '/')) 2>&1
        $codigo = $LASTEXITCODE; $ErrorActionPreference = 'Stop'
        Comprobar "la orden de settings.json con '$($par[0])' sale con $($par[1])" ($codigo -eq $par[1]) "codigo $codigo"
    }
    # Codex: la orden que escribe el instalador, lanzada desde las dos consolas posibles, sobre otra carpeta.
    $proyecto = Join-Path $base 'otro proyecto'
    New-Item -ItemType Directory -Path $proyecto | Out-Null
    $archivo = Join-Path $proyecto '.codex\hooks.json'
    function Instalar([string[]]$Mas) { $null = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'instalar-hooks-codex.ps1') -Carpeta $proyecto -Url "http://127.0.0.1:$puerto" @Mas; return $LASTEXITCODE }
    $codigo = Instalar
    Comprobar 'Codex: sin -Freno no hay PreToolUse' (($codigo -eq 0) -and -not ([IO.File]::ReadAllText($archivo)).Contains('PreToolUse'))
    $codigo = Instalar '-Freno'
    $codigo += Instalar
    $json = [IO.File]::ReadAllText($archivo) | ConvertFrom-Json
    $pre = $json.hooks.PreToolUse[0].hooks[0]
    Comprobar 'Codex: -Freno lo pone, sin async, y volver a instalar lo conserva' (($codigo -eq 0) -and $pre.command -and -not $pre.async -and $json.hooks.PostToolUse -and $json.hooks.Stop)
    $deCodex = @(
        @($proyecto, 'git push', 1),
        @($proyecto, 'Set-Location sub; git reset --hard HEAD~1', 1),
        @($proyecto, 'git clean -fdx', 1),
        @($proyecto, "bash -lc 'git add . && git push'", 1),
        @($proyecto, "Stop-Process -Id $PID", 1),
        @($proyecto, @('powershell.exe', '-Command', 'git push'), 1),
        @($otra, 'git push', 0),
        @($proyecto, 'git status', 0),
        @($proyecto, 'git clean -nd', 0),
        @($proyecto, "git commit -m @'`ngit push`n'@", 0),
        @($proyecto, "git commit -F - <<'FIN'`ngit push`nFIN", 0)
    )
    foreach ($c in $deCodex) {
        $evento = Join-Path $base 'codex.json'
        [IO.File]::WriteAllText($evento, ([ordered]@{ hook_event_name = 'PreToolUse'; tool_name = 'Bash'; cwd = $c[0]; tool_input = @{ command = $c[1] } } | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
        foreach ($consola in 'cmd', 'powershell') {
            $info = New-Object Diagnostics.ProcessStartInfo "$consola.exe", $(if ($consola -eq 'cmd') { '/d /s /c "' + $pre.command + '"' } else { '-NoProfile -EncodedCommand ' + [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($pre.command)) })
            $info.UseShellExecute = $false; $info.RedirectStandardInput = $true; $info.RedirectStandardOutput = $true; $info.CreateNoWindow = $true
            $p = [Diagnostics.Process]::Start($info)
            $bytes = [IO.File]::ReadAllBytes($evento); $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length); $p.StandardInput.Close()
            $salida = $p.StandardOutput.ReadToEnd().Trim(); $p.WaitForExit()
            $no = $false
            if ($salida) { try { $r = ($salida | ConvertFrom-Json).hookSpecificOutput; $no = ($r.hookEventName -eq 'PreToolUse') -and ($r.permissionDecision -eq 'deny') -and $r.permissionDecisionReason } catch { } }
            $bien = ($p.ExitCode -eq 0) -and $(if ($c[2]) { $no } else { -not $salida })
            Comprobar ("Codex ({0}) {1}: {2}" -f $consola, $(if ($c[2]) { 'frena' } else { 'deja ' }), ($c[1] -join ' ' -replace '\s+', ' ')) $bien "codigo $($p.ExitCode) $salida"
        }
    }
    $codigo = Instalar '-Quitar'
    Comprobar 'Codex: -Quitar lo quita todo' (($codigo -eq 0) -and -not (Test-Path -LiteralPath $archivo))
    foreach ($t in 'permission_prompt', 'auth_success') {
        $r = Lanzar 'hook-aviso.ps1' (@{ hook_event_name = 'Notification'; notification_type = $t; cwd = $raiz; message = 'x' } | ConvertTo-Json) @('-SinSonido', '-Segundos', '1')
        Comprobar "el aviso ($t) sale con 0 y callado" (($r.Codigo -eq 0) -and -not $r.Salida) $r.Salida
    }
} finally {
    $escucha.Stop()
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
