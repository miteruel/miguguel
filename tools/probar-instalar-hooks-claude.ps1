# Copyright: Antonio Alcazar Ruiz 2026
# Prueba de instalar-hooks-claude.ps1 en carpetas temporales: escribe los cuatro hooks, conserva lo que habia (tambien un hook
# ajeno en el mismo evento), no se duplica al repetir ni si ya estan en el otro archivo, se quita sin llevarse nada mas, no toca
# un JSON roto, y las ordenes que escribe funcionan de verdad con el bash de Git (contra un puerto donde no hay nadie).
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-instalar-hooks-claude.ps1
# Sale con 0 si todo va bien y con 1 si no. El script es solo ASCII a proposito (Windows PowerShell 5.1).
$ErrorActionPreference = 'Stop'
$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Instalar([string[]]$Mas) {
    $s = (& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'instalar-hooks-claude.ps1') @Mas 2>&1 | ForEach-Object { "$_" }) -join "`n"
    foreach ($m in [regex]::Matches($s, 'Como estaba antes: (.+miguguel-hooks-[\d-]+\.json)')) { $script:copias += $m.Groups[1].Value.Trim() }
    return @{ Codigo = $LASTEXITCODE; Salida = $s }
}
function Leer([string]$Ruta) { return [IO.File]::ReadAllText($Ruta, [Text.Encoding]::UTF8) | ConvertFrom-Json }
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-inst-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copias = @()
try {
    $utf8 = New-Object Text.UTF8Encoding $false
    # Una carpeta vacia, con espacios.
    $uno = Join-Path $base 'mi proyecto'
    New-Item -ItemType Directory -Force -Path $uno | Out-Null
    $local = Join-Path $uno '.claude\settings.local.json'
    $r = Instalar @('-Carpeta', $uno, '-Url', 'http://127.0.0.1:8199')
    $j = Leer $local
    Comprobar 'carpeta nueva: los cuatro eventos' (($r.Codigo -eq 0) -and (@($j.hooks.PSObject.Properties).Count -eq 4)) $r.Salida
    Comprobar 'la peticion y las acciones van en segundo plano, y el final no' (($j.hooks.UserPromptSubmit[0].hooks[0].async -eq $true) -and
        ($j.hooks.PostToolUse[0].hooks[0].async -eq $true) -and ($j.hooks.PostToolUseFailure[0].hooks[0].async -eq $true) -and
        -not $j.hooks.Stop[0].hooks[0].async)

    # Las ordenes, como las lanza Claude Code: con bash y el evento por la entrada.
    $sube = Split-Path -Parent (Get-Command git).Source
    while ($sube -and -not (Test-Path -LiteralPath (Join-Path $sube 'bin\bash.exe'))) { $sube = Split-Path -Parent $sube }
    if (-not $sube) { throw 'No encuentro el bash de Git.' }
    $bash = Join-Path $sube 'bin\bash.exe'
    $evento = Join-Path $base 'evento.json'
    [IO.File]::WriteAllText($evento, '{"hook_event_name":"Stop","session_id":"x","cwd":"C:/","last_assistant_message":"y"}', $utf8)
    foreach ($e in 'Stop', 'PostToolUse') {
        $guion = Join-Path $base "$e.sh"
        [IO.File]::WriteAllText($guion, $j.hooks.$e[0].hooks[0].command + "`n", $utf8)
        $salida = Get-Content -Raw -LiteralPath $evento | & $bash $guion.Replace('\', '/')
        Comprobar "la orden de $e arranca, calla y sale con 0" (($LASTEXITCODE -eq 0) -and -not "$salida".Trim()) "codigo $LASTEXITCODE $salida"
    }

    # Con cosas de la persona dentro.
    $enie = [string][char]0xF1
    $previo = '{"permissions":{"allow":["Bash(npm test)"],"deny":[]},"env":{"A":"a' + $enie + 'o <b> & ''c''"},"hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo mio"}]}]}}'
    [IO.File]::WriteAllText($local, $previo, $utf8)
    $null = Instalar @('-Carpeta', $uno)
    $r = Instalar @('-Carpeta', $uno)
    $j = Leer $local
    Comprobar 'conserva permisos, variables y acentos' (($j.permissions.allow -is [array]) -and ($j.permissions.allow[0] -eq 'Bash(npm test)') -and ($j.permissions.deny -is [array]) -and ($j.env.A -eq "a${enie}o <b> & 'c'"))
    Comprobar 'repetido no se duplica, y el hook ajeno sigue' (($r.Codigo -eq 0) -and ($j.hooks.Stop.Count -eq 2) -and ($j.hooks.Stop[0].hooks[0].command -eq 'echo mio') -and (@($j.hooks.PostToolUse).Count -eq 1))
    $r = Instalar @('-Carpeta', $uno, '-Compartido')
    Comprobar 'si ya estan en el otro archivo, no los repite' (($r.Codigo -eq 1) -and -not (Test-Path (Join-Path $uno '.claude\settings.json'))) $r.Salida
    $r = Instalar @('-Carpeta', $uno, '-Quitar')
    Comprobar 'quitar deja lo que habia' (($r.Codigo -eq 0) -and ((Leer $local | ConvertTo-Json -Depth 20 -Compress) -eq ($previo | ConvertFrom-Json | ConvertTo-Json -Depth 20 -Compress))) ([IO.File]::ReadAllText($local))

    [IO.File]::WriteAllText($local, '{"hooks": ', $utf8)
    $r = Instalar @('-Carpeta', $uno)
    Comprobar 'un JSON roto no se toca' (($r.Codigo -eq 1) -and ([IO.File]::ReadAllText($local) -eq '{"hooks": ')) $r.Salida
    Comprobar 'una direccion rara no se acepta' ((Instalar @('-Carpeta', $uno, '-Url', 'http://x; calc')).Codigo -eq 1)
} finally {
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
    foreach ($c in $copias) { Remove-Item -LiteralPath $c -Force -ErrorAction SilentlyContinue }
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
