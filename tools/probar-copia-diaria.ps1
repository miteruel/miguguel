# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo, sobre una copia aislada de MiGuguel (puerto 8186 por defecto; nunca el 8080), de la copia diaria de los datos:
#  - con CopiaDiariaCarpeta se hace sola al poco de arrancar, y se puede hacer a mano;
#  - se ve que trae, se recupera en una base nueva sin tocar la que se usa, y al cambiar a ella estan los datos;
#  - un zip danado o un nombre inventado no recuperan nada;
#  - si no se puede hacer, lo dicen /copias, /atencion y el inicio; y sin la clave esta apagada.
# Sale con 0 si todo sale como se espera y con 1 si no. Para las copias y borra lo temporal al acabar. Un minuto.
# -Capturas <carpeta> guarda ademas una imagen de cada pagina, con Edge.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-copia-diaria.ps1 -Ejecutable <MiGuguel.exe> [-Puerto 8186]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8186,
    [string]$Capturas = ''
)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$urlMala = "http://127.0.0.1:$($Puerto + 1)"

$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { $d = ($Detalle -replace '(?s)^.*</header>', '' -replace '<[^>]+>', ' ' -replace '\s+', ' '); Write-Host ('      ' + $d.Substring(0, [Math]::Min(500, $d.Length))) } }
}
function Pedir([string]$Direccion, [string]$Cuerpo = $null, [hashtable]$Cabeceras = @{}) {
    $p = @{ Uri = $Direccion; Headers = $Cabeceras; UseBasicParsing = $true; TimeoutSec = 60 }
    if ($Cuerpo) { $p.Method = 'Post'; $p.Body = $Cuerpo; $p.ContentType = 'application/x-www-form-urlencoded' }
    try {
        $r = Invoke-WebRequest @p
        return @{ Codigo = [int]$r.StatusCode; Texto = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) }
    } catch {
        if (-not $_.Exception.Response) { throw }
        return @{ Codigo = [int]$_.Exception.Response.StatusCode; Texto = '' }
    }
}
function Zips { return @(Get-ChildItem -LiteralPath $script:destino -Filter '*.zip' -ErrorAction SilentlyContinue) }
function Foto([string]$Nombre, [string]$Direccion) {
    if (-not $Capturas) { return }
    $null = New-Item -ItemType Directory -Force $Capturas
    $edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
    $p = Start-Process $edge -PassThru -WindowStyle Hidden -ArgumentList @('--headless', '--disable-gpu', '--hide-scrollbars', '--virtual-time-budget=5000',
        "--user-data-dir=$script:base\edge", '--window-size=1200,1000', "--screenshot=$Capturas\$Nombre.png", $Direccion)
    if (-not $p.WaitForExit(30000)) { $p.Kill() }
}

$base = Join-Path ([IO.Path]::GetTempPath()) ('mg-copia-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$destino = Join-Path $base 'destino'
$copia = $null; $mala = $null
try {
    $null = New-Item -ItemType Directory $base
    # La segunda no puede crear su carpeta: el nombre ya es un archivo.
    [IO.File]::WriteAllText((Join-Path $base 'archivo'), 'x')
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'a') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @("CopiaDiariaCarpeta=$destino")
    $desde = Get-Date
    $mala = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'b') -Ejecutable $Ejecutable -Puerto ($Puerto + 1) -ExtraIni @("CopiaDiariaCarpeta=$base\archivo")

    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'propio' -Raiz $copia.Codigo -SinEsperar | Out-Null
    # Una receta hace de dato propio: esta en los dos perfiles.
    $r = Pedir "$url/recetas/guardar" ('id=0&version=0&nombre=Centinela&descripcion=&definicion=' +
        [uri]::EscapeDataString('{"pasos":[{"herramienta":"estado_indice"}]}'))
    if ($r.Codigo -ge 400) { throw "No se pudo guardar la receta de prueba: $($r.Codigo)" }
    while (-not (Zips) -and ((Get-Date) - $desde).TotalSeconds -lt 60) { Start-Sleep -Milliseconds 500 }
    Comprobar 'se hace sola al poco de arrancar' ((Zips).Count -eq 1)

    $x = (Pedir "$url/copias/diaria" 'x=1').Texto
    $zips = @(Zips | Sort-Object Name)
    Comprobar 'el boton hace otra, y las de hoy se quedan' ($zips.Count -eq 2 -and ([regex]::Matches($x, '/copias/diaria/ver\?nombre=')).Count -eq 2) $x
    Comprobar 'solo hay zips terminados, y pequenos' (@(Get-ChildItem -LiteralPath $destino).Count -eq 2 -and $zips[1].Length -lt 2MB)
    Comprobar 'la pagina avisa de que es el mismo disco' ($x.Contains('mismo disco'))
    $nombre = $zips[1].Name
    $x = (Pedir "$url/copias/diaria/ver?nombre=$nombre").Texto
    Comprobar 'se ve que trae' ($x -match '<td>Trabajos</td><td>1</td><td>1</td>' -and $x -match '<td>Recetas</td><td>1</td><td>1</td>') $x
    Foto 'copias' "$url/copias"; Foto 'copia-ver' "$url/copias/diaria/ver?nombre=$nombre"

    Comprobar 'un nombre inventado o con ruta da 404' ((Pedir "$url/copias/diaria/ver?nombre=datos-x-20260101-000000.zip").Codigo -eq 404 -and
        (Pedir "$url/copias/diaria/ver?nombre=..%5Carchivo").Codigo -eq 404)
    Comprobar 'desde otro origen, 403' ((Pedir "$url/copias/diaria" 'x=1' @{ Origin = 'http://malo.example' }).Codigo -eq 403)
    $nueva = Join-Path $base 'a\datos\bases\vuelta.db'
    $x = (Pedir "$url/copias/diaria/recuperar" "nombre=$nombre&base=..%5Cfuera").Texto
    Comprobar 'un nombre de base con ruta no vale' ($x.Contains('class="aviso"') -and -not (Test-Path (Join-Path $base 'a\datos\fuera.db')))

    # Despues de la copia se pierde la receta; en la base recuperada tiene que estar.
    $null = Pedir "$url/recetas/borrar" 'id=1'
    Comprobar 'la receta se ha borrado de la base en uso' (-not (Pedir "$url/recetas").Texto.Contains('Centinela'))
    $x = (Pedir "$url/copias/diaria/recuperar" "nombre=$nombre&base=vuelta").Texto
    Comprobar 'se recupera en una base nueva' ((Test-Path $nueva) -and $x.Contains('vuelta')) $x
    Comprobar 'la base en uso sigue siendo la misma' (-not (Pedir "$url/recetas").Texto.Contains('Centinela'))
    $tamano = (Get-Item $nueva).Length
    $x = (Pedir "$url/copias/diaria/recuperar" "nombre=$nombre&base=vuelta").Texto
    Comprobar 'no pisa una base que ya existe' ($x.Contains('Ya existe') -and (Get-Item $nueva).Length -eq $tamano) $x
    [IO.File]::WriteAllBytes($zips[0].FullName, [IO.File]::ReadAllBytes($zips[0].FullName)[0..2000])
    $x = (Pedir "$url/copias/diaria/recuperar" "nombre=$($zips[0].Name)&base=rota").Texto
    Comprobar 'un zip danado no recupera nada' ($x.Contains('class="aviso"') -and -not (Test-Path (Join-Path $base 'a\datos\bases\rota.db'))) $x

    $x = (Pedir "$url/bases/cambiar" 'clave=datos%5Cbases%5Cvuelta.db').Texto
    Comprobar 'al cambiar a la recuperada, la receta ha vuelto' ((Pedir "$url/recetas").Texto.Contains('Centinela')) $x
    Comprobar 'y el trabajo, listo para reindexar' ((Pedir "$url/trabajos/lista").Texto.Contains('propio'))
    $x = Llamar-Mcp -Copia $copia -Herramienta 'reindexar_trabajo' -Argumentos @{ root = 'propio' }
    Comprobar 'que se deja reindexar' ($x -notmatch 'ERROR') $x
    # El perfil basico no lleva /atencion.
    $hayAtencion = (Pedir "$url/atencion/contenido").Codigo -eq 200
    if ($hayAtencion) { Comprobar 'lo que va bien no molesta en la portada' (-not (Pedir "$url/atencion/contenido").Texto.Contains('href="/copias"')) }

    $null = Pedir "$urlMala/copias/diaria" 'x=1'
    $x = (Pedir "$urlMala/copias").Texto
    Comprobar 'si no se puede hacer, /copias lo dice' ($x -match 'class="aviso">[^<]*fall') $x
    if ($hayAtencion) { Comprobar 'y tambien /atencion y el inicio' ((Pedir "$urlMala/atencion/contenido").Texto.Contains('href="/copias"') -and (Pedir "$urlMala/atencion/resumen").Texto.Contains('href="/copias"')) }
    Foto 'atencion-copia' "$urlMala/atencion"

    # Sin la clave: apagada, y el boton no hace nada.
    Parar-CopiaEnVivo -Copia $mala; $mala = $null
    $mala = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'c') -Ejecutable $Ejecutable -Puerto ($Puerto + 1)
    $x = (Pedir "$urlMala/copias/diaria" 'x=1').Texto
    Comprobar 'de fabrica esta apagada, y dice como encenderla' ($x.Contains('CopiaDiariaCarpeta') -and -not $x.Contains('action="/copias/diaria"')) $x
    Comprobar 'las dos claves salen en Estado' ((Pedir "$urlMala/estado").Texto -match 'CopiaDiariaDias')
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    if ($mala) { Parar-CopiaEnVivo -Copia $mala }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "RESULTADO: $fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'RESULTADO: todo bien.'
