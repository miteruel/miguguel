// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Registro;

interface

uses
  System.Generics.Collections,
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// Asocia cada extensión con su analizador. Las extensiones sin analizador propio usan el genérico.
  /// Para añadir un lenguaje nuevo: crear su unit y registrarlo en CrearRegistroPorDefecto.
  /// </summary>
  TRegistroAnalizadores = class
  strict private
    FAnalizadores: TDictionary<string, IAnalizadorArchivo>;
    FGenerico: IAnalizadorArchivo;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Registrar(const AAnalizador: IAnalizadorArchivo);
    function TieneAnalizador(const AExtension: string): Boolean;
    function Obtener(const AExtension: string): IAnalizadorArchivo;
  end;

/// <summary>Registro con los analizadores incluidos (Pascal y formularios .dfm/.fmx).</summary>
function CrearRegistroPorDefecto: TRegistroAnalizadores;

implementation

uses
  System.SysUtils,
  MiGuguel.Parsers.ActionScript,
  MiGuguel.Parsers.CSharp,
  MiGuguel.Parsers.Formulario,
  MiGuguel.Parsers.JavaScript,
  MiGuguel.Parsers.Mxml,
  MiGuguel.Parsers.Pascal,
  MiGuguel.Parsers.Proyecto,
  MiGuguel.Parsers.Python,
  MiGuguel.Parsers.Texto;

function CrearRegistroPorDefecto: TRegistroAnalizadores;
begin
  Result := TRegistroAnalizadores.Create;
  Result.Registrar(TAnalizadorPascal.Create);
  Result.Registrar(TAnalizadorFormulario.Create);
  Result.Registrar(TAnalizadorProyecto.Create);
  Result.Registrar(TAnalizadorPython.Create);
  Result.Registrar(TAnalizadorJavaScript.Create);
  Result.Registrar(TAnalizadorCSharp.Create);
  Result.Registrar(TAnalizadorActionScript.Create);
  Result.Registrar(TAnalizadorMxml.Create);
end;

constructor TRegistroAnalizadores.Create;
begin
  inherited Create;
  FAnalizadores := TDictionary<string, IAnalizadorArchivo>.Create;
  FGenerico := TAnalizadorTextoPlano.Create;
end;

destructor TRegistroAnalizadores.Destroy;
begin
  FAnalizadores.Free;
  inherited;
end;

procedure TRegistroAnalizadores.Registrar(const AAnalizador: IAnalizadorArchivo);
var
  LExtension: string;
begin
  for LExtension in AAnalizador.Extensiones do
    FAnalizadores.AddOrSetValue(LowerCase(LExtension), AAnalizador);
end;

function TRegistroAnalizadores.TieneAnalizador(const AExtension: string): Boolean;
begin
  Result := FAnalizadores.ContainsKey(LowerCase(AExtension));
end;

function TRegistroAnalizadores.Obtener(const AExtension: string): IAnalizadorArchivo;
begin
  if not FAnalizadores.TryGetValue(LowerCase(AExtension), Result) then
    Result := FGenerico;
end;

end.
