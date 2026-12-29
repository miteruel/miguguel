// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Multimedia;

// Ficheros de imagen, vídeo y sonido de la carpeta de un trabajo, para la página /multimedia. No se indexan: se buscan
// en disco al pedir la página. El cliente nunca envía una ruta absoluta: envía una ruta relativa a la raíz del
// trabajo, que ResolverRuta valida antes de abrir nada.

interface

type
  TTipoMedia = (tmImagen, tmVideo, tmAudio);

  /// <summary>Un fichero multimedia de la carpeta de un trabajo.</summary>
  TArchivoMedia = record
    /// <summary>Ruta relativa a la raíz del trabajo, con «\».</summary>
    Ruta: string;
    Nombre: string;
    Tipo: TTipoMedia;
    Bytes: Int64;
  end;

  /// <summary>Qué hacer con la cabecera Range de una petición.</summary>
  TResultadoRango = (rrNinguno, rrValido, rrNoSatisfacible);

  TMultimedia = class sealed
  public const
    /// <summary>Cuántos ficheros de la carpeta se miran como mucho.</summary>
    MaximoVisitados = 200000;
    /// <summary>Cuántos ficheros multimedia se devuelven como mucho.</summary>
    MaximoMedia = 2000;
  public
    /// <summary>True si la extensión (con o sin punto, sin distinguir mayúsculas) es de imagen, vídeo o sonido.</summary>
    class function TipoDe(const AExtension: string; out ATipo: TTipoMedia): Boolean; static;
    /// <summary>Tipo MIME para servir un fichero con esa extensión.</summary>
    class function TipoMime(const AExtension: string): string; static;
    /// <summary>
    /// Imágenes, vídeos y sonidos bajo ARaiz, respetando las exclusiones del trabajo. Ordenados por tipo (vídeo,
    /// sonido, imagen) y por ruta.
    /// </summary>
    class function Buscar(const ARaiz: string; const AExclusiones: TArray<string>): TArray<TArchivoMedia>; static;
    /// <summary>
    /// Valida una ruta relativa que viene del cliente y la convierte en absoluta. False si sale de la raíz (.., unidad,
    /// ruta absoluta, flujo alternativo), pasa por una carpeta excluida, no es multimedia o no existe.
    /// </summary>
    class function ResolverRuta(const ARaiz: string; const AExclusiones: TArray<string>; const ARelativa: string;
      out AAbsoluta: string): Boolean; static;
    /// <summary>
    /// Interpreta «bytes=a-b», «bytes=a-» o «bytes=-n» para un fichero de ATamano bytes. Con una cabecera vacía, de
    /// otra unidad o con varios rangos devuelve rrNinguno (se sirve entero).
    /// </summary>
    class function Rango(const ACabecera: string; ATamano: Int64; out AInicio, AFin: Int64): TResultadoRango; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Indexador.Exclusiones;

const
  Imagenes: array[0..8] of string = ('png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'svg', 'avif', 'ico');
  Videos: array[0..4] of string = ('mp4', 'webm', 'ogv', 'm4v', 'mov');
  Sonidos: array[0..7] of string = ('mp3', 'wav', 'ogg', 'oga', 'm4a', 'aac', 'flac', 'opus');

function Normalizada(const AExtension: string): string;
begin
  Result := LowerCase(Trim(AExtension));
  if Result.StartsWith('.') then
    Result := Copy(Result, 2, MaxInt);
end;

class function TMultimedia.TipoDe(const AExtension: string; out ATipo: TTipoMedia): Boolean;
var
  LExtension: string;
begin
  LExtension := Normalizada(AExtension);
  Result := True;
  if MatchStr(LExtension, Imagenes) then
    ATipo := tmImagen
  else if MatchStr(LExtension, Videos) then
    ATipo := tmVideo
  else if MatchStr(LExtension, Sonidos) then
    ATipo := tmAudio
  else
  begin
    ATipo := tmImagen;
    Result := False;
  end;
end;

class function TMultimedia.TipoMime(const AExtension: string): string;
var
  LExtension: string;
begin
  LExtension := Normalizada(AExtension);
  if LExtension = 'png' then Result := 'image/png'
  else if (LExtension = 'jpg') or (LExtension = 'jpeg') then Result := 'image/jpeg'
  else if LExtension = 'gif' then Result := 'image/gif'
  else if LExtension = 'webp' then Result := 'image/webp'
  else if LExtension = 'bmp' then Result := 'image/bmp'
  else if LExtension = 'svg' then Result := 'image/svg+xml'
  else if LExtension = 'avif' then Result := 'image/avif'
  else if LExtension = 'ico' then Result := 'image/x-icon'
  else if (LExtension = 'mp4') or (LExtension = 'm4v') then Result := 'video/mp4'
  else if LExtension = 'webm' then Result := 'video/webm'
  else if LExtension = 'ogv' then Result := 'video/ogg'
  else if LExtension = 'mov' then Result := 'video/quicktime'
  else if LExtension = 'mp3' then Result := 'audio/mpeg'
  else if LExtension = 'wav' then Result := 'audio/wav'
  else if (LExtension = 'ogg') or (LExtension = 'oga') or (LExtension = 'opus') then Result := 'audio/ogg'
  else if LExtension = 'm4a' then Result := 'audio/mp4'
  else if LExtension = 'aac' then Result := 'audio/aac'
  else if LExtension = 'flac' then Result := 'audio/flac'
  else Result := 'application/octet-stream';
end;

class function TMultimedia.Buscar(const ARaiz: string; const AExclusiones: TArray<string>): TArray<TArchivoMedia>;
var
  LPendientes: TStack<string>;
  LLista: TList<TArchivoMedia>;
  LDirectorio, LArchivo, LRaizCompleta: string;
  LArchivos, LSubdirectorios: TArray<string>;
  LMedia: TArchivoMedia;
  LTipo: TTipoMedia;
  LVisitados: Integer;
begin
  if not TDirectory.Exists(ARaiz) then
    Exit(nil);
  LRaizCompleta := IncludeTrailingPathDelimiter(TPath.GetFullPath(ARaiz));
  LLista := TList<TArchivoMedia>.Create;
  LPendientes := TStack<string>.Create;
  try
    LPendientes.Push(LRaizCompleta);
    LVisitados := 0;
    while (LPendientes.Count > 0) and (LVisitados < MaximoVisitados) and (LLista.Count < MaximoMedia) do
    begin
      LDirectorio := LPendientes.Pop;
      try
        LArchivos := TDirectory.GetFiles(LDirectorio);
        LSubdirectorios := TDirectory.GetDirectories(LDirectorio);
      except
        // Carpeta sin permiso de lectura: se omite sin parar la búsqueda.
        Continue;
      end;
      for LArchivo in LArchivos do
      begin
        Inc(LVisitados);
        if not TipoDe(ExtractFileExt(LArchivo), LTipo) then
          Continue;
        if TExclusiones.EsExcluido(ExtractFileName(LArchivo), AExclusiones) then
          Continue;
        if LLista.Count >= MaximoMedia then
          Break;
        LMedia.Nombre := ExtractFileName(LArchivo);
        LMedia.Ruta := Copy(LArchivo, Length(LRaizCompleta) + 1, MaxInt);
        LMedia.Tipo := LTipo;
        try
          LMedia.Bytes := TFile.GetSize(LArchivo);
        except
          LMedia.Bytes := 0;
        end;
        LLista.Add(LMedia);
      end;
      for LDirectorio in LSubdirectorios do
        if not TExclusiones.EsExcluido(ExtractFileName(ExcludeTrailingPathDelimiter(LDirectorio)), AExclusiones) then
          LPendientes.Push(IncludeTrailingPathDelimiter(LDirectorio));
    end;
    // Primero los vídeos, luego el sonido y las imágenes; dentro de cada tipo, por ruta.
    LLista.Sort(TComparer<TArchivoMedia>.Construct(
      function(const A, B: TArchivoMedia): Integer
      const
        Orden: array[TTipoMedia] of Integer = (2, 0, 1);
      begin
        Result := Orden[A.Tipo] - Orden[B.Tipo];
        if Result = 0 then
          Result := CompareText(A.Ruta, B.Ruta);
      end));
    Result := LLista.ToArray;
  finally
    LPendientes.Free;
    LLista.Free;
  end;
end;

class function TMultimedia.ResolverRuta(const ARaiz: string; const AExclusiones: TArray<string>;
  const ARelativa: string; out AAbsoluta: string): Boolean;
var
  LRelativa, LRaizCompleta, LCompleta, LParte: string;
  LTipo: TTipoMedia;
  LPartes: TArray<string>;
  I: Integer;
begin
  Result := False;
  AAbsoluta := '';
  LRelativa := Trim(ARelativa).Replace('/', '\');
  if (LRelativa = '') or (ARaiz = '') then
    Exit;
  // Unidad (C:), flujo alternativo (a.mp4:x), ruta absoluta o UNC, y caracteres de control.
  if (Pos(':', LRelativa) > 0) or LRelativa.StartsWith('\') then
    Exit;
  for I := 1 to Length(LRelativa) do
    if LRelativa[I] < ' ' then
      Exit;
  LPartes := LRelativa.Split(['\']);
  for LParte in LPartes do
    if (LParte = '') or (LParte = '.') or (LParte = '..') then
      Exit;
  if not TipoDe(ExtractFileExt(LRelativa), LTipo) then
    Exit;
  // Una carpeta o el propio fichero excluidos por el trabajo no se sirven.
  for I := 0 to Integer(Length(LPartes)) - 1 do
    if TExclusiones.EsExcluido(LPartes[I], AExclusiones) then
      Exit;
  LRaizCompleta := IncludeTrailingPathDelimiter(TPath.GetFullPath(ARaiz));
  LCompleta := TPath.GetFullPath(TPath.Combine(LRaizCompleta, LRelativa));
  if not LCompleta.StartsWith(LRaizCompleta, True) then
    Exit;
  if not TFile.Exists(LCompleta) then
    Exit;
  AAbsoluta := LCompleta;
  Result := True;
end;

class function TMultimedia.Rango(const ACabecera: string; ATamano: Int64; out AInicio, AFin: Int64): TResultadoRango;
var
  LTexto, LDesde, LHasta: string;
  LPosicion: Integer;
  LInicio, LFin: Int64;
begin
  AInicio := 0;
  AFin := ATamano - 1;
  LTexto := Trim(ACabecera);
  if not LTexto.StartsWith('bytes=', True) then
    Exit(rrNinguno);
  LTexto := Trim(Copy(LTexto, 7, MaxInt));
  if (LTexto = '') or (Pos(',', LTexto) > 0) then
    Exit(rrNinguno);
  LPosicion := Pos('-', LTexto);
  if LPosicion = 0 then
    Exit(rrNinguno);
  LDesde := Trim(Copy(LTexto, 1, LPosicion - 1));
  LHasta := Trim(Copy(LTexto, LPosicion + 1, MaxInt));
  if ATamano <= 0 then
    Exit(rrNinguno);

  if LDesde = '' then
  begin
    // «bytes=-n»: los n últimos bytes.
    if not TryStrToInt64(LHasta, LFin) or (LFin <= 0) then
      Exit(rrNoSatisfacible);
    if LFin > ATamano then
      LFin := ATamano;
    AInicio := ATamano - LFin;
    AFin := ATamano - 1;
    Exit(rrValido);
  end;
  if not TryStrToInt64(LDesde, LInicio) or (LInicio < 0) then
    Exit(rrNinguno);
  if LInicio >= ATamano then
    Exit(rrNoSatisfacible);
  if LHasta = '' then
    LFin := ATamano - 1
  else if not TryStrToInt64(LHasta, LFin) or (LFin < LInicio) then
    Exit(rrNinguno)
  else if LFin > ATamano - 1 then
    LFin := ATamano - 1;
  AInicio := LInicio;
  AFin := LFin;
  Result := rrValido;
end;

end.
