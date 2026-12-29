// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Proteccion;

// Protege un secreto para guardarlo en disco con DPAPI de Windows (CryptProtectData). Solo el mismo usuario de Windows, en
// el mismo equipo, puede recuperarlo: copiar la base de datos a otro equipo o usuario no revela el secreto. No es cifrado
// entre equipos ni protege frente a un proceso del mismo usuario.

interface

type
  TProteccion = class sealed
  public
    /// <summary>Protege un texto y lo devuelve en hexadecimal. Vacío si Windows no pudo protegerlo.</summary>
    class function Proteger(const ATexto: string): string; static;
    /// <summary>Recupera un texto protegido con Proteger. False si no es de este usuario y equipo o está alterado.</summary>
    class function Desproteger(const AHex: string; out ATexto: string): Boolean; static;
  end;

implementation

uses
  System.SysUtils,
  Winapi.Windows;

type
  TBlobDatos = record
    cbData: DWORD;
    pbData: PByte;
  end;
  PBlobDatos = ^TBlobDatos;

const
  Entropia = 'MiGuguel.GuguLlm.v1';
  CRYPTPROTECT_UI_FORBIDDEN = 1;

function CryptProtectData(pDataIn: PBlobDatos; szDataDescr: PWideChar; pOptionalEntropy: PBlobDatos;
  pvReserved: Pointer; pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: PBlobDatos): BOOL; stdcall;
  external 'crypt32.dll' name 'CryptProtectData';
function CryptUnprotectData(pDataIn: PBlobDatos; ppszDataDescr: PPWideChar; pOptionalEntropy: PBlobDatos;
  pvReserved: Pointer; pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: PBlobDatos): BOOL; stdcall;
  external 'crypt32.dll' name 'CryptUnprotectData';

function BytesAHex(const ABytes: TBytes): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(High(ABytes)) do
    Result := Result + LowerCase(IntToHex(ABytes[I], 2));
end;

function HexABytes(const AHex: string; out ABytes: TBytes): Boolean;
var
  I, LValor: Integer;
begin
  Result := False;
  if (AHex = '') or Odd(Length(AHex)) then
    Exit;
  SetLength(ABytes, Length(AHex) div 2);
  for I := 0 to Integer(High(ABytes)) do
  begin
    if not TryStrToInt('$' + Copy(AHex, I * 2 + 1, 2), LValor) then
      Exit;
    ABytes[I] := Byte(LValor);
  end;
  Result := True;
end;

function Blob(const ABytes: TBytes): TBlobDatos;
begin
  Result.cbData := DWORD(Length(ABytes));
  if Length(ABytes) > 0 then
    Result.pbData := @ABytes[0]
  else
    Result.pbData := nil;
end;

class function TProteccion.Proteger(const ATexto: string): string;
var
  LEntrada, LEntropia, LSalida: TBlobDatos;
  LBytes, LBytesEntropia, LProtegido: TBytes;
begin
  Result := '';
  LBytes := TEncoding.UTF8.GetBytes(ATexto);
  LBytesEntropia := TEncoding.UTF8.GetBytes(Entropia);
  LEntrada := Blob(LBytes);
  LEntropia := Blob(LBytesEntropia);
  LSalida := Default(TBlobDatos);
  if not CryptProtectData(@LEntrada, nil, @LEntropia, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @LSalida) then
    Exit;
  try
    SetLength(LProtegido, LSalida.cbData);
    if LSalida.cbData > 0 then
      Move(LSalida.pbData^, LProtegido[0], LSalida.cbData);
    Result := BytesAHex(LProtegido);
  finally
    LocalFree(HLOCAL(LSalida.pbData));
  end;
end;

class function TProteccion.Desproteger(const AHex: string; out ATexto: string): Boolean;
var
  LEntrada, LEntropia, LSalida: TBlobDatos;
  LBytes, LBytesEntropia, LClaro: TBytes;
begin
  Result := False;
  ATexto := '';
  if not HexABytes(AHex, LBytes) then
    Exit;
  LBytesEntropia := TEncoding.UTF8.GetBytes(Entropia);
  LEntrada := Blob(LBytes);
  LEntropia := Blob(LBytesEntropia);
  LSalida := Default(TBlobDatos);
  if not CryptUnprotectData(@LEntrada, nil, @LEntropia, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @LSalida) then
    Exit;
  try
    SetLength(LClaro, LSalida.cbData);
    if LSalida.cbData > 0 then
      Move(LSalida.pbData^, LClaro[0], LSalida.cbData);
    ATexto := TEncoding.UTF8.GetString(LClaro);
    Result := True;
  finally
    LocalFree(HLOCAL(LSalida.pbData));
  end;
end;

end.
