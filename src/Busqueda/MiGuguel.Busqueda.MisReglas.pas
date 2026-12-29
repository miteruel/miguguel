// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.MisReglas;

interface

uses
  MiGuguel.Nucleo.MisReglas,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.MisReglas;

type
  TReglaActiva = record
    Guardada: TReglaGuardada;
    Regla: TReglaPersona;
  end;

  /// <summary>Las reglas de la persona que están activas, y qué encargos las cumplen.</summary>
  TMisReglas = class sealed
  public
    /// <summary>Las de código o las de encargos. Una que ya no se entienda se salta: /mis-reglas la enseña con su motivo.</summary>
    class function Activas(ADeEncargos: Boolean): TArray<TReglaActiva>; static;
    /// <summary>
    /// True si el encargo cumple todas las condiciones. AAcaboFallando es lo que dice TAtencion.QuedoFallando. Sin datos de
    /// tokens no se sabe lo que gastó, y la condición no se cumple ni en afirmativo ni en negativo.
    /// </summary>
    class function Cumple(const ARegla: TReglaPersona; const AEncargo: TEncargo; AAcaboFallando: Boolean): Boolean; static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Tokens,
  MiGuguel.Datos.EncargoTokens;

const
  UnMillon = 1000000;

class function TMisReglas.Activas(ADeEncargos: Boolean): TArray<TReglaActiva>;
var
  LGuardada: TReglaGuardada;
  LUna: TReglaActiva;
  LError: string;
begin
  Result := nil;
  for LGuardada in TAlmacenMisReglas.Listar do
    if LGuardada.Activa and TReglasPersona.Leer(LGuardada.Definicion, LUna.Regla, LError) and
      (LUna.Regla.DeEncargos = ADeEncargos) then
    begin
      LUna.Guardada := LGuardada;
      Result := Result + [LUna];
    end;
end;

function TocoRuta(AEncargoId: Integer; const ATexto: string): Boolean;
var
  LArchivo: TArchivoEncargo;
begin
  for LArchivo in TEncargos.Archivos(AEncargoId) do
    if ContainsText(LArchivo.Ruta.Replace('/', '\'), ATexto.Replace('/', '\')) then
      Exit(True);
  Result := False;
end;

/// <summary>False si no se sabe.</summary>
function TokensDe(AEncargoId: Integer; out ATokens: Int64): Boolean;
var
  LUno: TTokensModelo;
  LTodos: TArray<TTokensModelo>;
begin
  ATokens := 0;
  LTodos := TEncargoTokens.DeEncargo(AEncargoId);
  for LUno in LTodos do
    ATokens := ATokens + LUno.EntradaTotal + LUno.Salida;
  Result := Length(LTodos) > 0;
end;

class function TMisReglas.Cumple(const ARegla: TReglaPersona; const AEncargo: TEncargo; AAcaboFallando: Boolean): Boolean;
var
  LCondicion: TCondicionRegla;
  LSi: Boolean;
  LTokens: Int64;
begin
  Result := False;
  if not ARegla.DeEncargos or ((ARegla.Trabajo <> '') and
    not MatchText(ARegla.Trabajo, AEncargo.Trabajos.Replace(#13, '').Split([#10]))) then
    Exit;
  for LCondicion in ARegla.Condiciones do
  begin
    if LCondicion.Tipo = TReglasPersona.Fallo then
      LSi := AAcaboFallando
    else if LCondicion.Tipo = TReglasPersona.Archivos then
      LSi := AEncargo.TotalArchivos > StrToInt(LCondicion.Valor)
    else if LCondicion.Tipo = TReglasPersona.Tokens then
    begin
      if not TokensDe(AEncargo.Id, LTokens) then
        Exit;
      LSi := LTokens > StrToInt64(LCondicion.Valor) * UnMillon;
    end
    else if LCondicion.Tipo = TReglasPersona.Toco then
      LSi := TocoRuta(AEncargo.Id, LCondicion.Valor)
    else
      Exit;
    if LSi = LCondicion.No then
      Exit;
  end;
  Result := True;
end;

end.
