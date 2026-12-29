# Copyright: Antonio Alcazar Ruiz 2026
# Datos de la revista Lupa, numeros 24 a 27, sobre una copia aislada (puerto 8216; nunca el 8080):
#  - secretos.txt: la herramienta secretos sobre una tienda inventada, con claves inventadas;
#  - usos.txt: find_usages de una rutina que nadie llama;
#  - camino.txt: la cadena de uses mas corta entre dos unidades de src;
#  - recetas.png: el editor de recetas con una plantilla; receta-no.txt: lo que contesta el servidor a una pieza que escribe;
#  - pendiente.txt: con McpTiempoMaximoSeg=1, una herramienta lenta contesta con un numero y su resultado se recoge despues;
# Para la copia y borra lo temporal al acabar. ASCII a proposito: PowerShell 5.1 lee mal el UTF-8 sin BOM.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\generar-capturas-revista-24-27.ps1 -Salida <carpeta>
param([Parameter(Mandatory = $true)][string]$Salida, [string]$Ejecutable = '', [int]$Puerto = 8216)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$base = Join-Path $env:TEMP ('miguguel-revista-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $base, $Salida | Out-Null
$copia = $null
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") |
    Where-Object { Test-Path $_ } | Select-Object -First 1
function Guarda([string]$Nombre, [string]$Texto) {
    [IO.File]::WriteAllText((Join-Path $Salida "$Nombre.txt"), $Texto, (New-Object Text.UTF8Encoding($false)))
    "OK    $Nombre"
}
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'MiGuguel') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('Idioma=es', 'McpTiempoMaximoSeg=1')
    $tienda = Join-Path $copia.Codigo 'tienda'
    New-Item -ItemType Directory -Path $tienda | Out-Null
    [IO.File]::WriteAllText("$tienda\Tienda.Cobros.pas", @'
unit Tienda.Cobros;
interface
function CalcularTotal(const ABase: Currency): Currency;
procedure ImprimirCartel;
implementation
const
  Password = 'esto-es-inventado-1';
  ApiKey: string = 'INVENTADA-0000-0000';
  Pin = '1234';
function CalcularTotal(const ABase: Currency): Currency;
begin
  Result := ABase * 1.21;
end;
procedure ImprimirCartel;
begin
  // Nadie llama a esta rutina.
end;
end.
'@)
    [IO.File]::WriteAllText("$tienda\Tienda.Caja.pas", @'
unit Tienda.Caja;
interface
uses Tienda.Cobros;
procedure Cobrar;
implementation
procedure Cobrar;
begin
  Writeln(CalcularTotal(100));
end;
end.
'@)
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre tienda -Raiz $tienda -Extensiones 'pas'
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre fuente -Raiz (Join-Path $proyecto 'src') -Extensiones 'pas'
    Guarda 'secretos' (Llamar-Mcp -Copia $copia -Herramienta 'secretos' -Argumentos @{ root = 'tienda' })
    Guarda 'usos' ((Llamar-Mcp -Copia $copia -Herramienta 'find_usages' -Argumentos @{ root = 'tienda'; name = 'ImprimirCartel' }) + "`n====`n" +
        (Llamar-Mcp -Copia $copia -Herramienta 'find_usages' -Argumentos @{ root = 'tienda'; name = 'CalcularTotal' }))
    $caminos = foreach ($par in @('MiGuguel.Web.Mcp', 'MiGuguel.Nucleo.Proteccion'), @('MiGuguel.Parsers.Pascal', 'MiGuguel.Parsers.Pascal.Lexer'), @('MiGuguel.Web.Servidor', 'MiGuguel.Parsers.Pascal.Lexer'), @('MiGuguel.Web.Mcp', 'MiGuguel.Parsers.Pascal.Lexer'), @('MiGuguel.Parsers.Pascal.Lexer', 'MiGuguel.Web.Mcp')) {
        Llamar-Mcp -Copia $copia -Herramienta 'camino' -Argumentos @{ root = 'fuente'; from = $par[0]; to = $par[1] }
    }
    Guarda 'camino' ($caminos -join "`n====`n")
    $png = Join-Path $Salida 'recetas.png'
    Start-Process -FilePath $edge -Wait -ArgumentList @('--headless', '--disable-gpu', '--hide-scrollbars', '--no-first-run',
        "--user-data-dir=$base\edge", '--virtual-time-budget=6000', '--window-size=1200,1000', "--screenshot=$png",
        "http://127.0.0.1:$Puerto/recetas/editar?plantilla=seguridad")
    if (Test-Path $png) { 'OK    recetas' } else { 'FALLO recetas' }
    $malas = foreach ($d in '{"pasos":[{"herramienta":"reindexar_trabajo","argumentos":{}}]}', '{"pasos":[{"herramienta":"secretos","argumentos":{"inventado":"1"}}]}') {
        try {
            $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -Method Post -Uri "http://127.0.0.1:$Puerto/recetas/guardar" -Body @{ id = '0'; version = '0'; nombre = 'Prueba'; descripcion = ''; definicion = $d }
            "$($r.StatusCode) $($r.Content)"
        } catch { $l = New-Object IO.StreamReader($_.Exception.Response.GetResponseStream(), [Text.Encoding]::UTF8); "$([int]$_.Exception.Response.StatusCode) " + $l.ReadToEnd() }
    }
    Guarda 'receta-no' ($malas -join "`n====`n")
    $texto = ''
    foreach ($h in 'auditoria_completa', 'analizar_hallazgos', 'muertas_confianza', 'informe_revision', 'copias_entre_proyectos') {
        $r = Llamar-Mcp -Copia $copia -Herramienta $h -Argumentos @{ root = 'fuente' }
        $texto += "[$h] " + $r.Substring(0, [Math]::Min(600, $r.Length)) + "`n====`n"
        if ($r -match 'resultado_pendiente' -and $r -match 'id=(\d+)') {
            $id = $Matches[1]
            foreach ($espera in 0, 12, 1) {
                Start-Sleep -Seconds $espera
                $r = Llamar-Mcp -Copia $copia -Herramienta 'resultado_pendiente' -Argumentos @{ id = $id }
                $texto += "== tras $espera s: " + $r.Substring(0, [Math]::Min(400, $r.Length)) + "`n"
            }
            break
        }
    }
    Guarda 'pendiente' $texto
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Start-Sleep -Milliseconds 500
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
