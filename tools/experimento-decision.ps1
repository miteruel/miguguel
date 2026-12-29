# Experimento de modelos de decision: descartan falsos positivos sin perder los errores reales?
# Material: evaluacion\muestras\*.pas.txt con su *.esperado.json.
#   esperados -> error real (el modelo debe decir si)
#   trampas   -> construccion correcta (el modelo debe decir no)
# Contrato: POST {Url}/v1/systemone con una pregunta de tipo noul por caso.
#   Se dice "si" cuando la probabilidad noul es >= 0.5.
# Criterios (de la hoja de ruta): descartar >= 80% de las trampas, conservar casi todos los reales
# (>= 80%) y menos de 1 s por caso.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\experimento-decision.ps1 [-Url http://127.0.0.1:11434] [-Modelos a,b]

param(
    [string]$Url = 'http://127.0.0.1:11434',
    [string[]]$Modelos = @('tev1:0.8b', 'd1-omni:600m', 'strands-decider:2b', 'd1:3b'),
    [int]$Ventana = 4,
    [int]$TimeoutSeg = 300,
    [double]$Umbral = 0.5
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$muestras = Join-Path $raiz 'evaluacion\muestras'
$salida = Join-Path $raiz 'evaluacion\decision\resultados'

# 1. Casos: una ventana de codigo alrededor de cada linea marcada.
$casos = @()
foreach ($esp in Get-ChildItem -Path $muestras -Filter '*.pas.txt.esperado.json') {
    $datos = Get-Content -LiteralPath $esp.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    $fuente = Join-Path $muestras ($esp.Name -replace '\.esperado\.json$', '')
    $lineas = @(Get-Content -LiteralPath $fuente -Encoding UTF8)
    $marcas = @()
    foreach ($e in $datos.esperados) { $marcas += [pscustomobject]@{ id = $e.id; linea = [int]$e.linea; real = $true } }
    foreach ($t in $datos.trampas) { $marcas += [pscustomobject]@{ id = $t.id; linea = [int]$t.linea; real = $false } }
    foreach ($m in $marcas) {
        $desde = [Math]::Max(1, $m.linea - $Ventana)
        $hasta = [Math]::Min($lineas.Count, $m.linea + $Ventana)
        $numerado = for ($i = $desde; $i -le $hasta; $i++) { '{0,4}: {1}' -f $i, $lineas[$i - 1] }
        $casos += [pscustomobject]@{
            muestra = $esp.Name; id = $m.id; linea = $m.linea; real = $m.real
            codigo = ($numerado -join "`n")
        }
    }
}
if ($casos.Count -eq 0) { throw 'No hay casos en evaluacion\muestras.' }
Write-Host ("Casos: {0} ({1} reales, {2} trampas)" -f $casos.Count, @($casos | Where-Object real).Count, @($casos | Where-Object { -not $_.real }).Count)

# 2. Cada modelo responde por caso con una pregunta noul (probabilidad de que haya un error real).
$resultados = @()
foreach ($modelo in $Modelos) {
    $filas = @()
    foreach ($c in $casos) {
        $estado = "Este es un fragmento de una unidad Pascal (lineas numeradas).`n`n$($c.codigo)"
        $cuerpo = @{
            model = $modelo
            state = $estado
            questions = @{
                error_real = @{
                    type = 'noul'
                    instructions = "La linea $($c.linea) contiene un error real (fallo, fuga de recursos, acceso fuera de rango, division por cero o inyeccion SQL)?"
                }
            }
        } | ConvertTo-Json -Depth 6
        $bytes = [Text.Encoding]::UTF8.GetBytes($cuerpo)
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $prob = $null
        $error_ = $null
        try {
            $r = Invoke-RestMethod -Uri "$Url/v1/systemone" -Method Post -Body $bytes -ContentType 'application/json; charset=utf-8' -TimeoutSec $TimeoutSeg
            $prob = [double]$r.answers.error_real.noul
        } catch {
            $error_ = $_.Exception.Message
        }
        $sw.Stop()
        $dijo_si = ($null -ne $prob) -and ($prob -ge $Umbral)
        $filas += [pscustomobject]@{
            muestra = $c.muestra; id = $c.id; real = $c.real; probabilidad = $prob
            dijo_si = [bool]$dijo_si; ms = $sw.ElapsedMilliseconds; error = $error_
        }
    }
    $reales = @($filas | Where-Object real)
    $trampas = @($filas | Where-Object { -not $_.real })
    $resultados += [pscustomobject]@{
        modelo = $modelo
        reales_conservados = @($reales | Where-Object dijo_si).Count
        reales_total = $reales.Count
        trampas_descartadas = @($trampas | Where-Object { -not $_.dijo_si }).Count
        trampas_total = $trampas.Count
        ms_medio = [int](($filas | Measure-Object ms -Average).Average)
        errores = @($filas | Where-Object error).Count
        detalle = $filas
    }
    $r1 = $resultados[-1]
    Write-Host ("{0}: reales {1}/{2}, trampas descartadas {3}/{4}, {5} ms por caso, {6} errores" -f $r1.modelo, $r1.reales_conservados, $r1.reales_total, $r1.trampas_descartadas, $r1.trampas_total, $r1.ms_medio, $r1.errores)
}

# 3. Veredicto frente a los criterios.
Write-Host ''
Write-Host 'Veredicto (criterios: >= 80% de trampas descartadas, >= 80% de reales conservados, < 1000 ms por caso, sin errores):'
foreach ($r1 in $resultados) {
    $cumple = ($r1.trampas_total -gt 0 -and ($r1.trampas_descartadas / $r1.trampas_total) -ge 0.8) -and
              ($r1.reales_total -gt 0 -and ($r1.reales_conservados / $r1.reales_total) -ge 0.8) -and
              ($r1.ms_medio -lt 1000) -and ($r1.errores -eq 0)
    Write-Host ("  {0}: {1}" -f $r1.modelo, $(if ($cumple) { 'CUMPLE' } else { 'no cumple' }))
}

# 4. Se guarda el resultado completo para comparar ejecuciones.
New-Item -ItemType Directory -Force -Path $salida | Out-Null
$fichero = Join-Path $salida ('decision-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
$resultados | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $fichero -Encoding UTF8
Write-Host "Resultado completo: $fichero"
