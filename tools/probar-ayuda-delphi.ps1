# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de /ayuda-delphi y del libro en /manual/libro sobre una copia aislada (puerto 8201 por defecto; nunca el 8080).
# Usa la ayuda de Delphi instalada en este equipo; sin ella solo prueba el libro y que la pagina lo dice. Comprueba: buscar,
# leer una pagina, que sus enlaces e imagenes abren, el nombre en un archivo segun su uses, lo que se rechaza, y que cada
# capitulo del libro y cada imagen abren. Con -Navegador, ademas, el boton del menu de la seleccion en el visor, con Edge y node.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-ayuda-delphi.ps1 [-Ejecutable <MiGuguel.exe>]
#        [-Puerto 8201] [-Navegador] [-Capturas <carpeta>]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param([string]$Ejecutable = '', [int]$Puerto = 8201, [switch]$Navegador, [string]$Capturas = '')
$ErrorActionPreference = 'Stop'
if (-not $Ejecutable) { $Ejecutable = Join-Path (Split-Path -Parent $PSScriptRoot) 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-ayuda-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$sinBom = New-Object System.Text.UTF8Encoding($false)
$fallos = 0
function Comprobar([string]$Que, [bool]$Bien) {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que" }
}
$script:estado = 0
function Pedir([string]$Ruta) {
    try {
        $r = Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto$Ruta" -UseBasicParsing -TimeoutSec 60
        $script:estado = [int]$r.StatusCode
        return [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
    } catch [Net.WebException] {
        if (-not $_.Exception.Response) { throw }
        $script:estado = [int]$_.Exception.Response.StatusCode
        return ''
    }
}
function Direcciones([string]$Html, [string]$Patron) {
    return @([regex]::Matches($Html, $Patron) | ForEach-Object { [Net.WebUtility]::HtmlDecode($_.Groups[1].Value) } | Select-Object -Unique)
}
function Rotas($Lista) {
    $malas = @()
    foreach ($d in $Lista) { [void](Pedir ($d -replace '#.*$', '')); if ($script:estado -ne 200) { $malas += $d } }
    return $malas
}
$raiz = Join-Path $base 'proyecto'
New-Item -ItemType Directory -Force -Path $raiz | Out-Null
$codigo = "unit uno;`r`ninterface`r`nuses SysUtils, Classes, System.Generics.Collections;`r`nvar`r`n  Una: TStringList;`r`n" +
    "  Otra: TList<string>;`r`nimplementation`r`nprocedure Hacer;`r`nbegin`r`n  Una.Add(Format('%d', [1])); // Format`r`n  Una[0].Trim;`r`n  with Otra do Una.Clear;`r`nend;`r`nend.`r`n"
[IO.File]::WriteAllText((Join-Path $raiz 'uno.pas'), $codigo, $sinBom)
$copia = $null
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'prueba' -Raiz $raiz -Extensiones 'pas'

    # El libro (la copia aislada no trae docs\)
    New-Item -ItemType Directory -Force -Path (Join-Path $copia.Carpeta 'docs') | Out-Null
    Copy-Item -Recurse -LiteralPath (Join-Path (Split-Path -Parent $PSScriptRoot) 'docs\libro') -Destination (Join-Path $copia.Carpeta 'docs')
    $h = Pedir '/manual'
    Comprobar 'el indice de manuales enlaza al libro' ($h -match 'href="/manual/libro"')
    $h = Pedir '/manual/libro'
    $capitulos = Direcciones $h 'href="(/manual/libro-[^"]+)"'
    Comprobar "el indice del libro trae sus $($capitulos.Count) capitulos por partes" ($capitulos.Count -ge 40 -and [regex]::Matches($h, '<h2>').Count -ge 10)
    $imagenes = @(); $malas = @()
    foreach ($c in $capitulos) {
        $h = Pedir $c
        if ($script:estado -ne 200 -or $h -notmatch '<h1 id=' -or $h -notmatch 'pasar-pagina') { $malas += $c }
        $imagenes += Direcciones $h '<img src="(/manual/imagen/[^"]+)"'
    }
    Comprobar "todos los capitulos abren $malas" ($malas.Count -eq 0)
    $malas = Rotas $imagenes
    Comprobar "sus $($imagenes.Count) imagenes abren $malas" ($imagenes.Count -gt 30 -and $malas.Count -eq 0)
    foreach ($mala in '/manual/libro-LIBRO', '/manual/libro-..%5CLIBRO', '/manual/imagen/..%5C..%5CMANUAL_USUARIO.md', '/manual/imagen/no-existe.png') {
        [void](Pedir $mala)
        Comprobar "no se sirve $mala" ($script:estado -eq 404)
    }

    # La ayuda
    $h = Pedir '/ayuda-delphi'
    if ($h -notmatch 'name="q"') {
        Comprobar 'sin la ayuda instalada, la pagina lo dice' ($h -match 'class="aviso"')
        Write-Host '      En este equipo no esta la ayuda de Delphi: lo demas no se prueba.'
    } else {
        $reloj = [Diagnostics.Stopwatch]::StartNew()
        $h = Pedir '/ayuda-delphi?q=TStringList'
        Write-Host "      buscar: $([int]$reloj.ElapsedMilliseconds) ms"
        Comprobar 'buscar TStringList da primero su pagina' ($h -match '(?s)<ul><li><a href="[^"]*">System\.Classes\.TStringList</a></li>')
        $h = Pedir '/ayuda-delphi?q=noexisteestenombre'
        Comprobar 'una busqueda sin resultados lo dice' ($script:estado -eq 200 -and $h -match 'noexisteestenombre' -and $h -notmatch '<li><a href="/ayuda-delphi\?pagina')
        $h = Pedir '/ayuda-delphi?q=%22%3E%3Cb%3Ex'
        Comprobar 'lo escrito se escapa' ($h -notmatch '"><b>x')
        foreach ($id in 'system:System.Classes.TStringList.htm', 'system:System.SysUtils.Format.htm', 'system:System.Generics-Collections.TList.htm', 'vcl:Vcl.Forms.TForm.htm', 'topics:String_Types_(Delphi).htm') {
            $h = Pedir ('/ayuda-delphi?pagina=' + [Uri]::EscapeDataString($id))
            $cuerpo = [regex]::Match($h, '(?s)<article class="manual-texto ayuda-delphi".*?</article>').Value
            Comprobar "abre $id" ($script:estado -eq 200 -and $cuerpo.Length -gt 800)
            Comprobar '   sin guiones, estilos ni eventos' ($cuerpo -notmatch '(?i)<script|<style|\son\w+=|javascript:')
            $enlaces = Direcciones $cuerpo '(?:href|src)="(/ayuda-delphi[^"]+)"'
            $malas = Rotas @($enlaces | Select-Object -First 40)
            Comprobar "   sus enlaces e imagenes abren ($($enlaces.Count)) $malas" ($enlaces.Count -gt 0 -and $malas.Count -eq 0)
        }
        foreach ($mala in 'system:no.htm', 'otro:a.htm', 'system:..%5Ca.htm', 'system:script.js') {
            [void](Pedir "/ayuda-delphi?pagina=$mala")
            Comprobar "no se sirve $mala" ($script:estado -eq 404)
        }
        $reloj = [Diagnostics.Stopwatch]::StartNew()
        $h = Pedir '/ayuda-delphi/nombre?archivo=1&nombre=TStringList'
        Write-Host "      un nombre: $([int]$reloj.ElapsedMilliseconds) ms"
        Comprobar 'TStringList sale por Classes, con declaracion y resumen' ($h -match 'System\.Classes\.TStringList</a>' -and $h -match '<pre>TStringList = class' -and $h -match 'list of strings')
        $h = Pedir '/ayuda-delphi/nombre?archivo=1&nombre=TList&generico=1'
        Comprobar 'TList<T> ensena las dos, primero la generica' ($h -match '(?s)Generics\.Collections\.TList</a>.*System\.Classes\.TList</a>')
        $h = Pedir '/ayuda-delphi/nombre?archivo=1&nombre=TForm'
        Comprobar 'TForm no sale: el archivo no usa Forms' ($h -notmatch 'Vcl\.Forms' -and $h -match 'q=TForm')
        $reloj = [Diagnostics.Stopwatch]::StartNew()
        $h = Pedir '/ayuda-delphi/nombre?archivo=1&nombre=Add&miembro=1&linea=10&vez=0'
        Write-Host "      un miembro: $([int]$reloj.ElapsedMilliseconds) ms"
        Comprobar 'Una.Add es el de TStringList, y dice por que' ($h -match 'System\.Classes\.TStringList\.Add</a>' -and $h -match '<code>Una</code>' -and $h -match '<pre>function Add')
        $h = Pedir '/ayuda-delphi/nombre?archivo=1&nombre=Trim&miembro=1&linea=11&vez=0'
        Comprobar 'Una[0].Trim es el de las cadenas' ($h -match 'TStringHelper\.Trim</a>')
        foreach ($caso in 'nombre=Clear&miembro=1&linea=12&vez=0', 'nombre=Add&miembro=1&linea=999', 'nombre=Add&miembro=1&linea=x&vez=-5') {
            $h = Pedir "/ayuda-delphi/nombre?archivo=1&$caso"
            Comprobar "si no se sabe, solo ofrece buscar ($caso)" ($script:estado -eq 200 -and $h -match 'ayuda-delphi\?q=' -and $h -notmatch '<pre>')
        }
        [void](Pedir '/ayuda-delphi/nombre?archivo=1&nombre=%3Cb%3E')
        Comprobar 'un nombre que no lo es se rechaza' ($script:estado -eq 400)
        $h = Pedir '/archivo/ver?id=1'
        Comprobar 'el visor lo activa en un .pas' ($h -match 'data-ayuda="1"')
        if ($Navegador) {
            if (-not $Capturas) { $Capturas = Join-Path $base 'capturas' }
            New-Item -ItemType Directory -Force -Path $Capturas | Out-Null
            node (Join-Path $PSScriptRoot 'probar-ayuda-delphi.mjs') $Puerto ($Puerto + 1) (Join-Path $base 'edge') $Capturas
            Comprobar 'el visor en el navegador' ($LASTEXITCODE -eq 0)
        }
    }
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Start-Sleep -Milliseconds 500
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
