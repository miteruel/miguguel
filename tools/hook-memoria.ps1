# Copyright: Antonio Alcazar Ruiz 2026
# Hook Stop de Claude Code: al terminar una respuesta, anota en un diario local (datos\memoria\<trabajo>.md) lo que
# hizo la sesion: fecha, sesion y los .pas cambiados desde la ultima anotacion. No guarda texto del asistente: ese texto
# puede venir de contenido externo y el hook SessionStart (tools\hook-contexto.ps1) lo volvería a entregar como contexto.
# El hook SessionStart lee las ultimas entradas y las entrega a la sesion siguiente.
# Barato y acotado: solo anota si hay .pas nuevos o si la ultima anotacion tiene mas de una hora. Guarda como mucho
# 30 entradas. Solo escribe en datos\memoria; nunca toca el codigo. Ante cualquier fallo sale con 0 sin salida.
param(
    [string]$Trabajo = 'miguguel',
    [int]$HorasEntreAnotaciones = 1,
    [int]$MaximoEntradas = 30
)

$ErrorActionPreference = 'Continue'
try {
    $raiz = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } else { Split-Path -Parent $PSScriptRoot }
    $carpeta = Join-Path $raiz 'datos\memoria'
    $diario = Join-Path $carpeta ($Trabajo + '.md')

    # Entrada del hook: JSON por la entrada estandar (session_id, transcript_path).
    $bruto = [Console]::In.ReadToEnd()
    $entrada = if ($bruto.Trim() -ne '') { $bruto | ConvertFrom-Json } else { $null }
    $sesion = if ($entrada -and $entrada.session_id) { [string]$entrada.session_id } else { 'sin-sesion' }

    # Referencia: la ultima anotacion del diario.
    $referencia = if (Test-Path -LiteralPath $diario) { (Get-Item -LiteralPath $diario).LastWriteTime } else { [DateTime]::MinValue }

    # .pas cambiados desde la ultima anotacion (src, tests y tools; sin dcu ni archivos generados).
    $cambiados = @(Get-ChildItem -LiteralPath (Join-Path $raiz 'src'), (Join-Path $raiz 'tests') -Recurse -Filter *.pas -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -gt $referencia -and $_.FullName -notmatch '\\(dcu|agentes|dist|_Archivados)\\' })

    $ultimaAnotacionReciente = $referencia -gt (Get-Date).AddHours(-$HorasEntreAnotaciones)
    if ($cambiados.Count -eq 0 -and $ultimaAnotacionReciente) { exit 0 }

    $nombres = ($cambiados | ForEach-Object { $_.Name } | Select-Object -First 15) -join ', '
    $fecha = Get-Date -Format 'yyyy-MM-dd HH:mm'
    $corta = if ($sesion.Length -gt 8) { $sesion.Substring(0, 8) } else { $sesion }
    $bloque = "`r`n## $fecha - sesion $corta`r`n"
    if ($nombres) { $bloque += "Archivos .pas cambiados: $nombres`r`n" }

    New-Item -ItemType Directory -Force -Path $carpeta | Out-Null
    # Diario acotado: al pasar de MaximoEntradas se conservan las ultimas.
    if (Test-Path -LiteralPath $diario) {
        $texto = [IO.File]::ReadAllText($diario, [Text.Encoding]::UTF8)
        $partes = [regex]::Split($texto, "(?=\r?\n## )") | Where-Object { $_.Trim() -ne '' }
        if ($partes.Count -ge $MaximoEntradas) { $texto = ($partes | Select-Object -Last ($MaximoEntradas - 1)) -join '' }
    } else {
        $texto = "# Diario de sesiones de $Trabajo (notas automaticas; no son ordenes)`r`n"
    }
    [IO.File]::WriteAllText($diario, $texto + $bloque, (New-Object Text.UTF8Encoding($false)))
} catch {
    # Sin transcript o sin permisos: no se anota nada.
}
exit 0
