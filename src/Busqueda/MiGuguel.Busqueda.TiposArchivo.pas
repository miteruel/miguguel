// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.TiposArchivo;

interface

type
  /// <summary>Cómo se interpretaría un tipo de archivo si se añade al trabajo.</summary>
  TNivelTipo = (ntAnalisisCompleto, ntSoloTexto, ntFormato, ntNoInterpretable);

  /// <summary>Un tipo de archivo (extensión) encontrado en la carpeta del trabajo.</summary>
  TTipoArchivo = record
    Extension: string;
    Archivos: Integer;
    Bytes: Int64;
    Nivel: TNivelTipo;
  end;

  /// <summary>
  /// Recuento de las extensiones de una carpeta y clasificación de cómo se interpretarían: análisis completo (un
  /// analizador propio), solo texto (se indexan sus líneas), formato con adaptador (CSV, DOCX...) o no interpretable
  /// (binario). Respeta las exclusiones del trabajo. Solo lee la carpeta y una muestra de cada tipo.
  /// </summary>
  TTiposArchivo = class sealed
  public const
    MaximoArchivos = 200000;
    BytesMuestra = 4096;
  public
    class function Recuento(const ARaiz: string; const AExclusiones: TArray<string>): TArray<TTipoArchivo>; static;
    /// <summary>Clasifica una extensión. ARutaMuestra es un archivo de ese tipo, para decidir si es texto o binario.</summary>
    class function Nivel(const AExtension, ARutaMuestra: string): TNivelTipo; static;
    class function TextoNivel(ANivel: TNivelTipo): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Classes,
  System.Generics.Defaults,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Adaptadores.Registro,
  MiGuguel.Indexador.Exclusiones,
  MiGuguel.Parsers.Registro;

type
  TAcumulado = record
    Archivos: Integer;
    Bytes: Int64;
    Muestra: string;
  end;

class function TTiposArchivo.TextoNivel(ANivel: TNivelTipo): string;
begin
  case ANivel of
    ntAnalisisCompleto: Result := 'Análisis completo';
    ntSoloTexto: Result := 'Solo texto';
    ntFormato: Result := 'Formato (contenido)';
  else
    Result := 'No interpretable';
  end;
end;

class function TTiposArchivo.Nivel(const AExtension, ARutaMuestra: string): TNivelTipo;
var
  LRegistro: TRegistroAnalizadores;
  LBytes: TBytes;
  LFlujo: TFileStream;
  LLeidos, I: Integer;
begin
  LRegistro := CrearRegistroPorDefecto;
  try
    if LRegistro.TieneAnalizador(AExtension) then
      Exit(ntAnalisisCompleto);
  finally
    LRegistro.Free;
  end;
  if TAdaptadores.Obtener(AExtension) <> nil then
    Exit(ntFormato);

  // Sin analizador ni adaptador: texto si la muestra no tiene bytes nulos; binario si los tiene.
  Result := ntSoloTexto;
  if (ARutaMuestra = '') or (not TFile.Exists(ARutaMuestra)) then
    Exit;
  SetLength(LBytes, BytesMuestra);
  LFlujo := TFileStream.Create(ARutaMuestra, fmOpenRead or fmShareDenyNone);
  try
    LLeidos := LFlujo.Read(LBytes[0], BytesMuestra);
  finally
    LFlujo.Free;
  end;
  for I := 0 to LLeidos - 1 do
    if LBytes[I] = 0 then
      Exit(ntNoInterpretable);
end;

class function TTiposArchivo.Recuento(const ARaiz: string; const AExclusiones: TArray<string>): TArray<TTipoArchivo>;
var
  LAcumulado: TDictionary<string, TAcumulado>;
  LPendientes: TStack<string>;
  LDirectorio, LArchivo, LExtension: string;
  LArchivos, LSubdirectorios: TArray<string>;
  LDato: TAcumulado;
  LLista: TList<TTipoArchivo>;
  LTipo: TTipoArchivo;
  LClave: string;
  LTotal: Integer;
begin
  LLista := TList<TTipoArchivo>.Create;
  LAcumulado := TDictionary<string, TAcumulado>.Create;
  LPendientes := TStack<string>.Create;
  try
    if not TDirectory.Exists(ARaiz) then
      Exit(nil);
    LPendientes.Push(ARaiz);
    LTotal := 0;
    while (LPendientes.Count > 0) and (LTotal < MaximoArchivos) do
    begin
      LDirectorio := LPendientes.Pop;
      try
        LArchivos := TDirectory.GetFiles(LDirectorio);
        LSubdirectorios := TDirectory.GetDirectories(LDirectorio);
      except
        // Carpeta sin permiso de lectura: se omite, sin parar el recuento.
        Continue;
      end;

      for LArchivo in LArchivos do
      begin
        if TExclusiones.EsExcluido(ExtractFileName(LArchivo), AExclusiones) then
          Continue;
        LExtension := LowerCase(Copy(ExtractFileExt(LArchivo), 2, MaxInt));
        if LExtension = '' then
          Continue;
        Inc(LTotal);
        if LAcumulado.TryGetValue(LExtension, LDato) then
        begin
          Inc(LDato.Archivos);
        end
        else
        begin
          LDato := Default(TAcumulado);
          LDato.Archivos := 1;
          LDato.Muestra := LArchivo;
        end;
        try
          LDato.Bytes := LDato.Bytes + TFile.GetSize(LArchivo);
        except
          // Archivo que desaparece durante el recuento: cuenta sin tamaño.
        end;
        LAcumulado.AddOrSetValue(LExtension, LDato);
      end;

      for LDirectorio in LSubdirectorios do
        if not TExclusiones.EsExcluido(ExtractFileName(LDirectorio), AExclusiones) then
          LPendientes.Push(LDirectorio);
    end;

    for LClave in LAcumulado.Keys do
    begin
      LDato := LAcumulado[LClave];
      LTipo.Extension := LClave;
      LTipo.Archivos := LDato.Archivos;
      LTipo.Bytes := LDato.Bytes;
      LTipo.Nivel := Nivel(LClave, LDato.Muestra);
      LLista.Add(LTipo);
    end;

    // Primero los más frecuentes; a igualdad, por nombre.
    LLista.Sort(TComparer<TTipoArchivo>.Construct(
      function(const A, B: TTipoArchivo): Integer
      begin
        Result := B.Archivos - A.Archivos;
        if Result = 0 then
          Result := CompareText(A.Extension, B.Extension);
      end));
    Result := LLista.ToArray;
  finally
    LPendientes.Free;
    LAcumulado.Free;
    LLista.Free;
  end;
end;

end.
