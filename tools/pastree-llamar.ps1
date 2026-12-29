# Copyright: Antonio Alcazar Ruiz 2026
# Llama a una herramienta de pastree-mcp (https://github.com/<autor>/pastree-mcp, índice semántico de proyectos Delphi) desde la
# terminal, sin configurarlo como servidor MCP: arranca pastree-mcp.exe sobre un proyecto, hace el apretón de manos, llama a la
# herramienta y apaga el proceso. Solo lee: no escribe nada en el proyecto (las herramientas de pastree que proponen ediciones, como
# rename_plan, solo devuelven posiciones). Pensado para probar y comparar con las herramientas de MiGuguel.
#
# pastree-mcp.exe no viene hecho: se compila desde su repositorio (necesita PasTree al lado). Ver docs\MANUAL_IA_AVANZADO.md §12.22.
# Uso:
#   .\tools\pastree-llamar.ps1 -Exe <pastree-mcp.exe> -Proyecto <X.dproj|X.groupproj> -Herramienta status
#   .\tools\pastree-llamar.ps1 -Exe ... -Proyecto ... -Herramienta references -Argumentos @{ name = 'TFoo.Bar' }
#   .\tools\pastree-llamar.ps1 -Exe ... -Proyecto ... -Listar        # las herramientas y su descripción
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [Parameter(Mandatory = $true)][string]$Proyecto,
    [string]$Herramienta = '',
    [hashtable]$Argumentos = @{},
    [switch]$Listar,
    # Tiempo máximo de la llamada. El primer análisis de un proyecto grande tarda.
    [int]$Segundos = 300
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Exe)) { throw "No existe ${Exe}." }
if (-not (Test-Path -LiteralPath $Proyecto)) { throw "No existe ${Proyecto}." }
if (-not $Listar -and -not $Herramienta) { throw 'Indica -Herramienta o -Listar.' }

$psi = New-Object Diagnostics.ProcessStartInfo $Exe
$registro = Join-Path ([IO.Path]::GetTempPath()) 'pastree-mcp-miguguel.log'
$psi.Arguments = '--project "' + (Resolve-Path -LiteralPath $Proyecto).Path + '" --log "' + $registro + '"'
$psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
$psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
$psi.StandardOutputEncoding = [Text.Encoding]::UTF8
$proceso = [Diagnostics.Process]::Start($psi)
try {
    $entrada = $proceso.StandardInput
    $entrada.WriteLine('{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"miguguel-prueba","version":"1"}}}')
    $entrada.WriteLine('{"jsonrpc":"2.0","method":"notifications/initialized"}')
    if ($Listar) {
        $entrada.WriteLine('{"jsonrpc":"2.0","id":2,"method":"tools/list"}')
    } else {
        $llamada = [ordered]@{ jsonrpc = '2.0'; id = 2; method = 'tools/call'; params = [ordered]@{ name = $Herramienta; arguments = $Argumentos } }
        $entrada.WriteLine(($llamada | ConvertTo-Json -Depth 8 -Compress))
    }
    $entrada.Flush()
    # La respuesta id 2 es la segunda línea (la primera es la de initialize).
    $respuestas = @()
    $limite = [Diagnostics.Stopwatch]::StartNew()
    $tarea = $null
    while ($respuestas.Count -lt 2) {
        if ($null -eq $tarea) { $tarea = $proceso.StandardOutput.ReadLineAsync() }
        if ($tarea.Wait(1000)) {
            $linea = $tarea.Result; $tarea = $null
            if ($null -eq $linea) { break }
            $respuestas += $linea
        } elseif ($limite.Elapsed.TotalSeconds -gt $Segundos) { throw "pastree no respondió en $Segundos s." }
    }
    if ($respuestas.Count -lt 2) { throw 'pastree terminó sin responder.' }
    $r = $respuestas[1] | ConvertFrom-Json
    if ($r.error) { throw ('Error de pastree: ' + $r.error.message) }
    if ($Listar) { $r.result.tools | ForEach-Object { '{0,-22} {1}' -f $_.name, (($_.description -replace '\s+', ' ')) } }
    else { ($r.result.content | ForEach-Object { $_.text }) -join "`n" }
}
finally {
    try { $proceso.StandardInput.Close() } catch { }
    Start-Sleep -Milliseconds 500
    if (-not $proceso.HasExited) { $proceso.Kill() }
}