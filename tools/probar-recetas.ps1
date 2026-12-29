# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de /recetas y de /mcp?herramientas=lectura sobre una copia aislada (puerto 8181 por defecto; nunca el 8080):
#  - la pagina, las plantillas, guardar, el nombre repetido, dos pestanas, borrar, el 403 de otro origen y el ingles;
#  - que una receta con una herramienta que escribe se rechaza al guardar;
#  - que el informe ejecuta cada paso y que uno que falla no corta los demas;
#  - que recargarlo no repite nada, que el siguiente dice que ha cambiado y que "Mi dia" lo lanza y recuerda la receta;
#  - que ?herramientas=lectura anuncia solo lo que lee, en una pagina, y rechaza lo demas, tambien con usar;
#  - con node en el PATH, el editor de bloques y la descarga en Edge sin ventana (probar-recetas-editor.mjs);
#  - con -MakerAi, que el cliente MCP de MakerAI conecta, lista y llama (compila ProbarClienteMakerAi.dpr).
# Sale con 0 si todo sale como se espera y con 1 si no. Para la copia y borra lo temporal al acabar.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-recetas.ps1 -Ejecutable <MiGuguel.exe> [-MakerAi] [-Capturas <carpeta>]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8181,
    [int]$PuertoEdge = 8182,
    [switch]$MakerAi,
    [string]$Capturas = ''
)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
. (Join-Path $PSScriptRoot 'proyecto-ejemplo.ps1')
$url = "http://127.0.0.1:$Puerto"
$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Pedir([string]$Ruta, [hashtable]$Cuerpo = $null, [hashtable]$Cabeceras = @{}) {
    $p = @{ Uri = $url + $Ruta; UseBasicParsing = $true; TimeoutSec = 60; Headers = $Cabeceras }
    if ($Cuerpo) { $p.Method = 'Post'; $p.Body = $Cuerpo }
    try {
        $r = Invoke-WebRequest @p
        return @{ Codigo = [int]$r.StatusCode; Texto = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()); Url = "$($r.BaseResponse.ResponseUri)" }
    } catch [System.Net.WebException] {
        if (-not $_.Exception.Response) { throw }
        # Invoke-WebRequest ya ha leido el cuerpo: hay que volver al principio.
        $s = $_.Exception.Response.GetResponseStream(); $s.Position = 0
        $l = New-Object IO.StreamReader($s, [Text.Encoding]::UTF8)
        return @{ Codigo = [int]$_.Exception.Response.StatusCode; Texto = $l.ReadToEnd(); Url = '' }
    }
}
function Mcp([string]$Metodo, [string]$Parametros) {
    $c = [Text.Encoding]::UTF8.GetBytes('{"jsonrpc":"2.0","id":1,"method":"' + $Metodo + '","params":' + $Parametros + '}')
    $r = Invoke-WebRequest -Uri "$url/mcp?herramientas=lectura" -Method Post -Body $c -ContentType 'application/json' -UseBasicParsing -TimeoutSec 60
    return [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
}
function Receta([string]$Nombre, [string]$Pasos, [int]$Id = 0, [int]$Version = 0) {
    return @{ id = $Id; version = $Version; nombre = $Nombre; descripcion = 'Prueba'; definicion = '{"pasos":[' + $Pasos + ']}' }
}

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-recetas-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = $null; $edge = $null
try {
    $raiz = Join-Path $base 'proyecto'
    New-Item -ItemType Directory -Force -Path $base | Out-Null
    Nuevo-ProyectoEjemplo -Carpeta $raiz | Out-Null
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'ejemplo' -Raiz $raiz | Out-Null

    $r = Pedir '/recetas'
    # En el perfil basico no estan las herramientas de las plantillas: se prueba con las que hay, y sin el editor.
    $basico = -not $r.Texto.Contains('codigo_dificil') -and -not (Pedir '/recetas/editar').Texto.Contains('"codigo_dificil"')
    if ($basico) { Write-Host 'Perfil basico.' }
    Comprobar 'la pagina abre y ofrece solo las plantillas que puede' ($r.Codigo -eq 200 -and $r.Texto.Contains('plantilla=dia') -ne $basico)
    Comprobar 'Herramientas la enlaza' ((Pedir '/herramientas').Texto.Contains('href="/recetas"'))
    $plantillas = @([regex]::Matches($r.Texto, 'plantilla=(\w+)"') | ForEach-Object { $_.Groups[1].Value })
    Comprobar 'el perfil completo ofrece las once plantillas' ($basico -or ($plantillas.Count -eq 11)) "$plantillas"
    foreach ($p in $plantillas) {
        $d = [Net.WebUtility]::HtmlDecode([regex]::Match((Pedir "/recetas/editar?plantilla=$p").Texto, 'id="receta-definicion" value="([^"]*)"').Groups[1].Value)
        $r = Pedir '/recetas/guardar' @{ id = 0; version = 0; nombre = "Plantilla $p"; descripcion = ''; definicion = $d }
        Comprobar "la plantilla $p se guarda" ($r.Url -match 'guardada=1') $r.Texto
    }
    $pasos = '{"nota":"<b>Primero</b>"},{"herramienta":"codigo_dificil","argumentos":{"limit":"3"}},{"herramienta":"ficha_unidad","argumentos":{"unidad":"NoExisteEsta"}},{"herramienta":"capas"}'
    $primera = 'codigo_dificil'
    if ($basico) { $primera = 'estado_indice'; $pasos = $pasos.Replace('"codigo_dificil","argumentos":{"limit":"3"}', '"estado_indice"').Replace('"capas"', '"diagnostico"') }
    $r = Pedir '/recetas/guardar' (Receta 'Del guion' $pasos)
    $id = [int][regex]::Match($r.Url, 'id=(\d+)').Groups[1].Value
    Comprobar 'una receta se guarda' ($id -gt 0) $r.Texto
    $r = Pedir '/recetas/guardar' (Receta 'del GUION' $pasos)
    Comprobar 'el nombre repetido se rechaza y no pierde lo escrito' ($r.Codigo -eq 400 -and $r.Texto.Contains('value="del GUION"') -and $r.Texto.Contains($primera))
    $r = Pedir '/recetas/guardar' (Receta 'Del guion' $pasos $id 99)
    Comprobar 'una version vieja no pisa la guardada' ($r.Codigo -eq 400)
    foreach ($h in 'compactar_base', 'compilar_unidad', 'usar') {
        Comprobar "una receta con $h se rechaza" ((Pedir '/recetas/guardar' (Receta "Mala $h" ('{"herramienta":"' + $h + '"}'))).Codigo -eq 400)
    }
    Comprobar 'un POST de otro origen recibe 403' ((Pedir '/recetas/guardar' (Receta 'Ajena' $pasos) @{ Origin = 'http://otro.example' }).Codigo -eq 403)

    $trabajo = [regex]::Match((Pedir '/recetas').Texto, '<option value="(\d+)"').Groups[1].Value
    function Ejecutar([hashtable]$Mas = @{}) {
        # Lanza la receta y pide los pasos como la pagina, de uno en uno. El informe acabado y cuantos pasos hicieron falta.
        $script:r = Pedir '/recetas/ejecutar' (@{ id = $id; trabajo = $trabajo } + $Mas)
        $script:informe = [regex]::Match($script:r.Url, 'informe=(\d+)').Groups[1].Value
        $script:primera = $script:r.Texto; $script:vueltas = 0; $x = $script:r
        while ($script:vueltas -lt 10 -and ($m = [regex]::Match($x.Texto, 'hx-post="(/recetas/paso[^"]*)" hx-trigger="load"')).Success) {
            $script:vueltas++
            $x = Pedir ([Net.WebUtility]::HtmlDecode($m.Groups[1].Value)) @{ x = 1 }
        }
        $script:ultimo = $x.Texto
        return (Pedir "/recetas/informe?informe=$script:informe").Texto
    }
    $x = Ejecutar
    Comprobar 'el informe escapa el titulo y pide el primer paso' ($primera.Contains('&lt;b&gt;Primero') -and $primera.Contains('/recetas/paso?'))
    $malos = ([regex]::Matches($x, 'hw-error')).Count
    Comprobar 'ejecuta los tres pasos, uno con error, y llega al final' ($vueltas -eq 3 -and $malos -eq 1 -and $ultimo.Contains('receta-fin') -and $ultimo.Contains('hx-swap-oob')) "vueltas $vueltas, con error $malos"
    Comprobar 'recargar lo ensena entero sin pedir ningun paso' ($x.Contains('receta-fin') -and -not $x.Contains('/recetas/paso?'))
    Comprobar 'el primero dice que no hay con que comparar' ($x.Contains('No hay otro informe completo') -and -not $x.Contains('receta-cambios'))
    Comprobar 'un paso que no existe no ejecuta nada' (-not (Pedir "/recetas/paso?informe=$informe&paso=0" @{ x = 1 }).Texto.Contains('receta-paso'))
    Comprobar 'ejecutar desde otro origen recibe 403' ((Pedir '/recetas/ejecutar' @{ id = $id; trabajo = $trabajo } @{ Origin = 'http://otro.example' }).Codigo -eq 403)
    $anterior = $informe
    if (-not $basico) {
        # Una rutina nueva y dificil, delante de otra: lo que ya habia se mueve de linea y no debe contar.
        $si = (1..12 | ForEach-Object { "  if A = $_ then if A > 0 then A := A + 1 else A := A - 1;" }) -join "`r`n"
        [IO.File]::WriteAllText((Join-Path $raiz 'lib\UNueva.pas'), "unit UNueva;`r`ninterface`r`nprocedure Enrevesada(A: Integer);`r`nimplementation`r`nprocedure Enrevesada(A: Integer);`r`nbegin`r`n$si`r`nend;`r`nend.`r`n")
        Pedir "/trabajos/$trabajo/indexar" @{ x = 1 } | Out-Null
        Start-Sleep -Seconds 1
        Esperar-TrabajoEnCopia -Copia $copia -Nombre 'ejemplo' | Out-Null
        Pedir "/trabajos/$trabajo/solo-lectura?valor=1" @{ x = 1 } | Out-Null
        $x = Ejecutar @{ dia = 1 }
        Comprobar 'un trabajo de solo lectura tambien se puede mirar' ($vueltas -eq 3) $r.Codigo
        Pedir "/trabajos/$trabajo/solo-lectura?valor=0" @{ x = 1 } | Out-Null
        $nuevas = [regex]::Match($x, '(?s)receta-cambio anadida">.*?</ul>').Value
        Comprobar 'el segundo dice que ha entrado y frente a cual' ($nuevas.Contains('Enrevesada') -and $x.Contains("informe=$anterior")) $x
        Comprobar 'lo que fallo no se compara y lo igual se dice' ($x.Contains('Sin comparar:') -and $x.Contains('Igual que la vez anterior'))
        $d = (Pedir '/mi-dia').Texto
        Comprobar 'mi dia recuerda la receta y ensena lo que cambio' ($d -match "value=""$id"" selected" -and $d.Contains("informe=$informe") -and $d -match 'neas nuevas: [1-9]') $d
        Comprobar 'ayer no ofrece informes' (-not (Pedir ('/mi-dia?fecha=' + (Get-Date).AddDays(-1).ToString('yyyy-MM-dd'))).Texto.Contains('/recetas/ejecutar'))
    }
    Comprobar 'el ingles' ((Pedir '/recetas' $null @{ Cookie = 'idioma=en'; 'Accept-Language' = 'en' }).Codigo -eq 200)

    $lista = (Mcp 'tools/list' '{}' | ConvertFrom-Json).result
    $nombres = @($lista.tools | ForEach-Object { $_.name })
    Comprobar "lectura anuncia $($nombres.Count) herramientas en una pagina" ($nombres.Count -gt $(if ($basico) { 10 } else { 50 }) -and -not $lista.nextCursor)
    Comprobar 'ninguna escribe segun sus anotaciones' (@($lista.tools | Where-Object { -not $_.annotations.readOnlyHint }).Count -eq 0)
    Comprobar 'lectura rechaza una que escribe' ((Mcp 'tools/call' '{"name":"compactar_base","arguments":{}}').Contains('modo solo lectura'))
    Comprobar 'y tambien por usar' ((Mcp 'tools/call' '{"name":"usar","arguments":{"herramienta":"compactar_base","argumentos":{}}}').Contains('modo solo lectura'))

    if ($MakerAi) {
        $salida = Join-Path $base 'cliente'
        New-Item -ItemType Directory -Path $salida | Out-Null
        $m = Join-Path $proyecto 'vendor\MakerAi-13\Source'
        $rutas = (Get-ChildItem -LiteralPath $m -Directory | ForEach-Object { $_.FullName }) -join ';'
        $bds = if ($env:BDS) { $env:BDS } else { 'C:\Program Files (x86)\Embarcadero\Studio\37.0' }
        $lote = Join-Path $base 'cliente.cmd'
        [IO.File]::WriteAllText($lote, "@call `"$bds\bin\rsvars.bat`"`r`n@cd /d `"$PSScriptRoot`"`r`n@dcc64 -B -Q -W- -H- -NS`"System;System.Win;Winapi;Data;Vcl;Xml;Web`" -NU`"$salida`" -E`"$salida`" -I`"$m\Core`" -U`"$rutas`" ProbarClienteMakerAi.dpr`r`n", [Text.Encoding]::ASCII)
        $c = & cmd.exe /c $lote
        Comprobar 'el cliente de MakerAI compila' ($LASTEXITCODE -eq 0) (($c | Select-Object -Last 6) -join ' | ')
        if ($LASTEXITCODE -eq 0) {
            $t = (& (Join-Path $salida 'ProbarClienteMakerAi.exe') "$url/mcp?herramientas=lectura" 'ejemplo' 'bitacora' 'cobertura_de_cambio' 'hallazgos' 'puerta_de_commit' 'compactar_base' 'usar') -join "`n"
            Comprobar 'MakerAI ve la misma lista' ($t -match "TOTAL $($nombres.Count)\b") $t
            Comprobar 'MakerAI ejecuta los pasos de la revision' (@([regex]::Matches($t, '(?m)^LLAMADA (bitacora|cobertura_de_cambio|hallazgos|puerta_de_commit): \{.*"content"')).Count -eq 4) $t
            Comprobar 'y lo que escribe se le rechaza' ($t -match 'LLAMADA compactar_base: .*modo solo lectura') $t
        }
    }

    if ($basico) { Write-Host 'El editor se prueba con el perfil completo.' }
    elseif (Get-Command node -ErrorAction SilentlyContinue) {
        if ($Capturas) { New-Item -ItemType Directory -Force -Path $Capturas | Out-Null }
        $edge = Start-Process "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe" -PassThru -WindowStyle Hidden -ArgumentList @(
            '--headless=new', '--disable-gpu', '--no-first-run', "--remote-debugging-port=$PuertoEdge", "--user-data-dir=$base\edge", 'about:blank')
        & node (Join-Path $PSScriptRoot 'probar-recetas-editor.mjs') $url $PuertoEdge $Capturas
        if ($LASTEXITCODE -ne 0) { $fallos++ }
    } else { Write-Host 'AVISO sin node: no se prueba el editor en el navegador.' }

    Pedir '/recetas/borrar' @{ id = $id } | Out-Null
    Comprobar 'borrar la quita, con sus informes' (-not (Pedir '/recetas').Texto.Contains('Del guion') -and (Pedir "/recetas/informe?informe=$informe").Codigo -eq 404)
} finally {
    if ($edge -and -not $edge.HasExited) { & cmd.exe /c "taskkill /PID $($edge.Id) /T /F >nul 2>&1" }
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Start-Sleep -Milliseconds 500
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos) { Write-Host "RESULTADO: $fallos fallo(s)."; exit 1 }
Write-Host 'RESULTADO: todo bien.'
