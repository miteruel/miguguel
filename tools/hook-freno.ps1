# Copyright: Antonio Alcazar Ruiz 2026
# Hook PreToolUse de Claude Code (Bash/PowerShell) y de Codex (-Cliente codex): impide cuatro cosas que decide la persona:
#  - en este repositorio, o en la carpeta de -Raiz: git push, git reset --hard y git clean (git clean -n, que solo ensena, si pasa);
#  - en cualquier sitio: parar el servidor del usuario (MiGuguel.exe por su nombre, o el proceso que escucha en -Puerto).
# Mira las ordenes, no el texto: un mensaje de commit, un heredoc o un grep que nombran "git push" no saltan. Sigue los "cd", el
# "git -C" y lo que va dentro de bash -c, powershell -Command, cmd /c, eval y $(...).
# Es una ayuda contra descuidos, no una barrera: no ve un alias, una variable ni lo que haga un script por dentro.
# Sale con 2 y el motivo en la salida de error para que Claude lo lea; con 0 y callado en cualquier otro caso, tambien si algo
# falla aqui: un fallo del hook no debe dejar sin consola a nadie. Prueba: tools\probar-hook-freno.ps1.
# Con -Cliente codex el no va en JSON por la salida normal y sale con 0: Codex tambien acepta el codigo 2, pero no documenta que
# consola lanza el hook en Windows, y si es PowerShell el 2 puede llegar como 1. Lo pone tools\instalar-hooks-codex.ps1 -Freno.
# Parametros: -Puerto del servidor que se protege, -Raiz (la carpeta donde valen las reglas de git; por defecto, este
# repositorio), -Cliente (claude o codex) y -Entrada (archivo con el JSON, para probarlo).
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [int]$Puerto = 8080,
    [string]$Entrada = '',
    [string]$Raiz = '',
    [string]$Cliente = 'claude'
)
$ErrorActionPreference = 'Stop'
$script:Motivo = ''
$script:Carpeta = ''
if (-not $Raiz) { $Raiz = Split-Path -Parent $PSScriptRoot }
$Raiz = $Raiz.Replace('/', '\').TrimEnd('\')

# Las ordenes de un texto: una lista de listas de palabras, sin comillas. Lo de dentro de $(...) entre comillas va aparte.
function Separar([string]$Texto, [bool]$EsPowerShell) {
    $ordenes = New-Object System.Collections.ArrayList
    $palabras = New-Object System.Collections.ArrayList
    $p = New-Object System.Text.StringBuilder
    $hay = $false
    if ($EsPowerShell) { $Texto = [regex]::Replace($Texto, "(?s)@(['""])\r?\n.*?\r?\n\1@", "''") }
    else { $Texto = [regex]::Replace($Texto, "(?s)<<-?[ \t]*(['""]?)(\w+)\1([^\n]*)\n(?:.*?\n)??[ \t]*\2(?=\r?\n|$)", '$3') }
    $escape = if ($EsPowerShell) { [char]96 } else { [char]92 }
    $n = $Texto.Length
    for ($i = 0; $i -lt $n; $i++) {
        $c = $Texto[$i]
        if ($c -eq "'") {
            $fin = $Texto.IndexOf("'", $i + 1); if ($fin -lt 0) { $fin = $n }
            [void]$p.Append($Texto.Substring($i + 1, $fin - $i - 1)); $hay = $true; $i = $fin
        } elseif ($c -eq '"') {
            $dentro = New-Object System.Text.StringBuilder
            for ($i++; $i -lt $n -and $Texto[$i] -ne '"'; $i++) {
                if ($Texto[$i] -eq $escape -and $i + 1 -lt $n -and '"\$`'.IndexOf($Texto[$i + 1]) -ge 0) { $i++ }
                [void]$dentro.Append($Texto[$i])
            }
            foreach ($m in [regex]::Matches($dentro.ToString(), '\$\(([^()]*)\)')) {
                foreach ($o in (Separar $m.Groups[1].Value $EsPowerShell)) { [void]$ordenes.Add($o) }
            }
            [void]$p.Append($dentro.ToString()); $hay = $true
        } elseif ($c -eq $escape -and $i + 1 -lt $n) {
            $i++
            if ($Texto[$i] -eq "`r" -and $i + 1 -lt $n) { $i++ }
            if ($Texto[$i] -ne "`n") { [void]$p.Append($Texto[$i]); $hay = $true }
        } elseif ($c -eq '#' -and -not $hay) {
            while ($i + 1 -lt $n -and $Texto[$i + 1] -ne "`n") { $i++ }
        } elseif (';&|(){}'.IndexOf($c) -ge 0 -or $c -eq "`n" -or $c -eq [char]96) {
            if ($hay) { [void]$palabras.Add($p.ToString()); [void]$p.Clear(); $hay = $false }
            if ($palabras.Count) { [void]$ordenes.Add($palabras.ToArray()); $palabras.Clear() }
        } elseif ([char]::IsWhiteSpace($c)) {
            if ($hay) { [void]$palabras.Add($p.ToString()); [void]$p.Clear(); $hay = $false }
        } else { [void]$p.Append($c); $hay = $true }
    }
    if ($hay) { [void]$palabras.Add($p.ToString()) }
    if ($palabras.Count) { [void]$ordenes.Add($palabras.ToArray()) }
    return , $ordenes
}

# La carpeta que resulta de ir a $Ruta. Si lleva una variable no se sabe: se queda la que habia.
function Ir([string]$Desde, [string]$Ruta) {
    if (-not $Ruta -or $Ruta -match '[$%*?]|^~|^-') { return $Desde }
    $Ruta = [regex]::Replace($Ruta, '^/([A-Za-z])(?=/|$)', '$1:/')
    if ($Ruta -match '^[A-Za-z]:$') { $Ruta += '\' }
    try { return [IO.Path]::GetFullPath([IO.Path]::Combine($Desde, $Ruta)) } catch { return $Desde }
}
function EnElRepositorio([string]$Donde) {
    $d = $Donde.Replace('/', '\').TrimEnd('\') + '\'
    return $d.StartsWith($raiz + '\', [StringComparison]::OrdinalIgnoreCase)
}
function EsElServidor([string]$Id) {
    foreach ($l in (& netstat.exe -ano -p TCP)) {
        if ($l -match "^\s*TCP\s+\S+:$Puerto\s+\S+:0\s+\S+\s+(\d+)\s*$" -and $Matches[1] -eq $Id) { return $true }
    }
    return $false
}
function Frenar([string]$Que) { if (-not $script:Motivo) { $script:Motivo = $Que } }

function Revisar([string]$Texto, [bool]$EsPowerShell, [int]$Nivel) {
    if ($Nivel -gt 4) { return }
    foreach ($o in (Separar $Texto $EsPowerShell)) {
        $w = @($o); $k = 0
        while ($k -lt $w.Count -and ($w[$k] -match '^\w+=' -or
            @('sudo', 'env', 'time', 'nohup', 'exec', 'command', 'xargs', 'do', 'then', 'else', 'if', 'while', 'until', '!', 'call') -contains $w[$k])) { $k++ }
        if ($k -ge $w.Count) { continue }
        $orden = ($w[$k] -replace '^.*[\\/]', '' -replace '\.exe$', '').ToLowerInvariant()
        $resto = @($w | Select-Object -Skip ($k + 1))
        if (@('cd', 'pushd', 'set-location', 'push-location', 'chdir', 'sl') -contains $orden) {
            $script:Carpeta = Ir $script:Carpeta ([string]($resto | Where-Object { $_ -notmatch '^-|^/d$' } | Select-Object -First 1))
        } elseif ($orden -eq 'git') {
            $donde = $script:Carpeta; $j = 0
            while ($j -lt $resto.Count -and $resto[$j].StartsWith('-')) {
                if ($resto[$j] -ceq '-C' -and $j + 1 -lt $resto.Count) { $donde = Ir $donde $resto[$j + 1]; $j++ }
                elseif ($resto[$j] -ceq '-c' -or @('--git-dir', '--work-tree', '--namespace') -contains $resto[$j]) { $j++ }
                $j++
            }
            if ($j -ge $resto.Count -or -not (EnElRepositorio $donde)) { continue }
            $con = @($resto | Select-Object -Skip ($j + 1))
            switch ($resto[$j]) {
                'push' { Frenar 'git push publica los commits' }
                'reset' { if ($con -contains '--hard') { Frenar 'git reset --hard borra los cambios sin guardar' } }
                'clean' { if (-not ($con | Where-Object { $_ -match '^-[a-zA-Z]*n|^--dry-run$' })) { Frenar 'git clean borra archivos que no estan en git' } }
            }
        } elseif (@('bash', 'sh', 'zsh', 'powershell', 'pwsh', 'cmd', 'eval') -contains $orden) {
            $ps = @('powershell', 'pwsh') -contains $orden
            $j = 0
            if ($orden -ne 'eval') {
                $marca = if ($ps) { '^-(c|command)$' } elseif ($orden -eq 'cmd') { '^/{1,2}[ck]$' } else { '^-[a-z]*c$' }
                while ($j -lt $resto.Count -and $resto[$j] -notmatch $marca) { $j++ }
                $j++
            }
            if ($j -lt $resto.Count) {
                $dentro = if ($ps -or $orden -eq 'cmd' -or $orden -eq 'eval') { ($resto | Select-Object -Skip $j) -join ' ' } else { $resto[$j] }
                Revisar $dentro $ps ($Nivel + 1)
            }
        } elseif (@('taskkill', 'stop-process', 'spps', 'kill', 'pkill', 'killall') -contains $orden) {
            $valores = @($resto | Where-Object { $_ -notmatch '^-[A-Za-z]|^//?[a-z]+$' } | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
            foreach ($v in $valores) {
                if ($v -match '^\d+$') { if (EsElServidor $v) { Frenar "ese proceso es el servidor del usuario (puerto $Puerto)" } }
                elseif ($v -match '[a-z]' -and ('MiGuguel' -like $v -or 'MiGuguel.exe' -like $v)) { Frenar 'pararia todos los MiGuguel, tambien el servidor del usuario' }
            }
            # Sin decir cual: le llega de otra orden, por ejemplo Get-Process MiGuguel | Stop-Process.
            if (-not ($valores -match '^\d+$') -and $Texto -match "(?i)(get-process|gps|pgrep|pidof)[^|;\r\n]*miguguel(?!\.tests)|LocalPort\s+$Puerto\b|:$Puerto\b") {
                Frenar 'pararia el servidor del usuario'
            }
        }
    }
}

try {
    if ($Entrada) { $texto = [IO.File]::ReadAllText($Entrada, [Text.Encoding]::UTF8) }
    else { [Console]::InputEncoding = New-Object Text.UTF8Encoding $false; $texto = [Console]::In.ReadToEnd() }
    # Lo que no nombra nada de esto no hace falta analizarlo.
    if ($texto -notmatch '(?i)push|reset|clean|kill|stop-process|spps') { exit 0 }
    # Quien lanza el hook puede poner un BOM delante, y ConvertFrom-Json no lo entiende: el freno callaria.
    $evento = $texto.TrimStart([char]0xFEFF) | ConvertFrom-Json
    $script:Carpeta = [string]$evento.cwd
    if (-not $script:Carpeta) { $script:Carpeta = $raiz }
    $orden = $evento.tool_input.command -join ' '
    # Codex llama Bash a cualquier consola, y en Windows suele ser PowerShell. Un heredoc solo puede ser de bash.
    $esPs = ($evento.tool_name -eq 'PowerShell') -or ($Cliente -eq 'codex' -and $orden -notmatch '<<-?[ \t]*[''"]?\w')
    Revisar $orden $esPs 0
} catch { exit 0 }
if ($script:Motivo) {
    $aviso = "Frenado por tools\hook-freno.ps1: $($script:Motivo). Eso lo decide la persona: dile que hace falta y por que, y que lo lance desde su terminal si quiere. No busques otra forma de hacerlo."
    if ($Cliente -eq 'codex') {
        [Console]::Out.WriteLine((@{ hookSpecificOutput = [ordered]@{ hookEventName = 'PreToolUse'; permissionDecision = 'deny'; permissionDecisionReason = $aviso } } | ConvertTo-Json -Compress))
        exit 0
    }
    [Console]::Error.WriteLine($aviso)
    exit 2
}
exit 0
