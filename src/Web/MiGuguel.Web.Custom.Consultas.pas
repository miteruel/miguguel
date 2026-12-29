// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Custom.Consultas;

// Consultas de los proyectos custom de TuGuguel sobre su propio índice: buscar texto, usos de un nombre, dependencias de
// una unidad y leer un archivo indexado. Las usan sus páginas, su API JSON y su servidor MCP. No registra rutas (lo hace
// MiGuguel.Web.Custom.Codigo), así que se puede probar con las pruebas de MiGuguel.
// Un archivo se pide siempre por su id o por una ruta que ya está en el índice: nunca se lee una ruta cualquiera.

interface

uses
  System.JSON,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Dependencias;

type
  /// <summary>Un archivo indexado leído del disco. Motivo no vacío si no se ha podido leer.</summary>
  TArchivoLeido = record
    Id: Integer;
    Ruta: string;
    Lineas: TArray<string>;
    Motivo: string;
  end;

  TConsultasCustom = class sealed
  public const
    /// <summary>Archivos como mucho por búsqueda o por usos.</summary>
    MaxResultados = 50;
    /// <summary>Un archivo más grande no se muestra entero: es un dato, no código.</summary>
    MaxBytesArchivo = 4 * 1024 * 1024;
  public
    /// <summary>Archivos cuyo contenido casa con el texto (sintaxis de la búsqueda de MiGuguel), hasta ALimite.</summary>
    class function Buscar(const ATexto: string; ALimite: Integer; out ATotal: Integer): TArray<TArchivoEncontrado>; static;
    /// <summary>Archivos que usan un identificador, con sus líneas, hasta ALimite.</summary>
    class function Usos(const ANombre: string; ALimite: Integer; out ATotal: Integer): TArray<TArchivoEncontrado>; static;
    /// <summary>Lo que usa una unidad y quién la usa, por sus cláusulas uses.</summary>
    class procedure Dependencias(const AUnidad: string; out AUsa, AUsadaPor: TArray<TRelacionUnidad>); static;
    /// <summary>Id del archivo indexado con esa ruta (admite / y mayúsculas distintas); 0 si no está en el índice.</summary>
    class function IdDeRuta(const ARuta: string): Integer; static;
    /// <summary>Lee un archivo indexado por su id, con la codificación que tenga.</summary>
    class function LeerArchivo(AId: Integer): TArchivoLeido; static;
    /// <summary>Respuestas de la API JSON. El llamador libera el objeto.</summary>
    class function BuscarJson(const ATexto: string; ALimite: Integer): TJSONObject; static;
    class function UsosJson(const ANombre: string; ALimite: Integer): TJSONObject; static;
    class function DependenciasJson(const AUnidad: string): TJSONObject; static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.Math,
  System.SysUtils,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Notas,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Nucleo.Rutas;

type
  TPaginaBuscador = reference to function(APagina: Integer; out ATotal: Integer): TArray<TArchivoEncontrado>;

/// <summary>Junta páginas del buscador (de TamanoPagina en TamanoPagina) hasta ALimite archivos o el total.</summary>
function Paginas(ALimite: Integer; const APagina: TPaginaBuscador; out ATotal: Integer): TArray<TArchivoEncontrado>;
var
  LPagina: Integer;
  LTanda: TArray<TArchivoEncontrado>;
begin
  Result := nil;
  ATotal := 0;
  ALimite := EnsureRange(ALimite, 1, TConsultasCustom.MaxResultados);
  LPagina := 1;
  repeat
    LTanda := APagina(LPagina, ATotal);
    Result := Result + LTanda;
    Inc(LPagina);
  until (Length(LTanda) = 0) or (Length(Result) >= ALimite) or (Length(Result) >= ATotal);
  if Length(Result) > ALimite then
    SetLength(Result, ALimite);
end;

class function TConsultasCustom.Buscar(const ATexto: string; ALimite: Integer; out ATotal: Integer): TArray<TArchivoEncontrado>;
var
  LConsulta: TConsulta;
begin
  ATotal := 0;
  if Trim(ATexto) = '' then
    Exit(nil);
  LConsulta := TParserConsulta.Analizar(Trim(ATexto));
  Result := Paginas(ALimite,
    function(APagina: Integer; out ATotalPagina: Integer): TArray<TArchivoEncontrado>
    begin
      // Contenido no toma el lock de lectura por su cuenta (Usos y RutaArchivo, sí).
      TFabricaConexiones.BloquearLectura;
      try
        Result := TBuscador.Contenido(LConsulta, APagina, ATotalPagina);
      finally
        TFabricaConexiones.DesbloquearLectura;
      end;
    end, ATotal);
end;

class function TConsultasCustom.Usos(const ANombre: string; ALimite: Integer; out ATotal: Integer): TArray<TArchivoEncontrado>;
var
  LConsulta: TConsulta;
  LNombre: string;
begin
  ATotal := 0;
  LNombre := Trim(ANombre);
  if LNombre = '' then
    Exit(nil);
  LConsulta := TParserConsulta.Analizar('');
  Result := Paginas(ALimite,
    function(APagina: Integer; out ATotalPagina: Integer): TArray<TArchivoEncontrado>
    begin
      Result := TBuscador.Usos(LNombre, LConsulta, APagina, ATotalPagina);
    end, ATotal);
end;

class procedure TConsultasCustom.Dependencias(const AUnidad: string; out AUsa, AUsadaPor: TArray<TRelacionUnidad>);
begin
  AUsa := nil;
  AUsadaPor := nil;
  if Trim(AUnidad) = '' then
    Exit;
  // TDependencias toma el lock por su cuenta. Raíz vacía: todos los trabajos del proyecto.
  AUsa := TDependencias.Usa(Trim(AUnidad), '');
  AUsadaPor := TDependencias.UsadaPor(Trim(AUnidad), '');
end;

class function TConsultasCustom.IdDeRuta(const ARuta: string): Integer;
begin
  if Trim(ARuta) = '' then
    Exit(0);
  Result := TNotas.IdArchivo(TRutas.Normalizar(Trim(ARuta).Replace('/', '\')));
end;

class function TConsultasCustom.LeerArchivo(AId: Integer): TArchivoLeido;
var
  LBytes: TBytes;
  LTexto: string;
  LLista: TStringList;
begin
  Result := Default(TArchivoLeido);
  Result.Id := AId;
  if AId > 0 then
    Result.Ruta := TBuscador.RutaArchivo(AId);
  if Result.Ruta = '' then
  begin
    Result.Motivo := 'Ese archivo no está en el índice.';
    Exit;
  end;
  if not TFile.Exists(Result.Ruta) then
  begin
    Result.Motivo := 'El archivo ya no está en el disco; reindexa el trabajo.';
    Exit;
  end;
  if TFile.GetSize(Result.Ruta) > MaxBytesArchivo then
  begin
    Result.Motivo := 'El archivo pasa de ' + IntToStr(MaxBytesArchivo div (1024 * 1024)) + ' MB: no se muestra.';
    Exit;
  end;
  try
    LBytes := TFile.ReadAllBytes(Result.Ruta);
  except
    on E: Exception do
    begin
      Result.Motivo := 'No se puede leer: ' + E.Message;
      Exit;
    end;
  end;
  TDetectorCodificacion.DetectarParaLeer(LBytes, LTexto);
  LLista := TStringList.Create;
  try
    LLista.Text := LTexto;
    Result.Lineas := LLista.ToStringArray;
  finally
    LLista.Free;
  end;
end;

function ArchivosJson(const AArchivos: TArray<TArchivoEncontrado>): TJSONArray;
var
  LArchivo: TArchivoEncontrado;
  LLinea: TLineaEncontrada;
  LObjeto, LObjetoLinea: TJSONObject;
  LLineas: TJSONArray;
begin
  Result := TJSONArray.Create;
  for LArchivo in AArchivos do
  begin
    LObjeto := TJSONObject.Create;
    Result.AddElement(LObjeto);
    LObjeto.AddPair('id', TJSONNumber.Create(LArchivo.Id));
    LObjeto.AddPair('ruta', LArchivo.Ruta);
    LLineas := TJSONArray.Create;
    LObjeto.AddPair('lineas', LLineas);
    for LLinea in LArchivo.Lineas do
    begin
      LObjetoLinea := TJSONObject.Create;
      LLineas.AddElement(LObjetoLinea);
      LObjetoLinea.AddPair('numero', TJSONNumber.Create(LLinea.Numero));
      LObjetoLinea.AddPair('texto', LLinea.Texto);
      if LLinea.Contexto <> '' then
        LObjetoLinea.AddPair('rutina', LLinea.Contexto);
    end;
  end;
end;

class function TConsultasCustom.BuscarJson(const ATexto: string; ALimite: Integer): TJSONObject;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  LArchivos := Buscar(ATexto, ALimite, LTotal);
  Result := TJSONObject.Create;
  Result.AddPair('consulta', Trim(ATexto));
  Result.AddPair('total', TJSONNumber.Create(LTotal));
  Result.AddPair('archivos', ArchivosJson(LArchivos));
end;

class function TConsultasCustom.UsosJson(const ANombre: string; ALimite: Integer): TJSONObject;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  LArchivos := Usos(ANombre, ALimite, LTotal);
  Result := TJSONObject.Create;
  Result.AddPair('nombre', Trim(ANombre));
  Result.AddPair('total', TJSONNumber.Create(LTotal));
  Result.AddPair('archivos', ArchivosJson(LArchivos));
end;

function RelacionesJson(const ARelaciones: TArray<TRelacionUnidad>): TJSONArray;
var
  LRelacion: TRelacionUnidad;
  LObjeto: TJSONObject;
begin
  Result := TJSONArray.Create;
  for LRelacion in ARelaciones do
  begin
    LObjeto := TJSONObject.Create;
    Result.AddElement(LObjeto);
    LObjeto.AddPair('nombre', LRelacion.Nombre);
    LObjeto.AddPair('seccion', LRelacion.Seccion);
    LObjeto.AddPair('archivo_id', TJSONNumber.Create(LRelacion.ArchivoId));
  end;
end;

class function TConsultasCustom.DependenciasJson(const AUnidad: string): TJSONObject;
var
  LUsa, LUsadaPor: TArray<TRelacionUnidad>;
begin
  Dependencias(AUnidad, LUsa, LUsadaPor);
  Result := TJSONObject.Create;
  Result.AddPair('unidad', Trim(AUnidad));
  Result.AddPair('usa', RelacionesJson(LUsa));
  Result.AddPair('usada_por', RelacionesJson(LUsadaPor));
end;

end.
