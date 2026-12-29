# Experimento: distinguen los modelos de decision una funcion pura de una que no lo es?
# Material: evaluacion\decision\referencia-pureza.json (funciones reales etiquetadas a mano: pura, lee_estado o efectos).
# Contrato: POST {Url}/v1/systemone con dos preguntas por funcion:
#   pura  (noul):   es pura?  -> se compara con "clase = pura"
#   clase (choice): pura, lee_estado o efectos
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\experimento-pureza.ps1 [-Url http://127.0.0.1:11434] [-Modelos a,b]

param(
    [string]$Url = 'http://127.0.0.1:11434',
    [string[]]$Modelos = @('d1:3b', 'd1-omni:600m', 'tev1:0.8b'),
    [int]$TimeoutSeg = 300,
    [double]$Umbral = 0.5
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$referencia = Get-Content -LiteralPath (Join-Path $raiz 'evaluacion\decision\referencia-pureza.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$salida = Join-Path $raiz 'evaluacion\decision\resultados'
$funciones = @($referencia.funciones)

$criterios = [ordered]@{
    pura = 'Solo usa sus parametros y variables locales: no lee ni cambia nada de fuera de la funcion.'
    lee_estado = 'Lee algo de fuera (campos del objeto, variables globales, el reloj, ficheros o la base de datos) pero no lo cambia.'
    efectos = 'Cambia algo de fuera: campos del objeto, variables globales, ficheros, la base de datos o el estado de otro objeto.'
}
$clases = @($criterios.Keys)
Write-Host ("Funciones: {0} ({1})" -f $funciones.Count, (($clases | ForEach-Object { $c = $_; '{0} {1}' -f @($funciones | Where-Object { $_.clase -eq $c }).Count, $c }) -join ', '))

$resultados = @()
foreach ($modelo in $Modelos) {
    $filas = @()
    foreach ($f in $funciones) {
        $cuerpo = @{
            model = $modelo
            state = "Funcion de una unidad Pascal (Delphi):`n`n$($f.codigo)"
            questions = [ordered]@{
                pura = @{ type = 'noul'; instructions = 'Es una funcion pura: su resultado depende solo de sus parametros y no lee ni cambia nada de fuera (campos del objeto, variables globales, ficheros, base de datos, reloj)?' }
                clase = @{ type = 'choice'; instructions = 'Que hace esta funcion con lo que esta fuera de ella?'; criteria = $criterios }
            }
        } | ConvertTo-Json -Depth 8
        $bytes = [Text.Encoding]::UTF8.GetBytes($cuerpo)
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $pPura = $null; $clase = $null; $confianza = $null; $error_ = $null
        try {
            $r = Invoke-RestMethod -Uri "$Url/v1/systemone" -Method Post -Body $bytes -ContentType 'application/json; charset=utf-8' -TimeoutSec $TimeoutSeg
            $pPura = [double]$r.answers.pura.noul
            $clase = [string]$r.answers.clase.choice
            $confianza = [double]$r.answers.clase.confidence
        } catch {
            $error_ = $_.Exception.Message
        }
        $sw.Stop()
        $esPura = $f.clase -eq 'pura'
        $filas += [pscustomobject]@{
            nombre = $f.nombre; clase_referencia = $f.clase; es_pura = $esPura
            prob_pura = $pPura; pura_ok = $(if ($null -eq $pPura) { $false } else { ($pPura -ge $Umbral) -eq $esPura })
            clase_modelo = $clase; confianza = $confianza; clase_ok = ($clase -eq $f.clase)
            ms = $sw.ElapsedMilliseconds; error = $error_
        }
    }
    $validas = @($filas | Where-Object { -not $_.error })
    $pos = @($validas | Where-Object es_pura | ForEach-Object { $_.prob_pura })
    $neg = @($validas | Where-Object { -not $_.es_pura } | ForEach-Object { $_.prob_pura })
    $pares = 0
    foreach ($p in $pos) { foreach ($q in $neg) { if ($p -gt $q) { $pares++ } } }
    $fallos = $validas | Where-Object { -not $_.clase_ok } | Group-Object { $_.clase_referencia + ' -> ' + $_.clase_modelo } | Sort-Object Count -Descending
    $res = [pscustomobject]@{
        modelo = $modelo
        total = $filas.Count
        errores = $filas.Count - $validas.Count
        pura_ok = @($validas | Where-Object pura_ok).Count
        pares_bien = $pares
        pares_total = $pos.Count * $neg.Count
        clase_ok = @($validas | Where-Object clase_ok).Count
        ms_medio = [int](($filas | Measure-Object ms -Average).Average)
        fallos_clase = @($fallos | ForEach-Object { '{0} x{1}' -f $_.Name, $_.Count })
        detalle = $filas
    }
    $resultados += $res
    $n = [Math]::Max(1, $res.total - $res.errores)
    Write-Host ''
    Write-Host ("== {0}: {1} funciones, {2} errores de llamada, {3} ms por funcion" -f $modelo, $res.total, $res.errores, $res.ms_medio)
    Write-Host ("   pura si/no (umbral {0}): {1}/{2} ({3:P0}); pares pura > no pura bien ordenados: {4}/{5}" -f $Umbral, $res.pura_ok, $n, ($res.pura_ok / $n), $res.pares_bien, $res.pares_total)
    Write-Host ("   clase (pura, lee_estado, efectos): {0}/{1} ({2:P0})" -f $res.clase_ok, $n, ($res.clase_ok / $n))
    if ($res.fallos_clase.Count -gt 0) { Write-Host ('   fallos de clase (referencia -> modelo): ' + ($res.fallos_clase -join '; ')) }
    if ($res.errores -gt 0) { Write-Host ('   primer error: ' + (@($filas | Where-Object error)[0].error)) }
}

New-Item -ItemType Directory -Force -Path $salida | Out-Null
$fichero = Join-Path $salida ('pureza-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
$resultados | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $fichero -Encoding UTF8
Write-Host ''
Write-Host "Resultado completo: $fichero"
