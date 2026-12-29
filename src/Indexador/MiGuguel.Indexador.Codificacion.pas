// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Indexador.Codificacion;

interface

uses
  System.SysUtils;

type
  /// <summary>
  /// cdFormularioBinario: un formulario de Delphi guardado en binario (los .dfm de versiones antiguas), pasado a texto. Solo
  /// lo devuelve DetectarParaLeer; Detectar lo sigue llamando cdBinario.
  /// </summary>
  TCodificacion = (cdUtf8Bom, cdUtf16Le, cdUtf16Be, cdUtf8, cdAnsi, cdBinario, cdFormularioBinario);

  /// <summary>
  /// Detecta la codificación de un archivo: BOM (UTF-8, UTF-16 LE/BE); sin BOM, bytes NUL
  /// (binario), UTF-8 estricto y, si falla, Windows-1252.
  /// </summary>
  TDetectorCodificacion = class sealed
  public
    class function Detectar(const ABytes: TBytes; out ATexto: string): TCodificacion; static;
    /// <summary>
    /// Como Detectar, pero un formulario binario de Delphi sale como texto (ObjectResourceToText u ObjectBinaryToText), con
    /// cdFormularioBinario. Solo para quien lee (el indexador, leer_archivo, el visor): quien reescribe el archivo
    /// (bom_corregir...) usa Detectar, que lo deja en cdBinario y así no lo toca. Si la conversión falla, cdBinario.
    /// </summary>
    class function DetectarParaLeer(const ABytes: TBytes; out ATexto: string): TCodificacion; static;
    /// <summary>
    /// True si los bytes son un formulario binario de Delphi: «TPF0» al principio, o con la cabecera de recurso delante
    /// ($FF $0A $00, el nombre de la clase y «TPF0»), que es como los guardaba el IDE.
    /// </summary>
    class function EsFormularioBinario(const ABytes: TBytes): Boolean; static;
    class function EsUtf8Valido(const ABytes: TBytes): Boolean; static;
    class function Nombre(ACodificacion: TCodificacion): string; static;
  end;

implementation

uses
  System.Classes,
  System.Math,
  System.RegularExpressions;

const
  /// <summary>
  /// La primera línea de un formulario pasado a texto: «object Form1: TForm1», «inherited Form1: TForm1», «inline ...» o,
  /// sin nombre, «object TForm1». ObjectBinaryToText no siempre falla con un binario dañado: a veces devuelve un formulario
  /// sin clase, y eso no se indexa.
  /// </summary>
  CabeceraFormulario = '^(object|inherited|inline) ([A-Za-z_][A-Za-z_0-9]*: )?[A-Za-z_][A-Za-z_0-9.]*( \[\d+\])?\s*$';

/// <summary>
/// Decodifica en Windows-1252. Los bytes 0x81, 0x8D, 0x8F, 0x90 y 0x9D no tienen carácter asignado: la API de Windows
/// rechaza el bloque entero («No mapping for the Unicode character...»). En ese caso se decodifica byte a byte y el
/// byte sin asignar se conserva como carácter Latin-1, para que el archivo se pueda indexar igual.
/// </summary>
function DecodificarAnsi(const ABytes: TBytes): string;
var
  LEncoding: TEncoding;
  LSalida: TStringBuilder;
  I: Integer;
begin
  // GetEncoding devuelve una instancia nueva para Windows-1252: hay que liberarla.
  LEncoding := TEncoding.GetEncoding(1252);
  try
    try
      Exit(LEncoding.GetString(ABytes));
    except
      on E: Exception do
        ; // Hay bytes sin asignar: se decodifica uno a uno abajo.
    end;
    LSalida := TStringBuilder.Create;
    try
      for I := 0 to Integer(High(ABytes)) do
        try
          LSalida.Append(LEncoding.GetString(ABytes, I, 1));
        except
          on E: Exception do
            LSalida.Append(Char(ABytes[I]));
        end;
      Result := LSalida.ToString;
    finally
      LSalida.Free;
    end;
  finally
    LEncoding.Free;
  end;
end;

class function TDetectorCodificacion.EsUtf8Valido(const ABytes: TBytes): Boolean;
var
  I, N, Pendientes: Integer;
  B, Inferior, Superior: Byte;
begin
  Result := False;
  N := Integer(Length(ABytes));
  I := 0;
  while I < N do
  begin
    B := ABytes[I];
    if B <= $7F then
    begin
      Inc(I);
      Continue;
    end;
    // Primer byte: cuántos continuación esperamos y el rango válido del siguiente.
    if (B >= $C2) and (B <= $DF) then
    begin
      Pendientes := 1; Inferior := $80; Superior := $BF;
    end
    else if B = $E0 then
    begin
      Pendientes := 2; Inferior := $A0; Superior := $BF;
    end
    else if ((B >= $E1) and (B <= $EC)) or ((B >= $EE) and (B <= $EF)) then
    begin
      Pendientes := 2; Inferior := $80; Superior := $BF;
    end
    else if B = $ED then
    begin
      Pendientes := 2; Inferior := $80; Superior := $9F;
    end
    else if B = $F0 then
    begin
      Pendientes := 3; Inferior := $90; Superior := $BF;
    end
    else if (B >= $F1) and (B <= $F3) then
    begin
      Pendientes := 3; Inferior := $80; Superior := $BF;
    end
    else if B = $F4 then
    begin
      Pendientes := 3; Inferior := $80; Superior := $8F;
    end
    else
      Exit;

    Inc(I);
    if (I >= N) or (ABytes[I] < Inferior) or (ABytes[I] > Superior) then
      Exit;
    Inc(I);
    Dec(Pendientes);
    while Pendientes > 0 do
    begin
      if (I >= N) or (ABytes[I] < $80) or (ABytes[I] > $BF) then
        Exit;
      Inc(I);
      Dec(Pendientes);
    end;
  end;
  Result := True;
end;

class function TDetectorCodificacion.Detectar(const ABytes: TBytes; out ATexto: string): TCodificacion;
var
  N, I: Integer;
  HayNul: Boolean;
  LResto: TBytes;
begin
  N := Integer(Length(ABytes));
  ATexto := '';

  if (N >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
  begin
    LResto := Copy(ABytes, 3, N - 3);
    // Un BOM no garantiza que el resto sea UTF-8: hay archivos ANSI con un BOM pegado por un editor. TEncoding.UTF8
    // lanza «No mapping for the Unicode character...» con bytes inválidos, y el archivo entero quedaba sin indexar.
    if EsUtf8Valido(LResto) then
    begin
      ATexto := TEncoding.UTF8.GetString(LResto);
      Exit(cdUtf8Bom);
    end;
    ATexto := DecodificarAnsi(LResto);
    Exit(cdAnsi);
  end;
  if (N >= 2) and (ABytes[0] = $FF) and (ABytes[1] = $FE) then
  begin
    ATexto := TEncoding.Unicode.GetString(ABytes, 2, N - 2);
    Exit(cdUtf16Le);
  end;
  if (N >= 2) and (ABytes[0] = $FE) and (ABytes[1] = $FF) then
  begin
    ATexto := TEncoding.BigEndianUnicode.GetString(ABytes, 2, N - 2);
    Exit(cdUtf16Be);
  end;

  HayNul := False;
  for I := 0 to N - 1 do
    if ABytes[I] = 0 then
    begin
      HayNul := True;
      Break;
    end;
  if HayNul then
    Exit(cdBinario);

  if EsUtf8Valido(ABytes) then
  begin
    ATexto := TEncoding.UTF8.GetString(ABytes);
    Exit(cdUtf8);
  end;

  ATexto := DecodificarAnsi(ABytes);
  Result := cdAnsi;
end;

class function TDetectorCodificacion.EsFormularioBinario(const ABytes: TBytes): Boolean;
const
  // La cabecera de recurso es corta: el nombre de la clase y 6 bytes de banderas y tamaño.
  MaxCabecera = 512;

  function FirmaEn(APosicion: Integer): Boolean;
  begin
    Result := (APosicion + 3 < Length(ABytes)) and (ABytes[APosicion] = Ord('T')) and (ABytes[APosicion + 1] = Ord('P')) and
      (ABytes[APosicion + 2] = Ord('F')) and (ABytes[APosicion + 3] = Ord('0'));
  end;

var
  I: Integer;
begin
  if FirmaEn(0) then
    Exit(True);
  Result := False;
  if (Length(ABytes) < 8) or (ABytes[0] <> $FF) or (ABytes[1] <> $0A) or (ABytes[2] <> $00) then
    Exit;
  for I := 3 to Min(Integer(Length(ABytes)), MaxCabecera) - 4 do
    if FirmaEn(I) then
      Exit(True);
end;

class function TDetectorCodificacion.DetectarParaLeer(const ABytes: TBytes; out ATexto: string): TCodificacion;
var
  LEntrada, LSalida: TBytesStream;
  LTexto: TBytes;
begin
  Result := Detectar(ABytes, ATexto);
  if (Result <> cdBinario) or not EsFormularioBinario(ABytes) then
    Exit;
  LEntrada := TBytesStream.Create(ABytes);
  LSalida := TBytesStream.Create;
  try
    try
      if ABytes[0] = $FF then
        ObjectResourceToText(LEntrada, LSalida)
      else
        ObjectBinaryToText(LEntrada, LSalida);
      LTexto := Copy(LSalida.Bytes, 0, LSalida.Size);
      // Lo normal es ASCII (los caracteres de fuera van como #233); por si acaso, UTF-8 o Windows-1252 como el resto.
      if EsUtf8Valido(LTexto) then
        ATexto := TEncoding.UTF8.GetString(LTexto)
      else
        ATexto := DecodificarAnsi(LTexto);
      if not TRegEx.IsMatch(Trim(Copy(ATexto, 1, Pos(#10, ATexto + #10) - 1)), CabeceraFormulario) then
        raise EConvertError.Create('no es un formulario');
      Result := cdFormularioBinario;
    except
      on Exception do
      begin
        // Un formulario dañado sigue siendo un binario: no se indexa, como antes.
        ATexto := '';
        Result := cdBinario;
      end;
    end;
  finally
    LSalida.Free;
    LEntrada.Free;
  end;
end;

class function TDetectorCodificacion.Nombre(ACodificacion: TCodificacion): string;
begin
  case ACodificacion of
    cdUtf8Bom: Result := 'utf-8-bom';
    cdUtf16Le: Result := 'utf-16le';
    cdUtf16Be: Result := 'utf-16be';
    cdUtf8: Result := 'utf-8';
    cdAnsi: Result := 'windows-1252';
    cdFormularioBinario: Result := 'formulario-binario';
  else
    Result := 'binario';
  end;
end;

end.
