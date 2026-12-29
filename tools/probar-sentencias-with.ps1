# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de /sentencias-with sobre una copia aislada (puerto 8196 por defecto; nunca el 8080). Sin -Carpeta monta un
# trabajo pequeno y comprueba: el selector, el orden (primero el que esta dentro de otro), el enlace al visor en su linea, el
# filtro por archivo, ocultar carpetas, que vendor\ no cuenta y un archivo borrado del disco. Con -Carpeta indexa esa carpeta (solo la
# lee) y dice cuantas encuentra y cuanto tarda la pagina. Sale con 0 si todo va bien y con 1 si no.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-sentencias-with.ps1 [-Ejecutable <MiGuguel.exe>]
#        [-Carpeta <carpeta con codigo>] [-Puerto 8196] [-Salida <carpeta para guardar el HTML>]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param([string]$Ejecutable = '', [string]$Carpeta = '', [int]$Puerto = 8196, [string]$Salida = '')
$ErrorActionPreference = 'Stop'
if (-not $Ejecutable) { $Ejecutable = Join-Path (Split-Path -Parent $PSScriptRoot) 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-with-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$sinBom = New-Object System.Text.UTF8Encoding($false)
$fallos = 0
function Comprobar([string]$Que, [bool]$Bien) {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que" }
}
function Pedir([string]$Ruta, [string]$Nombre) {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto$Ruta" -UseBasicParsing -TimeoutSec 120
    $html = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
    if ($Salida) {
        New-Item -ItemType Directory -Force -Path $Salida | Out-Null
        [IO.File]::WriteAllText((Join-Path $Salida "$Nombre.html"), $html, $sinBom)
    }
    return $html
}
$raiz = $Carpeta
if (-not $Carpeta) {
    $raiz = Join-Path $base 'proyecto'
    New-Item -ItemType Directory -Force -Path (Join-Path $raiz 'vendor') | Out-Null
    $cabeza = "unit {0};`r`ninterface`r`nimplementation`r`nprocedure Hacer;`r`nbegin`r`n"
    $pie = "end;`r`nend.`r`n"
    [IO.File]::WriteAllText((Join-Path $raiz 'uno.pas'), ($cabeza -f 'uno') + "  with Cliente do`r`n    with Factura do`r`n      Total := 1;`r`n" + $pie, $sinBom)
    New-Item -ItemType Directory -Force -Path (Join-Path $raiz 'mis libs') | Out-Null
    [IO.File]::WriteAllText((Join-Path $raiz 'mis libs\dos.pas'), ($cabeza -f 'dos') + "  with Suelto do Total := 1;`r`n" + $pie, $sinBom)
    [IO.File]::WriteAllText((Join-Path $raiz 'tres.pas'), ($cabeza -f 'tres') + "  // with Comentado do`r`n" + $pie, $sinBom)
    [IO.File]::WriteAllText((Join-Path $raiz 'vendor\ajena.pas'), ($cabeza -f 'ajena') + "  with Ajeno do Total := 1;`r`n" + $pie, $sinBom)
}
$copia = $null
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'prueba' -Raiz $raiz -Extensiones 'pas,dpr,inc'
    $h = Pedir '/sentencias-with' 'selector'
    Comprobar 'el selector enlaza al trabajo' ($h -match '/sentencias-with\?trabajo=1')
    $reloj = [Diagnostics.Stopwatch]::StartNew()
    $h = Pedir '/sentencias-with?trabajo=1' 'trabajo'
    $segundos = [math]::Round($reloj.Elapsed.TotalSeconds, 2)
    $resumen = [regex]::Match($h, 'Sentencias with: \d+, en \d+ archivos[^<]*').Value
    Write-Host "      $resumen ($segundos s)"
    Comprobar 'la pagina trae el resumen' ($resumen -ne '')
    if (-not $Carpeta) {
        Comprobar 'cuenta 3 en 2 archivos, con 1 que mezcla' ($resumen -match ': 3, en 2 archivos' -and $resumen -match ': 1\.')
        Comprobar 'primero, el que esta dentro de otro, enlazado a su linea' ($h -match '(?s)</thead><tbody><tr><td><a href="/archivo/ver\?id=\d+&amp;linea=7"><code>uno\.pas:7')
        Comprobar 'dice la rutina y el objeto' ($h -match '<code>Hacer</code></td><td><code>Factura</code>')
        Comprobar 'ni comentarios ni vendor' ($h -notmatch 'Comentado' -and $h -notmatch 'Ajeno')
        $id = [regex]::Match($h, 'archivo=(\d+)"><code>mis libs\\dos\.pas').Groups[1].Value
        $h = Pedir "/sentencias-with?trabajo=1&archivo=$id" 'archivo'
        Comprobar 'el filtro deja solo ese archivo' ($h -match 'Suelto' -and $h -notmatch 'Factura')
        $h = Pedir '/sentencias-with?trabajo=1&ocultar=mis+libs%2C+otra' 'ocultar'
        Comprobar 'ocultar una carpeta la quita de las listas y lo dice' ($h -match ': 2, en 1 archivos' -and $h -notmatch 'Suelto' -and $h -match 'ocultas por ese filtro: 1\.')
        Comprobar 'el filtro sigue en el cuadro y en los enlaces' ($h -match 'value="mis libs, otra"' -and $h -match 'trabajo=1&amp;ocultar=mis[^"&]+&amp;archivo=')
        $h = Pedir '/sentencias-with?trabajo=1&ocultar=%22%3E%3Cb%3E' 'comillas'
        Comprobar 'lo escrito se escapa' ($h -notmatch '"><b>' -and $h -match ': 3, en 2 archivos')
        Remove-Item -LiteralPath (Join-Path $raiz 'mis libs\dos.pas')
        $h = Pedir '/sentencias-with?trabajo=1' 'borrado'
        Comprobar 'un archivo borrado se dice y no rompe la pagina' ($h -match 'class="aviso"' -and $h -match 'Factura')
    }
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
