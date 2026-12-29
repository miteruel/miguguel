// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Ejemplo;

interface

type
  /// <summary>
  /// «Buscar por ejemplo»: de un trozo de código pegado saca los identificadores que mejor lo distinguen, para
  /// buscar los archivos que usan los mismos nombres.
  /// </summary>
  TEjemplo = class sealed
  public
    /// <summary>
    /// Identificadores distintivos del código, como mucho AMax, sin repetidos (sin distinguir mayúsculas). Se descartan
    /// las palabras reservadas, los nombres de menos de 4 letras y los nombres corrientes de Delphi (Result, Create,
    /// Free, Sender...), que no dicen nada. Se prefieren los más largos, que suelen ser más específicos.
    /// </summary>
    class function Identificadores(const ACodigo: string; AMax: Integer = 8): TArray<string>; static;
    /// <summary>Consulta de palabras clave: «uno OR dos OR tres». Vacía si no hay identificadores.</summary>
    class function ConsultaPalabras(const AIdentificadores: TArray<string>): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Parsers.Pascal.Lexer;

const
  MinLongitud = 4;
  Comunes: array[0..39] of string = ('result', 'self', 'string', 'integer', 'boolean', 'create', 'destroy', 'free',
    'freeandnil', 'sender', 'tobject', 'exception', 'true', 'false', 'length', 'count', 'index', 'value', 'text',
    'name', 'items', 'nil', 'inc', 'dec', 'format', 'inttostr', 'strtoint', 'trim', 'copy', 'pos', 'high', 'low',
    'writeln', 'readln', 'var', 'class', 'procedure', 'function', 'override', 'virtual');

type
  TCandidato = record
    Nombre: string;
    Orden: Integer;
  end;

class function TEjemplo.Identificadores(const ACodigo: string; AMax: Integer): TArray<string>;
var
  LVistos: TDictionary<string, Boolean>;
  LCandidatos: TList<TCandidato>;
  LCandidato: TCandidato;
  LToken: TToken;
  LMinusculas: string;
  I: Integer;
begin
  Result := nil;
  if AMax < 1 then
    Exit;
  LVistos := TDictionary<string, Boolean>.Create;
  LCandidatos := TList<TCandidato>.Create;
  try
    for LToken in TLexerPascal.Tokenizar(ACodigo) do
    begin
      if LToken.Tipo <> ttIdentificador then
        Continue;
      LMinusculas := LowerCase(LToken.Texto);
      if LMinusculas.StartsWith('&') then
        LMinusculas := Copy(LMinusculas, 2, MaxInt);
      if (Length(LMinusculas) < MinLongitud) or MatchStr(LMinusculas, Comunes) or LVistos.ContainsKey(LMinusculas) then
        Continue;
      LVistos.Add(LMinusculas, True);
      LCandidato.Nombre := LToken.Texto;
      LCandidato.Orden := Integer(LCandidatos.Count);
      LCandidatos.Add(LCandidato);
    end;

    // Los más largos primero; a igual longitud, el que aparece antes.
    LCandidatos.Sort(TComparer<TCandidato>.Construct(
      function(const A, B: TCandidato): Integer
      begin
        Result := Length(B.Nombre) - Length(A.Nombre);
        if Result = 0 then
          Result := A.Orden - B.Orden;
      end));
    if LCandidatos.Count > AMax then
      LCandidatos.DeleteRange(AMax, LCandidatos.Count - AMax);
    SetLength(Result, LCandidatos.Count);
    for I := 0 to Integer(LCandidatos.Count) - 1 do
      Result[I] := LCandidatos[I].Nombre;
  finally
    LCandidatos.Free;
    LVistos.Free;
  end;
end;

class function TEjemplo.ConsultaPalabras(const AIdentificadores: TArray<string>): string;
begin
  Result := string.Join(' OR ', AIdentificadores);
end;

end.
