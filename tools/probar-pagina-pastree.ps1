# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de la pagina /pastree con el pastree-mcp de verdad, sobre una copia aislada (puerto 8164 por defecto;
# nunca el 8080). Monta en una carpeta temporal nueva un trabajo sin .dproj en la raiz y con dos proyectos en subcarpetas
# que se llaman igual:
#   cliente\Cliente.dproj  con uno.pas (TCalculo.Sumar), dos.pas (Usar llama a TCalculo.Sumar) y ficha.pas/.dfm
#   otro\Cliente.dproj     con tres.pas
# Comprueba:
#  - GET /pastree ensena el formulario y la tarjeta de pastree de /estado enlaza a /pastree.
#  - referencias con proyecto=cliente\Cliente.dproj: tabla con dos.pas enlazado al visor (/archivo/ver?id=).
#  - el mismo nombre suelto (Cliente.dproj) es ambiguo: no lanza pastree y pide la ruta relativa.
#  - sin proyecto: el grupo de todo el trabajo tambien encuentra la llamada.
#  - llamadores con profundidad 2 nombra Usar; llamados e impacto responden sin error.
#  - el plan de renombrado no cambia ningun archivo.
#  - formulario de TFicha: senala OnCreate, que apunta a un metodo que no existe, y enlaza el .dfm al visor.
#  - que se recompila: sin simbolo, uno.pas arrastra a dos.pas; con TCalculo, sale dos.pas.
# Sale con 0 si todo sale como se espera y con 1 si no. Deja la copia parada y borra la carpeta temporal.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-pagina-pastree.ps1 -Ejecutable <MiGuguel.exe>
#        [-Pastree <pastree-mcp.exe>] [-Puerto 8164] [-Salida <carpeta para guardar el HTML>]
# Por defecto, el MiGuguel.exe del proyecto (solo se copia: el servidor en marcha no se toca) y terceros\pastree-mcp.exe.
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [string]$Pastree = '',
    [int]$Puerto = 8164,
    [string]$Salida = ''
)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $raiz 'MiGuguel.exe' }
if (-not $Pastree) { $Pastree = Join-Path $raiz 'terceros\pastree-mcp.exe' }
if (-not (Test-Path -LiteralPath $Pastree)) { throw "No existe el ejecutable de pastree: $Pastree" }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-pagina-pastree-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$proyecto = Join-Path $base 'proyecto'
$sinBom = New-Object System.Text.UTF8Encoding($false)
function Escribir([string]$Relativa, [string[]]$Lineas) {
    $ruta = Join-Path $proyecto $Relativa
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ruta) | Out-Null
    [IO.File]::WriteAllText($ruta, ($Lineas -join "`r`n"), $sinBom)
}
function Dproj([string[]]$Unidades) {
    $refs = ($Unidades | ForEach-Object { "    <DCCReference Include=`"$_`"/>" }) -join "`r`n"
    return @('<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">', '  <PropertyGroup>',
        '    <MainSource>Cliente.dpr</MainSource>', '    <ProjectVersion>20.1</ProjectVersion>', '    <FrameworkType>None</FrameworkType>',
        '    <Config Condition="''$(Config)''==''''">Debug</Config>', '    <Platform Condition="''$(Platform)''==''''">Win64</Platform>',
        '  </PropertyGroup>', '  <ItemGroup>', '    <DelphiCompile Include="$(MainSource)"><MainSource>MainSource</MainSource></DelphiCompile>',
        $refs, '  </ItemGroup>', '</Project>')
}
Escribir 'cliente\uno.pas' @('unit uno;', '', 'interface', '', 'type', '  TCalculo = class', '  public',
    '    class function Sumar(A, B: Integer): Integer; static;', '  end;', '', 'implementation', '',
    'class function TCalculo.Sumar(A, B: Integer): Integer;', 'begin', '  Result := A + B;', 'end;', '', 'end.')
Escribir 'cliente\dos.pas' @('unit dos;', '', 'interface', '', 'procedure Usar;', '', 'implementation', '', 'uses uno;', '',
    'procedure Usar;', 'begin', '  TCalculo.Sumar(1, 2);', 'end;', '', 'end.')
Escribir 'cliente\Cliente.dpr' @('program Cliente;', '', 'uses', "  uno in 'uno.pas',", "  dos in 'dos.pas',", "  ficha in 'ficha.pas' {Ficha};", '', 'begin', '  Usar;', 'end.')
Escribir 'cliente\Cliente.dproj' (Dproj @('uno.pas', 'dos.pas', 'ficha.pas'))
Escribir 'cliente\ficha.pas' @('unit ficha;', '', 'interface', '', 'uses System.Classes, Vcl.Forms, Vcl.StdCtrls;', '', 'type',
    '  TFicha = class(TForm)', '    Boton: TButton;', '    procedure BotonClick(Sender: TObject);', '  end;', '', 'implementation', '',
    '{$R *.dfm}', '', 'procedure TFicha.BotonClick(Sender: TObject);', 'begin', 'end;', '', 'end.')
Escribir 'cliente\ficha.dfm' @('object Ficha: TFicha', '  OnCreate = NoExiste', '  object Boton: TButton', '    OnClick = BotonClick', '  end', 'end')
Escribir 'otro\tres.pas' @('unit tres;', '', 'interface', '', 'procedure Nada;', '', 'implementation', '', 'procedure Nada;',
    'begin', 'end;', '', 'end.')
Escribir 'otro\Cliente.dpr' @('program Cliente;', '', 'uses', "  tres in 'tres.pas';", '', 'begin', '  Nada;', 'end.')
Escribir 'otro\Cliente.dproj' (Dproj @('tres.pas'))

function Huella {
    return (Get-ChildItem -LiteralPath $proyecto -Recurse -File -Include *.pas, *.dfm, *.dpr, *.dproj |
        Sort-Object FullName | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }) -join ','
}

$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Texto([string]$Html) {
    $t = [regex]::Replace($Html, '<[^>]+>', ' ')
    $t = [regex]::Replace($t, '\s+', ' ')
    if ($t.Length -gt 400) { $t = $t.Substring(0, 400) + '...' }
    return $t
}

$copia = $null
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @(
        'PastreeActivo=1', "PastreeExe=$Pastree", 'PastreeTrabajos=prueba')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'prueba' -Raiz $proyecto -Extensiones 'pas,dpr,dfm'
    $url = "http://127.0.0.1:$Puerto"
    $guardadas = 0
    function Pedir([string]$Nombre, [hashtable]$Campos) {
        # Un rechazo (400) trae la pagina con el aviso: se lee el cuerpo tambien entonces, y el codigo queda en $script:Codigo.
        try {
            if ($Campos) {
                $cuerpo = ($Campos.GetEnumerator() | ForEach-Object { $_.Key + '=' + [uri]::EscapeDataString($_.Value) }) -join '&'
                $r = Invoke-WebRequest -Uri "$url/pastree/consultar" -Method Post -Body $cuerpo -ContentType 'application/x-www-form-urlencoded' `
                    -UseBasicParsing -TimeoutSec 180
            } else {
                $r = Invoke-WebRequest -Uri "$url$Nombre" -UseBasicParsing -TimeoutSec 60
            }
            $script:Codigo = [int]$r.StatusCode
            $html = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
        } catch [System.Net.WebException] {
            if (-not $_.Exception.Response) { throw }
            $script:Codigo = [int]$_.Exception.Response.StatusCode
            # Windows PowerShell 5.1 ya ha leido el cuerpo del error: esta en ErrorDetails, no en la respuesta.
            $html = if ($_.ErrorDetails) { $_.ErrorDetails.Message } else { '' }
        }
        if ($Salida) {
            New-Item -ItemType Directory -Force -Path $Salida | Out-Null
            $script:guardadas++
            [IO.File]::WriteAllText((Join-Path $Salida ('{0:D2}-{1}.html' -f $script:guardadas, ($Nombre -replace '[^A-Za-z0-9]+', '-'))), $html, $sinBom)
        }
        return $html
    }

    $pagina = Pedir '/pastree' $null
    Comprobar 'GET /pastree ensena el formulario' ($pagina -match '/pastree/consultar' -and $pagina -match 'name="simbolo"') (Texto $pagina)
    $estado = Pedir '/estado' $null
    Comprobar '/estado enlaza a /pastree' ($estado -match 'href="/pastree"')

    $antes = Huella
    $h = Pedir 'referencias' @{ trabajo = 'prueba'; consulta = 'referencias'; simbolo = 'TCalculo.Sumar'; proyecto = 'cliente\Cliente.dproj' }
    Comprobar 'referencias con ruta relativa: dos.pas enlazado al visor' ($script:Codigo -eq 200 -and $h -match 'dos\.pas' -and $h -match '/archivo/ver\?id=\d+&amp;linea=13') (Texto $h)

    $h = Pedir 'ambiguo' @{ trabajo = 'prueba'; consulta = 'referencias'; simbolo = 'TCalculo.Sumar'; proyecto = 'Cliente.dproj' }
    Comprobar 'nombre suelto repetido: 400 y pide la ruta relativa' ($script:Codigo -eq 400 -and $h -match 'uno de los del trabajo' -and $h -notmatch '/archivo/ver\?id=') (Texto $h)

    $h = Pedir 'sin-proyecto' @{ trabajo = 'prueba'; consulta = 'referencias'; simbolo = 'TCalculo.Sumar' }
    Comprobar 'sin proyecto: el grupo del trabajo encuentra la llamada' ($script:Codigo -eq 200 -and $h -match 'dos\.pas' -and $h -match '/archivo/ver\?id=') (Texto $h)

    $h = Pedir 'llamadores' @{ trabajo = 'prueba'; consulta = 'llamadores'; simbolo = 'TCalculo.Sumar'; profundidad = '2'; proyecto = 'cliente\Cliente.dproj' }
    Comprobar 'llamadores con profundidad 2 nombra Usar' ($script:Codigo -eq 200 -and $h -cmatch '\bUsar\b') (Texto $h)

    $h = Pedir 'llamados' @{ trabajo = 'prueba'; consulta = 'llamados'; simbolo = 'dos.Usar'; proyecto = 'cliente\Cliente.dproj' }
    Comprobar 'llamados de Usar nombra Sumar' ($script:Codigo -eq 200 -and $h -cmatch '\bSumar\b') (Texto $h)

    $h = Pedir 'impacto' @{ trabajo = 'prueba'; consulta = 'impacto'; simbolo = 'TCalculo.Sumar'; profundidad = '2'; proyecto = 'cliente\Cliente.dproj' }
    Comprobar 'impacto nombra Usar' ($script:Codigo -eq 200 -and $h -cmatch '\bUsar\b') (Texto $h)

    $h = Pedir 'renombrado' @{ trabajo = 'prueba'; consulta = 'renombrado'; simbolo = 'TCalculo.Sumar'; nuevo = 'Anadir'; proyecto = 'cliente\Cliente.dproj' }
    Comprobar 'el plan de renombrado nombra dos.pas' ($script:Codigo -eq 200 -and $h -match 'dos\.pas') (Texto $h)

    $h = Pedir 'formulario' @{ trabajo = 'prueba'; consulta = 'formulario'; simbolo = 'TFicha'; proyecto = 'cliente\Cliente.dproj' }
    Comprobar 'formulario: senala el evento sin metodo' ($script:Codigo -eq 200 -and $h -match '<li><code>Ficha\.OnCreate</code>' -and $h -match 'NoExiste') (Texto $h)
    Comprobar 'formulario: el .dfm enlaza al visor y BotonClick sale como bueno' ($h -match '/archivo/ver\?id=\d+&amp;linea=4' -and $h -match '<code>TFicha\.BotonClick</code></td>') (Texto $h)

    $h = Pedir 'recompila' @{ trabajo = 'prueba'; consulta = 'recompila'; simbolo = ''; proyecto = 'cliente\Cliente.dproj' }
    Comprobar 'que se recompila sin simbolo: uno.pas arrastra una unidad' ($script:Codigo -eq 200 -and $h -match 'uno\.pas</a></code></td><td>1</td>') (Texto $h)
    $h = Pedir 'recompila-simbolo' @{ trabajo = 'prueba'; consulta = 'recompila'; simbolo = 'TCalculo'; proyecto = 'cliente\Cliente.dproj' }
    Comprobar 'que se recompila al cambiar TCalculo: dos.pas' ($script:Codigo -eq 200 -and $h -match 'dos\.pas</a></code></td><td><code>TCalculo') (Texto $h)
    Comprobar 'ninguna consulta cambia ningun archivo' ((Huella) -eq $antes)
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
