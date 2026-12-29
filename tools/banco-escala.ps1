# Copyright: Antonio Alcazar Ruiz 2026
# Banco de escala (B5 de la hoja de ruta): cuánto tarda MiGuguel con un proyecto de miles de unidades. Las medidas de
# siempre son sobre las ~370 unidades del propio repositorio; esto genera un proyecto sintético (generar-proyecto-
# sintetico.py, determinista), lo indexa en una copia aislada (nunca el 8080) y mide el indexado y las consultas y
# páginas que más pesan. Opcional: no está en comprobar-todo.ps1 (tarda minutos).
# Uso:
#   .\tools\banco-escala.ps1 -Ejecutable <MiGuguel.exe compilado aparte> [-Unidades 5000] [-Puerto 8104] [-Salida <md>]
#   Con -Unidades 1000,5000,20000 mide cada tamaño en su copia.
param(
    [Parameter(Mandatory = $true)][string]$Ejecutable,
    [int[]]$Unidades = @(5000),
    [int]$Puerto = 8104,
    [int]$SegundosIndexado = 3600,
    [string]$Salida = ''
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$raizProyecto = Split-Path -Parent $PSScriptRoot

function Medir([scriptblock]$Accion) {
    $reloj = [Diagnostics.Stopwatch]::StartNew()
    try { $null = & $Accion; $ok = 'ok' } catch { $ok = 'error: ' + $_.Exception.Message }
    return @{ Ms = $reloj.ElapsedMilliseconds; Ok = $ok }
}

$filas = @()
foreach ($n in $Unidades) {
    $base = Join-Path ([IO.Path]::GetTempPath()) ("mg-escala-$n-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $codigo = Join-Path $base 'sintetico'
    New-Item -ItemType Directory -Path $base | Out-Null
    python -I (Join-Path $PSScriptRoot 'generar-proyecto-sintetico.py') $codigo --unidades $n --carpetas ([Math]::Max(10, [int]($n / 100)))
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo generar el proyecto.' }
    $bytes = (Get-ChildItem -LiteralPath $codigo -Recurse -File | Measure-Object Length -Sum).Sum
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
    try {
        $m = Medir { Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'escala' -Raiz $codigo -SinEsperar; Esperar-TrabajoEnCopia -Copia $copia -Nombre 'escala' -SegundosDeEspera $SegundosIndexado }
        $filas += [pscustomobject]@{ Unidades = $n; Medida = 'indexado completo'; Ms = $m.Ms; Resultado = $m.Ok }
        $consultas = [ordered]@{
            'search_code «Validar»'          = { Llamar-Mcp -Copia $copia -Herramienta 'search_code' -Argumentos @{ query = 'Validar'; root = 'escala' } }
            'find_usages «Cargar»'           = { Llamar-Mcp -Copia $copia -Herramienta 'find_usages' -Argumentos @{ name = 'Cargar'; root = 'escala' } }
            'unit_dependencies (una unidad)' = { Llamar-Mcp -Copia $copia -Herramienta 'unit_dependencies' -Argumentos @{ unit = 'Sint.C000.U00000'; root = 'escala' } }
            'codigo_dificil'                 = { Llamar-Mcp -Copia $copia -Herramienta 'codigo_dificil' -Argumentos @{ root = 'escala' } }
            'nombres_mejorables'             = { Llamar-Mcp -Copia $copia -Herramienta 'nombres_mejorables' -Argumentos @{ root = 'escala' } }
            'muertas_confianza'              = { Llamar-Mcp -Copia $copia -Herramienta 'muertas_confianza' -Argumentos @{ root = 'escala' } }
            '/estado'                        = { Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto/estado" -UseBasicParsing -TimeoutSec 600 }
            '/muertas'                       = { Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto/muertas" -UseBasicParsing -TimeoutSec 1800 }
            '/zombis'                        = { Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto/zombis" -UseBasicParsing -TimeoutSec 1800 }
        }
        foreach ($nombre in $consultas.Keys) {
            $m = Medir $consultas[$nombre]
            $filas += [pscustomobject]@{ Unidades = $n; Medida = $nombre; Ms = $m.Ms; Resultado = $m.Ok }
        }
        # Lo que el centinela de SQL lento haya visto, para saber qué consulta se come el tiempo.
        $perfil = (Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto/perfil" -UseBasicParsing -TimeoutSec 120).Content
        $lentas = [regex]::Match($perfil, 'En esta sesi[^:]*: (\d+)').Groups[1].Value
        $filas += [pscustomobject]@{ Unidades = $n; Medida = "sentencias SQL de 2 s o más (centinela); proyecto de $([Math]::Round($bytes / 1MB, 1)) MB"; Ms = ''; Resultado = $lentas }
    } finally {
        Parar-CopiaEnVivo -Copia $copia
        Remove-Item -Recurse -Force -LiteralPath $base -ErrorAction SilentlyContinue
    }
}

$md = @('| Unidades | Medida | ms | Resultado |', '|---|---|---|---|') + @($filas | ForEach-Object { "| $($_.Unidades) | $($_.Medida) | $($_.Ms) | $($_.Resultado) |" })
$md -join "`n"
if ($Salida) {
    $cabecera = "# Banco de escala`n`nEjecutable: $Ejecutable. Fecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm').`n`n"
    [IO.File]::WriteAllText($Salida, $cabecera + ($md -join "`n") + "`n", (New-Object Text.UTF8Encoding($false)))
}
