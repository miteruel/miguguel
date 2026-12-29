# Copyright: Antonio Alcazar Ruiz 2026
# Pide por GET cada página de MiGuguel que el enrutador define y comprueba que responde sin error del servidor.
# Detecta plantillas rotas, rutas sin implementar y excepciones en el arranque de una página.
# Solo hace peticiones GET (no cambia datos). Las rutas con {id} se piden con id=1: un 404 por ese id es normal.
# Después pide cada sección de /asistentes/seccion y /seguridad/seccion (las que cargan por htmx /antes-del-commit, /mapas,
# /historia, /calidad...) con un trabajo: la lista sale de MiGuguel.Web.Controladores.Asistentes.pas. Falla con un error del
# servidor, «error interno» o «Sección desconocida»; un error de la propia herramienta (un trabajo que no está en git, sin
# SemanticaActiva...) depende del trabajo y sale como aviso. Todas leen: el historial de resúmenes sin confirmar solo cuenta.
# Comprueba también que alguna sección enlaza al visor las rutas que nombra (y que los tres primeros enlaces abren) y que
# /resultado-pendiente responde a un id que no existe sin volver a preguntar, y que una petición con «Authorization: Bearer»
# no se rechaza.
# Uso: powershell -ExecutionPolicy Bypass -File tools\pruebas-humo.ps1 -Url http://127.0.0.1:8080 [-Trabajo 3] [-SinSecciones]
# Requiere MiGuguel en marcha. Sale con código 1 si alguna página o sección falla.
param(
    [string]$Url = 'http://127.0.0.1:8080',
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [int]$TiempoMaximoSegundos = 30,
    # Trabajo (id) con el que se piden las secciones; 0: el primero que da /api/trabajos.
    [int]$Trabajo = 0,
    [string]$Unidad = 'System.SysUtils',
    [string]$Rutina = 'Create',
    [switch]$SinSecciones
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
# Las rutas están repartidas: el enrutador y las unidades de grupo (Definir en cada una).
$enrutador = [System.IO.File]::ReadAllText((Join-Path $Raiz 'src\Web\MiGuguel.Web.Enrutador.pas'), $utf8)
foreach ($grupo in Get-ChildItem (Join-Path $Raiz 'src\Web') -Filter 'MiGuguel.Web.Rutas.*.pas') {
    $enrutador += "`n" + [System.IO.File]::ReadAllText($grupo.FullName, $utf8)
}

# Rutas que no se piden: descargan un paquete pesado o son protocolo de máquina.
$omitidas = @('/descargas/paquete', '/mcp')
# Páginas de análisis pesado que tardan más que el tiempo normal (segundos). Medidas: /zombis tarda ~65 s.
$lentas = @{ '/zombis' = 180 }

$rutas = [regex]::Matches($enrutador, "Definir\('GET',\s*'([^']+)'") |
    ForEach-Object { $_.Groups[1].Value.Replace('{id}', '1') } |
    Where-Object { $omitidas -notcontains $_ } |
    Sort-Object -Unique

$fallos = @()
$correctas = 0
foreach ($ruta in $rutas) {
    try {
        $tiempo = if ($lentas.ContainsKey($ruta)) { $lentas[$ruta] } else { $TiempoMaximoSegundos }
        $respuesta = Invoke-WebRequest -Uri ($Url.TrimEnd('/') + $ruta) -UseBasicParsing -TimeoutSec $tiempo
        $codigo = [int]$respuesta.StatusCode
    } catch [System.Net.WebException] {
        if ($_.Exception.Response) {
            $codigo = [int]$_.Exception.Response.StatusCode
        } else {
            $codigo = 0
        }
    } catch {
        $codigo = 0
    }
    if ($codigo -ge 500 -or $codigo -eq 0) {
        $fallos += "$ruta -> $(if ($codigo -eq 0) { 'sin respuesta' } else { $codigo })"
    } else {
        $correctas++
    }
}

Write-Output ("Páginas probadas: {0} · correctas: {1} · con fallo: {2}" -f $rutas.Count, $correctas, $fallos.Count)

# Secciones de los asistentes.
$avisos = @()
if (-not $SinSecciones) {
    $asistentes = [System.IO.File]::ReadAllText((Join-Path $Raiz 'src\Web\MiGuguel.Web.Controladores.Asistentes.pas'), $utf8)
    function Lista($nombre) {
        $m = [regex]::Match($asistentes, $nombre + ':\s*array\[[^\]]*\]\s*of\s*string\s*=\s*\(([^;]*)\);')
        if (-not $m.Success) { throw "No encuentro $nombre en MiGuguel.Web.Controladores.Asistentes.pas." }
        [regex]::Matches($m.Groups[1].Value, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value }
    }
    # mensaje usa el modelo de chat: no se pide en una prueba de humo.
    $secciones = @(Lista 'SeccionesRevision' | Where-Object { $_ -ne 'mensaje' } | ForEach-Object { "/asistentes/seccion?seccion=$_" }) +
        @(Lista 'SeccionesSeguridad' | ForEach-Object { "/seguridad/seccion?seccion=$_" })
    if ($Trabajo -le 0) {
        $lista = Invoke-RestMethod -Uri ($Url.TrimEnd('/') + '/api/trabajos') -TimeoutSec $TiempoMaximoSegundos
        $primero = @($lista.trabajos) | Select-Object -First 1
        if ($primero) { $Trabajo = [int]$primero.id }
    }
    if ($Trabajo -le 0) {
        Write-Output 'Secciones: no hay ningún trabajo con el que pedirlas; se omiten.'
    } else {
        $extra = '&trabajo=' + $Trabajo + '&unidad=' + [uri]::EscapeDataString($Unidad) + '&rutina=' + [uri]::EscapeDataString($Rutina) +
            '&tarea=' + [uri]::EscapeDataString('buscar texto en el código') + '&nombre=' + [uri]::EscapeDataString($Rutina) +
            '&afirmacion=' + [uri]::EscapeDataString("$Rutina no se usa")
        # copias_entre_proyectos mira todos los trabajos: puede tardar.
        $lentasSeccion = @{ 'copias' = 180 }
        $seccionesBien = 0
        $enlaces = @()
        foreach ($seccion in $secciones) {
            $nombre = ($seccion -split 'seccion=')[1]
            $tiempo = if ($lentasSeccion.ContainsKey($nombre)) { $lentasSeccion[$nombre] } else { [Math]::Max($TiempoMaximoSegundos, 90) }
            $cuerpo = ''
            try {
                $respuesta = Invoke-WebRequest -Uri ($Url.TrimEnd('/') + $seccion + $extra) -UseBasicParsing -TimeoutSec $tiempo
                $codigo = [int]$respuesta.StatusCode
                $cuerpo = $respuesta.Content
            } catch [System.Net.WebException] {
                $codigo = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
            } catch {
                $codigo = 0
            }
            if ($codigo -ge 400 -or $codigo -eq 0) {
                $fallos += "$seccion -> $(if ($codigo -eq 0) { 'sin respuesta' } else { $codigo })"
            } elseif ($cuerpo -match 'error interno|Sección desconocida|La herramienta «[^»]*» no existe') {
                $fallos += "$seccion -> " + ([regex]::Match($cuerpo, '(error interno[^<]*|Sección desconocida|La herramienta «[^»]*» no existe)').Value)
            } elseif ($cuerpo -match 'asistente-error') {
                $texto = [System.Net.WebUtility]::HtmlDecode(([regex]::Match($cuerpo, '<pre[^>]*>(.*?)</pre>', 'Singleline')).Groups[1].Value)
                $avisos += "$nombre -> " + (($texto -split "`n")[0]).Trim()
            } else {
                $seccionesBien++
            }
            # Las rutas de archivos indexados del texto de la herramienta salen como enlaces al visor.
            foreach ($m in [regex]::Matches($cuerpo, 'href="(/archivo/ver\?id=\d+[^"]*)"')) {
                $enlaces += [System.Net.WebUtility]::HtmlDecode($m.Groups[1].Value)
            }
        }
        $enlaces = @($enlaces | Select-Object -Unique)
        Write-Output ("Enlaces al visor en las secciones: {0}" -f $enlaces.Count)
        if ($seccionesBien -gt 0 -and $enlaces.Count -eq 0) {
            $fallos += 'Secciones: ninguna enlaza al visor las rutas que nombra (TextoConEnlaces).'
        }
        foreach ($enlace in ($enlaces | Select-Object -First 3)) {
            try {
                $codigo = [int](Invoke-WebRequest -Uri ($Url.TrimEnd('/') + $enlace) -UseBasicParsing -TimeoutSec $TiempoMaximoSegundos).StatusCode
            } catch [System.Net.WebException] {
                $codigo = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
            }
            if ($codigo -ne 200) { $fallos += "$enlace -> $codigo" }
        }
        Write-Output ("Secciones probadas (trabajo {0}): {1} · correctas: {2} · con aviso de la herramienta: {3}" -f $Trabajo,
            $secciones.Count, $seccionesBien, $avisos.Count)
        if ($avisos.Count -gt 0) {
            Write-Output 'Avisos (la herramienta no pudo con este trabajo; no cuentan como fallo):'
            $avisos | ForEach-Object { Write-Output ("  " + $_) }
        }
    }
}

# La espera de un resultado pendiente: un id que no existe responde sin volver a preguntar.
try {
    $pendiente = (Invoke-WebRequest -Uri ($Url.TrimEnd('/') + '/resultado-pendiente?id=999999999&estilo=hw') -UseBasicParsing `
        -TimeoutSec $TiempoMaximoSegundos).Content
    if ($pendiente -notmatch 'No hay ning' -or $pendiente -match 'hx-trigger') {
        $fallos += '/resultado-pendiente con un id que no existe no dice que no lo hay, o sigue preguntando.'
    }
} catch {
    $fallos += "/resultado-pendiente -> $($_.Exception.Message)"
}

# Un cliente que manda «Authorization: Bearer» (un token configurado, un proxy que lo añade): Indy respondía 401
# «Unsupported authorization scheme» a todo lo que no fuera Basic.
try {
    $null = Invoke-WebRequest -Uri ($Url.TrimEnd('/') + '/estado') -Headers @{ Authorization = 'Bearer humo' } -UseBasicParsing `
        -TimeoutSec $TiempoMaximoSegundos
} catch {
    $fallos += "/estado con 'Authorization: Bearer' -> $($_.Exception.Message)"
}

if ($fallos.Count -eq 0) {
    Write-Output 'Ninguna página ni sección devuelve error del servidor.'
    exit 0
}
Write-Output 'Fallos:'
$fallos | ForEach-Object { Write-Output ("  " + $_) }
exit 1
