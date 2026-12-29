// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Gugu;

interface

uses
  System.Generics.Collections,
  System.SyncObjs,
  System.SysUtils;

type
  /// <summary>
  /// Núcleo del emparejamiento entre MiGuguel de distintos ordenadores («gugu»). Firma HMAC-SHA256 de las peticiones,
  /// códigos de emparejamiento de un solo uso y protección contra repeticiones. No toca la base de datos ni la red.
  /// Las peticiones se firman sobre: método, ruta, fecha, nombre del emisor y SHA-256 del cuerpo.
  /// </summary>
  TGugu = class sealed
  public const
    /// <summary>Diferencia máxima aceptada entre la fecha de la petición y la del receptor.</summary>
    VentanaFechaSegundos = 300;
    /// <summary>Cuánto se recuerda una firma para rechazar su repetición.</summary>
    VentanaRepeticionSegundos = 600;
    /// <summary>Minutos que vive un código de emparejamiento.</summary>
    MinutosCodigo = 10;
    LongitudCodigo = 8;
  public
    /// <summary>HMAC-SHA256 en hexadecimal (RFC 2104).</summary>
    class function HMAC(const AClave, AMensaje: string): string; static;
    /// <summary>Firma de una petición de gugu. Un secreto cualquiera de la pareja vale como clave.</summary>
    class function Firma(const ASecreto, AMetodo, ARuta, AFecha, ANombre, ANonce, ACuerpo: string): string; static;
    /// <summary>Identificador único de una petición (32 caracteres hexadecimales). Entra en la firma y evita repeticiones.</summary>
    class function NuevoNonce: string; static;
    /// <summary>Secreto compartido nuevo: 64 caracteres hexadecimales, generados con un GUID criptográfico.</summary>
    class function NuevoSecreto: string; static;
    /// <summary>Nombre válido para un ordenador: 1 a 40 caracteres sin acento, números, guion, punto o guion bajo.</summary>
    class function NombreValido(const ANombre: string): Boolean; static;
    /// <summary>Fecha de la petición en formato yyyy-mm-ddThh:nn:ss (UTC) y si está dentro de la ventana.</summary>
    class function FechaEnVentana(const AFecha: string; AAhora: TDateTime): Boolean; static;
    class function FechaActual: string; static;

    /// <summary>Crea un código nuevo y sustituye al anterior. Vale durante MinutosCodigo minutos.</summary>
    class function GenerarCodigo: string; static;
    /// <summary>Acepta el código si es el vigente y no ha caducado. Un código solo se acepta una vez.</summary>
    class function ConsumirCodigo(const ACodigo: string): Boolean; static;
    /// <summary>True si la firma no se ha visto en la ventana de repetición. La registra.</summary>
    class function FirmaNueva(const AFirma: string): Boolean; static;
  end;

implementation

uses
  System.DateUtils,
  System.Hash,
  System.RegularExpressions,
  System.Classes;

const
  AlfabetoCodigo = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

var
  GBloqueo: TCriticalSection;
  GCodigo: string;
  GCodigoExpira: TDateTime;
  GFirmas: TDictionary<string, TDateTime>;

class function TGugu.HMAC(const AClave, AMensaje: string): string;
var
  LClave, LClaveBloque, LIpad, LOpad, LInterno, LMensaje: TBytes;
  LHash: THashSHA2;
  I: Integer;
begin
  LClave := TEncoding.UTF8.GetBytes(AClave);
  if Length(LClave) > 64 then
  begin
    LHash := THashSHA2.Create;
    LHash.Update(LClave);
    LClave := LHash.HashAsBytes;
  end;

  SetLength(LClaveBloque, 64);
  FillChar(LClaveBloque[0], 64, 0);
  for I := 0 to Integer(Length(LClave)) - 1 do
    LClaveBloque[I] := LClave[I];

  SetLength(LIpad, 64);
  SetLength(LOpad, 64);
  for I := 0 to 63 do
  begin
    LIpad[I] := LClaveBloque[I] xor $36;
    LOpad[I] := LClaveBloque[I] xor $5C;
  end;

  LMensaje := TEncoding.UTF8.GetBytes(AMensaje);
  LHash := THashSHA2.Create;
  LHash.Update(LIpad);
  LHash.Update(LMensaje);
  LInterno := LHash.HashAsBytes;

  LHash := THashSHA2.Create;
  LHash.Update(LOpad);
  LHash.Update(LInterno);
  Result := LHash.HashAsString;
end;

class function TGugu.Firma(const ASecreto, AMetodo, ARuta, AFecha, ANombre, ANonce, ACuerpo: string): string;
var
  LHashCuerpo: THashSHA2;
  LCanonica: string;
begin
  LHashCuerpo := THashSHA2.Create;
  LHashCuerpo.Update(TEncoding.UTF8.GetBytes(ACuerpo));
  LCanonica := UpperCase(AMetodo) + #10 + ARuta + #10 + AFecha + #10 + ANombre + #10 + ANonce + #10 +
    LHashCuerpo.HashAsString;
  Result := HMAC(ASecreto, LCanonica);
end;

class function TGugu.NuevoNonce: string;
begin
  // NuevoSecreto ya da hexadecimal aleatorio de un GUID criptográfico; un nonce no necesita más longitud.
  Result := Copy(NuevoSecreto, 1, 32);
end;

/// <summary>32 caracteres hexadecimales de un GUID nuevo (sin llaves ni guiones).</summary>
function HexDeGuid: string;
begin
  Result := LowerCase(TGUID.NewGuid.ToString);
  Result := StringReplace(StringReplace(StringReplace(Result, '{', '', [rfReplaceAll]), '}', '', [rfReplaceAll]),
    '-', '', [rfReplaceAll]);
end;

class function TGugu.NuevoSecreto: string;
begin
  Result := HexDeGuid + HexDeGuid;
end;

class function TGugu.NombreValido(const ANombre: string): Boolean;
begin
  Result := TRegEx.IsMatch(ANombre, '^[a-z0-9_.\-]{1,40}$');
end;

class function TGugu.FechaActual: string;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', TTimeZone.Local.ToUniversalTime(Now));
end;

class function TGugu.FechaEnVentana(const AFecha: string; AAhora: TDateTime): Boolean;
var
  LFecha: TDateTime;
  LAnio, LMes, LDia, LHora, LMinuto, LSegundo: Integer;
begin
  Result := False;
  // Formato fijo yyyy-mm-ddThh:nn:ss, leído campo a campo: no depende de la configuración regional del equipo.
  if (Length(AFecha) <> 19) or (AFecha[11] <> 'T') then
    Exit;
  LAnio := StrToIntDef(Copy(AFecha, 1, 4), -1);
  LMes := StrToIntDef(Copy(AFecha, 6, 2), -1);
  LDia := StrToIntDef(Copy(AFecha, 9, 2), -1);
  LHora := StrToIntDef(Copy(AFecha, 12, 2), -1);
  LMinuto := StrToIntDef(Copy(AFecha, 15, 2), -1);
  LSegundo := StrToIntDef(Copy(AFecha, 18, 2), -1);
  if not TryEncodeDateTime(Word(LAnio), Word(LMes), Word(LDia), Word(LHora), Word(LMinuto), Word(LSegundo), 0, LFecha) then
    Exit;
  Result := Abs(SecondsBetween(TTimeZone.Local.ToUniversalTime(AAhora), LFecha)) <= VentanaFechaSegundos;
end;

class function TGugu.GenerarCodigo: string;
var
  LGuid: TGUID;
  I: Integer;
begin
  // Los bytes del GUID son aleatorios criptográficamente: cada carácter sale de uno de ellos.
  LGuid := TGUID.NewGuid;
  SetLength(Result, LongitudCodigo);
  for I := 1 to LongitudCodigo do
    Result[I] := AlfabetoCodigo[1 + (LGuid.D4[I - 1] mod Length(AlfabetoCodigo))];
  GBloqueo.Enter;
  try
    GCodigo := Result;
    GCodigoExpira := Now + MinutosCodigo / (24 * 60);
  finally
    GBloqueo.Leave;
  end;
end;

class function TGugu.ConsumirCodigo(const ACodigo: string): Boolean;
begin
  GBloqueo.Enter;
  try
    Result := (GCodigo <> '') and (UpperCase(Trim(ACodigo)) = GCodigo) and (Now <= GCodigoExpira);
    // Haya acierto o no, un código caducado o usado no sirve más.
    if Result then
      GCodigo := '';
  finally
    GBloqueo.Leave;
  end;
end;

class function TGugu.FirmaNueva(const AFirma: string): Boolean;
var
  LClave: string;
  LLimite: TDateTime;
begin
  GBloqueo.Enter;
  try
    LLimite := Now - VentanaRepeticionSegundos / 86400;
    for LClave in GFirmas.Keys.ToArray do
      if GFirmas[LClave] < LLimite then
        GFirmas.Remove(LClave);
    Result := not GFirmas.ContainsKey(AFirma);
    if Result then
      GFirmas.Add(AFirma, Now);
  finally
    GBloqueo.Leave;
  end;
end;

initialization
  GBloqueo := TCriticalSection.Create;
  GFirmas := TDictionary<string, TDateTime>.Create;

finalization
  GFirmas.Free;
  GBloqueo.Free;

end.
