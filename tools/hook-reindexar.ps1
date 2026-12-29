# Copyright: Antonio Alcazar Ruiz 2026
# Hook Stop de Claude Code: al terminar una respuesta, reindexa el trabajo de MiGuguel si hay .pas cambiados
# desde la ultima vez, y deja un aviso en el buzon de MiGuguel con los pasos hechos.
# Barato: si no hay cambios, no hace nada. Nunca sale con 2 y ante cualquier fallo sale con 0 sin salida.
# Parametros: -Trabajo (nombre del trabajo en MiGuguel, por defecto miguguel), -Url del servidor MCP y -Buzon (la
# sesion de Claude Code que recibe el aviso; por defecto claude-miguguel, con la convencion herramienta-proyecto).
param(
    [string]$Trabajo = 'miguguel',
    [string]$Url = 'http://127.0.0.1:8080/mcp',
    [string]$Buzon = 'claude-miguguel'
)

$ErrorActionPreference = 'Continue'
try {
    $raiz = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } else { Split-Path -Parent $PSScriptRoot }
    $marca = Join-Path $raiz 'dcu\reindexado.ok'

    # Cambios de .pas en src, tests y tools desde la ultima reindexacion.
    $referencia = if (Test-Path -LiteralPath $marca) { (Get-Item -LiteralPath $marca).LastWriteTime } else { [DateTime]::MinValue }
    $cambiados = @(Get-ChildItem -LiteralPath (Join-Path $raiz 'src'), (Join-Path $raiz 'tests') -Recurse -Filter *.pas -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -gt $referencia -and $_.FullName -notmatch '\\(dcu|agentes|dist|_Archivados)\\' })
    if ($cambiados.Count -eq 0) { exit 0 }

    function Llamar($nombre, $argumentos) {
        $cuerpo = @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = $nombre; arguments = $argumentos } } |
            ConvertTo-Json -Depth 5 -Compress
        $bytes = [Text.Encoding]::UTF8.GetBytes($cuerpo)
        Invoke-RestMethod -Uri $Url -Method Post -Body $bytes -ContentType 'application/json; charset=utf-8' -TimeoutSec 20
    }

    # Si el servidor no esta en marcha, no se marca nada: la siguiente respuesta lo vuelve a intentar.
    $respuesta = Llamar 'reindexar_trabajo' @{ root = $Trabajo }
    if ($null -eq $respuesta.result) { throw 'El servidor no reindexó: ' + ($respuesta.error | ConvertTo-Json -Compress) }
    $texto = $respuesta.result.content[0].text

    $nombres = ($cambiados | ForEach-Object { $_.Name } | Select-Object -First 15) -join ', '
    $mensaje = "Pasos de Claude Code: {0} archivo(s) .pas cambiados ({1}). Reindexado el trabajo '{2}': {3}" -f `
        $cambiados.Count, $nombres, $Trabajo, $texto
    # crear = true: el buzon puede no existir todavia si la sesion aun no se ha registrado con registrar_sesion.
    Llamar 'enviar' @{ to = $Buzon; from = "$Buzon-hook"; message = $mensaje; crear = 'true' } | Out-Null

    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $marca) | Out-Null
    Set-Content -LiteralPath $marca -Value (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') -Encoding ASCII
} catch {
    # Sin servidor o sin trabajo: no se muestra nada, y la marca no cambia para reintentar.
}
exit 0
