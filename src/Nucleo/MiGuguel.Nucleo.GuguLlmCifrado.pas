// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.GuguLlmCifrado;

// Cifrado de los sobres de GuGu-LLM (nivel 2). MiGuguel no escribe primitivas criptográficas propias:
// - AES-256-GCM y los aleatorios vienen de CNG, la criptografía de Windows (bcrypt.dll: BCryptEncrypt con GCM, BCryptGenRandom).
// - HMAC-SHA256 viene de la RTL de Delphi (System.Hash).
// - HKDF (RFC 5869) es la construcción estándar sobre ese HMAC, en pocas líneas, comprobada con el caso 1 del RFC.
// Las pruebas usan los vectores oficiales (GCM casos 13 y 16 de McGrew y Viega, los del NIST; RFC 4231; RFC 5869), comprobados
// aparte con OpenSSL, y pruebas negativas: una etiqueta, un nonce, un dato asociado o un byte del cifrado alterados no descifran.

interface

uses
  System.SysUtils;

type
  TCifradoGuguLlm = class sealed
  public const
    BytesClave = 32;
    /// <summary>Nonce de GCM: 96 bits, el tamaño recomendado (con él no hace falta derivarlo).</summary>
    BytesNonce = 12;
    BytesEtiqueta = 16;
  public
    /// <summary>ACantidad bytes del generador del sistema (BCryptGenRandom). Lanza una excepción si falla: nunca bytes débiles.</summary>
    class function Aleatorios(ACantidad: Integer): TBytes; static;
    /// <summary>
    /// AES-256-GCM. AClave de 32 bytes y ANonce de 12. ADatosAsociados se autentican pero no se cifran. Devuelve el cifrado
    /// (del mismo tamaño que AClaro) y la etiqueta de 16 bytes. Lanza una excepción si CNG falla o los tamaños no valen.
    /// </summary>
    class procedure CifrarAesGcm(const AClave, ANonce, AClaro, ADatosAsociados: TBytes; out ACifrado, AEtiqueta: TBytes); static;
    /// <summary>
    /// Descifra y comprueba la etiqueta. False si la etiqueta no cuadra (clave, nonce, datos asociados o cifrado distintos): en
    /// ese caso AClaro queda vacío, nunca a medias. Lanza una excepción solo si CNG falla por otra causa.
    /// </summary>
    class function DescifrarAesGcm(const AClave, ANonce, ACifrado, ADatosAsociados, AEtiqueta: TBytes;
      out AClaro: TBytes): Boolean; static;
    class function HmacSha256(const AClave, ADatos: TBytes): TBytes; static;
    /// <summary>HKDF-SHA256 (RFC 5869): extrae con ASal (vacía: 32 ceros) y expande con AInfo hasta ALongitud bytes.</summary>
    class function Hkdf(const AMaterial, ASal, AInfo: TBytes; ALongitud: Integer): TBytes; static;
    /// <summary>
    /// La clave de cifrado de una sesión: HKDF de los 32 bytes de su clave (que llega en hexadecimal), con la sal «GuguLlm/1» y
    /// la información «AES-256-GCM sobre». Es distinta de la del HMAC de la firma (que usa el texto hexadecimal), así que una no
    /// revela la otra. False si la clave no son 64 caracteres hexadecimales.
    /// </summary>
    class function ClaveDeSesion(const AClaveHex: string; out AClave: TBytes): Boolean; static;
    class function AHex(const ABytes: TBytes): string; static;
    /// <summary>Bytes de un texto hexadecimal (mayúsculas o minúsculas). False si no lo es.</summary>
    class function DeHex(const ATexto: string; out ABytes: TBytes): Boolean; static;
  end;

  ECifradoGuguLlm = class(Exception);

implementation

uses
  System.Hash,
  Winapi.Windows;

type
  NTSTATUS = Integer;
  BCRYPT_HANDLE = Pointer;

  /// <summary>BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO, con la alineación natural de C (la de Delphi por defecto).</summary>
  TBCryptAuthInfo = record
    cbSize: ULONG;
    dwInfoVersion: ULONG;
    pbNonce: PByte;
    cbNonce: ULONG;
    pbAuthData: PByte;
    cbAuthData: ULONG;
    pbTag: PByte;
    cbTag: ULONG;
    pbMacContext: PByte;
    cbMacContext: ULONG;
    cbAAD: ULONG;
    cbData: UInt64;
    dwFlags: ULONG;
  end;

const
  Bcrypt = 'bcrypt.dll';
  BCRYPT_USE_SYSTEM_PREFERRED_RNG = $00000002;
  BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO_VERSION = 1;
  STATUS_AUTH_TAG_MISMATCH = NTSTATUS($C000A002);
  AlgoritmoAes: PWideChar = 'AES';
  PropiedadModo: PWideChar = 'ChainingMode';
  ModoGcm: string = 'ChainingModeGCM';

function BCryptOpenAlgorithmProvider(out phAlgorithm: BCRYPT_HANDLE; pszAlgId, pszImplementation: PWideChar;
  dwFlags: ULONG): NTSTATUS; stdcall; external Bcrypt;
function BCryptCloseAlgorithmProvider(hAlgorithm: BCRYPT_HANDLE; dwFlags: ULONG): NTSTATUS; stdcall; external Bcrypt;
function BCryptSetProperty(hObject: BCRYPT_HANDLE; pszProperty: PWideChar; pbInput: PByte; cbInput: ULONG;
  dwFlags: ULONG): NTSTATUS; stdcall; external Bcrypt;
function BCryptGenerateSymmetricKey(hAlgorithm: BCRYPT_HANDLE; out phKey: BCRYPT_HANDLE; pbKeyObject: PByte;
  cbKeyObject: ULONG; pbSecret: PByte; cbSecret: ULONG; dwFlags: ULONG): NTSTATUS; stdcall; external Bcrypt;
function BCryptDestroyKey(hKey: BCRYPT_HANDLE): NTSTATUS; stdcall; external Bcrypt;
function BCryptEncrypt(hKey: BCRYPT_HANDLE; pbInput: PByte; cbInput: ULONG; pPaddingInfo: Pointer; pbIV: PByte;
  cbIV: ULONG; pbOutput: PByte; cbOutput: ULONG; out pcbResult: ULONG; dwFlags: ULONG): NTSTATUS; stdcall; external Bcrypt;
function BCryptDecrypt(hKey: BCRYPT_HANDLE; pbInput: PByte; cbInput: ULONG; pPaddingInfo: Pointer; pbIV: PByte;
  cbIV: ULONG; pbOutput: PByte; cbOutput: ULONG; out pcbResult: ULONG; dwFlags: ULONG): NTSTATUS; stdcall; external Bcrypt;
function BCryptGenRandom(hAlgorithm: BCRYPT_HANDLE; pbBuffer: PByte; cbBuffer: ULONG; dwFlags: ULONG): NTSTATUS; stdcall;
  external Bcrypt;

procedure Comprobar(AEstado: NTSTATUS; const AQue: string);
begin
  if AEstado < 0 then
    raise ECifradoGuguLlm.CreateFmt('CNG falló en %s (estado 0x%.8x).', [AQue, Cardinal(AEstado)]);
end;

/// <summary>Tamaño de un arreglo para CNG (ULONG).</summary>
function Tam(const ABytes: TBytes): ULONG;
begin
  Result := ULONG(Length(ABytes));
end;

/// <summary>Puntero al primer byte, o nil si está vacío (CNG admite nil con tamaño 0).</summary>
function Ptr(const ABytes: TBytes): PByte;
begin
  if Length(ABytes) = 0 then
    Result := nil
  else
    Result := @ABytes[0];
end;

/// <summary>Abre AES en modo GCM y crea la clave. Quien llama destruye la clave y cierra el algoritmo.</summary>
procedure AbrirAesGcm(const AClave: TBytes; out AAlgoritmo, AClaveCng: BCRYPT_HANDLE);
begin
  if Length(AClave) <> TCifradoGuguLlm.BytesClave then
    raise ECifradoGuguLlm.Create('La clave de AES-256 tiene que ser de 32 bytes.');
  AAlgoritmo := nil;
  AClaveCng := nil;
  Comprobar(BCryptOpenAlgorithmProvider(AAlgoritmo, AlgoritmoAes, nil, 0), 'BCryptOpenAlgorithmProvider');
  try
    Comprobar(BCryptSetProperty(AAlgoritmo, PropiedadModo, PByte(PWideChar(ModoGcm)), ULONG((Length(ModoGcm) + 1) * SizeOf(Char)), 0),
      'BCryptSetProperty');
    Comprobar(BCryptGenerateSymmetricKey(AAlgoritmo, AClaveCng, nil, 0, Ptr(AClave), Tam(AClave), 0),
      'BCryptGenerateSymmetricKey');
  except
    BCryptCloseAlgorithmProvider(AAlgoritmo, 0);
    AAlgoritmo := nil;
    raise;
  end;
end;

procedure PrepararInfo(out AInfo: TBCryptAuthInfo; const ANonce, ADatosAsociados: TBytes; AEtiqueta: PByte);
begin
  FillChar(AInfo, SizeOf(AInfo), 0);
  AInfo.cbSize := SizeOf(AInfo);
  AInfo.dwInfoVersion := BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO_VERSION;
  AInfo.pbNonce := Ptr(ANonce);
  AInfo.cbNonce := Tam(ANonce);
  AInfo.pbAuthData := Ptr(ADatosAsociados);
  AInfo.cbAuthData := Tam(ADatosAsociados);
  AInfo.pbTag := AEtiqueta;
  AInfo.cbTag := TCifradoGuguLlm.BytesEtiqueta;
end;

class function TCifradoGuguLlm.Aleatorios(ACantidad: Integer): TBytes;
begin
  SetLength(Result, ACantidad);
  if ACantidad > 0 then
    Comprobar(BCryptGenRandom(nil, @Result[0], ULONG(ACantidad), BCRYPT_USE_SYSTEM_PREFERRED_RNG), 'BCryptGenRandom');
end;

class procedure TCifradoGuguLlm.CifrarAesGcm(const AClave, ANonce, AClaro, ADatosAsociados: TBytes; out ACifrado,
  AEtiqueta: TBytes);
var
  LAlgoritmo, LClave: BCRYPT_HANDLE;
  LInfo: TBCryptAuthInfo;
  LEscritos: ULONG;
begin
  if Length(ANonce) <> BytesNonce then
    raise ECifradoGuguLlm.Create('El nonce de GCM tiene que ser de 12 bytes.');
  SetLength(ACifrado, Length(AClaro));
  SetLength(AEtiqueta, BytesEtiqueta);
  AbrirAesGcm(AClave, LAlgoritmo, LClave);
  try
    PrepararInfo(LInfo, ANonce, ADatosAsociados, @AEtiqueta[0]);
    Comprobar(BCryptEncrypt(LClave, Ptr(AClaro), Tam(AClaro), @LInfo, nil, 0, Ptr(ACifrado), Tam(ACifrado), LEscritos, 0),
      'BCryptEncrypt');
    if Integer(LEscritos) <> Length(AClaro) then
      raise ECifradoGuguLlm.Create('BCryptEncrypt devolvió un tamaño inesperado.');
  finally
    BCryptDestroyKey(LClave);
    BCryptCloseAlgorithmProvider(LAlgoritmo, 0);
  end;
end;

class function TCifradoGuguLlm.DescifrarAesGcm(const AClave, ANonce, ACifrado, ADatosAsociados, AEtiqueta: TBytes;
  out AClaro: TBytes): Boolean;
var
  LAlgoritmo, LClave: BCRYPT_HANDLE;
  LInfo: TBCryptAuthInfo;
  LEscritos: ULONG;
  LEstado: NTSTATUS;
  LEtiqueta: TBytes;
begin
  AClaro := nil;
  if (Length(ANonce) <> BytesNonce) or (Length(AEtiqueta) <> BytesEtiqueta) then
    Exit(False);
  LEtiqueta := Copy(AEtiqueta);
  SetLength(AClaro, Length(ACifrado));
  AbrirAesGcm(AClave, LAlgoritmo, LClave);
  try
    PrepararInfo(LInfo, ANonce, ADatosAsociados, @LEtiqueta[0]);
    LEstado := BCryptDecrypt(LClave, Ptr(ACifrado), Tam(ACifrado), @LInfo, nil, 0, Ptr(AClaro), Tam(AClaro), LEscritos, 0);
    if LEstado = STATUS_AUTH_TAG_MISMATCH then
    begin
      // Nada de lo descifrado sale: un texto sin autenticar no se usa.
      if Length(AClaro) > 0 then
        FillChar(AClaro[0], Length(AClaro), 0);
      AClaro := nil;
      Exit(False);
    end;
    Comprobar(LEstado, 'BCryptDecrypt');
    Result := Integer(LEscritos) = Length(ACifrado);
    if not Result then
      AClaro := nil;
  finally
    BCryptDestroyKey(LClave);
    BCryptCloseAlgorithmProvider(LAlgoritmo, 0);
  end;
end;

class function TCifradoGuguLlm.HmacSha256(const AClave, ADatos: TBytes): TBytes;
begin
  Result := THashSHA2.GetHMACAsBytes(ADatos, AClave, THashSHA2.TSHA2Version.SHA256);
end;

class function TCifradoGuguLlm.Hkdf(const AMaterial, ASal, AInfo: TBytes; ALongitud: Integer): TBytes;
var
  LSal, LPrk, LAnterior, LBloque: TBytes;
  LContador: Byte;
begin
  if (ALongitud <= 0) or (ALongitud > 255 * 32) then
    raise ECifradoGuguLlm.Create('HKDF: longitud fuera de rango.');
  // Extraer: PRK = HMAC(sal, material). Sin sal, 32 ceros (RFC 5869 §2.2).
  LSal := ASal;
  if Length(LSal) = 0 then
    SetLength(LSal, 32);
  LPrk := HmacSha256(LSal, AMaterial);
  // Expandir: T(i) = HMAC(PRK, T(i-1) | info | i).
  Result := nil;
  LAnterior := nil;
  LContador := 1;
  while Length(Result) < ALongitud do
  begin
    LBloque := HmacSha256(LPrk, LAnterior + AInfo + [LContador]);
    Result := Result + LBloque;
    LAnterior := LBloque;
    Inc(LContador);
  end;
  SetLength(Result, ALongitud);
end;

class function TCifradoGuguLlm.ClaveDeSesion(const AClaveHex: string; out AClave: TBytes): Boolean;
var
  LMaterial: TBytes;
begin
  AClave := nil;
  if (Length(AClaveHex) <> 2 * BytesClave) or not DeHex(AClaveHex, LMaterial) then
    Exit(False);
  AClave := Hkdf(LMaterial, TEncoding.UTF8.GetBytes('GuguLlm/1'), TEncoding.UTF8.GetBytes('AES-256-GCM sobre'), BytesClave);
  Result := True;
end;

class function TCifradoGuguLlm.AHex(const ABytes: TBytes): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(Length(ABytes)) - 1 do
    Result := Result + IntToHex(ABytes[I], 2);
  Result := LowerCase(Result);
end;

class function TCifradoGuguLlm.DeHex(const ATexto: string; out ABytes: TBytes): Boolean;
var
  I: Integer;
  LValor: Integer;
begin
  ABytes := nil;
  if Odd(Length(ATexto)) then
    Exit(False);
  SetLength(ABytes, Length(ATexto) div 2);
  for I := 0 to Integer(Length(ABytes)) - 1 do
  begin
    if not TryStrToInt('$' + Copy(ATexto, 2 * I + 1, 2), LValor) or not CharInSet(ATexto[2 * I + 1], ['0'..'9', 'a'..'f', 'A'..'F'])
      or not CharInSet(ATexto[2 * I + 2], ['0'..'9', 'a'..'f', 'A'..'F']) then
    begin
      ABytes := nil;
      Exit(False);
    end;
    ABytes[I] := Byte(LValor);
  end;
  Result := True;
end;

end.
