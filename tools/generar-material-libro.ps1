# Copyright: Antonio Alcazar Ruiz 2026
# Genera el material de apoyo del libro de MiGuguel: las salidas de las herramientas MCP y las capturas de las páginas web
# sobre el proyecto de demostración «Tienda» (docs\libro\demo\Tienda).
#
# Compila un MiGuguel aparte (o usa el que se le diga con -Exe), lo arranca en un puerto propio con su propia base de datos,
# indexa la demostración, llama a cada herramienta del manifiesto, hace las capturas con Edge y lo para todo. No toca el
# MiGuguel.exe ni los datos que tengas en marcha.
#
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\generar-material-libro.ps1 [-Puerto 8099] [-Exe ruta\MiGuguel.exe]
#      [-Conservar] [-SinCapturas]
# Resultado: docs\libro\generado\herramientas\NN-nombre.txt y docs\libro\generado\paginas\nombre.png
# Los ficheros de la demostración llevan el sufijo .demo para que no se indexen como código del propio MiGuguel.
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [string]$Salida = '',
    [int]$Puerto = 8099,
    [string]$Exe = '',
    [switch]$Conservar,
    [switch]$SinCapturas
)

$ErrorActionPreference = 'Stop'
if ($Salida -eq '') { $Salida = Join-Path $Raiz 'docs\libro\generado' }
$utf8 = New-Object System.Text.UTF8Encoding($false)
$url = "http://127.0.0.1:$Puerto"
# Una carpeta corta en la raíz de la unidad del repositorio: en las capturas salen rutas como E:\miguguel-libro-tmp\Tienda\src
# y no la carpeta temporal del usuario. Se borra al empezar y al terminar.
$trabajo = Join-Path ([IO.Path]::GetPathRoot($Raiz)) 'miguguel-libro-tmp'
if (Test-Path $trabajo) { Remove-Item -Recurse -Force $trabajo }
$carpetaDemo = Join-Path $trabajo 'Tienda'
$carpetaBin = Join-Path $trabajo 'bin'
$proceso = $null

# Lo que se pide a cada herramienta. {RAIZ} es la carpeta de la demostración; el trabajo se llama «tienda».
$manifiesto = @(
    @{ T = 'estado_indice'; A = @{} },
    @{ T = 'proyecto_resumen'; A = @{ path = '{RAIZ}' } },
    @{ T = 'carnet_proyecto'; A = @{ root = 'tienda' } },
    @{ T = 'search_code'; A = @{ query = 'Redondear'; root = 'tienda' } },
    @{ T = 'find_usages'; A = @{ name = 'Redondear'; root = 'tienda' } },
    @{ T = 'leer_rutina'; A = @{ root = 'tienda'; nombre = 'TPedido.Total' } },
    @{ T = 'unit_dependencies'; A = @{ unit = 'Pedidos'; root = 'tienda' } },
    @{ T = 'camino'; A = @{ from = 'Clientes'; to = 'Redondeo'; root = 'tienda' } },
    @{ T = 'acoplamiento'; A = @{ root = 'tienda' } },
    @{ T = 'mapa_capas'; A = @{ root = 'tienda' } },
    @{ T = 'capas'; A = @{ root = 'tienda' } },
    @{ T = 'arbol_clases'; A = @{ root = 'tienda' } },
    @{ T = 'diagrama_llamadas'; A = @{ root = 'tienda'; name = 'TPedido.Total'; depth = 3 } },
    @{ T = 'tablas_sql'; A = @{ root = 'tienda' } },
    @{ T = 'impact'; A = @{ name = 'Redondear' } },
    @{ T = 'riesgo_cambio'; A = @{ name = 'Redondeo' } },
    @{ T = 'ficha_unidad'; A = @{ root = 'tienda'; unidad = 'Pedidos' } },
    @{ T = 'puntos_entrada'; A = @{ root = 'tienda' } },
    @{ T = 'pantallas'; A = @{ root = 'tienda' } },
    @{ T = 'sin_prueba'; A = @{ root = 'tienda' } },
    @{ T = 'cobertura_tests'; A = @{ root = 'tienda' } },
    @{ T = 'muertas_confianza'; A = @{ root = 'tienda' } },
    @{ T = 'unidades_repetidas'; A = @{ root = 'tienda' } },
    @{ T = 'aridad_llamadas'; A = @{ root = 'tienda' } },
    @{ T = 'excepciones_vacias'; A = @{ root = 'tienda' } },
    @{ T = 'bloques_comentados'; A = @{ root = 'tienda' } },
    @{ T = 'anidamiento'; A = @{ root = 'tienda' } },
    @{ T = 'codigo_dificil'; A = @{ root = 'tienda' } },
    @{ T = 'constantes_repetidas'; A = @{ root = 'tienda' } },
    @{ T = 'nombres_mejorables'; A = @{ root = 'tienda' } },
    @{ T = 'bom_revisar'; A = @{ root = 'tienda' } },
    @{ T = 'reglas'; A = @{ root = 'tienda' } },
    @{ T = 'auditoria_completa'; A = @{ root = 'tienda' } },
    # Búsqueda y lectura (partes 2 y 3 del libro).
    @{ T = 'search_code'; A = @{ query = 'porcentaje'; root = 'tienda' } },
    @{ T = 'search_code'; A = @{ query = 'sym:Total'; root = 'tienda' } },
    @{ T = 'search_code'; A = @{ query = '"Result :=" Redondear -test'; root = 'tienda' } },
    @{ T = 'buscar_firma'; A = @{ root = 'tienda'; texto = 'Double' } },
    @{ T = 'ejemplos_de_uso'; A = @{ name = 'Total' } },
    @{ T = 'rastro_rutina'; A = @{ root = 'tienda'; name = 'Redondear' } },
    @{ T = 'leer_archivo'; A = @{ root = 'tienda'; ruta = 'src\Redondeo.pas' } },
    @{ T = 'frescura'; A = @{ path = '{RAIZ}\src\Pedidos.pas' } },
    @{ T = 'prever_indexacion'; A = @{ root = 'tienda' } },
    @{ T = 'configuracion_trabajo'; A = @{ root = 'tienda' } },
    @{ T = 'modulos_activos'; A = @{} },
    @{ T = 'glosario'; A = @{} },
    @{ T = 'catalogo'; A = @{ tarea = 'voy a cambiar la firma de una rutina y quiero saber a quién rompo' } },
    @{ T = 'resumen_carpeta'; A = @{ root = 'tienda'; carpeta = 'src' } },
    @{ T = 'atajos_busqueda'; A = @{} },
    # Entender el proyecto (parte 3 del libro).
    @{ T = 'recorrido'; A = @{ root = 'tienda' } },
    @{ T = 'recorrido'; A = @{ root = 'tienda'; step = 2 } },
    @{ T = 'recorrido'; A = @{ root = 'tienda'; step = 3 } },
    @{ T = 'recorrido'; A = @{ root = 'tienda'; step = 4 } },
    @{ T = 'recorrido'; A = @{ root = 'tienda'; step = 5 } },
    @{ T = 'contexto_inicial'; A = @{ root = 'tienda' } },
    @{ T = 'tendencias'; A = @{ root = 'tienda' } },
    @{ T = 'cadenas_heredadas'; A = @{ root = 'tienda' } },
    # Cambiar con seguridad (parte 4): antes de tocar, pruebas, después de tocar y decisiones.
    @{ T = 'antes_de_cambiar'; A = @{ path = '{RAIZ}\src\Redondeo.pas' } },
    @{ T = 'cambios_juntos'; A = @{ root = 'tienda' } },
    @{ T = 'capsula_ticket'; A = @{ root = 'tienda'; ticket = 'Redondear' } },
    @{ T = 'esqueleto_tests'; A = @{ unit = 'Descuentos' } },
    @{ T = 'pruebas_de_unidad'; A = @{ root = 'tienda'; unidad = 'Pedidos' } },
    @{ T = 'registrar_decision'; A = @{ path = '{RAIZ}\src\Redondeo.pas'; text = 'Se redondea a dos decimales por una norma contable: no cambiar sin hablarlo con administración.' } },
    @{ T = 'decisiones_de'; A = @{ path = '{RAIZ}\src\Redondeo.pas' } },
    @{ T = 'antes_de_cambiar'; A = @{ path = '{RAIZ}\src\Redondeo.pas' } },
    @{ T = 'anotar'; A = @{ root = 'tienda'; ruta = 'src\Pedidos.pas'; simbolo = 'AnadirLinea'; texto = 'Demasiada sangría: dividir en dos rutinas cuando se toque.'; etiquetas = 'refactor, pendiente' } },
    @{ T = 'notas_de_codigo'; A = @{ root = 'tienda' } },
    # Ahora se edita Redondear sin reindexar, como cuando alguien cambia código y todavía no ha vuelto al índice.
    @{ Accion = 'editar'; Ruta = 'src\Redondeo.pas'; De = 'function Redondear(AValor: Double; ADecimales: Integer): Double;'; A = 'function Redondear(AValor: Double; ADecimales, AModo: Integer): Double;' },
    @{ T = 'frescura'; A = @{ path = '{RAIZ}\src\Redondeo.pas' } },
    @{ T = 'cambios_pendientes'; A = @{ root = 'tienda' } },
    @{ T = 'impacto_cambios'; A = @{ root = 'tienda'; archivos = '{RAIZ}\src\Redondeo.pas' } },
    @{ T = 'comprobar_cambio'; A = @{ path = '{RAIZ}\src\Redondeo.pas' } },
    @{ T = 'puerta_de_commit'; A = @{ root = 'tienda' } },
    @{ T = 'explicar_error'; A = @{ texto = '{RAIZ}\src\Pedidos.pas(98): E2035 Not enough actual parameters' } },
    @{ Accion = 'reindexar' },
    @{ T = 'aridad_llamadas'; A = @{ root = 'tienda' } },
    @{ T = 'puerta_de_commit'; A = @{ root = 'tienda' } },
    @{ T = 'informe_revision'; A = @{ root = 'tienda' } },
    @{ T = 'preguntas_revision'; A = @{ root = 'tienda' } },
    @{ T = 'cuaderno_sesion'; A = @{ root = 'tienda' } },
    @{ T = 'resumen_semanal'; A = @{ root = 'tienda' } },
    @{ T = 'errores_recientes'; A = @{} },
    # Mantener limpio (parte 5 del libro). Lo último del manifiesto es lo que mueve archivos de la demostración.
    @{ T = 'unidades_dios'; A = @{ root = 'tienda' } },
    @{ T = 'mezcla_indentacion'; A = @{ root = 'tienda' } },
    @{ T = 'documentacion_huerfana'; A = @{ root = 'tienda' } },
    @{ T = 'documentacion_arquitectura'; A = @{ root = 'tienda' } },
    @{ T = 'bom_corregir'; A = @{ root = 'tienda'; archivos = '{RAIZ}\src\Clientes.pas' } },
    @{ T = 'archivar_archivos'; A = @{ root = 'tienda'; archivos = '{RAIZ}\src\Muerto.pas' } },
    @{ T = 'archivar_archivos'; A = @{ root = 'tienda'; archivos = '{RAIZ}\src\Muerto.pas'; confirmar = '1' } },
    @{ T = 'desarchivar_archivos'; A = @{ root = 'tienda'; ultima = 'true' } },
    @{ T = 'desarchivar_archivos'; A = @{ root = 'tienda'; ultima = 'true'; confirmar = '1' } },
    # Trabajar con varias sesiones (parte 7): buzón y reclamos. Dos sesiones imaginarias.
    @{ T = 'registrar_sesion'; A = @{ name = 'claude-tienda'; tipo = 'claude'; proyecto = 'tienda' } },
    @{ T = 'registrar_sesion'; A = @{ name = 'codex-tienda'; tipo = 'codex'; proyecto = 'tienda' } },
    @{ T = 'participantes'; A = @{} },
    @{ T = 'reclamar'; A = @{ name = 'codex-tienda'; path = '{RAIZ}\src\Pedidos.pas' } },
    @{ T = 'quien_edita'; A = @{ path = '{RAIZ}\src\Pedidos.pas' } },
    @{ T = 'antes_de_cambiar'; A = @{ path = '{RAIZ}\src\Pedidos.pas'; name = 'claude-tienda' } },
    @{ Accion = 'editar'; Ruta = 'src\Pedidos.pas'; De = 'Result := Redondear(Result);'; A = 'Result := Redondear(Result, 2, 0);' },
    @{ Accion = 'reindexar' },
    @{ T = 'leer_buzon'; A = @{ name = 'claude-tienda'; token = '{TOKEN:claude-tienda}' } },
    @{ T = 'enviar'; A = @{ from = 'codex-tienda'; to = 'claude-tienda'; token = '{TOKEN:codex-tienda}'; message = 'Corregí la llamada de TPedido.Total: Redondear pedía tres argumentos. ¿Revisas Pedidos.pas?' } },
    @{ T = 'enviar'; A = @{ from = 'codex-tienda'; to = 'claude-tienda'; token = 'token-falso'; message = 'Esto no debería llegar.' } },
    @{ T = 'leer_buzon'; A = @{ name = 'claude-tienda'; token = '{TOKEN:claude-tienda}' } },
    @{ T = 'siguiente_paso'; A = @{ root = 'tienda' } },
    @{ T = 'traspaso'; A = @{ root = 'tienda' } },
    @{ T = 'bloqueos'; A = @{} })

# Las páginas que se fotografían: nombre del fichero, ruta y alto de la ventana.
$paginas = @(
    @{ N = 'trabajos'; R = '/trabajos'; H = 700 },
    @{ N = 'buscar'; R = '/buscar?q=Redondear'; H = 900 },
    @{ N = 'arbol-clases'; R = '/arbol-clases?trabajo=1&clase=TProductoFisico'; H = 900 },
    @{ N = 'dependencias'; R = '/dependencias?unidad=Pedidos&raiz=tienda'; H = 900 },
    @{ N = 'mapa'; R = '/mapa?id=1'; H = 900 },
    @{ N = 'llamadas'; R = '/llamadas?trabajo=1&unidad=Pedidos&name=TPedido.Total&depth=3'; H = 900 },
    @{ N = 'analisis'; R = '/analisis?raiz=tienda'; H = 1000 },
    @{ N = 'muertas'; R = '/muertas'; H = 800 },
    @{ N = 'reglas'; R = '/reglas'; H = 800 },
    @{ N = 'decisiones'; R = '/decisiones'; H = 700 })

function Llamar-Herramienta([string]$nombre, [hashtable]$argumentos) {
    $cuerpo = @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = $nombre; arguments = $argumentos } } |
        ConvertTo-Json -Depth 6 -Compress
    $respuesta = Invoke-WebRequest -Uri "$url/mcp" -Method Post -UseBasicParsing -TimeoutSec 180 `
        -ContentType 'application/json; charset=utf-8' -Body $utf8.GetBytes($cuerpo)
    $json = $utf8.GetString($respuesta.RawContentStream.ToArray()) | ConvertFrom-Json
    return [string]$json.result.content[0].text
}

# Salidas reproducibles: las rutas temporales se sustituyen por unas fijas.
function Limpiar-Texto([string]$texto) {
    # Las rutas temporales, también en minúsculas (algunas herramientas las devuelven así) y con barras normales.
    foreach ($par in @(@($carpetaDemo, 'C:\Tienda'), @($trabajo, 'C:\MiGuguel-demo'))) {
        $texto = [regex]::Replace($texto, [regex]::Escape($par[0]), $par[1].Replace('$', '$$'), 'IgnoreCase')
        $texto = [regex]::Replace($texto, [regex]::Escape($par[0].Replace('\', '/')), $par[1].Replace('\', '/'), 'IgnoreCase')
    }
    # Las fechas cambian en cada ejecución: se fijan para que los ficheros solo cambien si cambia el programa.
    # Los tokens de sesión son secretos y cambian en cada ejecución.
    $texto = [regex]::Replace($texto, '(?<![0-9a-fA-F])[0-9a-fA-F]{64}(?![0-9a-fA-F])', '<token de 64 caracteres>')
    $texto = [regex]::Replace($texto, '\d{8}-\d{6}', '20260101-000000')
    # Las duraciones medidas («1 s para 13 archivos», «unos 1 s») también cambian: se fijan a 1 s.
    $texto = [regex]::Replace($texto, '(?<=: |unos )\d+ s\b', '1 s')
    $texto = [regex]::Replace($texto, '\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}(:\d{2}(\.\d+)?)?', '2026-01-01 00:00')
    $texto = [regex]::Replace($texto, '\d{4}-\d{2}-\d{2}', '2026-01-01')
    return $texto
}

try {
    # 1. La demostración, sin el sufijo .demo.
    $origen = Join-Path $Raiz 'docs\libro\demo\Tienda'
    foreach ($f in Get-ChildItem $origen -Recurse -File -Filter '*.demo') {
        $relativa = $f.FullName.Substring($origen.Length + 1)
        $destino = Join-Path $carpetaDemo ($relativa -replace '\.demo$', '')
        New-Item -ItemType Directory -Force -Path (Split-Path $destino) | Out-Null
        Copy-Item -LiteralPath $f.FullName -Destination $destino
    }
    Write-Host "Demostración copiada en $carpetaDemo"

    # 2. El ejecutable: uno propio, o el indicado.
    New-Item -ItemType Directory -Force -Path $carpetaBin | Out-Null
    if ($Exe -eq '') {
        Write-Host 'Compilando un MiGuguel aparte...'
        & (Join-Path $Raiz 'construir.cmd') $carpetaBin | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'No compila.' }
    } else {
        Copy-Item -LiteralPath $Exe -Destination (Join-Path $carpetaBin 'MiGuguel.exe')
    }
    foreach ($c in @('sqlite3.dll', 'plantillas', 'estaticos')) {
        Copy-Item -Recurse -Force -LiteralPath (Join-Path $Raiz $c) -Destination $carpetaBin
    }
    $ini = @"
[General]
Puerto=$Puerto
GuguPuerto=$($Puerto + 1)
RutaBaseDatos=datos\libro.db
RutaSQLite=sqlite3.dll
Bandeja=0
SemanticaActiva=0
ResumenesActivos=0
EntidadesActivas=0
Trazado=0
"@
    [IO.File]::WriteAllText((Join-Path $carpetaBin 'MiGuguel.ini'), $ini, $utf8)

    # 3. Arrancarlo con la entrada abierta (con Bandeja=0 se para si la entrada se cierra).
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = Join-Path $carpetaBin 'MiGuguel.exe'
    $info.WorkingDirectory = $carpetaBin
    $info.UseShellExecute = $false
    $info.RedirectStandardInput = $true
    $info.CreateNoWindow = $true
    $proceso = [Diagnostics.Process]::Start($info)
    $listo = $false
    for ($i = 0; $i -lt 60 -and -not $listo; $i++) {
        Start-Sleep -Milliseconds 500
        try { $null = Invoke-WebRequest -Uri "$url/trabajos" -UseBasicParsing -TimeoutSec 5; $listo = $true } catch { }
    }
    if (-not $listo) { throw "MiGuguel no responde en $url" }

    # 4. El trabajo de la demostración, indexado.
    $null = Invoke-WebRequest -Uri "$url/trabajos" -Method Post -UseBasicParsing -Headers @{ Origin = $url } -Body @{
        nombre = 'tienda'; raiz = $carpetaDemo; extensiones = 'pas,dpr,dfm'; exclusiones = ''; tamano = '2'; visible = '1' }
    # Crear un trabajo no lo indexa: se lanza aparte.
    $null = Invoke-WebRequest -Uri "$url/trabajos/1/indexar" -Method Post -UseBasicParsing -Headers @{ Origin = $url }
    $terminado = $false
    $estado = ''
    for ($i = 0; $i -lt 120 -and -not $terminado; $i++) {
        Start-Sleep -Milliseconds 500
        $estado = Llamar-Herramienta 'estado_indice' @{}
        if ($estado -match 'tienda: terminado') { $terminado = $true }
    }
    if (-not $terminado) { throw "La demostración no termina de indexarse. Estado: $estado" }
    # El estado «terminado» llega un instante antes de que se guarde la duración de la indexación: sin esta espera,
    # prever_indexacion a veces dice que todavía no hay una indexación completa.
    Start-Sleep -Seconds 3
    Write-Host 'Demostración indexada.'

    # 5. Las herramientas.
    $carpetaHerramientas = Join-Path $Salida 'herramientas'
    # Se vacía la carpeta en lugar de borrarla: si alguien la tiene abierta en una terminal, borrarla falla.
    if (Test-Path $carpetaHerramientas) { Get-ChildItem -LiteralPath $carpetaHerramientas | Remove-Item -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $carpetaHerramientas | Out-Null
    $n = 0
    $tokens = @{}
    foreach ($paso in $manifiesto) {
        # Acciones que no son llamadas a herramientas: editar un archivo de la demostración (sin reindexar, como cuando
        # alguien cambia código) o reindexar el trabajo. No generan fichero de salida.
        if ($paso.Accion -eq 'editar') {
            $archivo = Join-Path $carpetaDemo $paso.Ruta
            $contenido = [IO.File]::ReadAllText($archivo, $utf8)
            if (-not $contenido.Contains($paso.De)) { throw "La edición no encuentra «$($paso.De)» en $($paso.Ruta)." }
            [IO.File]::WriteAllText($archivo, $contenido.Replace($paso.De, $paso.A), $utf8)
            Write-Host "  (editado $($paso.Ruta))"
            continue
        }
        if ($paso.Accion -eq 'reindexar') {
            $null = Invoke-WebRequest -Uri "$url/trabajos/1/indexar" -Method Post -UseBasicParsing -Headers @{ Origin = $url }
            Start-Sleep -Seconds 3
            for ($i = 0; $i -lt 120; $i++) {
                if ((Llamar-Herramienta 'estado_indice' @{}) -match 'tienda: terminado') { break }
                Start-Sleep -Milliseconds 500
            }
            Start-Sleep -Seconds 3
            Write-Host '  (reindexado)'
            continue
        }
        $n++
        $argumentos = @{}
        foreach ($clave in $paso.A.Keys) {
            $valor = $paso.A[$clave]
            if ($valor -is [string]) {
                $valor = $valor.Replace('{RAIZ}', $carpetaDemo)
                # {TOKEN:nombre}: el token que devolvió registrar_sesion para esa sesión.
                foreach ($m in [regex]::Matches($valor, '\{TOKEN:([^}]+)\}')) {
                    $valor = $valor.Replace($m.Value, [string]$tokens[$m.Groups[1].Value])
                }
            }
            $argumentos[$clave] = $valor
        }
        try { $texto = Llamar-Herramienta $paso.T $argumentos } catch { $texto = 'ERROR: ' + $_.Exception.Message }
        if ($paso.T -eq 'registrar_sesion') {
            $m = [regex]::Match($texto, 'Tu token es «([0-9a-fA-F]{64})»')
            if ($m.Success) { $tokens[[string]$argumentos['name']] = $m.Groups[1].Value }
        }
        $nombre = '{0:00}-{1}.txt' -f $n, $paso.T
        [IO.File]::WriteAllText((Join-Path $carpetaHerramientas $nombre), (Limpiar-Texto $texto).TrimEnd() + "`r`n", $utf8)
        Write-Host ('  {0} ({1} bytes)' -f $nombre, $texto.Length)
    }

    # 6. Las páginas.
    if (-not $SinCapturas) {
        $edge = @("$env:ProgramFiles (x86)\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") |
            Where-Object { Test-Path $_ } | Select-Object -First 1
        if (-not $edge) { Write-Host 'No hay Edge: se omiten las capturas.' }
        else {
            $carpetaPaginas = Join-Path $Salida 'paginas'
            New-Item -ItemType Directory -Force -Path $carpetaPaginas | Out-Null
            foreach ($p in $paginas) {
                $png = Join-Path $carpetaPaginas ($p.N + '.png')
                # Edge escribe avisos internos por stderr: con Start-Process no llegan al script.
                Start-Process -FilePath $edge -Wait -WindowStyle Hidden -ArgumentList @('--headless=new', '--disable-gpu',
                    '--hide-scrollbars', "--window-size=1200,$($p.H)", "--screenshot=$png", ($url + $p.R))
                Write-Host ('  {0}.png {1}' -f $p.N, $(if (Test-Path $png) { 'ok' } else { 'FALLO' }))
            }
        }
    }
    Write-Host "Material generado en $Salida"
} finally {
    if ($proceso -and -not $proceso.HasExited) {
        try { $proceso.StandardInput.WriteLine('') } catch { }
        if (-not $proceso.WaitForExit(15000)) { $proceso.Kill() }
    }
    if (-not $Conservar -and (Test-Path $trabajo)) { Remove-Item -Recurse -Force $trabajo -ErrorAction SilentlyContinue }
}
