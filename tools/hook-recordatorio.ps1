# Copyright: Antonio Alcazar Ruiz 2026
# Hook Stop de Claude Code: recuerda pasar tools\comprobar-todo.ps1 si hay .pas de src\ o tests\ nuevos o
# modificados desde la ultima comprobacion completa (marca dcu\comprobar-todo.ok).
# Solo informa: nunca sale con 2, porque en Stop bloquearia la parada en bucle. Ante cualquier fallo sale con 0 sin salida.
$ErrorActionPreference = 'Continue'
try {
    $raiz = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } else { Split-Path -Parent $PSScriptRoot }

    $estado = git -C $raiz status --porcelain
    if ($LASTEXITCODE -ne 0 -or -not $estado) { exit 0 }

    $marca = Join-Path $raiz 'dcu\comprobar-todo.ok'
    $hayMarca = Test-Path -LiteralPath $marca
    $fechaMarca = if ($hayMarca) { (Get-Item -LiteralPath $marca).LastWriteTime } else { $null }

    $pendiente = $false
    foreach ($linea in @($estado)) {
        if ($linea.Length -lt 4) { continue }
        $ruta = $linea.Substring(3).Trim()
        if ($ruta -match ' -> ') { $ruta = ($ruta -split ' -> ')[-1] }
        $ruta = $ruta.Trim('"')
        if ($ruta -notmatch '^(src|tests)/' -or $ruta -notmatch '\.pas$') { continue }

        $archivo = Join-Path $raiz $ruta
        if (-not (Test-Path -LiteralPath $archivo)) { continue }
        if (-not $hayMarca -or (Get-Item -LiteralPath $archivo).LastWriteTime -gt $fechaMarca) {
            $pendiente = $true
            break
        }
    }

    if ($pendiente) {
        $mensaje = 'Hay .pas cambiados desde la ultima comprobacion completa: pasa tools\comprobar-todo.ps1 antes del commit.'
        [Console]::Out.Write((@{ systemMessage = $mensaje } | ConvertTo-Json -Compress))
    }
} catch {
    # Si algo falla, no se muestra nada: el recordatorio no debe estorbar.
}
exit 0
