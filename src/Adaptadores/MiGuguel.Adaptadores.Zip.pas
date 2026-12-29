// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Adaptadores.Zip;

interface

uses
  System.SysUtils;

type
  /// <summary>Entrada de un ZIP según su directorio central (sin descomprimir nada).</summary>
  TEntradaZip = record
    Nombre: string;
    Comprimido: Int64;
    Descomprimido: Int64;
  end;

  /// <summary>
  /// Acceso seguro a un ZIP (base de DOCX, XLSX). Lee el directorio central antes de descomprimir y rechaza
  /// entradas demasiado grandes o con una razón de compresión sospechosa (zip bombs). No admite ZIP64.
  /// </summary>
  TZipSeguro = class sealed
  public
    const
      MaximoEntradas = 2000;
      MaximoBytesEntrada = 20 * 1024 * 1024;
      MaximoBytesTotales = 60 * 1024 * 1024;
      /// <summary>Por encima de este tamaño, una razón de compresión de 100:1 se considera sospechosa.</summary>
      UmbralRazonSospechosa = 1024 * 1024;
  public
    class function Entradas(const ARuta: string): TArray<TEntradaZip>; static;
    /// <summary>Contenido de una entrada, tras comprobar sus límites. Lanza EAdaptadorError si no es válida.</summary>
    class function Leer(const ARuta, ANombre: string): TBytes; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.IOUtils,
  System.Zip,
  MiGuguel.Adaptadores.Interfaz;

function LeerU16(const ADatos: TBytes; APosicion: Integer): Integer;
begin
  Result := ADatos[APosicion] or (ADatos[APosicion + 1] shl 8);
end;

function LeerU32(const ADatos: TBytes; APosicion: Integer): Int64;
begin
  Result := Int64(ADatos[APosicion]) or (Int64(ADatos[APosicion + 1]) shl 8) or
    (Int64(ADatos[APosicion + 2]) shl 16) or (Int64(ADatos[APosicion + 3]) shl 24);
end;

class function TZipSeguro.Entradas(const ARuta: string): TArray<TEntradaZip>;
var
  LDatos: TBytes;
  LFin, LPosicion, LTotal, LOffset, LNombreLen, LExtraLen, LComentarioLen, I: Integer;
  LEntrada: TEntradaZip;
  LLista: TArray<TEntradaZip>;
  LBytesTotales: Int64;
begin
  LDatos := TFile.ReadAllBytes(ARuta);
  // El registro de fin de directorio central está al final, seguido de un comentario de hasta 64 KB.
  LFin := -1;
  for I := Integer(Length(LDatos)) - 22 downto Integer(Length(LDatos)) - 65557 do
    if (I >= 0) and (LeerU32(LDatos, I) = $06054B50) then
    begin
      LFin := I;
      Break;
    end;
  if LFin < 0 then
    raise EAdaptadorError.Create(Tr('No es un ZIP válido (falta el directorio central).'));

  LTotal := LeerU16(LDatos, LFin + 10);
  LOffset := Integer(LeerU32(LDatos, LFin + 16));
  if (LTotal = $FFFF) or (LOffset = Integer($FFFFFFFF)) then
    raise EAdaptadorError.Create(Tr('ZIP64 no admitido.'));
  if LTotal > MaximoEntradas then
    raise EAdaptadorError.Create(Tr('Demasiadas entradas en el ZIP.'));

  SetLength(LLista, LTotal);
  LBytesTotales := 0;
  LPosicion := LOffset;
  for I := 0 to LTotal - 1 do
  begin
    if (LPosicion < 0) or (LPosicion + 46 > Length(LDatos)) or (LeerU32(LDatos, LPosicion) <> $02014B50) then
      raise EAdaptadorError.Create(Tr('Directorio central dañado.'));
    LEntrada.Comprimido := LeerU32(LDatos, LPosicion + 20);
    LEntrada.Descomprimido := LeerU32(LDatos, LPosicion + 24);
    LNombreLen := LeerU16(LDatos, LPosicion + 28);
    LExtraLen := LeerU16(LDatos, LPosicion + 30);
    LComentarioLen := LeerU16(LDatos, LPosicion + 32);
    LEntrada.Nombre := TEncoding.UTF8.GetString(LDatos, LPosicion + 46, LNombreLen);
    LLista[I] := LEntrada;

    if LEntrada.Descomprimido > MaximoBytesEntrada then
      raise EAdaptadorError.Create(TrF('Entrada demasiado grande dentro del ZIP: %s', [LEntrada.Nombre]));
    if (LEntrada.Descomprimido > UmbralRazonSospechosa) and
      (LEntrada.Descomprimido > LEntrada.Comprimido * 100) then
      raise EAdaptadorError.Create(TrF('Razón de compresión sospechosa: %s', [LEntrada.Nombre]));
    Inc(LBytesTotales, LEntrada.Descomprimido);
    if LBytesTotales > MaximoBytesTotales then
      raise EAdaptadorError.Create(Tr('El ZIP descomprime demasiado.'));

    LPosicion := LPosicion + 46 + LNombreLen + LExtraLen + LComentarioLen;
  end;
  Result := LLista;
end;

class function TZipSeguro.Leer(const ARuta, ANombre: string): TBytes;
var
  LZip: TZipFile;
  LBytes: TBytes;
  LEntrada: TEntradaZip;
  LEncontrada: Boolean;
begin
  LEncontrada := False;
  for LEntrada in Entradas(ARuta) do
    if SameText(LEntrada.Nombre, ANombre) then
    begin
      LEncontrada := True;
      Break;
    end;
  if not LEncontrada then
    raise EAdaptadorError.Create(TrF('Falta la entrada %s en el ZIP.', [ANombre]));

  LZip := TZipFile.Create;
  try
    LZip.Open(ARuta, zmRead);
    LZip.Read(ANombre, LBytes);
    LZip.Close;
  finally
    LZip.Free;
  end;
  Result := LBytes;
end;

end.
