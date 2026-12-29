# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de /semantica (mapa semántico de archivos) y del botón «Abrir en Delphi» del visor, sobre una copia
# aislada de MiGuguel (ejecutable, base y puerto propios; nunca el 8080). Indexa una carpeta, pide el mapa, los vecinos de
# un archivo, el mapa en inglés (Idioma=auto con Accept-Language: en) y el visor del archivo, y comprueba lo esencial.
# Solo hace GET: el botón del editor no se pulsa, para no abrir Delphi en el escritorio.
#
# Uso:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-mapa-semantico.ps1 -Ejecutable <carpeta>\MiGuguel.exe
#   [-Raiz <carpeta a indexar>] [-Puerto 8153] [-Salida <carpeta para guardar el HTML>]
# Sale con 0 si todo pasa y con 1 si algo falla.

param(
    [Parameter(Mandatory = $true)][string]$Ejecutable,
    [string]$Raiz = '',
    [int]$Puerto = 8153,
    [string]$Salida = ''
)
$ErrorActionPreference = 'Stop'
# En los valores por defecto de param, $PSScriptRoot aún está vacío en PowerShell 5.1.
if ($Raiz -eq '') { $Raiz = Join-Path (Split-Path -Parent $PSScriptRoot) 'src' }
if ($Puerto -eq 8080) { throw 'El 8080 es el servidor del usuario: elige otro puerto.' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')

$fallos = New-Object System.Collections.Generic.List[string]
function Comprobar([bool]$Condicion, [string]$Texto) {
    if ($Condicion) { Write-Host "ok     $Texto" } else { Write-Host "FALLO  $Texto"; $fallos.Add($Texto) }
}
function Guardar([string]$Nombre, [string]$Html) {
    if ($Salida -ne '') { [IO.File]::WriteAllText((Join-Path $Salida $Nombre), $Html) }
}

if ($Salida -ne '') { New-Item -ItemType Directory -Force $Salida | Out-Null }
$carpeta = Join-Path $env:TEMP ('miguguel-mapa-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = Iniciar-CopiaEnVivo -Carpeta $carpeta -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('Idioma=auto')
try {
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre mapa -Raiz $Raiz -SegundosDeEspera 900
    $base = "http://127.0.0.1:$Puerto"
    $es = @{ 'Accept-Language' = 'es' }

    $r = Invoke-WebRequest "$base/semantica" -Headers $es -UseBasicParsing
    $id = [regex]::Match($r.Content, '/semantica\?trabajo=(\d+)').Groups[1].Value
    Comprobar ($id -ne '') 'sin trabajo elegido, la página lista los trabajos'

    $reloj = [Diagnostics.Stopwatch]::StartNew()
    $r = Invoke-WebRequest "$base/semantica?trabajo=$id" -Headers $es -UseBasicParsing
    $ms = $reloj.ElapsedMilliseconds
    Guardar 'mapa.html' $r.Content
    $temas = [regex]::Matches($r.Content, '<summary>').Count
    $archivos = [regex]::Matches($r.Content, 'archivo=(\d+)#vecinos').Count
    Write-Host "       mapa: $temas temas, $archivos enlaces a archivos, $ms ms"
    Comprobar ($temas -gt 1) 'el mapa tiene temas'
    Comprobar ($archivos -gt 1) 'el árbol enlaza los archivos'
    $reloj.Restart()
    $null = Invoke-WebRequest "$base/semantica?trabajo=$id" -Headers $es -UseBasicParsing
    Write-Host "       segunda vez (caché): $($reloj.ElapsedMilliseconds) ms"

    $aid = [regex]::Match($r.Content, 'archivo=(\d+)#vecinos').Groups[1].Value
    $r = Invoke-WebRequest "$base/semantica?trabajo=$id&archivo=$aid" -Headers $es -UseBasicParsing
    Guardar 'vecinos.html' $r.Content
    Comprobar ($r.Content.Contains('id="vecinos"')) 'con un archivo, salen sus parecidos'
    Comprobar ($r.Content.Contains('<svg')) 'los parecidos llevan grafo'
    Comprobar ($r.Content.Contains('<details open')) 'el tema del archivo elegido sale abierto'

    $r = Invoke-WebRequest "$base/semantica?trabajo=$id&archivo=999999" -Headers $es -UseBasicParsing
    Comprobar ($r.Content.Contains('no está en el mapa')) 'un archivo que no está en el mapa se dice, sin error'

    $r = Invoke-WebRequest "$base/semantica?trabajo=$id&archivo=$aid" -Headers @{ 'Accept-Language' = 'en' } -UseBasicParsing
    Guardar 'vecinos-en.html' $r.Content
    Comprobar ($r.Content.Contains('Semantic map') -and -not $r.Content.Contains('Mapa semántico')) 'en inglés con Accept-Language: en'

    $r = Invoke-WebRequest "$base/archivo/ver?id=$aid&linea=12" -Headers $es -UseBasicParsing
    $boton = [regex]::Match($r.Content, '<a href="#" hx-post="/archivo/editar\?id=' + $aid + '&linea=12"[^>]*>([^<]*)</a>')
    Write-Host "       visor: $($boton.Groups[1].Value)"
    Comprobar ($boton.Success) 'el visor ofrece abrir el archivo en el editor, por id y con la línea'
} catch {
    $fallos.Add($_.Exception.Message)
    Write-Host "FALLO  $($_.Exception.Message)"
} finally {
    Parar-CopiaEnVivo -Copia $copia
}
if ($fallos.Count -gt 0) { Write-Host "$($fallos.Count) fallos."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
