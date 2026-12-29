// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.RutaLarga;

interface

uses
  System.SysUtils;

type
  /// <summary>
  /// Operaciones de disco que valen también con rutas de más de MAX_PATH (260) caracteres. Sin el prefijo «\\?\» Windows
  /// las rechaza aunque el sistema de archivos las admita, y un proyecto con carpetas profundas pasa del límite al
  /// archivarlo (raiz\_Archivados\...) o al copiarlo. Cada operación llama a la API de Windows con la ruta extendida, sin
  /// las comprobaciones de System.IOUtils. Si algo falla, lanza EInOutError con el mensaje del sistema.
  /// </summary>
  TRutaLarga = class sealed
  public const
    /// <summary>A partir de esta longitud se añade el prefijo. Con margen: una carpeta debe dejar sitio a un nombre 8.3.</summary>
    LongitudMaxima = 240;
  public
    /// <summary>
    /// La ruta con el prefijo «\\?\» (o «\\?\UNC\» si es de red) cuando es absoluta y larga; si no, tal cual. Con el
    /// prefijo Windows no resuelve «..» ni «/»: se normaliza antes.
    /// </summary>
    class function Extendida(const ARuta: string): string; static;
    /// <summary>True si existe un archivo (no una carpeta) en ARuta.</summary>
    class function ExisteArchivo(const ARuta: string): Boolean; static;
    /// <summary>True si existe algo (archivo o carpeta) en ARuta.</summary>
    class function Existe(const ARuta: string): Boolean; static;
    /// <summary>Crea ACarpeta y las carpetas que le falten por encima.</summary>
    class procedure CrearCarpetas(const ACarpeta: string); static;
    /// <summary>Mueve un archivo. No sobrescribe; entre discos distintos, copia y borra.</summary>
    class procedure Mover(const AOrigen, ADestino: string); static;
    /// <summary>Copia un archivo; con ASobrescribir = False falla si el destino existe.</summary>
    class procedure Copiar(const AOrigen, ADestino: string; ASobrescribir: Boolean); static;
    /// <summary>
    /// El contenido de un archivo. Con una ruta corta es TFile.ReadAllBytes; con una larga, un TFileStream sobre la ruta
    /// extendida (TFile rechaza las rutas de más de MAX_PATH).
    /// </summary>
    class function LeerBytes(const ARuta: string): TBytes; static;
    /// <summary>Tamaño en bytes de un archivo (TFile.GetSize con una ruta corta).</summary>
    class function Tamano(const ARuta: string): Int64; static;
    /// <summary>Fecha de la última escritura, en hora local (TFile.GetLastWriteTime con una ruta corta).</summary>
    class function FechaModificacion(const ARuta: string): TDateTime; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.IOUtils,
  Winapi.Windows;

const
  Prefijo = '\\?\';
  PrefijoUnc = '\\?\UNC\';

/// <summary>Lanza EInOutError con el mensaje ya traducido. Quien llama lee SysErrorMessage(GetLastError) en los argumentos de
/// TrF, antes de que nada más cambie el último error.</summary>
procedure Fallo(const AMensaje: string);
begin
  raise EInOutError.Create(AMensaje);
end;

/// <summary>Ruta absoluta y normalizada con GetFullPathName, sin el tope de MAX_PATH. Si falla, la de entrada.</summary>
function Completa(const ARuta: string): string;
var
  LParte: PChar;
  LLongitud: DWORD;
begin
  LLongitud := GetFullPathName(PChar(ARuta), 0, nil, LParte);
  if LLongitud = 0 then
    Exit(ARuta);
  SetLength(Result, LLongitud);
  LLongitud := GetFullPathName(PChar(ARuta), LLongitud, PChar(Result), LParte);
  if LLongitud = 0 then
    Exit(ARuta);
  SetLength(Result, LLongitud);
end;

class function TRutaLarga.Extendida(const ARuta: string): string;
begin
  Result := ARuta;
  if (Length(Result) < LongitudMaxima) or Result.StartsWith(Prefijo) then
    Exit;
  Result := Completa(Result.Replace('/', '\'));
  if Result.StartsWith('\\') then
    Result := PrefijoUnc + Copy(Result, 3, MaxInt)
  else if (Length(Result) >= 3) and (Result[2] = ':') and (Result[3] = '\') then
    Result := Prefijo + Result;
end;

class function TRutaLarga.ExisteArchivo(const ARuta: string): Boolean;
var
  LAtributos: DWORD;
begin
  LAtributos := GetFileAttributes(PChar(Extendida(ARuta)));
  Result := (LAtributos <> INVALID_FILE_ATTRIBUTES) and (LAtributos and FILE_ATTRIBUTE_DIRECTORY = 0);
end;

class function TRutaLarga.Existe(const ARuta: string): Boolean;
begin
  Result := GetFileAttributes(PChar(Extendida(ARuta))) <> INVALID_FILE_ATTRIBUTES;
end;

class procedure TRutaLarga.CrearCarpetas(const ACarpeta: string);
var
  LCarpeta, LPadre: string;
begin
  LCarpeta := ExcludeTrailingPathDelimiter(ACarpeta);
  if (LCarpeta = '') or Existe(LCarpeta) then
    Exit;
  LPadre := ExtractFileDir(LCarpeta);
  // Una raíz («E:», «\\servidor\recurso») ya existe o no se puede crear: ahí se para.
  if (LPadre <> '') and (LPadre <> LCarpeta) then
    CrearCarpetas(LPadre);
  if not CreateDirectory(PChar(Extendida(LCarpeta)), nil) and (GetLastError <> ERROR_ALREADY_EXISTS) then
    Fallo(TrF('No se pudo crear la carpeta «%s»: %s', [LCarpeta, SysErrorMessage(GetLastError)]));
end;

class procedure TRutaLarga.Mover(const AOrigen, ADestino: string);
begin
  if not MoveFileEx(PChar(Extendida(AOrigen)), PChar(Extendida(ADestino)), MOVEFILE_COPY_ALLOWED) then
    Fallo(TrF('No se pudo mover «%s»: %s', [AOrigen, SysErrorMessage(GetLastError)]));
end;

class procedure TRutaLarga.Copiar(const AOrigen, ADestino: string; ASobrescribir: Boolean);
begin
  if not CopyFile(PChar(Extendida(AOrigen)), PChar(Extendida(ADestino)), not ASobrescribir) then
    Fallo(TrF('No se pudo copiar «%s»: %s', [AOrigen, SysErrorMessage(GetLastError)]));
end;

/// <summary>Atributos de un archivo con su ruta extendida. Lanza EInOutError si no se pueden leer.</summary>
procedure Atributos(const ARuta: string; out ADatos: TWin32FileAttributeData);
begin
  if not GetFileAttributesEx(PChar(TRutaLarga.Extendida(ARuta)), GetFileExInfoStandard, @ADatos) then
    Fallo(TrF('No se pudo leer «%s»: %s', [ARuta, SysErrorMessage(GetLastError)]));
end;

class function TRutaLarga.LeerBytes(const ARuta: string): TBytes;
var
  LFlujo: TFileStream;
begin
  if Length(ARuta) < LongitudMaxima then
    Exit(TFile.ReadAllBytes(ARuta));
  LFlujo := TFileStream.Create(Extendida(ARuta), fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, LFlujo.Size);
    if Length(Result) > 0 then
      LFlujo.ReadBuffer(Result, Length(Result));
  finally
    LFlujo.Free;
  end;
end;

class function TRutaLarga.Tamano(const ARuta: string): Int64;
var
  LDatos: TWin32FileAttributeData;
begin
  if Length(ARuta) < LongitudMaxima then
    Exit(TFile.GetSize(ARuta));
  Atributos(ARuta, LDatos);
  Result := Int64(LDatos.nFileSizeHigh) shl 32 or LDatos.nFileSizeLow;
end;

class function TRutaLarga.FechaModificacion(const ARuta: string): TDateTime;
var
  LDatos: TWin32FileAttributeData;
  LLocal: TFileTime;
  LSistema: TSystemTime;
begin
  if Length(ARuta) < LongitudMaxima then
    Exit(TFile.GetLastWriteTime(ARuta));
  Atributos(ARuta, LDatos);
  if not FileTimeToLocalFileTime(LDatos.ftLastWriteTime, LLocal) or not FileTimeToSystemTime(LLocal, LSistema) then
    Fallo(TrF('No se pudo leer la fecha de «%s»: %s', [ARuta, SysErrorMessage(GetLastError)]));
  Result := SystemTimeToDateTime(LSistema);
end;

end.
