# Evalua modelos de Ollama con las muestras y los prompts de evaluacion\ y deja un informe comparable.
#
# Para cada modelo: 1) le dice "hola" (carga el modelo y mide la carga, para no cargar el peso de la primera pregunta),
# 2) le hace cada pregunta (prompt x muestra x repeticion) y mide el tiempo, 3) puntua la respuesta, 4) lo descarga.
# Cada pregunta se mide con el reloj y con los tiempos que da Ollama (carga, lectura del prompt, generacion).
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\evaluar-modelos.ps1
#   ... -Modelos gemma4:e4b,granite4.2 -Prompts hallazgos -Repeticiones 3
#   ... -SoloComprobar        (muestra el plan sin llamar a Ollama)
#
# Guia completa: evaluacion\LEEME.md. Los resultados van a evaluacion\resultados\<fecha>\ (no se versionan).
param(
    [string[]]$Modelos,
    [string[]]$Muestras,
    [string[]]$Prompts,
    [int]$Repeticiones = 1,
    [int]$Contexto = 16384,
    [int]$TimeoutSeg = 3600,
    [double]$Temperatura = 0,
    [int]$Semilla = 42,
    [string]$Url = 'http://localhost:11434',
    [string]$Salida,
    [switch]$ConservarCargado,
    [switch]$SoloComprobar
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$carpetaEval = Join-Path $raiz 'evaluacion'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$invariante = [System.Globalization.CultureInfo]::InvariantCulture

function F1([double]$Valor) { return $Valor.ToString('0.0', $invariante) }

function Norm([string]$Texto) {
    if ($null -eq $Texto) { return '' }
    return ([regex]::Replace($Texto, '\s+', ' ')).Trim().ToLowerInvariant()
}

# POST (con cuerpo) o GET (sin cuerpo) a Ollama. El tiempo maximo es largo a proposito: cambiar de modelo tarda.
function Invoke-Ollama([string]$Ruta, $Cuerpo, [int]$Espera) {
    $peticion = [System.Net.HttpWebRequest]::Create($Url.TrimEnd('/') + $Ruta)
    $milis = [int][Math]::Min([long]$Espera * 1000, 2147483647)
    $peticion.Timeout = $milis
    $peticion.ReadWriteTimeout = $milis
    if ($null -ne $Cuerpo) {
        $peticion.Method = 'POST'
        $peticion.ContentType = 'application/json; charset=utf-8'
        $bytes = $utf8.GetBytes(($Cuerpo | ConvertTo-Json -Depth 10 -Compress))
        $peticion.ContentLength = $bytes.Length
        $flujo = $peticion.GetRequestStream()
        $flujo.Write($bytes, 0, $bytes.Length)
        $flujo.Close()
    } else {
        $peticion.Method = 'GET'
    }
    try {
        $respuesta = $peticion.GetResponse()
    } catch [System.Net.WebException] {
        $detalle = $_.Exception.Message
        if ($null -ne $_.Exception.Response) {
            $lectorError = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream(), $utf8)
            $detalle = $detalle + ' ' + $lectorError.ReadToEnd()
            $lectorError.Close()
        }
        throw $detalle
    }
    $lector = New-Object System.IO.StreamReader($respuesta.GetResponseStream(), $utf8)
    $texto = $lector.ReadToEnd()
    $lector.Close()
    $respuesta.Close()
    return ($texto | ConvertFrom-Json)
}

# Una llamada de chat. Devuelve los tiempos (reloj y Ollama) y el texto; un fallo no corta la evaluacion, queda en Error.
function Invoke-Chat([string]$Modelo, [string]$Sistema, [string]$Usuario, [int]$MaxTokens) {
    $mensajes = @()
    if ($Sistema -ne '') { $mensajes += @{ role = 'system'; content = $Sistema } }
    $mensajes += @{ role = 'user'; content = $Usuario }
    $opciones = @{ temperature = $Temperatura; seed = $Semilla; num_ctx = $Contexto }
    if ($MaxTokens -gt 0) { $opciones['num_predict'] = $MaxTokens }
    $cuerpo = @{ model = $Modelo; stream = $false; messages = $mensajes; options = $opciones; keep_alive = '30m' }
    $r = [ordered]@{
        Error = ''; EsperaS = 0.0; CargaS = 0.0; EntradaTok = 0; EntradaS = 0.0; SalidaTok = 0; SalidaS = 0.0; TokS = 0.0
        RazonFin = ''; Contenido = ''; Pensamiento = ''
    }
    $reloj = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $o = Invoke-Ollama '/api/chat' $cuerpo $TimeoutSeg
        $reloj.Stop()
        $r.EsperaS = $reloj.Elapsed.TotalSeconds
        if ($null -ne $o.load_duration) { $r.CargaS = [double]$o.load_duration / 1e9 }
        if ($null -ne $o.prompt_eval_count) { $r.EntradaTok = [int]$o.prompt_eval_count }
        if ($null -ne $o.prompt_eval_duration) { $r.EntradaS = [double]$o.prompt_eval_duration / 1e9 }
        if ($null -ne $o.eval_count) { $r.SalidaTok = [int]$o.eval_count }
        if ($null -ne $o.eval_duration) { $r.SalidaS = [double]$o.eval_duration / 1e9 }
        if ($r.SalidaS -gt 0) { $r.TokS = $r.SalidaTok / $r.SalidaS }
        if ($null -ne $o.done_reason) { $r.RazonFin = [string]$o.done_reason }
        if ($null -ne $o.message) {
            if ($null -ne $o.message.content) { $r.Contenido = [string]$o.message.content }
            if ($null -ne $o.message.thinking) { $r.Pensamiento = [string]$o.message.thinking }
        }
    } catch {
        $reloj.Stop()
        $r.EsperaS = $reloj.Elapsed.TotalSeconds
        $r.Error = [string]$_.Exception.Message
        if ($r.Error -eq '') { $r.Error = [string]$_ }
    }
    return $r
}

# Linea (1..n) donde esta la cita; si esta en varias, la mas cercana a la que dijo el modelo. 0 si no esta.
function Buscar-Cita([string[]]$Lineas, [string]$Cita, [int]$LineaDicha) {
    $c = Norm $Cita
    if ($c.Length -lt 6) { return 0 }
    $mejor = 0
    $distancia = [int]::MaxValue
    for ($i = 0; $i -lt $Lineas.Count; $i++) {
        if ((Norm $Lineas[$i]).Contains($c)) {
            $d = [Math]::Abs(($i + 1) - $LineaDicha)
            if ($d -lt $distancia) { $distancia = $d; $mejor = $i + 1 }
        }
    }
    return $mejor
}

# Saca el array JSON de la respuesta (con o sin vallas de codigo): desde el primer [ hasta el ultimo ].
function Leer-Hallazgos([string]$Texto) {
    $resultado = @{ Valido = $false; Lista = @() }
    $inicio = $Texto.IndexOf('[')
    $fin = $Texto.LastIndexOf(']')
    if ($inicio -lt 0 -or $fin -le $inicio) { return $resultado }
    try {
        $valor = $Texto.Substring($inicio, $fin - $inicio + 1) | ConvertFrom-Json
    } catch {
        return $resultado
    }
    $resultado.Valido = $true
    $lista = @()
    foreach ($h in @($valor)) {
        if ($null -ne $h -and $null -ne $h.PSObject.Properties['cita']) { $lista += $h }
    }
    $resultado.Lista = $lista
    return $resultado
}

# Puntua una respuesta de hallazgos contra lo esperado: aciertos, errores no vistos, trampas en que cayo, citas inventadas.
function Puntuar-Hallazgos([string]$Texto, [string[]]$Lineas, $Esperado) {
    $p = [ordered]@{ JsonValido = $false; Encontrados = 0; Validos = 0; Inventados = 0; Aciertos = 0; Esperados = 0
        Recall = ''; Trampas = 0; Otros = 0; Detalle = '' }
    $leido = Leer-Hallazgos $Texto
    $p.JsonValido = $leido.Valido
    $p.Encontrados = @($leido.Lista).Count
    $tolerancia = 2
    if ($null -ne $Esperado -and $null -ne $Esperado.tolerancia) { $tolerancia = [int]$Esperado.tolerancia }
    $esperados = @()
    $trampas = @()
    if ($null -ne $Esperado) {
        if ($null -ne $Esperado.esperados) { $esperados = @($Esperado.esperados) }
        if ($null -ne $Esperado.trampas) { $trampas = @($Esperado.trampas) }
    }
    $p.Esperados = $esperados.Count
    $lineasValidas = @()
    foreach ($h in @($leido.Lista)) {
        $dicha = 0
        [void][int]::TryParse([string]$h.linea, [ref]$dicha)
        $real = Buscar-Cita $Lineas ([string]$h.cita) $dicha
        if ($real -eq 0) { $p.Inventados++ } else { $lineasValidas += $real }
    }
    $p.Validos = $lineasValidas.Count
    $acertados = @()
    foreach ($e in $esperados) {
        foreach ($l in $lineasValidas) {
            if ([Math]::Abs($l - [int]$e.linea) -le $tolerancia) { $acertados += [string]$e.id; break }
        }
    }
    $p.Aciertos = $acertados.Count
    if ($esperados.Count -gt 0) { $p.Recall = F1 (100.0 * $p.Aciertos / $esperados.Count) }
    $caidas = @()
    foreach ($l in $lineasValidas) {
        $clasificada = $false
        foreach ($e in $esperados) { if ([Math]::Abs($l - [int]$e.linea) -le $tolerancia) { $clasificada = $true } }
        if (-not $clasificada) {
            $trampa = $null
            foreach ($t in $trampas) { if ([Math]::Abs($l - [int]$t.linea) -le 1) { $trampa = $t } }
            if ($null -ne $trampa) { $p.Trampas++; $caidas += [string]$trampa.id } else { $p.Otros++ }
        }
    }
    $perdidos = @()
    foreach ($e in $esperados) { if ($acertados -notcontains [string]$e.id) { $perdidos += [string]$e.id } }
    $p.Detalle = 'aciertos: ' + ($acertados -join ',') + ' | perdidos: ' + ($perdidos -join ',') + ' | trampas: ' + ($caidas -join ',')
    return $p
}

function Slug([string]$Texto) { return ([regex]::Replace($Texto, '[^A-Za-z0-9._-]', '_')) }

# ---------------------------------------------------------------- Plan: que se va a preguntar
if (-not $Modelos -or $Modelos.Count -eq 0) {
    $fichero = Join-Path $carpetaEval 'modelos.txt'
    if (-not (Test-Path -LiteralPath $fichero)) { throw "No hay modelos: usa -Modelos o crea $fichero" }
    $Modelos = @(Get-Content -LiteralPath $fichero -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' -and -not $_.StartsWith('#') })
}
$Modelos = @($Modelos | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
# Con -File, PowerShell pasa "a,b" como una sola cadena: las listas se aceptan separadas por comas.
if ($Prompts) { $Prompts = @($Prompts | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }) }
if ($Muestras) { $Muestras = @($Muestras | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }) }

$listaPrompts = @()
foreach ($f in Get-ChildItem -LiteralPath (Join-Path $carpetaEval 'prompts') -Filter '*.json') {
    $p = [System.IO.File]::ReadAllText($f.FullName, $utf8) | ConvertFrom-Json
    if ($Prompts -and $Prompts.Count -gt 0 -and ($Prompts -notcontains $p.id)) { continue }
    $p | Add-Member -NotePropertyName Fichero -NotePropertyValue $f.FullName
    $listaPrompts += $p
}

$listaMuestras = @()
foreach ($f in Get-ChildItem -LiteralPath (Join-Path $carpetaEval 'muestras') -File | Where-Object { $_.Name -notlike '*.esperado.json' }) {
    if ($Muestras -and $Muestras.Count -gt 0) {
        $coincide = $false
        foreach ($m in $Muestras) { if ($f.Name -like $m) { $coincide = $true } }
        if (-not $coincide) { continue }
    }
    # El tipo es la extension anterior a .txt: inventario.pas.txt es codigo Pascal, politica.md.txt es Markdown.
    $tipo = ''
    $base = $f.Name
    if ($base -match '^(.*)\.([A-Za-z0-9]+)\.txt$') { $base = $Matches[1]; $tipo = $Matches[2].ToLowerInvariant() }
    else { $tipo = $f.Extension.TrimStart('.').ToLowerInvariant(); $base = [System.IO.Path]::GetFileNameWithoutExtension($f.Name) }
    $texto = [System.IO.File]::ReadAllText($f.FullName, $utf8)
    $esperado = $null
    $rutaEsperado = $f.FullName + '.esperado.json'
    if (Test-Path -LiteralPath $rutaEsperado) { $esperado = [System.IO.File]::ReadAllText($rutaEsperado, $utf8) | ConvertFrom-Json }
    $listaMuestras += [pscustomobject]@{
        Nombre = $f.Name; Base = $base; Tipo = $tipo; Texto = $texto; Lineas = [System.IO.File]::ReadAllLines($f.FullName, $utf8)
        Esperado = $esperado; Hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.Substring(0, 12)
    }
}

$plan = @()
foreach ($p in $listaPrompts) {
    foreach ($m in $listaMuestras) {
        if (@($p.extensiones) -contains $m.Tipo) { $plan += [pscustomobject]@{ Prompt = $p; Muestra = $m } }
    }
}
$totalPreguntas = $Modelos.Count * $plan.Count * $Repeticiones

Write-Host ("Modelos ({0}): {1}" -f $Modelos.Count, ($Modelos -join ', '))
Write-Host ("Preguntas por modelo: {0} ({1} repeticion(es)) + el 'hola' de carga" -f ($plan.Count * $Repeticiones), $Repeticiones)
foreach ($x in $plan) { Write-Host ("  - prompt {0} x muestra {1}" -f $x.Prompt.id, $x.Muestra.Nombre) }
Write-Host ("Total: {0} preguntas. Contexto {1}, temperatura {2}, semilla {3}, tiempo maximo {4} s por llamada." -f $totalPreguntas, $Contexto, (F1 $Temperatura), $Semilla, $TimeoutSeg)
if ($plan.Count -eq 0) { throw 'No hay ninguna pregunta: revisa -Prompts, -Muestras y las extensiones de cada prompt.' }
if ($SoloComprobar) { Write-Host 'Solo se ha comprobado el plan (-SoloComprobar): no se ha llamado a Ollama.'; return }

# ---------------------------------------------------------------- Ejecucion
if (-not $Salida) { $Salida = Join-Path (Join-Path $carpetaEval 'resultados') (Get-Date -Format 'yyyy-MM-dd_HHmmss') }
$carpetaRespuestas = Join-Path $Salida 'respuestas'
New-Item -ItemType Directory -Force -Path $carpetaRespuestas | Out-Null

$version = ''
try { $version = [string](Invoke-Ollama '/api/version' $null 30).version } catch { $version = '(no se pudo leer)' }
$instalados = @()
try { $instalados = @((Invoke-Ollama '/api/tags' $null 60).models | ForEach-Object { [string]$_.name }) } catch { throw "No se puede hablar con Ollama en $Url : $($_.Exception.Message)" }

$meta = [ordered]@{
    fecha = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); equipo = $env:COMPUTERNAME; ollama = $version; url = $Url
    contexto = $Contexto; temperatura = $Temperatura; semilla = $Semilla; repeticiones = $Repeticiones; timeout_seg = $TimeoutSeg
    prompts = @($listaPrompts | ForEach-Object { [ordered]@{ id = $_.id; sha = (Get-FileHash -LiteralPath $_.Fichero -Algorithm SHA256).Hash.Substring(0, 12) } })
    muestras = @($listaMuestras | ForEach-Object { [ordered]@{ nombre = $_.Nombre; sha = $_.Hash } })
}
$holas = New-Object System.Collections.ArrayList
$ejecuciones = New-Object System.Collections.ArrayList
$omitidos = New-Object System.Collections.ArrayList

function Guardar-Resultados {
    $todo = [ordered]@{ meta = $meta; holas = @($holas); ejecuciones = @($ejecuciones); omitidos = @($omitidos) }
    [System.IO.File]::WriteAllText((Join-Path $Salida 'resultados.json'), ($todo | ConvertTo-Json -Depth 8), $utf8)
}

foreach ($modelo in $Modelos) {
    $resuelto = ''
    if ($instalados -contains $modelo) { $resuelto = $modelo }
    elseif ($instalados -contains ($modelo + ':latest')) { $resuelto = $modelo + ':latest' }
    if ($resuelto -eq '') {
        Write-Host ("[{0}] no esta instalado: se omite." -f $modelo) -ForegroundColor Yellow
        [void]$omitidos.Add([ordered]@{ modelo = $modelo; motivo = 'no instalado' })
        Guardar-Resultados
        continue
    }
    Write-Host ("[{0}] hola (carga del modelo)..." -f $resuelto)
    $hola = Invoke-Chat $resuelto '' 'hola' 8
    [void]$holas.Add([ordered]@{ modelo = $resuelto; espera_s = [Math]::Round($hola.EsperaS, 1); carga_s = [Math]::Round($hola.CargaS, 1); error = $hola.Error })
    Guardar-Resultados
    if ($hola.Error -ne '') {
        Write-Host ("[{0}] fallo al cargar: {1}" -f $resuelto, $hola.Error) -ForegroundColor Red
        [void]$omitidos.Add([ordered]@{ modelo = $resuelto; motivo = 'fallo en el hola: ' + $hola.Error })
        Guardar-Resultados
        continue
    }
    Write-Host ("[{0}] listo: hola en {1} s (carga {2} s)" -f $resuelto, (F1 $hola.EsperaS), (F1 $hola.CargaS))
    try {
        foreach ($x in $plan) {
            for ($n = 1; $n -le $Repeticiones; $n++) {
                $m = $x.Muestra
                $numerado = New-Object System.Text.StringBuilder
                for ($i = 0; $i -lt $m.Lineas.Count; $i++) { [void]$numerado.Append(($i + 1)).Append(': ').Append($m.Lineas[$i]).Append("`n") }
                $usuario = $x.Prompt.usuario.Replace('{nombre}', $m.Base).Replace('{codigo_numerado}', $numerado.ToString()).Replace('{codigo}', $m.Texto)
                Write-Host ("[{0}] {1} x {2} ({3}/{4})..." -f $resuelto, $x.Prompt.id, $m.Nombre, $n, $Repeticiones) -NoNewline
                $r = Invoke-Chat $resuelto ([string]$x.Prompt.sistema) $usuario 0
                $e = [ordered]@{
                    modelo = $resuelto; prompt = [string]$x.Prompt.id; muestra = $m.Nombre; repeticion = $n
                    ok = ($r.Error -eq ''); error = $r.Error; espera_s = [Math]::Round($r.EsperaS, 1); carga_s = [Math]::Round($r.CargaS, 1)
                    entrada_tok = $r.EntradaTok; entrada_s = [Math]::Round($r.EntradaS, 1); salida_tok = $r.SalidaTok
                    salida_s = [Math]::Round($r.SalidaS, 1); tok_s = [Math]::Round($r.TokS, 1); razon_fin = $r.RazonFin
                    chars = $r.Contenido.Length; chars_pensamiento = $r.Pensamiento.Length; vacia = ($r.Error -eq '' -and $r.Contenido.Trim() -eq '')
                    json_valido = ''; encontrados = ''; validos = ''; inventados = ''; aciertos = ''; esperados = ''; recall_pct = ''
                    trampas = ''; otros = ''; contiene_pct = ''; detalle = ''
                }
                if ($r.Error -eq '' -and -not $e.vacia) {
                    if ($x.Prompt.formato -eq 'hallazgos') {
                        $s = Puntuar-Hallazgos $r.Contenido $m.Lineas $m.Esperado
                        $e.json_valido = $s.JsonValido; $e.encontrados = $s.Encontrados; $e.validos = $s.Validos; $e.inventados = $s.Inventados
                        $e.aciertos = $s.Aciertos; $e.esperados = $s.Esperados; $e.recall_pct = $s.Recall; $e.trampas = $s.Trampas
                        $e.otros = $s.Otros; $e.detalle = $s.Detalle
                    } elseif ($null -ne $m.Esperado -and $null -ne $m.Esperado.contiene -and $null -ne $m.Esperado.contiene.PSObject.Properties[[string]$x.Prompt.id]) {
                        $claves = @($m.Esperado.contiene.PSObject.Properties[[string]$x.Prompt.id].Value)
                        $texto = Norm $r.Contenido
                        $presentes = @($claves | Where-Object { $texto.Contains((Norm ([string]$_))) })
                        $e.contiene_pct = F1 (100.0 * $presentes.Count / [Math]::Max(1, $claves.Count))
                        $e.detalle = 'faltan: ' + ((@($claves | Where-Object { $presentes -notcontains $_ })) -join ',')
                    }
                }
                $nombreRespuesta = '{0}__{1}__{2}__{3}.txt' -f (Slug $resuelto), $x.Prompt.id, (Slug $m.Nombre), $n
                $volcado = "== contenido`r`n" + $r.Contenido + "`r`n`r`n== pensamiento`r`n" + $r.Pensamiento + "`r`n`r`n== error`r`n" + $r.Error + "`r`n"
                [System.IO.File]::WriteAllText((Join-Path $carpetaRespuestas $nombreRespuesta), $volcado, $utf8)
                [void]$ejecuciones.Add($e)
                Guardar-Resultados
                if ($r.Error -ne '') { Write-Host (" ERROR en {0} s: {1}" -f (F1 $r.EsperaS), $r.Error) -ForegroundColor Red }
                elseif ($e.vacia) { Write-Host (" VACIA en {0} s (fin: {1})" -f (F1 $r.EsperaS), $r.RazonFin) -ForegroundColor Yellow }
                else { Write-Host (" {0} s, {1} tok/s{2}" -f (F1 $r.EsperaS), (F1 $r.TokS), $(if ($e.recall_pct -ne '') { ', aciertos ' + $e.aciertos + '/' + $e.esperados + ', trampas ' + $e.trampas } else { '' })) }
            }
        }
    } finally {
        if (-not $ConservarCargado) {
            try { [void](Invoke-Ollama '/api/generate' @{ model = $resuelto; keep_alive = 0 } 120) } catch { }
        }
    }
}

# ---------------------------------------------------------------- Informe
$todas = @($ejecuciones)
$csv = $todas | ForEach-Object { New-Object psobject -Property $_ }
if ($todas.Count -gt 0) { $csv | Export-Csv -LiteralPath (Join-Path $Salida 'resultados.csv') -NoTypeInformation -Encoding UTF8 }

function Media($Valores) { $v = @($Valores | Where-Object { $null -ne $_ -and -not (($_ -is [string]) -and $_ -eq '') }); if ($v.Count -eq 0) { return $null }; return ($v | Measure-Object -Average).Average }
function Celda($Valor) { if ($null -eq $Valor) { return '-' }; return (F1 ([double]$Valor)) }

$md = New-Object System.Text.StringBuilder
[void]$md.AppendLine('# Evaluacion de modelos')
[void]$md.AppendLine('')
[void]$md.AppendLine(('Fecha: {0}. Equipo: {1}. Ollama {2}. Contexto {3}, temperatura {4}, semilla {5}, {6} repeticion(es), tiempo maximo {7} s por llamada.' -f $meta.fecha, $meta.equipo, $meta.ollama, $Contexto, (F1 $Temperatura), $Semilla, $Repeticiones, $TimeoutSeg))
[void]$md.AppendLine('')
[void]$md.AppendLine('Muestras: ' + (($meta.muestras | ForEach-Object { $_.nombre + ' (' + $_.sha + ')' }) -join ', ') + '. Prompts: ' + (($meta.prompts | ForEach-Object { $_.id + ' (' + $_.sha + ')' }) -join ', ') + '.')
[void]$md.AppendLine('')
[void]$md.AppendLine('## Resumen por modelo')
[void]$md.AppendLine('')
[void]$md.AppendLine('Los tiempos son segundos de reloj por pregunta (sin contar el "hola"). Aciertos, trampas, otros e inventados solo cuentan los prompts de hallazgos (y se suman entre prompts): aciertos = errores colocados que encontro, trampas = construcciones correctas que senalo como error, otros = hallazgos que no estaban previstos (hay que mirarlos a mano), inventados = citas que no existen en la muestra.')
[void]$md.AppendLine('')
[void]$md.AppendLine('| Modelo | Hola (s) | Carga (s) | OK / errores / vacias | Tiempo medio (s) | tok/s | Aciertos % | Trampas | Otros | Inventados |')
[void]$md.AppendLine('|---|---|---|---|---|---|---|---|---|---|')
foreach ($h in $holas) {
    $mios = @($todas | Where-Object { $_.modelo -eq $h.modelo })
    $conHallazgos = @($mios | Where-Object { $_.recall_pct -ne '' })
    $bien = @($mios | Where-Object { $_.ok -and -not $_.vacia }).Count
    $mal = @($mios | Where-Object { -not $_.ok }).Count
    $vacias = @($mios | Where-Object { $_.vacia }).Count
    $suma = { param($campo) if ($conHallazgos.Count -eq 0) { return '-' }; return [string](($conHallazgos | ForEach-Object { [int]$_.$campo } | Measure-Object -Sum).Sum) }
    [void]$md.AppendLine(('| {0} | {1} | {2} | {3} / {4} / {5} | {6} | {7} | {8} | {9} | {10} | {11} |' -f $h.modelo, (Celda $h.espera_s), (Celda $h.carga_s), $bien, $mal, $vacias,
        (Celda (Media ($mios | Where-Object { $_.ok } | ForEach-Object { $_.espera_s }))), (Celda (Media ($mios | Where-Object { $_.ok -and -not $_.vacia } | ForEach-Object { $_.tok_s }))),
        (Celda (Media ($conHallazgos | ForEach-Object { [double]$_.recall_pct }))), (& $suma 'trampas'), (& $suma 'otros'), (& $suma 'inventados')))
}
foreach ($o in $omitidos) { [void]$md.AppendLine(('| {0} | omitido: {1} | | | | | | | | |' -f $o.modelo, $o.motivo)) }
[void]$md.AppendLine('')
[void]$md.AppendLine('## Detalle por pregunta')
[void]$md.AppendLine('')
[void]$md.AppendLine('| Modelo | Prompt | Muestra | # | Estado | Espera (s) | Entrada tok | Salida tok | tok/s | Fin | Aciertos | Trampas | Otros | Inventados | Contiene % | Detalle |')
[void]$md.AppendLine('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|')
foreach ($e in $todas) {
    $estado = 'ok'
    if (-not $e.ok) { $estado = 'ERROR: ' + $e.error } elseif ($e.vacia) { $estado = 'vacia' }
    $aciertos = ''
    if ($e.recall_pct -ne '') { $aciertos = [string]$e.aciertos + '/' + [string]$e.esperados }
    [void]$md.AppendLine(('| {0} | {1} | {2} | {3} | {4} | {5} | {6} | {7} | {8} | {9} | {10} | {11} | {12} | {13} | {14} | {15} |' -f $e.modelo, $e.prompt, $e.muestra, $e.repeticion, $estado.Replace('|', '/'),
        (F1 $e.espera_s), $e.entrada_tok, $e.salida_tok, (F1 $e.tok_s), $e.razon_fin, $aciertos, $e.trampas, $e.otros, $e.inventados, $e.contiene_pct, $e.detalle))
}
[void]$md.AppendLine('')
[void]$md.AppendLine('Las respuestas completas (contenido, razonamiento y error) estan en `respuestas\`; los datos en bruto, en `resultados.json` y `resultados.csv`.')
[System.IO.File]::WriteAllText((Join-Path $Salida 'informe.md'), $md.ToString(), $utf8)

Write-Host ''
Write-Host ("Informe: {0}" -f (Join-Path $Salida 'informe.md'))
