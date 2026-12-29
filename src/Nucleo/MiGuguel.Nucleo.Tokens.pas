// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Tokens;

interface

type
  /// <summary>Los tokens que gastó un modelo, como los cuenta su API.</summary>
  TTokensModelo = record
    Modelo: string;
    /// <summary>Entrada que no pasó por la caché.</summary>
    Entrada: Int64;
    /// <summary>Entrada guardada en la caché de 5 minutos y en la de una hora: cada una tiene su precio.</summary>
    Escritura5m: Int64;
    Escritura1h: Int64;
    /// <summary>Entrada leída de la caché.</summary>
    Lectura: Int64;
    Salida: Int64;
    function EntradaTotal: Int64;
  end;

  /// <summary>Dólares por millón de tokens.</summary>
  TPrecioModelo = record
    Modelo: string;
    Entrada: Double;
    Escritura5m: Double;
    Escritura1h: Double;
    Lectura: Double;
    Salida: Double;
  end;

  /// <summary>
  /// Cuentas con tokens y con los precios de la clave PreciosTokens. MiGuguel no trae precios: cambian, y uno viejo daría un
  /// coste falso sin avisar.
  /// </summary>
  TTokens = class sealed
  public
    /// <summary>AUnos más AOtros, una entrada por modelo.</summary>
    class function Sumar(const AUnos, AOtros: TArray<TTokensModelo>): TArray<TTokensModelo>; static;
    /// <summary>
    /// Lee «modelo=entrada/escritura5m/escritura1h/lectura/salida», separados por comas y con punto decimal. False, con el
    /// trozo que no se entiende en AMal.
    /// </summary>
    class function LeerPrecios(const ATexto: string; out APrecios: TArray<TPrecioModelo>; out AMal: string): Boolean; static;
    /// <summary>False si ese modelo no tiene precio. Vale el nombre exacto o seguido de una fecha (-20260101).</summary>
    class function Coste(const ATokens: TTokensModelo; const APrecios: TArray<TPrecioModelo>; out ADolares: Double): Boolean; static;
    /// <summary>Legible: «692», «12,3 k», «69,1 M».</summary>
    class function EnCorto(ACantidad: Int64): string; static;
  end;

implementation

uses
  System.RegularExpressions,
  System.SysUtils;

const
  Millon = 1000000;

function TTokensModelo.EntradaTotal: Int64;
begin
  Result := Entrada + Escritura5m + Escritura1h + Lectura;
end;

class function TTokens.Sumar(const AUnos, AOtros: TArray<TTokensModelo>): TArray<TTokensModelo>;
var
  LUno: TTokensModelo;
  I: Integer;
begin
  Result := Copy(AUnos);
  for LUno in AOtros do
  begin
    I := Integer(High(Result));
    while (I >= 0) and not SameText(Result[I].Modelo, LUno.Modelo) do
      Dec(I);
    if I < 0 then
      Result := Result + [LUno]
    else
    begin
      Inc(Result[I].Entrada, LUno.Entrada);
      Inc(Result[I].Escritura5m, LUno.Escritura5m);
      Inc(Result[I].Escritura1h, LUno.Escritura1h);
      Inc(Result[I].Lectura, LUno.Lectura);
      Inc(Result[I].Salida, LUno.Salida);
    end;
  end;
end;

class function TTokens.LeerPrecios(const ATexto: string; out APrecios: TArray<TPrecioModelo>; out AMal: string): Boolean;
var
  LTrozo: string;
  LEncontrado: TMatch;
  LPrecio: TPrecioModelo;

  function Numero(AGrupo: Integer): Double;
  begin
    Result := StrToFloat(LEncontrado.Groups[AGrupo].Value, TFormatSettings.Invariant);
  end;

begin
  APrecios := nil;
  AMal := '';
  for LTrozo in ATexto.Split([',']) do
  begin
    if Trim(LTrozo) = '' then
      Continue;
    LEncontrado := TRegEx.Match(Trim(LTrozo), '^([^\s=/]{1,100})\s*=\s*' +
      '(\d{1,6}(?:\.\d{1,6})?)\s*/\s*(\d{1,6}(?:\.\d{1,6})?)\s*/\s*(\d{1,6}(?:\.\d{1,6})?)\s*/\s*' +
      '(\d{1,6}(?:\.\d{1,6})?)\s*/\s*(\d{1,6}(?:\.\d{1,6})?)$');
    if not LEncontrado.Success then
    begin
      AMal := Trim(LTrozo);
      Exit(False);
    end;
    LPrecio.Modelo := LEncontrado.Groups[1].Value;
    LPrecio.Entrada := Numero(2);
    LPrecio.Escritura5m := Numero(3);
    LPrecio.Escritura1h := Numero(4);
    LPrecio.Lectura := Numero(5);
    LPrecio.Salida := Numero(6);
    APrecios := APrecios + [LPrecio];
  end;
  Result := True;
end;

class function TTokens.Coste(const ATokens: TTokensModelo; const APrecios: TArray<TPrecioModelo>; out ADolares: Double): Boolean;
var
  LPrecio: TPrecioModelo;
  LModelo: string;
begin
  // Solo una fecha detrás: «claude-opus-5» no es el precio de «claude-opus-5-6».
  LModelo := TRegEx.Replace(ATokens.Modelo, '-\d{8}$', '');
  for LPrecio in APrecios do
    if SameText(LPrecio.Modelo, ATokens.Modelo) or SameText(LPrecio.Modelo, LModelo) then
    begin
      ADolares := (ATokens.Entrada * LPrecio.Entrada + ATokens.Escritura5m * LPrecio.Escritura5m +
        ATokens.Escritura1h * LPrecio.Escritura1h + ATokens.Lectura * LPrecio.Lectura + ATokens.Salida * LPrecio.Salida) / Millon;
      Exit(True);
    end;
  ADolares := 0;
  Result := False;
end;

class function TTokens.EnCorto(ACantidad: Int64): string;
var
  LFormato: TFormatSettings;
begin
  LFormato := TFormatSettings.Invariant;
  LFormato.DecimalSeparator := ',';
  if ACantidad < 1000 then
    Result := IntToStr(ACantidad)
  else if ACantidad < Millon then
    Result := FormatFloat('0.#', ACantidad / 1000, LFormato) + ' k'
  else
    Result := FormatFloat('0.0', ACantidad / Millon, LFormato) + ' M';
end;

end.
