# Experimento: clasificar hallazgos con modelos de decision (tipo, gravedad y si es de estilo).
# Material:
#   evaluacion\tipologia.json                       los tipos y las gravedades, con su descripcion
#   evaluacion\decision\referencia-hallazgos.json   hallazgos etiquetados a mano
# Al modelo solo le llega la descripcion y la cita de cada hallazgo, nunca su etiqueta.
# Contrato: POST {Url}/v1/systemone con tres preguntas por hallazgo:
#   tipo (choice), gravedad (score, 0 = info .. 2 = grave) y estilo (noul).
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\experimento-tipologia.ps1 [-Url http://127.0.0.1:11434] [-Modelos a,b]

param(
    [string]$Url = 'http://127.0.0.1:11434',
    [string[]]$Modelos = @('d1:3b', 'd1-omni:600m', 'tev1:0.8b'),
    [int]$TimeoutSeg = 300,
    [double]$Umbral = 0.5
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$tipologia = Get-Content -LiteralPath (Join-Path $raiz 'evaluacion\tipologia.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$referencia = Get-Content -LiteralPath (Join-Path $raiz 'evaluacion\decision\referencia-hallazgos.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$salida = Join-Path $raiz 'evaluacion\decision\resultados'

$criteriosTipo = [ordered]@{}
foreach ($t in $tipologia.tipos) { $criteriosTipo[$t.id] = $t.descripcion }
$niveles = @($tipologia.gravedades | ForEach-Object { $_.id })
$criteriosGravedad = @($tipologia.gravedades | ForEach-Object { $_.id + ': ' + $_.descripcion })

$hallazgos = @($referencia.hallazgos)
Write-Host ("Hallazgos de referencia: {0}; tipos: {1}" -f $hallazgos.Count, $criteriosTipo.Count)

$resultados = @()
foreach ($modelo in $Modelos) {
    $filas = @()
    foreach ($h in $hallazgos) {
        $estado = "Hallazgo de un analizador sobre una unidad Pascal.`nDescripcion: $($h.descripcion)`nCodigo senalado: $($h.cita)"
        $cuerpo = @{
            model = $modelo
            state = $estado
            questions = [ordered]@{
                tipo = @{ type = 'choice'; instructions = 'Que tipo de problema describe este hallazgo?'; criteria = $criteriosTipo }
                gravedad = @{ type = 'score'; instructions = 'Si el hallazgo fuera real, que gravedad tendria?'; criteria = $criteriosGravedad }
                estilo = @{ type = 'noul'; instructions = 'Describe un problema de estilo o legibilidad, y no un error que pueda hacer fallar el programa?' }
            }
        } | ConvertTo-Json -Depth 8
        $bytes = [Text.Encoding]::UTF8.GetBytes($cuerpo)
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $tipo = $null; $confianza = $null; $nivel = $null; $score = $null; $pEstilo = $null; $error_ = $null
        try {
            $r = Invoke-RestMethod -Uri "$Url/v1/systemone" -Method Post -Body $bytes -ContentType 'application/json; charset=utf-8' -TimeoutSec $TimeoutSeg
            $tipo = [string]$r.answers.tipo.choice
            $confianza = [double]$r.answers.tipo.confidence
            $score = [double]$r.answers.gravedad.score
            $indice = [int][Math]::Round($score)
            $indice = [Math]::Max(0, [Math]::Min($niveles.Count - 1, $indice))
            $nivel = $niveles[$indice]
            $pEstilo = [double]$r.answers.estilo.noul
        } catch {
            $error_ = $_.Exception.Message
        }
        $sw.Stop()
        $validos = @($h.tipos_validos)
        $filas += [pscustomobject]@{
            id = $h.id
            tipo_referencia = $validos[0]
            tipos_validos = ($validos -join ',')
            tipo_modelo = $tipo
            confianza = $confianza
            tipo_principal_ok = ($tipo -eq $validos[0])
            tipo_valido_ok = ($validos -contains $tipo)
            gravedad_referencia = $h.gravedad
            gravedad_modelo = $nivel
            gravedad_score = $score
            gravedad_ok = ($nivel -eq $h.gravedad)
            gravedad_cerca = ($null -ne $nivel) -and ([Math]::Abs([array]::IndexOf($niveles, $nivel) - [array]::IndexOf($niveles, [string]$h.gravedad)) -le 1)
            estilo_referencia = $h.estilo
            estilo_prob = $pEstilo
            estilo_ok = $(if ($null -eq $h.estilo -or $null -eq $pEstilo) { $null } else { ($pEstilo -ge $Umbral) -eq [bool]$h.estilo })
            ms = $sw.ElapsedMilliseconds
            error = $error_
        }
    }
    $validas = @($filas | Where-Object { -not $_.error })
    $conEstilo = @($validas | Where-Object { $null -ne $_.estilo_ok })
    $fallosTipo = $validas | Where-Object { -not $_.tipo_valido_ok } | Group-Object { $_.tipo_referencia + ' -> ' + $_.tipo_modelo } | Sort-Object Count -Descending
    $resultados += [pscustomobject]@{
        modelo = $modelo
        total = $filas.Count
        errores = $filas.Count - $validas.Count
        tipo_principal = @($validas | Where-Object tipo_principal_ok).Count
        tipo_valido = @($validas | Where-Object tipo_valido_ok).Count
        gravedad_exacta = @($validas | Where-Object gravedad_ok).Count
        gravedad_cerca = @($validas | Where-Object gravedad_cerca).Count
        estilo_ok = @($conEstilo | Where-Object estilo_ok).Count
        estilo_total = $conEstilo.Count
        ms_medio = [int](($filas | Measure-Object ms -Average).Average)
        fallos_tipo = @($fallosTipo | ForEach-Object { '{0} x{1}' -f $_.Name, $_.Count })
        detalle = $filas
    }
    $r1 = $resultados[-1]
    $n = [Math]::Max(1, $r1.total - $r1.errores)
    Write-Host ''
    Write-Host ("== {0}: {1} hallazgos, {2} errores de llamada, {3} ms por hallazgo" -f $r1.modelo, $r1.total, $r1.errores, $r1.ms_medio)
    Write-Host ("   tipo principal acertado: {0}/{1} ({2:P0})" -f $r1.tipo_principal, $n, ($r1.tipo_principal / $n))
    Write-Host ("   tipo valido (admite alternativas): {0}/{1} ({2:P0})" -f $r1.tipo_valido, $n, ($r1.tipo_valido / $n))
    Write-Host ("   gravedad exacta: {0}/{1} ({2:P0}); a un nivel: {3}/{1}" -f $r1.gravedad_exacta, $n, ($r1.gravedad_exacta / $n), $r1.gravedad_cerca)
    Write-Host ("   estilo acertado: {0}/{1}" -f $r1.estilo_ok, $r1.estilo_total)
    if ($r1.fallos_tipo.Count -gt 0) { Write-Host ('   fallos de tipo (referencia -> modelo): ' + ($r1.fallos_tipo -join '; ')) }
    if ($r1.errores -gt 0) { Write-Host ('   primer error: ' + (@($filas | Where-Object error)[0].error)) }
}

New-Item -ItemType Directory -Force -Path $salida | Out-Null
$fichero = Join-Path $salida ('tipologia-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
$resultados | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $fichero -Encoding UTF8
Write-Host ''
Write-Host "Resultado completo: $fichero"
