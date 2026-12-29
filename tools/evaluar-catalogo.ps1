# Copyright: Antonio Alcazar Ruiz 2026
# Mide la herramienta MCP catalogo con el banco de evaluacion\catalogo.json: para cada tarea, en qué puesto sale la primera
# herramienta que vale. Da el acierto en el puesto 1, entre las 3 primeras, entre las 8 que enseña catalogo, y el MRR.
# Se lanza contra una copia aislada (tools\copia-en-vivo.ps1), no contra el servidor del usuario: cada tarea es una llamada
# a catalogo y ensuciaría sus cifras de uso.
# Uso:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\evaluar-catalogo.ps1 -Url http://127.0.0.1:8098/mcp [-Muestra reserva] [-Detalle]
# La muestra de reserva se mide una vez, al final: no la mires para ajustar la puntuación.
param(
    [Parameter(Mandatory = $true)][string]$Url,
    [ValidateSet('diagnostico', 'reserva')][string]$Muestra = 'diagnostico',
    [switch]$Detalle
)

$ErrorActionPreference = 'Stop'
if ($Url -match ':8080/') { Write-Output 'El 8080 es el servidor del usuario: mide en una copia aislada.'; exit 2 }
$banco = Get-Content -LiteralPath (Join-Path (Split-Path -Parent $PSScriptRoot) 'evaluacion\catalogo.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$casos = @($banco.$Muestra)
$en1 = 0; $en3 = 0; $en8 = 0; $mrr = 0.0
foreach ($caso in $casos) {
    $cuerpo = @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = 'catalogo'; arguments = @{ tarea = $caso.tarea } } } | ConvertTo-Json -Depth 6 -Compress
    $r = Invoke-RestMethod -Uri $Url -Method Post -ContentType 'application/json' -Body ([Text.Encoding]::UTF8.GetBytes($cuerpo))
    $texto = $r.result.content[0].text
    $nombres = @([regex]::Matches($texto, '(?m)^- ([a-z0-9_]+)') | ForEach-Object { $_.Groups[1].Value })
    $puesto = 0
    for ($i = 0; $i -lt $nombres.Count; $i++) { if ($caso.valen -contains $nombres[$i]) { $puesto = $i + 1; break } }
    if ($puesto -eq 1) { $en1++ }
    if ($puesto -ge 1 -and $puesto -le 3) { $en3++ }
    if ($puesto -ge 1) { $en8++; $mrr += 1.0 / $puesto }
    if ($Detalle) { Write-Output ("{0,2}  {1}  ->  {2}" -f $puesto, $caso.tarea, (($nombres | Select-Object -First 3) -join ', ')) }
}
$n = $casos.Count
Write-Output ("{0} ({1} tareas): puesto 1 = {2}; entre las 3 primeras = {3}; entre las 8 = {4}; MRR = {5:N3}" -f $Muestra, $n, $en1, $en3, $en8, ($mrr / $n))
