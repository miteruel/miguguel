# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de /proyectos-web contra una copia aislada (puerto 8195 por defecto; nunca el 8080) y el GitHub de verdad:
# apagada de fábrica, buscar, la ficha, traer un proyecto pequeño e indexarlo, que solo llegan archivos de texto, dejar uno
# grande a medias sin que quede nada, lo que se rechaza y el inglés. Necesita red: hace 2 peticiones sin cuenta a su API y baja
# menos de 1 MB (y el principio de un proyecto grande). Sale con 1 si algo falla.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-proyectos-web.ps1 [-Ejecutable <MiGuguel.exe>] [-Salida <carpeta>]
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8195,
    [string]$Salida = ''
)
$ErrorActionPreference = 'Stop'
if ($Puerto -eq 8080) { throw 'El 8080 es el del servidor del usuario.' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$raiz = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $raiz 'MiGuguel.exe' }
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-pw-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$proyectos = Join-Path $base 'proyectos'
$pequeno = 'RomanYankovsky/DelphiAST'
$grande = 'HeidiSQL/HeidiSQL'
New-Item -ItemType Directory -Force $base | Out-Null
$url = "http://127.0.0.1:$Puerto"
$script:fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLA $Que $Detalle" }
}
function Pedir([string]$Ruta, $Cuerpo = $null, [hashtable]$Cabeceras = @{}) {
    $p = [Net.HttpWebRequest]::Create($url + $Ruta)
    $p.AllowAutoRedirect = $false; $p.Timeout = 60000
    foreach ($c in $Cabeceras.Keys) { $p.Headers[$c] = $Cabeceras[$c] }
    if ($null -ne $Cuerpo) {
        $p.Method = 'POST'; $p.ContentType = 'application/x-www-form-urlencoded'
        $b = [Text.Encoding]::UTF8.GetBytes($Cuerpo); $p.ContentLength = $b.Length
        $f = $p.GetRequestStream(); $f.Write($b, 0, $b.Length); $f.Close()
    }
    try { $r = $p.GetResponse() } catch [Net.WebException] { $r = $_.Exception.Response; if (-not $r) { throw } }
    $l = New-Object IO.StreamReader($r.GetResponseStream(), [Text.Encoding]::UTF8)
    $t = $l.ReadToEnd(); $l.Close()
    [pscustomobject]@{ Codigo = [int]$r.StatusCode; Texto = $t }
}
function Guardar([string]$Nombre, $Respuesta) {
    if ($Salida) { New-Item -ItemType Directory -Force $Salida | Out-Null; [IO.File]::WriteAllText((Join-Path $Salida "$Nombre.html"), $Respuesta.Texto) }
}
# Espera a que no haya nada en marcha y devuelve cómo acabó.
function Acabar([int]$Segundos = 90) {
    $hasta = (Get-Date).AddSeconds($Segundos)
    do { Start-Sleep -Milliseconds 300; $e = (Pedir '/proyectos-web/estado').Texto } while ($e.Contains('id="trayendo"') -and (Get-Date) -lt $hasta)
    $e
}

$copia = $null
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'apagada') -Ejecutable $Ejecutable -Puerto $Puerto
    $r = Pedir '/proyectos-web?q=sqlite'
    Comprobar 'apagada de fábrica: lo dice y no busca' (($r.Codigo -eq 200) -and $r.Texto.Contains('ProyectosWebCarpeta') -and -not $r.Texto.Contains('<table'))
    $r = Pedir '/proyectos-web/traer' "nombre=$pequeno&confirmar=1"
    Comprobar 'apagada, tampoco trae nada' ($r.Texto.Contains('class="aviso"'))
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @("ProyectosWebCarpeta=$proyectos")
    $r = Pedir '/proyectos-web'
    Comprobar 'encendida: el formulario, sin buscar nada todavía' ($r.Texto.Contains('name="q"') -and -not $r.Texto.Contains('<table'))
    $r = Pedir '/proyectos-web?q=DelphiAST&orden=estrellas'
    Guardar 'buscar' $r
    Comprobar 'buscar enseña el proyecto y el enlace para traerlo' ($r.Texto.Contains("/proyectos-web/confirmar?nombre=$pequeno")) ($r.Texto -replace '(?s).*</header>', '' -replace '<[^>]+>', ' ')
    $r = Pedir "/proyectos-web/confirmar?nombre=$pequeno"
    Guardar 'confirmar' $r
    Comprobar 'la ficha: licencia, carpeta y botón' ($r.Texto.Contains('MPL-2.0') -and $r.Texto.Contains($proyectos) -and $r.Texto.Contains('name="confirmar"'))
    $r = Pedir '/proyectos-web/confirmar?nombre=../../user'
    Comprobar 'un nombre raro no se pregunta' ($r.Texto.Contains('class="aviso"') -and -not $r.Texto.Contains('name="confirmar"'))
    $r = Pedir '/proyectos-web/traer' "nombre=$pequeno"
    Comprobar 'sin confirmar no trae' ($r.Texto.Contains('class="aviso"') -and -not (Test-Path -LiteralPath $proyectos))
    $r = Pedir '/proyectos-web/traer' "nombre=$pequeno&confirmar=1" @{ 'Origin' = 'http://otra.example' }
    Comprobar 'desde otra página, 403' ($r.Codigo -eq 403)

    $r = Pedir '/proyectos-web/traer' "nombre=$pequeno&confirmar=1"
    Comprobar 'traer empieza y vuelve a la página' ($r.Codigo -eq 303) $r.Texto
    $e = Acabar
    $destino = Join-Path $proyectos 'RomanYankovsky\DelphiAST'
    Comprobar 'acaba y dice cuántos archivos' ($e.Contains($pequeno) -and $e.Contains('/trabajos')) $e
    $hay = @(Get-ChildItem -LiteralPath $destino -Recurse -File)
    Comprobar 'el código está en su carpeta' (@($hay | Where-Object Extension -eq '.pas').Count -gt 5)
    $raros = @($hay | Where-Object { $_.Extension -notin '.pas', '.dpr', '.dpk', '.inc', '.pp', '.lpr', '.lpk', '.dfm', '.fmx', '.lfm', '.dproj', '.md', '.txt', '' })
    Comprobar 'solo hay archivos de texto conocidos' ($raros.Count -eq 0) (($raros | ForEach-Object Name) -join ', ')
    Esperar-TrabajoEnCopia -Copia $copia -Nombre $pequeno -SegundosDeEspera 60
    $r = Llamar-Mcp -Copia $copia -Herramienta search_code -Argumentos @{ query = 'TPasSyntaxTreeBuilder'; root = $pequeno }
    Comprobar 'indexado: se busca en su código' ("$r" -match 'DelphiAST\.pas') "$r"
    $r = Pedir '/proyectos-web/traer' "nombre=$pequeno&confirmar=1"
    Comprobar 'otra vez, avisa de que ya está' ($r.Texto.Contains('class="aviso"'))

    $r = Pedir '/proyectos-web/traer' "nombre=$grande&confirmar=1"
    $r2 = Pedir '/proyectos-web/traer' 'nombre=HashLoad/horse&confirmar=1'
    Comprobar 'uno cada vez' (($r.Codigo -eq 303) -and $r2.Texto.Contains($grande)) $r2.Texto
    $null = Pedir '/proyectos-web/dejar' 'x=1'
    $e = Acabar
    Comprobar 'dejarlo a medias' ($e.Contains($grande) -and -not $e.Contains('/trabajos')) $e
    Start-Sleep -Milliseconds 500
    Comprobar 'y no queda nada suyo' (@(Get-ChildItem -LiteralPath $proyectos -Force).Count -eq 1) ((Get-ChildItem -LiteralPath $proyectos -Force | ForEach-Object Name) -join ', ')
    $r = Pedir '/proyectos-web/traer' 'nombre=embarcadero/no-existe-este-proyecto&confirmar=1'
    $e = Acabar
    Comprobar 'uno que no existe: lo dice y no deja rastro' ($e.Contains('class="aviso"') -and (@(Get-ChildItem -LiteralPath $proyectos -Force).Count -eq 1)) $e
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'ingles') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @("ProyectosWebCarpeta=$proyectos", 'Idioma=en', 'SoloLectura=1')
    $r = Pedir '/proyectos-web'
    Guardar 'ingles' $r
    Comprobar 'en inglés' ($r.Texto.Contains('Search Pascal projects'))
    $r = Pedir '/proyectos-web/traer' "nombre=HashLoad/horse&confirmar=1"
    Comprobar 'con SoloLectura no se trae nada' ($r.Codigo -eq 403)
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    if ($base -like (Join-Path ([IO.Path]::GetTempPath()) 'miguguel-pw-*')) { Remove-Item -Recurse -Force -LiteralPath $base -ErrorAction SilentlyContinue }
}
if ($script:fallos -gt 0) { Write-Host "$($script:fallos) comprobación(es) fallan"; exit 1 }
Write-Host 'Todo bien.'
