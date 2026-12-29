# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de /mis-reglas sobre una copia aislada (puerto 8189 por defecto; nunca el 8080):
#  - las plantillas, guardar, el nombre repetido, dos pestanas, lo que no vale, borrar y el 403 de otro origen;
#  - que una regla de codigo dice que archivos la cumplen, sale en /atencion y en el inicio, y "Visto" la quita;
#  - que una regla de encargos hace salir en /atencion un encargo que no pedia nada;
#  - con node en el PATH, el editor de bloques en Edge sin ventana (probar-mis-reglas-editor.mjs).
# Sale con 0 si todo sale como se espera y con 1 si no. Para la copia y borra lo temporal al acabar.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-mis-reglas.ps1 -Ejecutable <MiGuguel.exe> [-Capturas <carpeta>]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8189,
    [int]$PuertoEdge = 8190,
    [string]$Capturas = ''
)
$ErrorActionPreference = 'Stop'
if (-not $Ejecutable) { $Ejecutable = Join-Path (Split-Path -Parent $PSScriptRoot) 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Pedir([string]$Ruta, $Cuerpo = $null, [hashtable]$Cabeceras = @{}) {
    $p = @{ Uri = $url + $Ruta; UseBasicParsing = $true; TimeoutSec = 60; Headers = $Cabeceras }
    if ($Cuerpo) { $p.Method = 'Post'; $p.Body = $Cuerpo }
    try {
        $r = Invoke-WebRequest @p
        return @{ Codigo = [int]$r.StatusCode; Texto = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()); Url = "$($r.BaseResponse.ResponseUri)" }
    } catch [System.Net.WebException] {
        if (-not $_.Exception.Response) { throw }
        $s = $_.Exception.Response.GetResponseStream(); $s.Position = 0
        $l = New-Object IO.StreamReader($s, [Text.Encoding]::UTF8)
        return @{ Codigo = [int]$_.Exception.Response.StatusCode; Texto = $l.ReadToEnd(); Url = '' }
    }
}
function Regla([string]$Nombre, [string]$Sobre, [string]$Condiciones, [int]$Id = 0, [int]$Version = 0) {
    return @{ id = $Id; version = $Version; nombre = $Nombre; activa = '1'
        definicion = '{"sobre":"' + $Sobre + '","trabajo":"","condiciones":[' + $Condiciones + ']}' }
}
function Contenido { return (Pedir '/atencion/contenido' $null @{ 'HX-Request' = 'true' }).Texto }
function IdDe($Respuesta) { return [int][regex]::Match($Respuesta.Url, 'id=(\d+)').Groups[1].Value }

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-reglas-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = $null; $edge = $null
try {
    $raiz = Join-Path $base 'proyecto'
    New-Item -ItemType Directory -Force -Path (Join-Path $raiz 'ui') | Out-Null
    [IO.File]::WriteAllText((Join-Path $raiz 'ui\Ventana.pas'), "unit Ventana;`r`ninterface`r`nuses FireDAC.Comp.Client, Vcl.Dialogs;`r`nimplementation`r`nprocedure Avisar;`r`nbegin`r`n  ShowMessage('x');`r`nend;`r`nend.`r`n")
    [IO.File]::WriteAllText((Join-Path $raiz 'Limpia.pas'), "unit Limpia;`r`ninterface`r`nimplementation`r`nend.`r`n")
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('EncargosTrabajos=proyecto')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'proyecto' -Raiz $raiz -Extensiones 'pas' | Out-Null

    $r = Pedir '/mis-reglas'
    $plantillas = @([regex]::Matches($r.Texto, 'plantilla=(\w+)"') | ForEach-Object { $_.Groups[1].Value })
    Comprobar 'la pagina abre, vacia, con sus cinco ejemplos' ($r.Codigo -eq 200 -and $plantillas.Count -eq 5) "$plantillas"
    Comprobar 'Herramientas la enlaza' ((Pedir '/herramientas').Texto.Contains('href="/mis-reglas"'))
    $ids = @{}
    foreach ($p in $plantillas) {
        $d = [Net.WebUtility]::HtmlDecode([regex]::Match((Pedir "/mis-reglas/editar?plantilla=$p").Texto, 'id="regla-definicion" value="([^"]*)"').Groups[1].Value)
        $r = Pedir '/mis-reglas/guardar' @{ id = 0; version = 0; nombre = "Regla $p"; activa = '1'; definicion = $d }
        $ids[$p] = IdDe $r
        Comprobar "el ejemplo $p se guarda" ($ids[$p] -gt 0) $r.Texto
    }
    $x = (Pedir "/mis-reglas/resultado?id=$($ids.pantallas)").Texto
    Comprobar 'dice que archivo la cumple y lo enlaza' ($x.Contains('Ventana.pas') -and $x.Contains('/archivo/ver?id=') -and -not $x.Contains('Limpia.pas')) $x
    Comprobar 'una que nadie cumple lo dice' ((Pedir "/mis-reglas/resultado?id=$($ids.largas)").Texto -match 'cumplen: 0<')
    $x = Contenido
    Comprobar 'atencion ensena las dos que se cumplen y no las demas' (([regex]::Matches($x, 'action="/mis-reglas/visto"')).Count -eq 2 -and $x.Contains('Regla mensajes') -and -not $x.Contains('Regla largas')) $x
    Comprobar 'el inicio las cuenta' ((Pedir '/atencion/resumen').Texto -match '<strong>2</strong> reglas')
    $m = [regex]::Match($x, 'name="id" value="' + $ids.mensajes + '"><input type="hidden" name="hasta" value="([^"]+)"')
    $visto = @{ id = $ids.mensajes; hasta = $m.Groups[1].Value }
    Comprobar 'visto desde otro origen da 403' ((Pedir '/mis-reglas/visto' $visto @{ Origin = 'http://otro.example' }).Codigo -eq 403)
    Pedir '/mis-reglas/visto' $visto | Out-Null
    $x = Contenido
    Comprobar 'visto: esa se va y la otra sigue' (-not $x.Contains('Regla mensajes') -and $x.Contains('Regla pantallas')) $x
    Comprobar 'pero en su lista sigue estando' ((Pedir "/mis-reglas/resultado?id=$($ids.mensajes)").Texto.Contains('Ventana.pas'))

    foreach ($e in 'UserPromptSubmit', 'Stop') {
        Pedir '/encargos/evento' ([Text.Encoding]::UTF8.GetBytes((@{ evento = $e; sesion = 'a'; peticion_id = 'p1'; cliente = 'prueba'; carpeta = $raiz; texto = 'Mira <b>esto</b>' } | ConvertTo-Json))) | Out-Null
    }
    Comprobar 'un encargo que no cambia nada no sale' (-not (Contenido).Contains('/encargo?id=1"'))
    $r = Pedir '/mis-reglas/guardar' (Regla 'Pocos <i>' 'encargos' '{"tipo":"archivos","valor":"5","no":true}')
    $x = Contenido
    Comprobar 'con una regla que cumple, si, con su nombre escapado' ($x.Contains('/encargo?id=1"') -and $x.Contains('Pocos &lt;i&gt;')) $x
    $x = (Pedir "/mis-reglas/resultado?id=$(IdDe $r)").Texto
    Comprobar 'y su lista lo enlaza, escapado' ($x.Contains('/encargo?id=1"') -and $x.Contains('Mira &lt;b&gt;')) $x

    $una = '{"tipo":"usa","valor":"Vcl.Dialogs"}'
    $r = Pedir '/mis-reglas/guardar' (Regla 'regla LARGAS' 'codigo' $una)
    Comprobar 'el nombre repetido se rechaza sin perder lo escrito' ($r.Codigo -eq 400 -and $r.Texto.Contains('value="regla LARGAS"') -and $r.Texto.Contains('Vcl.Dialogs')) $r.Texto
    Comprobar 'una version vieja no pisa la guardada' ((Pedir '/mis-reglas/guardar' (Regla 'Regla largas' 'codigo' $una $ids.largas 99)).Codigo -eq 400)
    Comprobar 'una sin condiciones se rechaza' ((Pedir '/mis-reglas/guardar' (Regla 'Vacia' 'codigo' '')).Codigo -eq 400)
    Comprobar 'una condicion de encargos en una de codigo se rechaza' ((Pedir '/mis-reglas/guardar' (Regla 'Mezcla' 'codigo' '{"tipo":"tokens","valor":"1"}')).Codigo -eq 400)
    Comprobar 'guardar desde otro origen da 403' ((Pedir '/mis-reglas/guardar' (Regla 'Ajena' 'codigo' $una) @{ Origin = 'http://otro.example' }).Codigo -eq 403)
    Comprobar 'una regla que no existe da 404' ((Pedir '/mis-reglas/editar?id=999').Codigo -eq 404)
    $en = @{ Cookie = 'idioma=en'; 'Accept-Language' = 'en' }
    Comprobar 'el ingles' ((Pedir '/mis-reglas' $null $en).Codigo -eq 200)

    if (Get-Command node -ErrorAction SilentlyContinue) {
        if ($Capturas) { New-Item -ItemType Directory -Force -Path $Capturas | Out-Null }
        $edge = Start-Process "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe" -PassThru -WindowStyle Hidden -ArgumentList @(
            '--headless=new', '--disable-gpu', '--no-first-run', "--remote-debugging-port=$PuertoEdge", "--user-data-dir=$base\edge", 'about:blank')
        & node (Join-Path $PSScriptRoot 'probar-mis-reglas-editor.mjs') $url $PuertoEdge $Capturas
        if ($LASTEXITCODE -ne 0) { $fallos++ }
    } else { Write-Host 'AVISO sin node: no se prueba el editor en el navegador.' }

    Pedir '/mis-reglas/borrar' @{ id = $ids.pantallas } | Out-Null
    Comprobar 'borrar la quita, tambien de atencion' (-not (Pedir '/mis-reglas').Texto.Contains('Regla pantallas') -and -not (Contenido).Contains('Regla pantallas'))
} finally {
    if ($edge -and -not $edge.HasExited) { & cmd.exe /c "taskkill /PID $($edge.Id) /T /F >nul 2>&1" }
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Start-Sleep -Milliseconds 500
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos) { Write-Host "RESULTADO: $fallos fallo(s)."; exit 1 }
Write-Host 'RESULTADO: todo bien.'
