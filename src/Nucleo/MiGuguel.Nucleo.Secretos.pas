// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Secretos;

// Detector de secretos (claves de API, claves de AWS, asignaciones de contraseñas) para una línea de texto. Lo usan la
// publicación de repositorios y la búsqueda de secretos en un trabajo indexado. No toca la base ni los archivos: solo
// mira la línea. Nunca devuelve el valor de la clave. Es una heurística: puede dar falsos positivos.

interface

type
  TSecretos = class sealed
  public
    /// <summary>True si la línea parece contener un secreto. ATipo describe qué se ha encontrado.</summary>
    class function Linea(const ALinea: string; out ATipo: string): Boolean; static;
  end;

/// <summary>El texto sin caracteres no ASCII: así un acento no rompe la búsqueda de patrones.</summary>
function SoloAscii(const ATexto: string): string;

implementation

uses
  System.RegularExpressions,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

const
  // La tercera se mira sobre SoloAscii, que deja «contraseña» en «contrase a». «clave» a secas no cuenta: casi siempre es la
  // clave de un ajuste o de un diccionario. Tras un := (Delphi) el valor va entre comillas; sin ellas es otra variable.
  Patrones: array[0..2] of string = (
    'sk-[A-Za-z0-9_\-]{20,}',
    'AKIA[0-9A-Z]{16}',
    '(?i)(api[_-]?key|secret|password|passwd|token|contrase[ n]a|clave[_-]?(api|secreta|privada))' +
      '\s*(:=\s*["'']|[=:]\s*["'']?)[A-Za-z0-9_\-\.]{12,}');

/// <summary>Qué se ha encontrado con el patrón J, para enseñarlo.</summary>
function TipoDe(J: Integer): string;
begin
  case J of
    0: Result := Tr('clave de API tipo sk-');
    1: Result := Tr('clave de AWS');
  else
    Result := Tr('asignación de clave o contraseña');
  end;
end;

function SoloAscii(const ATexto: string): string;
var
  I: Integer;
begin
  Result := ATexto;
  for I := 1 to Length(Result) do
    if Ord(Result[I]) > 127 then
      Result[I] := ' ';
end;

class function TSecretos.Linea(const ALinea: string; out ATipo: string): Boolean;
var
  J: Integer;
begin
  ATipo := '';
  Result := False;
  for J := Low(Patrones) to High(Patrones) do
    if TRegEx.IsMatch(SoloAscii(ALinea), Patrones[J]) then
    begin
      ATipo := TipoDe(J);
      Exit(True);
    end;
end;

end.
