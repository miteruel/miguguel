# Copyright: Antonio Alcazar Ruiz 2026
# Comprueba TODAS las herramientas MCP llamándolas de verdad sobre una copia aislada de MiGuguel (puerto 8173 por defecto;
# nunca el 8080) y un proyecto de ejemplo del que se sabe la respuesta. Las que escriben, escriben en la copia y en el ejemplo.
# Los casos están en tools\comprobar-mcp.py. Una herramienta nueva sin caso cuenta como fallo: hay que añadirle uno.
#
# Cada herramienta acaba en uno de estos estados:
#   funciona    hizo su trabajo y la respuesta (o el disco) es la que toca con el ejemplo;
#   solo aviso  no se ha podido probar entera (vista previa, le falta Ollama, pastree, Atlas, una pareja...) y lo dice bien;
#   FALLA       respondió otra cosa, dio un error interno o no respondió;
#   SIN CASO    nadie ha escrito cómo comprobarla.
#
# Uso:  powershell -NoProfile -ExecutionPolicy Bypass -File tools\comprobar-mcp.ps1 [-Ejecutable <MiGuguel.exe>] [-Salida tabla.md]
#       -Detalle enseña también la respuesta de lo que falla. Sale con 0 si no hay fallos ni herramientas sin caso, y con 1 si los hay.
# No necesita red ni modelos. Para la copia y borra lo temporal al acabar.
param(
    [string]$Ejecutable = '',
    [string]$Salida = '',
    [int]$Puerto = 8173,
    [switch]$Detalle
)
$ErrorActionPreference = 'Stop'
if (-not $Ejecutable) { $Ejecutable = Join-Path (Split-Path -Parent $PSScriptRoot) 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
. (Join-Path $PSScriptRoot 'proyecto-ejemplo.ps1')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('comprobar-mcp-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$ejemplo = Join-Path $tmp 'ej'
New-Item -ItemType Directory -Force $tmp | Out-Null

# Defectos a propósito, para que cada detector tenga algo que encontrar. La clave es inventada.
$defectos = @"
unit UDefectos;

interface

const
  Contrasena = 'inventada-Xk29dLq7';

procedure Enredar(A: Integer);
procedure Consultar;

implementation

uses
  UCalculos;

// TODO: ordenar esto. Antes lo hacía TInexistenteDelTodo.Procesar.
procedure Enredar(A: Integer);
begin
  if A > 1 then
  begin
    if A > 2 then
    begin
      if A > 3 then
      begin
        if A > 4 then
        begin
          if A > 5 then
          begin
            if A > 6 then
              Writeln(A);
          end;
        end;
      end;
    end;
  end;
end;

procedure Consultar;
var
  LSql: string;
begin
  LSql := 'SELECT nombre FROM clientes WHERE id = 1';
  Writeln(LSql);
  Enredar(1, 2, 3);
  {
  LSql := 'uno';
  Writeln(LSql);
  Enredar(2);
  Enredar(3);
  }
end;

end.
"@

$fallo = 1
$copia = $null
try {
    Nuevo-ProyectoEjemplo -Carpeta $ejemplo
    [IO.File]::WriteAllText((Join-Path $ejemplo 'lib\UDefectos.pas'), ($defectos -replace "`r?`n", "`r`n"), (New-Object Text.UTF8Encoding $true))
    # En ANSI y con acentos: lo que bom_revisar tiene que ver y bom_corregir arreglar.
    [IO.File]::WriteAllText((Join-Path $ejemplo 'lib\UAnsi.pas'), "unit UAnsi;`r`n`r`ninterface`r`n`r`n// a$([char]0xF1)adido`r`n`r`nimplementation`r`n`r`nend.`r`n", [Text.Encoding]::GetEncoding(1252))
    # Con BuzonTokens=1, como viene de fábrica (la copia lo apaga por defecto).
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $tmp 'copia') -Ejecutable $Ejecutable -Puerto $Puerto -ComprobacionTrabajos 'ej' `
        -ExtraIni @('GuguLlm=1', 'BuzonTokens=1')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'ej' -Raiz $ejemplo -Extensiones 'pas,dpr,dfm,csv'
    $opciones = @('--puerto', $Puerto, '--ejemplo', $ejemplo)
    if ($Salida) { $opciones += @('--salida', $Salida) }
    if ($Detalle) { $opciones += '--detalle' }
    $ErrorActionPreference = 'Continue'
    & python -X utf8 (Join-Path $PSScriptRoot 'comprobar-mcp.py') @opciones
    $fallo = $LASTEXITCODE
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -Recurse -Force -LiteralPath $tmp -ErrorAction SilentlyContinue
}
exit $fallo
