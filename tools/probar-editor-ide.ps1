# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de lo que la extension de Delphi pide de una linea, una rutina o el proyecto, sobre una copia aislada (puerto 8207
# por defecto; nunca el 8080), con un Ollama de mentira en el 8208:
#  - apagado de fabrica: 403, y tampoco desde otro origen;
#  - marcas del margen, por que esta asi una linea, revisar antes del commit, llamadas, ejemplos en otros proyectos y errores;
#  - ejecutar las pruebas de una unidad (compila un proyecto DUnitX minimo): sin permiso no, con el si, y donde esta la que falla;
#  - explicar una rutina: solo con un modelo de la red de la persona.
# No abre Delphi. No comprueba lo que se pinta dentro del IDE. Necesita python y RAD Studio.
# Sale con 0 si todo sale como se espera y con 1 si no.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-editor-ide.ps1 -Ejecutable <MiGuguel.exe>
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param([string]$Ejecutable = '', [int]$Puerto = 8207, [int]$PuertoOllama = 8208)
$ErrorActionPreference = 'Stop'
if (-not $Ejecutable) { $Ejecutable = Join-Path (Split-Path -Parent $PSScriptRoot) 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$fallos = 0
$es = @{ 'Accept-Language' = 'es' }
$forma = @{ 'Accept-Language' = 'es'; 'Content-Type' = 'application/x-www-form-urlencoded' }
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Pedir([string]$Ruta, [string]$Metodo = 'Get', [hashtable]$Cabeceras = $es, [string]$Cuerpo = '') {
    $p = @{ Uri = $url + $Ruta; UseBasicParsing = $true; TimeoutSec = 60; Headers = $Cabeceras; Method = $Metodo; ErrorAction = 'SilentlyContinue' }
    if ($Metodo -eq 'Post') { $p.Body = $Cuerpo }
    try {
        $r = Invoke-WebRequest @p
        $t = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
        return @{ Codigo = [int]$r.StatusCode; Texto = $t; Json = ($t | ConvertFrom-Json) }
    } catch [System.Net.WebException] {
        if (-not $_.Exception.Response) { throw }
        $s = $_.Exception.Response.GetResponseStream(); $s.Position = 0
        $l = New-Object IO.StreamReader($s, [Text.Encoding]::UTF8)
        return @{ Codigo = [int]$_.Exception.Response.StatusCode; Texto = $l.ReadToEnd() }
    }
}
function Esc([string]$Texto) { [Uri]::EscapeDataString($Texto) }
# Como la extension: vuelve a preguntar mientras diga donde.
function Hasta-ElFinal($R) {
    for ($i = 0; $i -lt 100 -and $R.Codigo -eq 200 -and $R.Json.seguir; $i++) { Start-Sleep -Milliseconds 300; $R = Pedir $R.Json.seguir }
    return $R
}
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-editor-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = $null; $ollama = $null
try {
    $repo = Join-Path $base 'uno'; $otro = Join-Path $base 'dos'
    New-Item -ItemType Directory -Path "$repo\tests", $otro | Out-Null
    $unidad = "$repo\uUna.pas"
    $codigo = "unit uUna;`r`n`r`ninterface`r`n`r`nfunction Sumar(A, B: Integer): Integer;`r`nprocedure Hola;`r`n`r`nimplementation`r`n`r`nfunction Sumar(A, B: Integer): Integer;`r`nbegin`r`n  Result := A + B;`r`nend;`r`n`r`nprocedure Hola;`r`nbegin`r`n  Sumar(1, 2);`r`n  Sumar(3, 4);`r`nend;`r`n`r`nend.`r`n"
    [IO.File]::WriteAllText($unidad, $codigo)
    [IO.File]::WriteAllText("$repo\uBorrada.pas", "unit uBorrada;`r`ninterface`r`nimplementation`r`nend.`r`n")
    [IO.File]::WriteAllText("$otro\uDos.pas", "unit uDos;`r`n`r`ninterface`r`n`r`nimplementation`r`n`r`nuses`r`n  uUna;`r`n`r`nprocedure Usar;`r`nbegin`r`n  Sumar(7, 8);`r`nend;`r`n`r`nend.`r`n")
    [IO.File]::WriteAllText("$repo\tests\uPruebas.pas", "unit uPruebas;`r`n`r`ninterface`r`n`r`nuses`r`n  DUnitX.TestFramework, uUna;`r`n`r`ntype`r`n  [TestFixture]`r`n  TPruebas = class`r`n  public`r`n    [Test] procedure Bien;`r`n    [Test] procedure Mal;`r`n  end;`r`n`r`nimplementation`r`n`r`nprocedure TPruebas.Bien;`r`nbegin`r`n  Assert.AreEqual(3, Sumar(1, 2));`r`nend;`r`n`r`nprocedure TPruebas.Mal;`r`nbegin`r`n  Assert.AreEqual(4, Sumar(1, 2));`r`nend;`r`n`r`ninitialization`r`n  TDUnitX.RegisterTestFixture(TPruebas);`r`n`r`nend.`r`n")
    [IO.File]::WriteAllText("$repo\tests\UnoTests.dpr", "program UnoTests;`r`n{`$APPTYPE CONSOLE}`r`n{`$STRONGLINKTYPES ON}`r`nuses`r`n  DUnitX.Loggers.Console, DUnitX.TestFramework, uUna in '..\uUna.pas', uPruebas in 'uPruebas.pas';`r`nvar`r`n  R: ITestRunner;`r`nbegin`r`n  TDUnitX.CheckCommandLine;`r`n  R := TDUnitX.CreateRunner;`r`n  R.UseRTTI := True;`r`n  R.AddLogger(TDUnitXConsoleLogger.Create(False));`r`n  if not R.Execute.AllPassed then`r`n    ExitCode := 1;`r`nend.`r`n")
    [IO.File]::WriteAllText("$repo\.gitignore", "*.exe`n*.dcu`n*.xml`n")
    foreach ($orden in @(@('init', '-q'), @('-c', 'core.autocrlf=false', 'add', '.'), @('-c', 'user.name=prueba', '-c', 'user.email=prueba@example.invalid', 'commit', '-q', '-m', 'La primera version'))) { & git -C $repo $orden }
    $bds = if ($env:BDS) { $env:BDS } else { 'C:\Program Files (x86)\Embarcadero\Studio\37.0' }
    Push-Location "$repo\tests"
    $sal = & "$bds\bin\dcc64.exe" -Q '-NSSystem;System.Win;Winapi' "-U$bds\lib\win64\release;$bds\source\DUnitX" "-I$bds\source\DUnitX" UnoTests.dpr | Out-String
    Pop-Location
    Comprobar 'las pruebas de ejemplo compilan' (Test-Path "$repo\tests\UnoTests.exe") $sal
    $ruta = '?ruta=' + (Esc $unidad)

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'apagada') -Ejecutable $Ejecutable -Puerto $Puerto
    $gets = 'marcas', 'linea', 'revision', 'llamadas', 'ejemplos', 'error', 'pruebas/estado', 'explicar/estado'
    Comprobar 'apagado de fabrica: 403 en todo' (-not (@($gets | Where-Object { (Pedir "/ide/$_$ruta").Codigo -ne 403 }) + @('pruebas', 'explicar' | Where-Object { (Pedir "/ide/$_" 'Post').Codigo -ne 403 })))
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    $peticiones = Join-Path $base 'ollama.txt'
    [IO.File]::WriteAllText($peticiones, '')
    [IO.File]::WriteAllText((Join-Path $base 'ollama.py'), @'
import sys, json, time
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def dar(self, d):
        b = json.dumps(d).encode()
        self.send_response(200); self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self): self.dar({'models': []})
    def do_POST(self):
        c = self.rfile.read(int(self.headers.get('Content-Length', 0))).decode('utf-8')
        if self.path == '/api/chat':
            open(sys.argv[2], 'a', encoding='utf-8').write(c + '\n'); time.sleep(1)
        self.dar({'model': 'm', 'message': {'role': 'assistant', 'content': 'Suma dos numeros.\nNo cambia nada.'}, 'response': '', 'done': True})
HTTPServer(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
'@)
    $ollama = Start-Process python -PassThru -WindowStyle Hidden -ArgumentList "`"$base\ollama.py`"", $PuertoOllama, "`"$peticiones`""

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'encendida') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('ExtensionIde=1', 'Idioma=auto', 'EncargosTrabajos=uno', 'ComprobacionTrabajos=uno', 'SemanticaActiva=1', 'OllamaModeloChat=modelo-de-prueba', "OllamaUrl=http://127.0.0.1:$PuertoOllama")
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre uno -Raiz $repo
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre dos -Raiz $otro
    $nada = Esc "$env:WINDIR\win.ini"
    Comprobar 'un archivo que no esta en el indice, 404' (-not (@('marcas', 'linea', 'revision', 'llamadas') | Where-Object { (Pedir "/ide/$_`?ruta=$nada").Codigo -ne 404 }))
    Comprobar 'desde otro origen, 403' ((Pedir "/ide/revision$ruta" 'Get' @{ Origin = 'http://malo.example' }).Codigo -eq 403 -and (Pedir '/ide/pruebas' 'Post' @{ Origin = 'http://malo.example' }).Codigo -eq 403)

    Comprobar 'sin cambios no hay marcas' ((Pedir "/ide/marcas$ruta").Texto -eq '{"marcas":[]}')
    $r = Pedir "/ide/linea$ruta&linea=12&texto=$(Esc '  Result := A + B;')"
    Comprobar 'de quien es una linea con commit' ($r.Codigo -eq 200 -and $r.Texto.Contains('La primera version')) $r.Texto
    $r = Pedir "/ide/revision$ruta"
    Comprobar 'nada que revisar' ($r.Codigo -eq 200 -and @($r.Json.grupos).Count -eq 0) $r.Texto

    [IO.File]::WriteAllText($unidad, $codigo.Replace("  Result := A + B;", "  // rapido`r`n  Result := B + A;").Replace("  Sumar(3, 4);`r`n", ''))
    [IO.File]::WriteAllText("$repo\uNueva.pas", "unit uNueva;`r`ninterface`r`nimplementation`r`nend.`r`n")
    Remove-Item -LiteralPath "$repo\uBorrada.pas"
    $m = (Pedir "/ide/marcas$ruta").Json.marcas
    $que = ($m | ForEach-Object { "$($_.tipo)$($_.linea)" }) -join ' '
    Comprobar 'marca lo cambiado y donde falta algo' ($que -eq 'cambio12 cambio13 quitada19' -and $m[1].texto -eq 'Result := B + A;') $que
    $r = Pedir "/ide/linea$ruta&linea=40&texto=$(Esc 'Result := B + A;')"
    Comprobar 'la linea se encuentra aunque se haya movido, y no tiene commit' ($r.Codigo -eq 200 -and $r.Json.titulo -match '13' -and $r.Json.grupos[0].titulo -match 'commit') $r.Texto
    Comprobar 'una sin guardar lo dice' ((Pedir "/ide/linea$ruta&linea=3&texto=no_esta").Codigo -eq 404)
    $r = Pedir "/ide/revision$ruta"
    $una = @($r.Json.grupos | Where-Object { $_.titulo -match 'uUna\.pas' })[0]
    Comprobar 'revisar: modificado, borrado y nuevo' (@($r.Json.grupos).Count -eq 3 -and $una.titulo -match '\+2' -and $una.ruta -eq $unidad -and $una.huella) $r.Texto
    Comprobar 'con lo de antes y lo de despues' ($una.elementos.Count -eq 4 -and (($una.elementos | ForEach-Object { $_.linea }) -join ' ') -eq '12 12 13 19') ($una | ConvertTo-Json -Depth 5)
    Comprobar 'la huella no cambia sola' (@((Pedir "/ide/revision$ruta").Json.grupos | Where-Object { $_.ruta -eq $unidad })[0].huella -eq $una.huella)
    [IO.File]::AppendAllText($unidad, "// fin`r`n")
    Comprobar 'y cambia si el archivo cambia' (@((Pedir "/ide/revision$ruta").Json.grupos | Where-Object { $_.ruta -eq $unidad })[0].huella -ne $una.huella)
    [IO.File]::WriteAllText($unidad, $codigo)

    $r = Pedir "/ide/llamadas$ruta&linea=12&texto=$(Esc '  Result := A + B;')"
    Comprobar 'quien llama a la rutina' ($r.Codigo -eq 200 -and $r.Json.titulo -match 'Sumar' -and (@($r.Json.grupos[0].elementos | ForEach-Object { $_.texto }) -join ' ') -match 'Hola' -and @($r.Json.grupos).Count -eq 3) $r.Texto
    Comprobar 'fuera de una rutina lo dice' ((Pedir "/ide/llamadas$ruta&linea=1&texto=$(Esc 'unit uUna;')").Codigo -eq 404)
    $r = Pedir "/ide/ejemplos?nombre=Sumar&ruta=$(Esc $unidad)"
    Comprobar 'ejemplos: los de los demas y no los suyos' (@($r.Json.grupos).Count -eq 1 -and $r.Json.grupos[0].titulo -match '^dos' -and $r.Texto -match 'Sumar\(7, 8\)' -and $r.Json.grupos[0].elementos.Count -eq 5) $r.Texto
    Comprobar 'lo que no es un nombre, no' ((Pedir '/ide/ejemplos?nombre=a%20b').Codigo -eq 404)
    $r = Pedir "/ide/error?texto=$(Esc "[dcc64 Error] uUna.pas(12): E2003 Undeclared identifier: 'C'")"
    Comprobar 'un error: que quiere decir y su sitio' ($r.Codigo -eq 200 -and $r.Json.titulo -match 'E2003' -and $r.Json.grupos[0].elementos[1].linea -eq 12 -and $r.Json.grupos[0].elementos[1].ruta -eq $unidad -and @($r.Json.grupos).Count -eq 3) $r.Texto
    Comprobar 'lo que no es un error, no' ((Pedir '/ide/error?texto=hola').Codigo -eq 404)
    Comprobar 'en ingles' ((Pedir "/ide/revision$ruta" 'Get' @{ 'Accept-Language' = 'en' }).Texto.Contains('To review'))

    Comprobar 'un trabajo sin permiso no ejecuta nada' ((Pedir '/ide/pruebas' 'Post' $forma ('ruta=' + (Esc "$otro\uDos.pas"))).Codigo -eq 403)
    $r = Pedir '/ide/pruebas' 'Post' $forma ('ruta=' + (Esc $unidad))
    Comprobar 'las pruebas se lanzan y no se espera' ($r.Codigo -eq 200 -and $r.Json.seguir -like '/ide/pruebas/estado*') $r.Texto
    $r = Hasta-ElFinal $r
    $falla = @($r.Json.grupos)[0].elementos
    Comprobar 'dice cuantas y cual falla, con su sitio' ($r.Codigo -eq 200 -and $r.Json.subtitulo -match '2 pruebas, 1 ' -and $falla[0].texto -eq 'uPruebas.TPruebas.Mal' -and $falla[0].linea -eq 23 -and $falla[1].texto -match 'Expected') $r.Texto
    Comprobar 'y no deja carpetas en el proyecto' (-not (Test-Path "$repo\dcu"))
    Comprobar 'el resultado no se da a otro trabajo' ((Pedir ($r.Json.url + "/ide/pruebas/estado?id=20260101-000000-ABCD&ruta=$(Esc $unidad)")).Codigo -eq 404)

    $cuerpo = 'linea=12&texto=' + (Esc 'Result := A + B;') + '&ruta=' + (Esc $unidad)
    $r = Pedir '/ide/explicar' 'Post' $forma $cuerpo
    Comprobar 'explicar no hace esperar' ($r.Codigo -eq 200 -and $r.Json.seguir) $r.Texto
    $r = Hasta-ElFinal $r
    Comprobar 'llega la explicacion entera' ($r.Codigo -eq 200 -and $r.Json.cuerpo -eq "Suma dos numeros.`nNo cambia nada.") $r.Texto
    $mandado = [IO.File]::ReadAllText($peticiones)
    Comprobar 'solo se manda esa rutina' ($mandado.Contains('Result := A + B') -and -not $mandado.Contains('procedure Hola')) $mandado
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    foreach ($caso in @(@('un modelo de la nube', 'algo:cloud', "http://127.0.0.1:$PuertoOllama"), @('un servidor de fuera', 'modelo-de-prueba', 'http://ollama.example.invalid:11434'))) {
        [IO.File]::WriteAllText($peticiones, '')
        $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base ('fuera' + $caso[1].Length)) -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('ExtensionIde=1', 'SemanticaActiva=1', "OllamaModeloChat=$($caso[1])", "OllamaUrl=$($caso[2])")
        $r = Pedir '/ide/explicar' 'Post' $forma $cuerpo
        Comprobar "con $($caso[0]), el codigo no sale" ($r.Codigo -eq 409 -and [IO.File]::ReadAllText($peticiones) -eq '') $r.Texto
        Parar-CopiaEnVivo -Copia $copia; $copia = $null
    }
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    if ($ollama -and -not $ollama.HasExited) { Stop-Process -Id $ollama.Id -Force }
    if (Test-Path -LiteralPath $base) { Remove-Item -Recurse -Force -LiteralPath $base -ErrorAction SilentlyContinue }
}
if ($fallos) { Write-Host "$fallos comprobaciones fallan."; exit 1 }
Write-Host 'Todo como se espera.'
