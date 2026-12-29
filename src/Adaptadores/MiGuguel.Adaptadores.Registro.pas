// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Adaptadores.Registro;

interface

uses
  MiGuguel.Adaptadores.Interfaz;

type
  /// <summary>
  /// Adaptadores de formatos que no son texto, por extensión. Para añadir un formato: implementar IAdaptadorFormato y
  /// registrarlo en la sección initialization de esta unit.
  /// </summary>
  TAdaptadores = class sealed
  public
    /// <summary>Adaptador de la extensión (sin punto), o nil si el formato se trata como texto.</summary>
    class function Obtener(const AExtension: string): IAdaptadorFormato; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Adaptadores.Formatos,
  MiGuguel.Adaptadores.Sqlite;

var
  GAdaptadores: TDictionary<string, IAdaptadorFormato>;

procedure Registrar(const AAdaptador: IAdaptadorFormato);
var
  LExtension: string;
begin
  for LExtension in AAdaptador.Extensiones do
    GAdaptadores.AddOrSetValue(LowerCase(LExtension), AAdaptador);
end;

class function TAdaptadores.Obtener(const AExtension: string): IAdaptadorFormato;
begin
  if not GAdaptadores.TryGetValue(LowerCase(AExtension), Result) then
    Result := nil;
end;

initialization
  GAdaptadores := TDictionary<string, IAdaptadorFormato>.Create;
  Registrar(TAdaptadorCsv.Create);
  Registrar(TAdaptadorDocx.Create);
  Registrar(TAdaptadorXlsx.Create);
  Registrar(TAdaptadorZip.Create);
  Registrar(TAdaptadorSqlite.Create);

finalization
  GAdaptadores.Free;

end.
