# Copyright: Antonio Alcazar Ruiz 2026
# El proyecto Delphi de ejemplo, pequeño y siempre igual, con el que se prueban las herramientas MCP. Lo usan
# tools\comprobar-mcp.ps1 y tools\respuestas-mcp-copias.ps1. No hace nada por sí solo: se carga con
#   . (Join-Path $PSScriptRoot 'proyecto-ejemplo.ps1')
# y ofrece Nuevo-ProyectoEjemplo -Carpeta <carpeta que no existe>.
# Cambiarlo cambia lo que esperan las dos pruebas: mejor añadir en la prueba lo que haga falta que tocarlo aquí.

function Nuevo-ProyectoEjemplo {
param([Parameter(Mandatory = $true)][string]$Carpeta)
$utf8 = New-Object System.Text.UTF8Encoding($true)
# Proyecto de ejemplo: un ciclo entre dos unidades, una rutina sin usos, un except vacío, un bloque comentado, una cadena
# antigua, constantes repetidas, sangría mezclada, un formulario con un evento sin código, una prueba DUnitX y un CSV.
$archivos = [ordered]@{
    'app\Prueba.dpr' = @"
program Prueba;

uses
  UPrincipal in 'UPrincipal.pas',
  UCalculos in '..\lib\UCalculos.pas';

begin
  TPrincipal.Ejecutar;
end.
"@
    'app\UPrincipal.pas' = @"
unit UPrincipal;

interface

type
  TPrincipal = class
  public
    class procedure Ejecutar;
  end;

implementation

uses
  UCalculos, UCicloA;

class procedure TPrincipal.Ejecutar;
var
  LCalculadora: TCalculadora;
begin
  LCalculadora := TCalculadora.Create;
  try
    Writeln(LCalculadora.Calcular(2, 3));
    Writeln(Doble(4));
  finally
    LCalculadora.Free;
  end;
end;

end.
"@
    'lib\UCalculos.pas' = @"
unit UCalculos;

interface

type
  TCalculadora = class
  public
    function Calcular(A, B: Integer): Integer;
    function Restar(A, B: Integer): Integer;
  end;

function SinUso(const ATexto: AnsiString): Integer;

implementation

uses
  System.SysUtils;

function TCalculadora.Calcular(A, B: Integer): Integer;
begin
  Result := A + B;
  if Result > 1000 then
    Result := 1000;
end;

function TCalculadora.Restar(A, B: Integer): Integer;
begin
  try
    Result := A - B;
  except
  end;
  if Result > 1000 then
    Result := 1000;
end;

function SinUso(const ATexto: AnsiString): Integer;
begin
  Result := Length(ATexto) + 1000;
  { if Result > 0 then
      Result := Result * 2;
    Writeln(Result); }
end;

end.
"@
    'lib\UCicloA.pas' = @"
unit UCicloA;

interface

function Doble(A: Integer): Integer;

implementation

uses
  UCicloB;

function Doble(A: Integer): Integer;
begin
	if A > 0 then
    Result := Triple(A) - A
  else
    Result := 0;
end;

end.
"@
    'lib\UCicloB.pas' = @"
unit UCicloB;

interface

function Triple(A: Integer): Integer;

implementation

uses
  UCicloA;

function Triple(A: Integer): Integer;
begin
  Result := A * 3;
end;

end.
"@
    'app\UFormulario.pas' = @"
unit UFormulario;

interface

uses
  Vcl.Forms, Vcl.StdCtrls;

type
  TFormulario = class(TForm)
    Boton: TButton;
    procedure BotonClick(Sender: TObject);
  end;

implementation

{`$R *.dfm}

procedure TFormulario.BotonClick(Sender: TObject);
begin
  Caption := 'Pulsado';
end;

end.
"@
    'app\UFormulario.dfm' = @"
object Formulario: TFormulario
  Caption = 'Formulario'
  object Boton: TButton
    Caption = 'Pulsar'
    OnClick = BotonClick
    OnDblClick = BotonDobleClick
  end
end
"@
    'tests\TestCalculos.pas' = @"
unit TestCalculos;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsCalculos = class
  public
    [Test] procedure SumaDosNumeros;
  end;

implementation

uses
  UCalculos;

procedure TTestsCalculos.SumaDosNumeros;
var
  LCalculadora: TCalculadora;
begin
  LCalculadora := TCalculadora.Create;
  try
    Assert.AreEqual(5, LCalculadora.Calcular(2, 3));
  finally
    LCalculadora.Free;
  end;
end;

end.
"@
    'datos\clientes.csv' = "id;nombre;ciudad`r`n1;Ana;Madrid`r`n2;Luis;Sevilla`r`n"
}
foreach ($k in $archivos.Keys) {
    $ruta = Join-Path $Carpeta $k
    New-Item -ItemType Directory -Force (Split-Path -Parent $ruta) | Out-Null
    [System.IO.File]::WriteAllText($ruta, ($archivos[$k] -replace "`r?`n", "`r`n"), $utf8)
}

# Un repositorio con un commit y un cambio sin commit, para las herramientas de cambios (diff_semantico, cobertura_de_cambio...).
# Autor genérico: nada del usuario sale en el ejemplo.
$git = @('-C', $Carpeta, '-c', 'user.name=Prueba', '-c', 'user.email=prueba@ejemplo.invalid', '-c', 'core.autocrlf=false')
& git @git init -q
& git @git add -A
& git @git commit -q -m 'Ejemplo'
$calculos = Join-Path $Carpeta 'lib\UCalculos.pas'
$texto = [System.IO.File]::ReadAllText($calculos) -replace 'Result := A \+ B;', "Result := A + B;`r`n  if Result < 0 then`r`n    Result := 0;"
[System.IO.File]::WriteAllText($calculos, $texto, $utf8)
}
