// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.FiltrosExtra;

interface

uses
  System.DateUtils,
  System.SysUtils;

type
  /// <summary>Límites de tamaño en bytes. Minimo = 0 y MaximoExclusivo = 0 significan «sin límite».</summary>
  TRangoTamano = record
    Minimo: Int64;
    MaximoExclusivo: Int64;
  end;

/// <summary>
/// Interpreta el valor de un filtro de fecha (desde: y hasta:) y devuelve el periodo que cubre:
/// AAAA-MM-DD (ese día), AAAA-MM (ese mes completo) o relativa: 7d, 2w, 3m, 1y, que es el día que cae
/// 7 días, 2 semanas, 3 meses o 1 año antes de ANow. AInicio es el primer instante del periodo y AFin
/// el primero después de él. Devuelve False si el valor no es válido. ANow se pasa desde fuera: no se lee el reloj.
/// </summary>
function InterpretarFecha(const AValor: string; ANow: TDateTime; out AInicio, AFin: TDateTime): Boolean;

/// <summary>
/// Interpreta el valor del filtro tam: con operador opcional (&gt;, &gt;=, &lt;, &lt;=, =) y un número con
/// unidad opcional k, m o g (potencias de 1024; sin unidad son bytes). Sin operador equivale a «=».
/// Devuelve False si no es válido, por ejemplo «xyz», «&lt;0», «10x» o «100kb».
/// </summary>
function InterpretarTamano(const AValor: string; out ARango: TRangoTamano): Boolean;

/// <summary>Fecha y hora en el mismo formato que guarda el indexador en archivos.fecha_modificacion.</summary>
function FechaComoTexto(ATiempo: TDateTime): string;

/// <summary>
/// Quita de AQ los filtros AClave:valor. Con ASoloExactas, solo los de fecha exacta AAAA-MM-DD: los relativos
/// (desde:7d) se respetan. Los términos se separan por espacios y se vuelven a unir con uno solo.
/// </summary>
function QuitarFiltroFecha(const AQ, AClave: string; ASoloExactas: Boolean): string;

/// <summary>
/// Pone AClave:AAAA-MM-DD al final de AQ, sustituyendo una fecha exacta anterior de la misma clave. Si AValor no es
/// una fecha AAAA-MM-DD válida, AQ no cambia.
/// </summary>
function PonerFiltroFecha(const AQ, AClave, AValor: string): string;

/// <summary>La fecha exacta AAAA-MM-DD que AQ fija para AClave (la última si hay varias), o vacío si no fija ninguna.</summary>
function FechaExactaEnConsulta(const AQ, AClave: string): string;

implementation

const
  // Mismo formato que TMotorIndexador.FormatearFecha: la comparación de texto solo es correcta si coinciden.
  FormatoFechaBase = 'yyyy-mm-dd hh:nn:ss.zzz';
  // Fechas relativas anteriores a 1900 no sirven para archivos: se consideran inválidas.
  AnioMinimo = 1900;
  MaximoDigitosRelativa = 4;
  MaximoDigitosTamano = 9;

/// <summary>True si el texto no está vacío y solo tiene dígitos 0-9.</summary>
function SoloDigitos(const ATexto: string): Boolean;
var
  I: Integer;
begin
  Result := ATexto <> '';
  for I := 1 to Length(ATexto) do
    if not CharInSet(ATexto[I], ['0'..'9']) then
      Exit(False);
end;

/// <summary>AAAA-MM-DD o AAAA-MM. El periodo es el día o el mes completo.</summary>
function InterpretarAbsoluta(const AValor: string; out AInicio, AFin: TDateTime): Boolean;
var
  LAnio, LMes, LDia: Word;
begin
  Result := False;
  if Length(AValor) = 10 then
  begin
    if (AValor[5] <> '-') or (AValor[8] <> '-') then
      Exit;
    if not (SoloDigitos(AValor.Substring(0, 4)) and SoloDigitos(AValor.Substring(5, 2)) and
      SoloDigitos(AValor.Substring(8, 2))) then
      Exit;
    LAnio := Word(StrToInt(AValor.Substring(0, 4)));
    LMes := Word(StrToInt(AValor.Substring(5, 2)));
    LDia := Word(StrToInt(AValor.Substring(8, 2)));
    if not TryEncodeDate(LAnio, LMes, LDia, AInicio) then
      Exit;
    AFin := AInicio + 1;
    Result := True;
  end
  else if Length(AValor) = 7 then
  begin
    if (AValor[5] <> '-') then
      Exit;
    if not (SoloDigitos(AValor.Substring(0, 4)) and SoloDigitos(AValor.Substring(5, 2))) then
      Exit;
    LAnio := Word(StrToInt(AValor.Substring(0, 4)));
    LMes := Word(StrToInt(AValor.Substring(5, 2)));
    if not TryEncodeDate(LAnio, LMes, 1, AInicio) then
      Exit;
    AFin := IncMonth(AInicio, 1);
    Result := True;
  end;
end;

/// <summary>Nd, Nw, Nm o Ny respecto a ANow. El periodo es el día resultante completo.</summary>
function InterpretarRelativa(const AValor: string; ANow: TDateTime; out AInicio, AFin: TDateTime): Boolean;
var
  LNumero, LUnidad: string;
  LCantidad: Integer;
  LAnio, LMes, LDia: Word;
  LMesesTotales: Integer;
  LAnioResultado, LMesResultado, LDiaResultado: Word;
  LHoy: TDateTime;
begin
  Result := False;
  if Length(AValor) < 2 then
    Exit;
  LUnidad := LowerCase(AValor.Substring(AValor.Length - 1));
  LNumero := AValor.Substring(0, AValor.Length - 1);
  if (not SoloDigitos(LNumero)) or (Length(LNumero) > MaximoDigitosRelativa) then
    Exit;
  LCantidad := StrToInt(LNumero);
  LHoy := Trunc(ANow);

  if LUnidad = 'd' then
    AInicio := LHoy - LCantidad
  else if LUnidad = 'w' then
    AInicio := LHoy - 7 * LCantidad
  else if (LUnidad = 'm') or (LUnidad = 'y') then
  begin
    DecodeDate(LHoy, LAnio, LMes, LDia);
    if LUnidad = 'm' then
      LMesesTotales := LAnio * 12 + (LMes - 1) - LCantidad
    else
      LMesesTotales := LAnio * 12 + (LMes - 1) - LCantidad * 12;
    if LMesesTotales < 0 then
      Exit;
    LAnioResultado := Word(LMesesTotales div 12);
    LMesResultado := Word(LMesesTotales mod 12 + 1);
    // Si el día no existe en el mes resultante (31 de marzo menos un mes), se toma el último día del mes.
    LDiaResultado := LDia;
    if LDiaResultado > DaysInAMonth(LAnioResultado, LMesResultado) then
      LDiaResultado := DaysInAMonth(LAnioResultado, LMesResultado);
    if not TryEncodeDate(LAnioResultado, LMesResultado, LDiaResultado, AInicio) then
      Exit;
  end
  else
    Exit;

  if AInicio < EncodeDate(AnioMinimo, 1, 1) then
    Exit;
  AFin := AInicio + 1;
  Result := True;
end;

function InterpretarFecha(const AValor: string; ANow: TDateTime; out AInicio, AFin: TDateTime): Boolean;
begin
  AInicio := 0;
  AFin := 0;
  Result := InterpretarAbsoluta(AValor, AInicio, AFin) or InterpretarRelativa(AValor, ANow, AInicio, AFin);
end;

function InterpretarTamano(const AValor: string; out ARango: TRangoTamano): Boolean;
const
  Operadores: array[0..4] of string = ('>=', '<=', '>', '<', '=');
var
  LOperador, LResto, LUnidad: string;
  LMultiplo, LBytes: Int64;
  I: Integer;
begin
  ARango := Default(TRangoTamano);
  Result := False;

  LOperador := '=';
  LResto := AValor;
  for I := Low(Operadores) to High(Operadores) do
    if LResto.StartsWith(Operadores[I]) then
    begin
      LOperador := Operadores[I];
      LResto := LResto.Substring(Length(Operadores[I]));
      Break;
    end;

  if LResto = '' then
    Exit;
  LMultiplo := 1;
  LUnidad := LowerCase(LResto.Substring(LResto.Length - 1));
  if LUnidad = 'k' then
    LMultiplo := 1024
  else if LUnidad = 'm' then
    LMultiplo := 1024 * 1024
  else if LUnidad = 'g' then
    LMultiplo := 1024 * 1024 * 1024;
  if LMultiplo > 1 then
    LResto := LResto.Substring(0, LResto.Length - 1);
  if (not SoloDigitos(LResto)) or (Length(LResto) > MaximoDigitosTamano) then
    Exit;
  LBytes := StrToInt64(LResto) * LMultiplo;

  if LOperador = '>' then
    ARango.Minimo := LBytes + 1
  else if LOperador = '>=' then
    ARango.Minimo := LBytes
  else if LOperador = '<' then
  begin
    // Ningún archivo tiene menos de 0 bytes: «<0» no es un filtro útil.
    if LBytes = 0 then
      Exit;
    ARango.MaximoExclusivo := LBytes;
  end
  else if LOperador = '<=' then
    ARango.MaximoExclusivo := LBytes + 1
  else
  begin
    ARango.Minimo := LBytes;
    ARango.MaximoExclusivo := LBytes + 1;
  end;
  Result := True;
end;

function FechaComoTexto(ATiempo: TDateTime): string;
begin
  Result := FormatDateTime(FormatoFechaBase, ATiempo);
end;

/// <summary>True si el término empieza por AClave: (sin distinguir mayúsculas).</summary>
function EsFiltro(const ATermino, AClave: string): Boolean;
begin
  Result := SameText(Copy(ATermino, 1, Length(AClave) + 1), AClave + ':');
end;

/// <summary>True si el término es AClave:AAAA-MM-DD y devuelve el día.</summary>
function FechaExactaDeTermino(const ATermino, AClave: string; out AFecha: TDateTime): Boolean;
var
  LValor: string;
begin
  Result := EsFiltro(ATermino, AClave);
  if Result then
  begin
    LValor := Copy(ATermino, Length(AClave) + 2, MaxInt);
    Result := (Length(LValor) = 10) and TryISO8601ToDate(LValor, AFecha);
  end;
end;

function QuitarFiltroFecha(const AQ, AClave: string; ASoloExactas: Boolean): string;
var
  LTermino: string;
  LFecha: TDateTime;
begin
  Result := '';
  for LTermino in AQ.Split([' ']) do
  begin
    if LTermino = '' then
      Continue;
    if EsFiltro(LTermino, AClave) and (not ASoloExactas or FechaExactaDeTermino(LTermino, AClave, LFecha)) then
      Continue;
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + LTermino;
  end;
end;

function PonerFiltroFecha(const AQ, AClave, AValor: string): string;
var
  LFecha: TDateTime;
begin
  Result := AQ;
  if (Length(AValor) <> 10) or not TryISO8601ToDate(AValor, LFecha) then
    Exit;
  Result := QuitarFiltroFecha(AQ, AClave, True);
  if Result <> '' then
    Result := Result + ' ';
  Result := Result + AClave + ':' + FormatDateTime('yyyy-mm-dd', LFecha);
end;

function FechaExactaEnConsulta(const AQ, AClave: string): string;
var
  LTermino: string;
  LFecha: TDateTime;
begin
  Result := '';
  for LTermino in AQ.Split([' ']) do
    if FechaExactaDeTermino(LTermino, AClave, LFecha) then
      Result := FormatDateTime('yyyy-mm-dd', LFecha);
end;

end.
