# Copyright: Antonio Alcazar Ruiz 2026
# Datos de la revista Lupa, numeros 28 a 30, sobre una copia aislada (puerto 8218; nunca el 8080), con una tienda inventada:
#  - contexto-antes.txt y contexto-despues.txt: contexto_inicial sin nada apuntado y tras guardar dos decisiones;
#  - pendientes.txt: cambios_pendientes tras tocar un archivo sin reindexar;
#  - secretos.txt: una clave larga y una corta; usos.txt: la frase de find_usages cuando solo hay un archivo.
# Para la copia y borra lo temporal al acabar. ASCII a proposito: PowerShell 5.1 lee mal el UTF-8 sin BOM.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\generar-capturas-revista-28-30.ps1 -Salida <carpeta>
param([Parameter(Mandatory = $true)][string]$Salida, [string]$Ejecutable = '', [int]$Puerto = 8218)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$base = Join-Path $env:TEMP ('miguguel-revista-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $base, $Salida | Out-Null
$copia = $null
function Guarda([string]$Nombre, [string]$Texto) {
    [IO.File]::WriteAllText((Join-Path $Salida "$Nombre.txt"), $Texto, (New-Object Text.UTF8Encoding($false)))
    "OK    $Nombre"
}
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'MiGuguel') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('Idioma=es')
    $tienda = Join-Path $copia.Codigo 'tienda'
    New-Item -ItemType Directory -Path $tienda | Out-Null
    [IO.File]::WriteAllText("$tienda\Tienda.Cobros.pas", @'
unit Tienda.Cobros;
interface
type
  TCobros = class
    function CalcularTotal(const ABase: Currency): Currency;
  end;
implementation
const
  Password = 'esto-es-inventado-1';
  DbPassword = 'sesamo';
function TCobros.CalcularTotal(const ABase: Currency): Currency;
begin
  Result := ABase * 1.21;
end;
end.
'@)
    [IO.File]::WriteAllText("$tienda\Tienda.Caja.pas", @'
unit Tienda.Caja;
interface
uses Tienda.Cobros;
procedure Cobrar(const ACobros: TCobros);
implementation
procedure Cobrar(const ACobros: TCobros);
begin
  Writeln(ACobros.CalcularTotal(100));
end;
end.
'@)
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre tienda -Raiz $tienda -Extensiones 'pas'
    Guarda 'contexto-antes' (Llamar-Mcp -Copia $copia -Herramienta 'contexto_inicial' -Argumentos @{ root = 'tienda' })
    $r1 = Llamar-Mcp -Copia $copia -Herramienta 'registrar_decision' -Argumentos @{ path = "$tienda\Tienda.Cobros.pas"; author = 'Marta'; text = 'El total se redondea al final, no en cada linea: en cada linea no cuadraba con la factura.' }
    $r2 = Llamar-Mcp -Copia $copia -Herramienta 'registrar_decision' -Argumentos @{ path = "$tienda\Tienda.Caja.pas"; author = 'Marta'; text = 'A medias: falta el descuento. No tocar Cobrar hasta que este su prueba.' }
    Guarda 'contexto-despues' ("$r1`n$r2`n====`n" + (Llamar-Mcp -Copia $copia -Herramienta 'contexto_inicial' -Argumentos @{ root = 'tienda' }))
    [IO.File]::AppendAllText("$tienda\Tienda.Caja.pas", "`r`n// Cambio sin acabar`r`n")
    Guarda 'pendientes' (Llamar-Mcp -Copia $copia -Herramienta 'cambios_pendientes' -Argumentos @{ root = 'tienda' })
    Guarda 'secretos' (Llamar-Mcp -Copia $copia -Herramienta 'secretos' -Argumentos @{ root = 'tienda' })
    Guarda 'usos' (Llamar-Mcp -Copia $copia -Herramienta 'find_usages' -Argumentos @{ root = 'tienda'; name = 'CalcularTotal' })
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Start-Sleep -Milliseconds 500
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
