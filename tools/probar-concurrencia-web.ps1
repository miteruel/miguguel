# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo, sobre una copia aislada (puerto 8165 por defecto; nunca el 8080), de lo que falla cuando la web atiende
# varias peticiones a la vez, y de la composicion en /relaciones. Indexa src\ del proyecto (o -Raiz) y comprueba:
#  - una peticion con "Authorization: Bearer" no se rechaza (Indy respondia 401 "Unsupported authorization scheme");
#  - dos peticiones iguales de una seccion a la vez llaman una sola vez a la herramienta (TLlamadasCompartidas): la
#    auditoria de la copia cuenta una llamada a tablas_sql;
#  - las cuatro secciones de /antes-del-commit a la vez (todas lanzan git), tres veces, sin "error interno" ni EInOutError
#    en el registro (un git heredaba el .tmp de salida de otro; ver MiGuguel.Nucleo.LanzarProceso);
#  - /relaciones de TMotorIndexador marca con su campo FRegistro la composicion con TRegistroAnalizadores.
# Sale con 0 si todo sale como se espera y con 1 si no. Deja la copia parada y borra la carpeta temporal.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-concurrencia-web.ps1 -Ejecutable <MiGuguel.exe>
#        [-Raiz <carpeta con codigo en git>] [-Puerto 8165]
# El ejecutable por defecto es el MiGuguel.exe del proyecto: solo se copia, el servidor en marcha no se toca.
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [string]$Raiz = '',
    [int]$Puerto = 8165
)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
if (-not $Raiz) { $Raiz = Join-Path $proyecto 'src' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
Add-Type -AssemblyName System.Net.Http

$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
# Varias peticiones GET a la vez, de verdad en paralelo (HttpClient asincrono). Devuelve los textos en el mismo orden.
function Pedir-ALaVez([string[]]$Rutas) {
    $cliente = New-Object System.Net.Http.HttpClient
    $cliente.Timeout = [TimeSpan]::FromSeconds(300)
    try {
        $tareas = @($Rutas | ForEach-Object { $cliente.GetStringAsync("http://127.0.0.1:$Puerto$_") })
        [System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$tareas)
        return @($tareas | ForEach-Object { $_.Result })
    } finally {
        $cliente.Dispose()
    }
}

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-concurrencia-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = $null
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'prueba' -Raiz $Raiz -Extensiones 'pas' -SegundosDeEspera 600
    $trabajo = 1

    # Bearer.
    try {
        $r = Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto/estado" -Headers @{ Authorization = 'Bearer prueba' } -UseBasicParsing -TimeoutSec 60
        Comprobar 'una peticion con Authorization: Bearer responde 200' ($r.StatusCode -eq 200)
    } catch {
        Comprobar 'una peticion con Authorization: Bearer responde 200' $false $_.Exception.Message
    }

    # La misma seccion dos veces a la vez: una llamada.
    $seccion = "/asistentes/seccion?seccion=tablas&trabajo=$trabajo"
    $textos = Pedir-ALaVez @($seccion, $seccion)
    Comprobar 'las dos peticiones de la seccion reciben el resultado' (($textos[0] -match 'asistente-texto') -and ($textos[0] -eq $textos[1]))
    $auditoria = Llamar-Mcp -Copia $copia -Herramienta 'auditoria_mcp' -Argumentos @{ herramienta = 'tablas_sql'; origen = 'web'; limite = '20' }
    $llamadas = @(($auditoria -split "`n") | Where-Object { $_ -match '^\d{4}-\d\d-\d\d .* tablas_sql ' }).Count
    Comprobar 'dos peticiones iguales a la vez llaman una vez a tablas_sql' ($llamadas -eq 1) "llamadas en la auditoria: $llamadas"

    # Las secciones que lanzan git, a la vez, tres veces.
    $secciones = @('puerta', 'diff', 'cobertura', 'preguntas') | ForEach-Object { "/asistentes/seccion?seccion=$_&trabajo=$trabajo&base=" }
    $internos = 0
    for ($vuelta = 1; $vuelta -le 3; $vuelta++) {
        foreach ($texto in (Pedir-ALaVez $secciones)) {
            if ($texto -match 'error interno') { $internos++ }
        }
    }
    $registro = (Get-ChildItem -LiteralPath (Join-Path $copia.Carpeta 'datos') -Filter '*.log' | ForEach-Object { Get-Content -LiteralPath $_.FullName }) -join "`n"
    Comprobar 'cuatro secciones con git a la vez, tres veces, sin error interno' ($internos -eq 0) "con error interno: $internos"
    Comprobar 'y sin EInOutError en el registro de la copia' ($registro -notmatch 'EInOutError')

    # Composicion.
    $relaciones = (Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto/relaciones?trabajo=$trabajo&clase=TMotorIndexador" -UseBasicParsing -TimeoutSec 120).Content
    Comprobar '/relaciones de TMotorIndexador: composicion con TRegistroAnalizadores por FRegistro' (
        # Entre el enlace y el campo va un punto medio: segun como se decodifique, uno o varios caracteres.
        $relaciones -match 'TRegistroAnalizadores</a> .{1,8} <code>FRegistro')
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
