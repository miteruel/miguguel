# Copyright: Antonio Alcazar Ruiz 2026
# Prueba completa del uso de IA local sobre el propio código de MiGuguel, sin tocar el servidor del usuario: levanta una copia
# aislada (ejecutable, base de datos y puerto propios), indexa src\ con embeddings, mide buscar_por_intencion con las consultas de
# evaluacion\busqueda-ia.json (base, expandir, reordenar, ambas), opcionalmente prueba una vez la herramienta mensaje_de_commit
# (-Humo; resumen_de_cambios y triaje_ia se retiraron el 2026-11-22), guarda el resultado en evaluacion\resultados\ y apaga y borra la copia.
#
# Necesita Ollama en marcha con el modelo de embeddings y el de chat que se pidan, y un ejecutable ya compilado
# (tools\resumen-compilacion.ps1 -Carpeta dcu\ayuda-herramienta\completo). Tarda: en un equipo sin GPU, de 10 a 40 s por consulta
# con chat; el modelo de embeddings y el de chat se desalojan entre sí. «diagnostico» sirve para ajustar prompts; «reserva» se
# mide una vez y es la nota que vale (ver evaluacion\LEEME.md): no retoques las consultas para subirla.
#
# Ejemplos:
#   .\tools\evaluar-ia-local.ps1 -Conjunto diagnostico -Variantes base,reordenar -Modelo granite4.1:3b
#   .\tools\evaluar-ia-local.ps1 -Conjunto reserva -Humo
param(
    [string]$Modelo = 'granite4.1:3b',
    [string]$ModeloEmbeddings = 'nomic-embed-text',
    [string]$OllamaUrl = 'http://localhost:11434',
    [ValidateSet('diagnostico', 'reserva', 'ambos')][string]$Conjunto = 'diagnostico',
    [string[]]$Variantes = @('base', 'expandir', 'reordenar', 'ambas'),
    # Prueba suelta de mensaje_de_commit (una llamada).
    [switch]$Humo,
    [string]$Ejecutable = '',
    [int]$Puerto = 8097,
    [int]$MinutosParaEmbeddings = 20
)
$ErrorActionPreference = 'Stop'
if ($Puerto -eq 8080) { throw 'El 8080 es el servidor del usuario: usa otro puerto.' }
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
if (-not $Ejecutable) { $Ejecutable = Join-Path $raiz 'dcu\ayuda-herramienta\completo\MiGuguel.exe' }
if (-not (Test-Path -LiteralPath $Ejecutable)) { throw "No existe ${Ejecutable}: compila antes con tools\resumen-compilacion.ps1." }
try { $null = Invoke-RestMethod -Uri "$OllamaUrl/api/tags" -TimeoutSec 5 } catch { throw "Ollama no responde en $OllamaUrl." }

$carpeta = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-ia-' + (Get-Date -Format 'yyyyMMddHHmmss'))
$copia = $null
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta $carpeta -Ejecutable $Ejecutable -Puerto $Puerto -SegundosDeEspera 90 -ExtraIni @(
        'SemanticaActiva=1', "OllamaUrl=$OllamaUrl", "OllamaModelo=$ModeloEmbeddings", "OllamaModeloChat=$Modelo",
        'ProveedorChat=ollama', 'ResumenesActivos=0', 'DecisionActiva=0', 'McpTiempoMaximoSeg=900')
    $src = Join-Path $raiz 'src'
    Write-Host "Indexando $src ..."
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre mg -Raiz $src -Exclusiones 'dcu,__recovery,__history' -SegundosDeEspera 180

    Write-Host 'Generando embeddings ...'
    $id = (Invoke-RestMethod "http://127.0.0.1:$Puerto/api/trabajos").trabajos[0].id
    $cuerpo = 'nombre=mg&raiz=' + [uri]::EscapeDataString($src) + '&extensiones=pas&exclusiones=' + [uri]::EscapeDataString('dcu,__recovery,__history') + '&tamano=1&tipo=&visible=1&embeddings=1'
    $null = Invoke-WebRequest "http://127.0.0.1:$Puerto/trabajos/$id/guardar" -Method Post -Body $cuerpo -ContentType 'application/x-www-form-urlencoded' -UseBasicParsing
    $null = Invoke-WebRequest "http://127.0.0.1:$Puerto/trabajos/$id/regenerar" -Method Post -Body '' -UseBasicParsing
    Start-Sleep -Seconds 8
    $limite = (Get-Date).AddMinutes($MinutosParaEmbeddings)
    while ((Invoke-RestMethod "http://127.0.0.1:$Puerto/api/trabajos").trabajos[0].estado -eq 'ejecutando') {
        if ((Get-Date) -gt $limite) { throw "Los embeddings no terminaron en $MinutosParaEmbeddings minutos." }
        Start-Sleep -Seconds 5
    }

    $resultados = Join-Path $raiz 'evaluacion\resultados'
    if (-not (Test-Path $resultados)) { New-Item -ItemType Directory -Path $resultados | Out-Null }
    $salida = Join-Path $resultados ('busqueda-ia-' + (Get-Date -Format 'yyyyMMdd-HHmm') + '-' + ($Modelo -replace '[^A-Za-z0-9.]', '_') + '.json')
    Write-Host "Midiendo ($Conjunto; $($Variantes -join ', ')) con $Modelo ..."
    $null = & (Join-Path $PSScriptRoot 'evaluar-busqueda-ia.ps1') -Puerto $Puerto -Trabajo mg -Conjunto $Conjunto -Variantes $Variantes -Salida $salida
    Write-Host "Detalle guardado en $salida"

    if ($Humo) {
        foreach ($h in @(
            @{ n = 'mensaje_de_commit'; a = @{ root = 'mg' } })) {
            Write-Host ''
            Write-Host "=== $($h.n) ===" -ForegroundColor Cyan
            $reloj = [Diagnostics.Stopwatch]::StartNew()
            Write-Host (Llamar-Mcp -Copia $copia -Herramienta $h.n -Argumentos $h.a)
            Write-Host ("({0:N0} s)" -f $reloj.Elapsed.TotalSeconds)
        }
    }
}
finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
}