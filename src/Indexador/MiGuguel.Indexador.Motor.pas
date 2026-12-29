// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Indexador.Motor;

interface

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Parsers.Interfaz,
  MiGuguel.Parsers.Registro;

type
  TEstadisticasIndexado = record
    CarpetasRecorridas: Integer;
    CarpetasBorradas: Integer;
    ArchivosNuevos: Integer;
    ArchivosModificados: Integer;
    ArchivosSinCambios: Integer;
    ArchivosBorrados: Integer;
    Errores: TArray<string>;
  end;

  /// <summary>
  /// Indexado incremental de un trabajo. Recorre la raíz (sin las exclusiones), registra carpetas
  /// y nombres, y solo reanaliza los archivos cuyo tamaño/fecha o hash han cambiado. Lo que ya no
  /// existe se borra del índice. Cada operación de BD va en una unidad: lock de la conexión compartida
  /// + transacción propia. Entre unidades el lock se suelta, así que pausar, cancelar o las peticiones
  /// web no esperan a todo el trabajo.
  /// Los archivos se tratan en dos pasos: preparar (leer del disco, calcular el hash y analizar, sin el lock) y
  /// aplicar (escribir en la base). Lo preparado se aplica por lotes, en una transacción por lote y un punto de
  /// guardado por archivo: un archivo que falla se deshace solo, y el lock solo se retiene mientras se escribe.
  /// </summary>
  TMotorIndexador = class
  strict private
    const
      BaseLinea = 4194304;
      /// <summary>Un lote se aplica al llegar a cualquiera de estos topes.</summary>
      MaxArchivosLote = 50;
      MaxBytesLote = 4 * 1024 * 1024;
      MaxMsLote = 1000;
  strict private
    type
      TResultadoProceso = (prNuevo, prModificado, prSinCambios, prIgnorado);
      /// <summary>Qué hay que escribir para un archivo ya preparado.</summary>
      TAccionArchivo = (
        /// <summary>Sin cambios: como mucho, actualizar la fecha o completar referencias.</summary>
        aaSinCambios,
        /// <summary>No se indexa (demasiado grande): solo se anota en ignorados.</summary>
        aaIgnorar,
        /// <summary>No se puede indexar (formato, binario): se quita del índice y se anota.</summary>
        aaQuitar,
        /// <summary>Nuevo o modificado: se guarda su contenido.</summary>
        aaGuardar,
        /// <summary>Falló al prepararlo (por ejemplo, no se pudo leer).</summary>
        aaError);
      TArchivoPreparado = record
        Ruta, Minusculas, Nombre, Extension: string;
        IdCarpeta: Integer;
        Existe: Boolean;
        Id: Integer;
        Accion: TAccionArchivo;
        Tamano: Int64;
        Fecha, Hash, Codificacion: string;
        /// <summary>Solo en aaSinCambios: la fecha cambió pero el contenido no.</summary>
        ActualizarFecha: Boolean;
        /// <summary>Solo en aaSinCambios: archivo de antes del esquema v5, al que le faltan las referencias.</summary>
        CompletarReferencias: Boolean;
        Motivo, Detalle: string;
        Analisis: TResultadoAnalisis;
      end;
      TFalloArchivo = record
        Ruta, Mensaje: string;
      end;
      /// <summary>Archivo tal como lo devuelve la enumeración de su carpeta: ya trae tamaño y fecha, sin más viajes al disco.</summary>
      TEntradaDisco = record
        Ruta: string;
        Tamano: Int64;
        Fecha: TDateTime;
      end;
      /// <summary>Contenido de una carpeta leído de una vez.</summary>
      TContenidoCarpeta = record
        Archivos: TArray<TEntradaDisco>;
        Carpetas: TArray<string>;
      end;
      /// <summary>Lo que el índice ya sabe de un archivo del trabajo, leído de una vez al empezar (CargarFilas).</summary>
      TFilaArchivo = record
        Id: Integer;
        Tamano: Int64;
        Fecha, Hash: string;
      end;
  strict private
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: TTrabajo;
    /// <summary>Ramas quitadas del índice para este trabajo: no se recorren ni se cuentan.</summary>
    FRamas: TArray<string>;
    /// <summary>Ruta del archivo que se está indexando (la necesitan los miembros de proyecto para resolver rutas relativas).</summary>
    FRutaActual: string;
    FContinuar: TFunc<Boolean>;
    FEstadisticas: TEstadisticasIndexado;
    FErrores: TList<string>;
    FArchivosVistos: TDictionary<string, Boolean>;
    FCarpetasVistas: TDictionary<string, Boolean>;
    /// <summary>
    /// Carpetas (en minúsculas) cuyo recorrido falló a medias en esta indexación. Lo que cuelga de ellas no se ha podido
    /// ver, pero no ha desaparecido: EliminarNoVistos no lo toca, y se conserva lo de la indexación anterior.
    /// </summary>
    FCarpetasFallidas: TList<string>;
    /// <summary>Carpetas (id) con archivos procesados o borrados en esta indexación: solo ellas recalculan su recuento.</summary>
    FCarpetasTocadas: TDictionary<Integer, Boolean>;
    FTotal: Integer;
    FProcesados: Integer;
    /// <summary>Archivo que se está tratando ahora mismo: se muestra en el detalle del trabajo.</summary>
    FArchivoActual: string;
    /// <summary>Identifica esta indexación en el historial de cambios (fecha y hora de inicio con milisegundos).</summary>
    FCorrida: string;
    /// <summary>Archivos preparados que aún no se han escrito, y su tamaño acumulado.</summary>
    FLote: TList<TArchivoPreparado>;
    FBytesLote: Int64;
    FInicioLote: Int64;
    /// <summary>Contenido de las carpetas ya leídas al contar: el recorrido las reutiliza en vez de enumerarlas otra vez.</summary>
    FContenidos: TDictionary<string, TContenidoCarpeta>;
    /// <summary>Carpetas bajo la raíz que son de otro trabajo (ruta en minúsculas): el recuento las salta igual que el
    /// recorrido, que no las registra.</summary>
    FCarpetasAjenas: TDictionary<string, Boolean>;
    /// <summary>Tamaño y fecha de los archivos de la carpeta que se está recorriendo (clave: ruta en minúsculas).</summary>
    FInfoCarpeta: TDictionary<string, TEntradaDisco>;
    /// <summary>
    /// Los archivos que el trabajo tenía al empezar (clave: ruta en minúsculas) y, por id, los que tienen referencias,
    /// los .pas sin la marca «unidad Pascal v5» y los que llevan la de «módulo Python v2». Antes eran cuatro consultas por
    /// archivo, con el lock: en proyecto-a (2 898 archivos, sin cambios) 39 s de los 113 de la pasada. Ver docs\HOJA_DE_RUTA.md, B2.
    /// </summary>
    FFilas: TDictionary<string, TFilaArchivo>;
    FConReferencias: TDictionary<Integer, Boolean>;
    FSinMarcaPascal: TDictionary<Integer, Boolean>;
    FConMarcaModulo: TDictionary<Integer, Boolean>;
    FSinMarcaCSharp: TDictionary<Integer, Boolean>;

    function PuedeContinuar: Boolean;
    procedure EnUnidad(AAccion: TProc);
    function ExtensionDe(const ARuta: string): string;
    function ContarCandidatos(const ARuta: string): Integer;
    /// <summary>Enumera la carpeta una sola vez (archivos con tamaño y fecha, y subcarpetas). Usa lo guardado al contar si existe.</summary>
    function LeerCarpeta(const ARuta: string; AConsumir: Boolean): TContenidoCarpeta;
    procedure ActualizarProgreso;
    /// <summary>Llena FFilas y los tres conjuntos por id con una consulta cada uno. Se llama con el lock.</summary>
    procedure CargarFilas;
    function Consulta(const ASql: string; const AValores: array of Variant): TFDQuery;
    function UltimoId: Integer;
    function FormatearFecha(const AFecha: TDateTime): string;
    function EsIndexable(const AExtension: string): Boolean;
    /// <summary>
    /// Analiza el texto con el analizador de la extensión y, si nombra sus módulos por el archivo
    /// (IAnalizadorConModulo, como Python), le deja añadir el símbolo del módulo a partir de la ruta.
    /// </summary>
    function AnalizarTexto(const AExtension, ARuta, ATexto: string): TResultadoAnalisis;
    procedure RecorrerCarpeta(const ARuta: string; AIdPadre: Integer);
    function RegistrarCarpeta(const ARuta: string; AIdPadre: Integer): Integer;
    procedure ProcesarArchivoEnLote(const ARuta: string; AIdCarpeta: Integer);
    /// <summary>Lee, calcula el hash y analiza el archivo. Solo toma el lock para la consulta de su fila.</summary>
    function PrepararArchivo(const ARuta: string; AIdCarpeta: Integer): TArchivoPreparado;
    /// <summary>Escribe un archivo preparado. Se llama con el lock y la transacción del lote.</summary>
    function AplicarArchivo(const AArchivo: TArchivoPreparado): TResultadoProceso;
    /// <summary>Escribe los archivos preparados pendientes en una transacción.</summary>
    procedure AplicarLote;
    procedure InsertarNombre(const ATipo: string; AId: Integer; const ANombre: string);
    procedure GuardarReferencias(AIdArchivo: Integer; const AResultado: TResultadoAnalisis);
    procedure GuardarMiembros(AIdArchivo: Integer; const ARutaProyecto: string; const AResultado: TResultadoAnalisis);
    procedure LimpiarContenido(AIdArchivo: Integer);
    procedure RegistrarIgnorado(const ARuta, AMotivo, ADetalle: string);
    /// <summary>
    /// Los submódulos de git que el .gitmodules de la raíz nombra y cuya carpeta está vacía (no se han descargado) se
    /// anotan como ignorados: sin esto parece que faltan unidades sin explicación. Solo mira la raíz del trabajo.
    /// </summary>
    procedure AvisarSubmodulosVacios;
    procedure RegistrarCambio(const ARuta, ATipo: string);
    procedure InsertarContenido(AIdArchivo: Integer; const AResultado: TResultadoAnalisis);
    procedure EliminarNoVistos;
    /// <summary>True si la ruta (en minúsculas) es una carpeta fallida o está dentro de una.</summary>
    function BajoCarpetaFallida(const ARutaMinusculas: string): Boolean;
    procedure ActualizarContadores;
  public
    /// <summary>Niveles de carpetas bajo la raíz que se recorren. 0 = sin límite. Lo fija el arranque (ProfundidadMaxima).</summary>
    class var ProfundidadMaxima: Integer;
    constructor Create(AConexion: TFDConnection; ARegistro: TRegistroAnalizadores);
    destructor Destroy; override;
    /// <summary>Indexa el trabajo. AContinuar (opcional) se consulta por archivo para cancelar o pausar.</summary>
    function Indexar(const ATrabajo: TTrabajo; AContinuar: TFunc<Boolean> = nil): TEstadisticasIndexado;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Diagnostics,
  System.Hash,
  Winapi.Windows,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.Variants,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Errores,
  MiGuguel.Datos.Fases,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Adaptadores.Interfaz,
  MiGuguel.Adaptadores.Registro,
  MiGuguel.Datos.Fotos,
  MiGuguel.Datos.Instantaneas,
  MiGuguel.Datos.Ramas,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Indexador.Exclusiones,
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.RutaLarga,
  MiGuguel.Nucleo.Subpalabras;

const
  /// <summary>
  /// Las firmas de módulo vigentes de los lenguajes que nombran el módulo por el archivo (IAnalizadorConModulo). Un archivo
  /// sin ninguna se vuelve a analizar una vez, aunque no haya cambiado.
  /// </summary>
  CondicionMarcaModulo = 'firma LIKE ''módulo Python v2 %'' OR firma LIKE ''módulo JavaScript v1 %'' ' +
    'OR firma LIKE ''módulo ActionScript v1 %'' OR firma LIKE ''módulo MXML v1 %''';

/// <summary>Enlaces simbólicos y uniones de carpeta: no se siguen, para evitar ciclos y duplicados.</summary>
constructor TMotorIndexador.Create(AConexion: TFDConnection; ARegistro: TRegistroAnalizadores);
begin
  inherited Create;
  FConexion := AConexion;
  FRegistro := ARegistro;
  FErrores := TList<string>.Create;
  FArchivosVistos := TDictionary<string, Boolean>.Create;
  FCarpetasVistas := TDictionary<string, Boolean>.Create;
  FCarpetasFallidas := TList<string>.Create;
  FCarpetasTocadas := TDictionary<Integer, Boolean>.Create;
  FLote := TList<TArchivoPreparado>.Create;
  FContenidos := TDictionary<string, TContenidoCarpeta>.Create;
  FCarpetasAjenas := TDictionary<string, Boolean>.Create;
  FInfoCarpeta := TDictionary<string, TEntradaDisco>.Create;
  FFilas := TDictionary<string, TFilaArchivo>.Create;
  FConReferencias := TDictionary<Integer, Boolean>.Create;
  FSinMarcaPascal := TDictionary<Integer, Boolean>.Create;
  FConMarcaModulo := TDictionary<Integer, Boolean>.Create;
  FSinMarcaCSharp := TDictionary<Integer, Boolean>.Create;
end;

destructor TMotorIndexador.Destroy;
begin
  FConMarcaModulo.Free;
  FSinMarcaCSharp.Free;
  FSinMarcaPascal.Free;
  FConReferencias.Free;
  FFilas.Free;
  FInfoCarpeta.Free;
  FCarpetasAjenas.Free;
  FContenidos.Free;
  FLote.Free;
  FCarpetasTocadas.Free;
  FCarpetasFallidas.Free;
  FCarpetasVistas.Free;
  FArchivosVistos.Free;
  FErrores.Free;
  inherited;
end;

function HashSha256(const ABytes: TBytes): string;
var
  LHash: THashSHA2;
begin
  LHash := THashSHA2.Create;
  LHash.Update(ABytes);
  Result := LHash.HashAsString;
end;

function TMotorIndexador.PuedeContinuar: Boolean;
begin
  Result := (not Assigned(FContinuar)) or FContinuar();
end;

procedure TMotorIndexador.EnUnidad(AAccion: TProc);
var
  LConfirmada: Boolean;
begin
  TFabricaConexiones.Bloquear;
  try
    FConexion.StartTransaction;
    LConfirmada := False;
    try
      AAccion;
      LConfirmada := True;
    finally
      if LConfirmada then
        FConexion.Commit
      else
        FConexion.Rollback;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

procedure TMotorIndexador.CargarFilas;

  procedure LlenarIds(ADestino: TDictionary<Integer, Boolean>; const ASql: string);
  var
    LConsulta: TFDQuery;
  begin
    LConsulta := Consulta(ASql, [FTrabajo.Id]);
    try
      while not LConsulta.Eof do
      begin
        ADestino.AddOrSetValue(LConsulta.Fields[0].AsInteger, True);
        LConsulta.Next;
      end;
    finally
      LConsulta.Close;
      LConsulta.Free;
    end;
  end;

var
  LConsulta: TFDQuery;
  LFila: TFilaArchivo;
begin
  FFilas.Clear;
  FConReferencias.Clear;
  FSinMarcaPascal.Clear;
  FConMarcaModulo.Clear;
  FSinMarcaCSharp.Clear;
  LConsulta := Consulta('SELECT id, ruta_minusculas, tamano, fecha_modificacion, hash FROM archivos WHERE trabajo_id = ?',
    [FTrabajo.Id]);
  try
    while not LConsulta.Eof do
    begin
      LFila.Id := LConsulta.Fields[0].AsInteger;
      LFila.Tamano := LConsulta.Fields[2].AsLargeInt;
      LFila.Fecha := LConsulta.Fields[3].AsString;
      LFila.Hash := LConsulta.Fields[4].AsString;
      FFilas.AddOrSetValue(LConsulta.Fields[1].AsString, LFila);
      LConsulta.Next;
    end;
  finally
    LConsulta.Close;
    LConsulta.Free;
  end;
  LlenarIds(FConReferencias, 'SELECT a.id FROM archivos a WHERE a.trabajo_id = ? AND ' +
    'EXISTS (SELECT 1 FROM referencias r WHERE r.archivo_id = a.id)');
  LlenarIds(FSinMarcaPascal, 'SELECT DISTINCT s.archivo_id FROM archivos a JOIN simbolos s ON s.archivo_id = a.id ' +
    'WHERE a.trabajo_id = ? AND s.tipo = ''unit'' AND (s.firma IS NULL OR s.firma NOT LIKE ''unidad Pascal v5%'')');
  LlenarIds(FConMarcaModulo, 'SELECT DISTINCT s.archivo_id FROM archivos a JOIN simbolos s ON s.archivo_id = a.id ' +
    'WHERE a.trabajo_id = ? AND s.tipo = ''unit'' AND (' + CondicionMarcaModulo + ')');
  LlenarIds(FSinMarcaCSharp, 'SELECT DISTINCT s.archivo_id FROM archivos a JOIN simbolos s ON s.archivo_id = a.id ' +
    'WHERE a.trabajo_id = ? AND a.extension = ''cs'' AND s.tipo = ''unit'' AND (s.firma IS NULL OR s.firma NOT LIKE ''espacio C# v2 %'')');
end;

function TMotorIndexador.Consulta(const ASql: string; const AValores: array of Variant): TFDQuery;
begin
  Result := TFDQuery.Create(nil);
  try
    Result.Connection := FConexion;
    Result.Open(ASql, AValores);
  except
    Result.Free;
    raise;
  end;
end;

function TMotorIndexador.UltimoId: Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := Consulta('SELECT last_insert_rowid()', []);
  try
    Result := LConsulta.Fields[0].AsInteger;
  finally
    LConsulta.Close;
    LConsulta.Free;
  end;
end;

function TMotorIndexador.FormatearFecha(const AFecha: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', AFecha);
end;

function TMotorIndexador.EsIndexable(const AExtension: string): Boolean;
begin
  Result := MatchText(AExtension, FTrabajo.Extensiones);
end;

function TMotorIndexador.Indexar(const ATrabajo: TTrabajo; AContinuar: TFunc<Boolean>): TEstadisticasIndexado;
var
  LTarea: ITarea;
  LMedida: IMedida;
begin
  LTarea := TPerfil.Tarea('indexar.archivos', ATrabajo.Id);
  FTrabajo := ATrabajo;
  FTrabajo.RutaRaiz := TRutas.Normalizar(ATrabajo.RutaRaiz);
  FRamas := TRamas.Excluidas(FConexion, ATrabajo.Id);
  FContinuar := AContinuar;
  FArchivosVistos.Clear;
  FCarpetasVistas.Clear;
  FCarpetasFallidas.Clear;
  FContenidos.Clear;
  FErrores.Clear;
  FLote.Clear;
  FBytesLote := 0;
  FEstadisticas := Default(TEstadisticasIndexado);
  // Los ignorados y los cambios son los de la última ejecución: se parte de cero.
  FCorrida := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now);
  EnUnidad(procedure
    var
      LMedida: IMedida;
    begin
      LMedida := TPerfil.Medir('indexar.bloque.limpieza');
      FConexion.ExecSQL('DELETE FROM ignorados WHERE trabajo_id = ?', [ATrabajo.Id]);
      FConexion.ExecSQL('DELETE FROM cambios WHERE trabajo_id = ?', [ATrabajo.Id]);
      AvisarSubmodulosVacios;
      // El historial conserva las últimas 200 indexaciones: se recortan las anteriores a las 199 más recientes.
      FConexion.ExecSQL('DELETE FROM cambios_historial WHERE trabajo_id = ? AND corrida NOT IN ' +
        '(SELECT corrida FROM cambios_historial WHERE trabajo_id = ? GROUP BY corrida ORDER BY corrida DESC LIMIT 199)',
        [ATrabajo.Id, ATrabajo.Id]);
    end);
  EnUnidad(procedure
    var
      LMedida: IMedida;
    begin
      LMedida := TPerfil.Medir('indexar.bloque.cargar_filas');
      CargarFilas;
    end);

  if not TDirectory.Exists(FTrabajo.RutaRaiz) then
    raise ETrabajoInvalido.Create(TrF('La carpeta raíz no existe: %s', [FTrabajo.RutaRaiz]));

  // Recuento previo (solo disco): el progreso se muestra como archivos procesados sobre el total.
  FProcesados := 0;
  // El recorrido entero del disco se hace aquí una vez (LeerCarpeta guarda lo leído): en una unidad de red es lo que más pesa.
  LMedida := TPerfil.Medir('indexar.bloque.leer_disco');
  EnUnidad(procedure
    var
      LConsulta: TFDQuery;
      LRaiz: string;
    begin
      // La raíz misma y lo que cuelga de ella. Sin LIKE: la barra invertida de las rutas es su carácter de escape.
      FCarpetasAjenas.Clear;
      LRaiz := TRutas.Minusculas(ExcludeTrailingPathDelimiter(FTrabajo.RutaRaiz));
      LConsulta := Consulta('SELECT ruta_minusculas FROM carpetas WHERE trabajo_id <> ? AND (ruta_minusculas = ? OR ' +
        'substr(ruta_minusculas, 1, ?) = ?)', [FTrabajo.Id, LRaiz, Length(LRaiz) + 1, LRaiz + PathDelim]);
      try
        while not LConsulta.Eof do
        begin
          FCarpetasAjenas.AddOrSetValue(LConsulta.Fields[0].AsString, True);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
    end);
  FTotal := ContarCandidatos(FTrabajo.RutaRaiz);
  LMedida := nil;
  EnUnidad(procedure
    begin
      FConexion.ExecSQL('UPDATE trabajos SET archivos_totales = ?, archivos_procesados = 0, progreso = 0 WHERE id = ?',
        [FTotal, FTrabajo.Id]);
    end);

  RecorrerCarpeta(FTrabajo.RutaRaiz, 0);
  FContenidos.Clear;
  FInfoCarpeta.Clear;
  // Lo preparado se escribe también si se ha cancelado: el trabajo ya está hecho.
  AplicarLote;

  // Sin el recorrido completo no se sabe qué ha desaparecido: solo se borra si terminó.
  // Cada paso va en su propio bloque bajo el cerrojo: así se suelta entre uno y otro y el trazado dice cuál retiene.
  if PuedeContinuar then
  begin
    // Fuera de EnUnidad: busca lo que sobra y lo borra en pasos cortos, soltando el cerrojo entre uno y otro.
    LMedida := TPerfil.Medir('indexar.bloque.eliminar_no_vistos');
    EliminarNoVistos;
    LMedida := nil;
  end;
  if PuedeContinuar then
    EnUnidad(procedure
      var
        LMedida: IMedida;
      begin
        LMedida := TPerfil.Medir('indexar.bloque.contadores');
        ActualizarContadores;
      end);
  if PuedeContinuar then
    EnUnidad(procedure
      var
        LMedida: IMedida;
      begin
        // Fotografía del trabajo: archivos, unidades y rutinas tras una indexación completa.
        LMedida := TPerfil.Medir('indexar.bloque.fotos');
        TFotos.Registrar(FConexion, FTrabajo.Id);
      end);
  if PuedeContinuar then
  begin
    // Foto de las rutinas (firma y llamadas desde tests) de esta indexación, para el rastro y la cobertura.
    // Fuera de EnUnidad: toma el lock por pasos y lo suelta entre uno y otro.
    LMedida := TPerfil.Medir('indexar.bloque.instantaneas');
    TInstantaneas.Registrar(FConexion, FTrabajo.Id, FCorrida);
    LMedida := nil;
  end;
  EnUnidad(procedure
    begin
      ActualizarProgreso;
    end);

  FEstadisticas.Errores := FErrores.ToArray;
  Result := FEstadisticas;
end;

/// <summary>Cuántos separadores de carpeta tiene el texto.</summary>
function ContarSeparadores(const ATexto: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(ATexto) do
    if ATexto[I] = '\' then
      Inc(Result);
end;

procedure TMotorIndexador.RecorrerCarpeta(const ARuta: string; AIdPadre: Integer);
var
  LContenido: TContenidoCarpeta;
  LEntrada: TEntradaDisco;
  LArchivo, LCarpeta: string;
  LId: Integer;
begin
  if not PuedeContinuar then
    Exit;
  // Cada nivel bajo la raíz cuenta una vez; más allá del límite la carpeta entera se omite.
  if (ProfundidadMaxima > 0) and
    (ContarSeparadores(ARuta) - ContarSeparadores(FTrabajo.RutaRaiz) > ProfundidadMaxima) then
    Exit;
  try
    EnUnidad(procedure
      var
        LMedida: IMedida;
      begin
        LMedida := TPerfil.Medir('indexar.carpeta.registrar');
        LId := RegistrarCarpeta(ARuta, AIdPadre);
      end);
    if LId < 0 then
    begin
      // La ruta ya es de otro trabajo: la carpeta y su contenido se omiten y se anota.
      FErrores.Add(TrF('Carpeta %s: ya pertenece a otro trabajo; se omite', [ARuta]));
      Exit;
    end;
    Inc(FEstadisticas.CarpetasRecorridas);

    LContenido := LeerCarpeta(ARuta, True);
    FInfoCarpeta.Clear;
    for LEntrada in LContenido.Archivos do
      FInfoCarpeta.AddOrSetValue(TRutas.Minusculas(LEntrada.Ruta), LEntrada);
    for LEntrada in LContenido.Archivos do
    begin
      LArchivo := LEntrada.Ruta;
      if not PuedeContinuar then
        Break;
      // Mismo filtro que ContarCandidatos, para que procesados nunca supere al total.
      if TExclusiones.EsExcluido(ExtractFileName(LArchivo), FTrabajo.Exclusiones) or
        not EsIndexable(ExtensionDe(LArchivo)) then
        Continue;
      FArchivoActual := LArchivo;
      ProcesarArchivoEnLote(LArchivo, LId);
    end;

    FInfoCarpeta.Clear;
    for LCarpeta in LContenido.Carpetas do
    begin
      if not PuedeContinuar then
        Break;
      if TExclusiones.EsExcluidaCarpeta(LCarpeta, FTrabajo.RutaRaiz, FTrabajo.Exclusiones) or
        TRamas.EstaExcluida(LCarpeta, FRamas) then
        Continue;
      RecorrerCarpeta(LCarpeta, LId);
    end;
  except
    on E: Exception do
    begin
      FErrores.Add(TrF('Carpeta %s: %s', [ARuta, E.Message]));
      // Sin esto, lo que quedaba por ver de la carpeta contaba como desaparecido y EliminarNoVistos lo borraba del índice:
      // un «database is locked» pasajero se llevaba la carpeta entera (y el trabajo acababa «terminado»).
      FCarpetasFallidas.Add(TRutas.Minusculas(ARuta));
      TErrores.Registrar('indexado', FTrabajo.Id, ARuta, E.Message);
    end;
  end;
end;

function TMotorIndexador.RegistrarCarpeta(const ARuta: string; AIdPadre: Integer): Integer;
var
  LConsulta: TFDQuery;
  LMinusculas, LNombre: string;
begin
  LMinusculas := TRutas.Minusculas(ARuta);
  LNombre := ExtractFileName(ARuta);

  LConsulta := Consulta('SELECT id, trabajo_id FROM carpetas WHERE ruta_minusculas = ?', [LMinusculas]);
  try
    if LConsulta.Eof then
      Result := 0
    else
    begin
      Result := LConsulta.Fields[0].AsInteger;
      // La ruta es única en toda la base: si la carpeta es de otro trabajo no se reutiliza (se movería de trabajo).
      if LConsulta.Fields[1].AsInteger <> FTrabajo.Id then
        Exit(-1);
    end;
  finally
    LConsulta.Close;
    LConsulta.Free;
  end;

  if Result = 0 then
  begin
    // NULLIF(?, 0): el padre 0 significa "sin padre" (raíz). FireDAC no tipa bien un Null suelto.
    FConexion.ExecSQL(
      'INSERT INTO carpetas (trabajo_id, carpeta_padre_id, ruta, ruta_minusculas, nombre, num_archivos) VALUES (?, NULLIF(?, 0), ?, ?, ?, 0)',
      [FTrabajo.Id, AIdPadre, ARuta, LMinusculas, LNombre]);
    Result := UltimoId;
  end
  else
    FConexion.ExecSQL('UPDATE carpetas SET carpeta_padre_id = NULLIF(?, 0), nombre = ? WHERE id = ?',
      [AIdPadre, LNombre, Result]);

  InsertarNombre('carpeta', Result, LNombre);
  FCarpetasVistas.AddOrSetValue(LMinusculas, True);
end;

procedure TMotorIndexador.ProcesarArchivoEnLote(const ARuta: string; AIdCarpeta: Integer);
var
  LPreparado: TArchivoPreparado;
begin
  // Preparar no toma el lock salvo para leer la fila del archivo: leer del disco y analizar no frena a nadie.
  LPreparado := PrepararArchivo(ARuta, AIdCarpeta);
  if FLote.Count = 0 then
    FInicioLote := TStopwatch.GetTimeStamp;
  FLote.Add(LPreparado);
  Inc(FBytesLote, LPreparado.Tamano);
  Inc(FProcesados);
  if (FLote.Count >= MaxArchivosLote) or (FBytesLote >= MaxBytesLote) or
    ((TStopwatch.GetTimeStamp - FInicioLote) * 1000 div TStopwatch.Frequency >= MaxMsLote) then
    AplicarLote;
end;

procedure TMotorIndexador.AplicarLote;
var
  LFallos: TList<TFalloArchivo>;
  LFallo: TFalloArchivo;
  LNuevos, LModificados, LSinCambios: Integer;
  LArchivo: TArchivoPreparado;
  I: Integer;
begin
  if FLote.Count = 0 then
    Exit;
  LFallos := TList<TFalloArchivo>.Create;
  try
    LNuevos := 0;
    LModificados := 0;
    LSinCambios := 0;
    try
      EnUnidad(procedure
        var
          LMedida: IMedida;
          LPreparado: TArchivoPreparado;
          LResultado: TResultadoProceso;
          LFalloArchivo: TFalloArchivo;
        begin
          LMedida := TPerfil.Medir('indexar.bloque.lote');
          for LPreparado in FLote do
          begin
            // Transacción anidada por archivo (FireDAC la hace con un punto de guardado): si uno falla, se deshace
            // solo él y el lote sigue.
            FConexion.StartTransaction;
            try
              LResultado := AplicarArchivo(LPreparado);
              FConexion.Commit;
              case LResultado of
                prNuevo: Inc(LNuevos);
                prModificado: Inc(LModificados);
                prSinCambios: Inc(LSinCambios);
              end;
            except
              on E: Exception do
              begin
                FConexion.Rollback;
                LFalloArchivo.Ruta := LPreparado.Ruta;
                LFalloArchivo.Mensaje := E.Message;
                LFallos.Add(LFalloArchivo);
                RegistrarIgnorado(LPreparado.Ruta, 'error', E.Message);
              end;
            end;
          end;
          // El progreso va en la misma transacción que los archivos: nunca cuenta uno sin indexar.
          ActualizarProgreso;
        end);
      Inc(FEstadisticas.ArchivosNuevos, LNuevos);
      Inc(FEstadisticas.ArchivosModificados, LModificados);
      Inc(FEstadisticas.ArchivosSinCambios, LSinCambios);
    except
      on E: Exception do
      begin
        // No se pudo confirmar el lote: ninguno de sus archivos quedó escrito.
        LFallos.Clear;
        for I := 0 to Integer(FLote.Count) - 1 do
        begin
          LArchivo := FLote[I];
          LFallo.Ruta := LArchivo.Ruta;
          LFallo.Mensaje := E.Message;
          LFallos.Add(LFallo);
        end;
      end;
    end;
    FLote.Clear;
    FBytesLote := 0;
    // Los errores se anotan fuera de la transacción del lote, como antes de agrupar los archivos.
    for LFallo in LFallos do
    begin
      FErrores.Add(Format('%s: %s', [LFallo.Ruta, LFallo.Mensaje]));
      TErrores.Registrar('indexado', FTrabajo.Id, LFallo.Ruta, LFallo.Mensaje);
    end;
  finally
    LFallos.Free;
  end;
end;

function TMotorIndexador.AnalizarTexto(const AExtension, ARuta, ATexto: string): TResultadoAnalisis;
var
  LAnalizador: IAnalizadorArchivo;
  LConModulo: IAnalizadorConModulo;
begin
  LAnalizador := FRegistro.Obtener(AExtension);
  Result := LAnalizador.Analizar(ATexto);
  if Supports(LAnalizador, IAnalizadorConModulo, LConModulo) then
    LConModulo.CompletarModulo(ARuta, FTrabajo.RutaRaiz, Result);
end;

/// <summary>
/// Extensiones cuyo analizador guarda referencias: un archivo de estas sin ninguna se tiene por indexado antes del esquema
/// v5 y se completa. Los .dpr y .dpk las producen desde el 2026-11-30: los indexados antes se releen una vez. Los .dproj y
/// .groupproj no (solo miembros); cuando estaban en la lista, cada pasada los releía. Completar borra antes las referencias
/// y las dependencias del archivo, así que releer un programa no duplica nada.
/// </summary>
function ProduceReferencias(const AExtension: string): Boolean;
begin
  Result := MatchText(AExtension, ['pas', 'dfm', 'fmx', 'dpr', 'dpk']);
end;

function TMotorIndexador.PrepararArchivo(const ARuta: string; AIdCarpeta: Integer): TArchivoPreparado;
var
  LStream: TFileStream;
  LInfo: TEntradaDisco;
  LFechaDisco: TDateTime;
  LConsulta: TFDQuery;
  LTamanoAnterior: Int64;
  LFechaAnterior, LHashAnterior, LTexto: string;
  LTrabajoAnterior: Integer;
  LHayReferencias, LFaltaModulo: Boolean;
  LBytes: TBytes;
  LCodificacion: TCodificacion;
  LAdaptador: IAdaptadorFormato;
  LFragmentos: TArray<TFragmentoExtraido>;
  LFragmento: TFragmentoExtraido;
  LMedida, LMedidaAnalisis: IMedida;
  LFila: TFilaArchivo;
begin
  Result := Default(TArchivoPreparado);
  Result.Ruta := ARuta;
  Result.IdCarpeta := AIdCarpeta;
  Result.Nombre := ExtractFileName(ARuta);
  Result.Extension := LowerCase(Copy(ExtractFileExt(Result.Nombre), 2, MaxInt));
  Result.Minusculas := TRutas.Minusculas(ARuta);
  try
    LMedida := TPerfil.MedirArchivo(ARuta);
    if AIdCarpeta > 0 then
      FCarpetasTocadas.AddOrSetValue(AIdCarpeta, True);

    if FInfoCarpeta.TryGetValue(Result.Minusculas, LInfo) then
    begin
      Result.Tamano := LInfo.Tamano;
      LFechaDisco := LInfo.Fecha;
    end
    else
    begin
      LStream := TFileStream.Create(TRutaLarga.Extendida(ARuta), fmOpenRead or fmShareDenyNone);
      try
        Result.Tamano := LStream.Size;
      finally
        LStream.Free;
      end;
      LFechaDisco := TRutaLarga.FechaModificacion(ARuta);
    end;
    if Result.Tamano > FTrabajo.TamanoMax then
    begin
      Result.Accion := aaIgnorar;
      Result.Motivo := 'demasiado_grande';
      Result.Detalle := TrF('%d bytes (máximo %d)', [Result.Tamano, FTrabajo.TamanoMax]);
      Result.Tamano := 0;
      Exit;
    end;
    Result.Fecha := FormatearFecha(LFechaDisco);

    // Lo único que necesita la base: la fila del archivo, si ya tiene referencias y si le falta la marca del analizador.
    // Los archivos que el trabajo ya tenía se leyeron de una vez al empezar (CargarFilas); solo uno que no estaba (nuevo,
    // o de otro trabajo) se consulta aquí, con el lock.
    LTamanoAnterior := 0;
    LTrabajoAnterior := 0;
    LHayReferencias := True;
    LFaltaModulo := False;
    // Incluye la espera por el cerrojo: si sube mucho, alguien lo retiene (ver /bloqueos).
    LMedidaAnalisis := TPerfil.Medir('indexar.preparar.base');
    if FFilas.TryGetValue(Result.Minusculas, LFila) then
    begin
      Result.Existe := True;
      Result.Id := LFila.Id;
      LTrabajoAnterior := FTrabajo.Id;
      LTamanoAnterior := LFila.Tamano;
      LFechaAnterior := LFila.Fecha;
      LHashAnterior := LFila.Hash;
      if ProduceReferencias(Result.Extension) then
        LHayReferencias := FConReferencias.ContainsKey(Result.Id);
      if Supports(FRegistro.Obtener(Result.Extension), IAnalizadorConModulo) then
        LFaltaModulo := not FConMarcaModulo.ContainsKey(Result.Id);
      if Result.Extension = 'pas' then
        LFaltaModulo := LFaltaModulo or FSinMarcaPascal.ContainsKey(Result.Id);
      // Un .cs indexado antes de las referencias con tipo y de los using: su namespace no lleva «espacio C# v2».
      if Result.Extension = 'cs' then
        LFaltaModulo := LFaltaModulo or FSinMarcaCSharp.ContainsKey(Result.Id);
    end
    else
    begin
      TFabricaConexiones.Bloquear;
      try
        LConsulta := Consulta('SELECT id, trabajo_id, tamano, fecha_modificacion, hash FROM archivos WHERE ruta_minusculas = ?',
          [Result.Minusculas]);
        try
          Result.Existe := not LConsulta.Eof;
          if Result.Existe then
          begin
            Result.Id := LConsulta.FieldByName('id').AsInteger;
            LTrabajoAnterior := LConsulta.FieldByName('trabajo_id').AsInteger;
            LTamanoAnterior := LConsulta.FieldByName('tamano').AsLargeInt;
            LFechaAnterior := LConsulta.FieldByName('fecha_modificacion').AsString;
            LHashAnterior := LConsulta.FieldByName('hash').AsString;
          end;
        finally
          LConsulta.Close;
          LConsulta.Free;
        end;
        if Result.Existe and ProduceReferencias(Result.Extension) then
        begin
          LConsulta := Consulta('SELECT 1 FROM referencias WHERE archivo_id = ? LIMIT 1', [Result.Id]);
          try
            LHayReferencias := not LConsulta.Eof;
          finally
            LConsulta.Close;
            LConsulta.Free;
          end;
        end;
        // Un archivo de un lenguaje que nombra el módulo por el archivo (Python) indexado antes de que existiera ese
        // símbolo, o cuando el módulo se nombraba sin su paquete: se reanaliza entero una vez, aunque no haya cambiado,
        // para que sus dependencias se enlacen. La marca es la firma «módulo Python ...» del símbolo.
        if Result.Existe and Supports(FRegistro.Obtener(Result.Extension), IAnalizadorConModulo) then
        begin
          LConsulta := Consulta('SELECT 1 FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' ' +
            'AND (' + CondicionMarcaModulo + ') LIMIT 1', [Result.Id]);
          try
            LFaltaModulo := LConsulta.Eof;
          finally
            LConsulta.Close;
            LConsulta.Free;
          end;
        end;
        // Un .pas indexado antes de que el analizador guardara el padre de las clases: su unidad no lleva la marca
        // «unidad Pascal v2». Se reanaliza una vez, aunque no haya cambiado, para que el árbol de clases tenga la herencia.
        if Result.Existe and (Result.Extension = 'pas') then
        begin
          LConsulta := Consulta('SELECT 1 FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' ' +
            'AND (firma IS NULL OR firma NOT LIKE ''unidad Pascal v5%'') LIMIT 1', [Result.Id]);
          try
            LFaltaModulo := LFaltaModulo or not LConsulta.Eof;
          finally
            LConsulta.Close;
            LConsulta.Free;
          end;
        end;
        // Lo mismo con un .cs de antes de las referencias con tipo y de los using («espacio C# v2»).
        if Result.Existe and (Result.Extension = 'cs') then
        begin
          LConsulta := Consulta('SELECT 1 FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' ' +
            'AND (firma IS NULL OR firma NOT LIKE ''espacio C# v2 %'') LIMIT 1', [Result.Id]);
          try
            LFaltaModulo := LFaltaModulo or not LConsulta.Eof;
          finally
            LConsulta.Close;
            LConsulta.Free;
          end;
        end;
      finally
        TFabricaConexiones.Desbloquear;
      end;
    end;
    LMedidaAnalisis := nil;

    // La ruta es única en toda la base: si el archivo ya es de otro trabajo, no se toca (reubicarlo lo movería de trabajo).
    if Result.Existe and (LTrabajoAnterior <> FTrabajo.Id) then
    begin
      Result.Accion := aaIgnorar;
      Result.Motivo := 'otro_trabajo';
      Result.Detalle := TrF('ya pertenece al trabajo %d', [LTrabajoAnterior]);
      Result.Tamano := 0;
      Exit;
    end;

    // Mismo tamaño y misma fecha: no se lee el archivo (salvo que le falten las referencias).
    if Result.Existe and not LFaltaModulo and (Result.Tamano = LTamanoAnterior) and (Result.Fecha = LFechaAnterior) then
    begin
      Result.Accion := aaSinCambios;
      FArchivosVistos.AddOrSetValue(Result.Minusculas, True);
      if not LHayReferencias then
      begin
        // Archivo indexado antes del esquema v5: se completan solo las referencias, sin tocar el resto del índice.
        LMedidaAnalisis := TPerfil.Medir('indexar.preparar.completar_referencias');
        if TDetectorCodificacion.DetectarParaLeer(TRutaLarga.LeerBytes(ARuta), LTexto) <> cdBinario then
        begin
          Result.Analisis := AnalizarTexto(Result.Extension, ARuta, LTexto);
          Result.CompletarReferencias := True;
        end;
      end;
      Exit;
    end;

    LMedidaAnalisis := TPerfil.Medir('indexar.preparar.leer');
    LBytes := TRutaLarga.LeerBytes(ARuta);
    Result.Hash := HashSha256(LBytes);
    LMedidaAnalisis := nil;

    // Fecha cambiada pero contenido igual (por ejemplo, un guardado sin cambios): no se reanaliza.
    if Result.Existe and not LFaltaModulo and (Result.Hash = LHashAnterior) then
    begin
      Result.Accion := aaSinCambios;
      Result.ActualizarFecha := True;
      FArchivosVistos.AddOrSetValue(Result.Minusculas, True);
      if not LHayReferencias and (TDetectorCodificacion.DetectarParaLeer(LBytes, LTexto) <> cdBinario) then
      begin
        Result.Analisis := AnalizarTexto(Result.Extension, ARuta, LTexto);
        Result.CompletarReferencias := True;
      end;
      Exit;
    end;

    // Formatos que no son texto (ZIP, DOCX, XLSX, DB...): el adaptador da el texto con su ubicación.
    LAdaptador := TAdaptadores.Obtener(Result.Extension);
    if LAdaptador <> nil then
    begin
      try
        LFragmentos := LAdaptador.Extraer(ARuta);
      except
        on E: Exception do
        begin
          Result.Accion := aaQuitar;
          Result.Motivo := 'formato';
          Result.Detalle := E.Message;
          Exit;
        end;
      end;
      LTexto := '';
      for LFragmento in LFragmentos do
        LTexto := LTexto + '[' + LFragmento.Ubicacion + '] ' + LFragmento.Texto + sLineBreak;
      LCodificacion := cdUtf8;
    end
    else
      // Un .dfm binario (Delphi antiguo) se indexa pasado a texto: antes se quitaba del índice y la pasada siguiente lo
      // releía como nuevo (222 en proyecto-a).
      LCodificacion := TDetectorCodificacion.DetectarParaLeer(LBytes, LTexto);
    if LCodificacion = cdBinario then
    begin
      Result.Accion := aaQuitar;
      Result.Motivo := 'binario';
      Exit;
    end;

    LMedidaAnalisis := TPerfil.Medir('analizar.' + Result.Extension);
    Result.Analisis := AnalizarTexto(Result.Extension, ARuta, LTexto);
    LMedidaAnalisis := nil;
    Result.Codificacion := TDetectorCodificacion.Nombre(LCodificacion);
    Result.Accion := aaGuardar;
    FArchivosVistos.AddOrSetValue(Result.Minusculas, True);
  except
    on E: Exception do
    begin
      Result.Accion := aaError;
      Result.Detalle := E.Message;
      Result.Tamano := 0;
    end;
  end;
end;

function TMotorIndexador.AplicarArchivo(const AArchivo: TArchivoPreparado): TResultadoProceso;
var
  LId: Integer;
  LMedida: IMedida;
begin
  case AArchivo.Accion of
    aaError:
      raise Exception.Create(AArchivo.Detalle);
    aaIgnorar:
      begin
        RegistrarIgnorado(AArchivo.Ruta, AArchivo.Motivo, AArchivo.Detalle);
        Exit(prIgnorado);
      end;
    aaQuitar:
      begin
        if AArchivo.Existe then
          FConexion.ExecSQL('DELETE FROM archivos WHERE id = ?', [AArchivo.Id]);
        RegistrarIgnorado(AArchivo.Ruta, AArchivo.Motivo, AArchivo.Detalle);
        Exit(prIgnorado);
      end;
    aaSinCambios:
      begin
        if AArchivo.ActualizarFecha then
          FConexion.ExecSQL('UPDATE archivos SET tamano = ?, fecha_modificacion = ? WHERE id = ?',
            [AArchivo.Tamano, AArchivo.Fecha, AArchivo.Id]);
        if AArchivo.CompletarReferencias then
        begin
          FRutaActual := AArchivo.Ruta;
          // GuardarReferencias también escribe las dependencias: sin borrar antes las que hubiera, se duplicaban.
          FConexion.ExecSQL('DELETE FROM referencias WHERE archivo_id = ?', [AArchivo.Id]);
          FConexion.ExecSQL('DELETE FROM dependencias WHERE archivo_id = ?', [AArchivo.Id]);
          GuardarReferencias(AArchivo.Id, AArchivo.Analisis);
        end;
        Exit(prSinCambios);
      end;
  end;

  // aaGuardar. La fila se leyó al preparar, sin el lock del lote: si alguien la borró entretanto, se inserta de nuevo.
  LId := AArchivo.Id;
  if AArchivo.Existe then
  begin
    LimpiarContenido(LId);
    if FConexion.ExecSQL(
      'UPDATE archivos SET tamano = ?, fecha_modificacion = ?, hash = ?, codificacion_detectada = ?, fecha_indexado = ? WHERE id = ?',
      [AArchivo.Tamano, AArchivo.Fecha, AArchivo.Hash, AArchivo.Codificacion, FormatearFecha(Now), LId]) = 0 then
      LId := 0;
  end
  else
    LId := 0;
  if LId > 0 then
    Result := prModificado
  else
  begin
    FConexion.ExecSQL(
      'INSERT INTO archivos (trabajo_id, carpeta_id, ruta, ruta_minusculas, nombre, extension, tamano, fecha_modificacion, hash, codificacion_detectada, fecha_indexado) ' +
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [FTrabajo.Id, AArchivo.IdCarpeta, AArchivo.Ruta, AArchivo.Minusculas, AArchivo.Nombre, AArchivo.Extension,
       AArchivo.Tamano, AArchivo.Fecha, AArchivo.Hash, AArchivo.Codificacion, FormatearFecha(Now)]);
    LId := UltimoId;
    InsertarNombre('archivo', LId, AArchivo.Nombre);
    Result := prNuevo;
  end;

  FRutaActual := AArchivo.Ruta;
  LMedida := TPerfil.Medir('indexar.guardar_contenido');
  InsertarContenido(LId, AArchivo.Analisis);
  LMedida := nil;
  if Result = prNuevo then
    RegistrarCambio(AArchivo.Ruta, 'nuevo')
  else
    RegistrarCambio(AArchivo.Ruta, 'modificado');
end;

procedure TMotorIndexador.GuardarReferencias(AIdArchivo: Integer; const AResultado: TResultadoAnalisis);
var
  LReferencia: TReferenciaAnalizada;
  LDependencia: TDependenciaAnalizada;
begin
  for LReferencia in AResultado.Referencias do
    FConexion.ExecSQL('INSERT INTO referencias (archivo_id, nombre, linea, tipo) VALUES (?, ?, ?, ?)',
      [AIdArchivo, LReferencia.Nombre, LReferencia.Linea, LReferencia.Tipo]);
  for LDependencia in AResultado.Dependencias do
    FConexion.ExecSQL('INSERT INTO dependencias (archivo_id, unidad, nombre, seccion) VALUES (?, ?, ?, ?)',
      [AIdArchivo, LowerCase(LDependencia.Nombre), LDependencia.Nombre, LDependencia.Seccion]);
  GuardarMiembros(AIdArchivo, FRutaActual, AResultado);
end;

procedure TMotorIndexador.GuardarMiembros(AIdArchivo: Integer; const ARutaProyecto: string;
  const AResultado: TResultadoAnalisis);
var
  LMiembro: TMiembroProyecto;
  LAbsoluta: string;
begin
  FConexion.ExecSQL('DELETE FROM proyecto_miembros WHERE archivo_id = ?', [AIdArchivo]);
  for LMiembro in AResultado.Miembros do
  begin
    try
      // La ruta del miembro es relativa a la carpeta del archivo de proyecto.
      LAbsoluta := TRutas.Minusculas(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ARutaProyecto), LMiembro.Ruta)));
    except
      LAbsoluta := '';
    end;
    FConexion.ExecSQL('INSERT INTO proyecto_miembros (archivo_id, ruta, absoluta) VALUES (?, ?, ?)',
      [AIdArchivo, LMiembro.Ruta, LAbsoluta]);
  end;
end;

procedure TMotorIndexador.RegistrarIgnorado(const ARuta, AMotivo, ADetalle: string);
begin
  FConexion.ExecSQL('INSERT INTO ignorados (trabajo_id, ruta, motivo, detalle, fecha) VALUES (?, ?, ?, ?, ?)',
    [FTrabajo.Id, ARuta, AMotivo, ADetalle, FormatearFecha(Now)]);
end;

procedure TMotorIndexador.AvisarSubmodulosVacios;
var
  LArchivo, LLinea, LRelativa, LCarpeta: string;
  LPartes: TArray<string>;
begin
  LArchivo := TPath.Combine(FTrabajo.RutaRaiz, '.gitmodules');
  if not TFile.Exists(LArchivo) then
    Exit;
  try
    for LLinea in TFile.ReadAllLines(LArchivo) do
    begin
      LPartes := Trim(LLinea).Split(['=']);
      if (Length(LPartes) <> 2) or not SameText(Trim(LPartes[0]), 'path') then
        Continue;
      LRelativa := Trim(LPartes[1]).Replace('/', '\');
      // Una ruta con «..» o absoluta no es de este trabajo: no se mira.
      if (LRelativa = '') or LRelativa.Contains('..') or TPath.IsPathRooted(LRelativa) then
        Continue;
      LCarpeta := TPath.Combine(FTrabajo.RutaRaiz, LRelativa);
      if TDirectory.Exists(LCarpeta) and TDirectory.IsEmpty(LCarpeta) then
        RegistrarIgnorado(LCarpeta, 'submodulo_vacio',
          Tr('Submódulo de git sin descargar (carpeta vacía): sus unidades no existen en disco. Ejecuta «git submodule update --init».'));
    end;
  except
    // Un .gitmodules ilegible no impide indexar.
    on E: Exception do
      ;
  end;
end;

procedure TMotorIndexador.RegistrarCambio(const ARuta, ATipo: string);
begin
  FConexion.ExecSQL('INSERT INTO cambios (trabajo_id, ruta, tipo, fecha) VALUES (?, ?, ?, ?)',
    [FTrabajo.Id, ARuta, ATipo, FormatearFecha(Now)]);
  FConexion.ExecSQL('INSERT INTO cambios_historial (trabajo_id, corrida, ruta, fecha) VALUES (?, ?, ?, ?)',
    [FTrabajo.Id, FCorrida, ARuta, FormatearFecha(Now)]);
end;

procedure TMotorIndexador.InsertarNombre(const ATipo: string; AId: Integer; const ANombre: string);
var
  LRowid: Int64;
begin
  // rowid = id * 2 para archivos e id * 2 + 1 para carpetas: así se borra sin recorrer la tabla.
  LRowid := Int64(AId) * 2;
  if ATipo = 'carpeta' then
    Inc(LRowid);
  FConexion.ExecSQL('DELETE FROM nombres_fts WHERE rowid = ?', [LRowid]);
  FConexion.ExecSQL('INSERT INTO nombres_fts (rowid, nombre, subpalabras, tipo, ref_id) VALUES (?, ?, ?, ?, ?)',
    [LRowid, ANombre, TSubpalabras.DeTexto(ANombre), ATipo, AId]);
end;

procedure TMotorIndexador.LimpiarContenido(AIdArchivo: Integer);
var
  LBase: Int64;
begin
  LBase := Int64(AIdArchivo) * BaseLinea;
  FConexion.ExecSQL('DELETE FROM lineas_fts WHERE rowid >= ? AND rowid < ?', [LBase, LBase + BaseLinea]);
  FConexion.ExecSQL('DELETE FROM simbolos WHERE archivo_id = ?', [AIdArchivo]);
  FConexion.ExecSQL('DELETE FROM fragmentos WHERE archivo_id = ?', [AIdArchivo]);
  FConexion.ExecSQL('DELETE FROM referencias WHERE archivo_id = ?', [AIdArchivo]);
  FConexion.ExecSQL('DELETE FROM dependencias WHERE archivo_id = ?', [AIdArchivo]);
  FConexion.ExecSQL('DELETE FROM campos_clase WHERE archivo_id = ?', [AIdArchivo]);
  FConexion.ExecSQL('DELETE FROM resumenes WHERE archivo_id = ?', [AIdArchivo]);
  FConexion.ExecSQL('DELETE FROM resumenes_pasos WHERE archivo_id = ?', [AIdArchivo]);
end;

procedure TMotorIndexador.InsertarContenido(AIdArchivo: Integer; const AResultado: TResultadoAnalisis);
var
  LLinea: TLineaAnalizada;
  LSimbolo: TSimboloAnalizado;
  LFragmento: TFragmentoAnalizado;
  LIdsSimbolos: TArray<Integer>;
  LIdSimbolo: Variant;
  LCampo: TCampoAnalizado;
  I: Integer;
begin
  GuardarReferencias(AIdArchivo, AResultado);
  for LCampo in AResultado.Campos do
    FConexion.ExecSQL('INSERT INTO campos_clase (archivo_id, clase, clase_minusculas, campo, tipo, forma, linea) ' +
      'VALUES (?, ?, ?, ?, ?, ?, ?)', [AIdArchivo, LCampo.Clase, LowerCase(LCampo.Clase), LCampo.Nombre, LCampo.Tipo,
      LCampo.Forma, LCampo.Linea]);

  for LLinea in AResultado.Lineas do
    if (Trim(LLinea.Texto) <> '') and (LLinea.Numero < BaseLinea) then
      FConexion.ExecSQL(
        'INSERT INTO lineas_fts (rowid, texto, subpalabras, archivo_id, num_linea) VALUES (?, ?, ?, ?, ?)',
        [Int64(AIdArchivo) * BaseLinea + LLinea.Numero, LLinea.Texto, LLinea.Subpalabras, AIdArchivo, LLinea.Numero]);

  SetLength(LIdsSimbolos, Integer(Length(AResultado.Simbolos)));
  for I := 0 to Integer(Length(AResultado.Simbolos)) - 1 do
  begin
    LSimbolo := AResultado.Simbolos[I];
    FConexion.ExecSQL(
      'INSERT INTO simbolos (archivo_id, nombre, nombre_minusculas, tipo, padre, firma, linea_inicio, linea_fin, publico) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [AIdArchivo, LSimbolo.Nombre, LowerCase(LSimbolo.Nombre), LSimbolo.Tipo, LSimbolo.Padre, LSimbolo.Firma,
       LSimbolo.LineaInicio, LSimbolo.LineaFin, Ord(LSimbolo.Publico)]);
    LIdsSimbolos[I] := UltimoId;
  end;

  for LFragmento in AResultado.Fragmentos do
  begin
    // 0 = sin símbolo (código de sección); NULLIF lo convierte en NULL.
    if LFragmento.SimboloIndice >= 0 then
      LIdSimbolo := LIdsSimbolos[LFragmento.SimboloIndice]
    else
      LIdSimbolo := 0;
    FConexion.ExecSQL(
      'INSERT INTO fragmentos (archivo_id, simbolo_id, linea_inicio, linea_fin, texto, hash) VALUES (?, NULLIF(?, 0), ?, ?, ?, ?)',
      [AIdArchivo, LIdSimbolo, LFragmento.LineaInicio, LFragmento.LineaFin, LFragmento.Texto,
       HashSha256(TEncoding.UTF8.GetBytes(LFragmento.Texto))]);
  end;
end;

function TMotorIndexador.ExtensionDe(const ARuta: string): string;
begin
  Result := LowerCase(Copy(ExtractFileExt(ExtractFileName(ARuta)), 2, MaxInt));
end;

function TMotorIndexador.LeerCarpeta(const ARuta: string; AConsumir: Boolean): TContenidoCarpeta;
var
  LBusqueda: TSearchRec;
  LArchivos: TList<TEntradaDisco>;
  LCarpetas: TList<string>;
  LEntrada: TEntradaDisco;
begin
  if FContenidos.TryGetValue(ARuta, Result) then
  begin
    if AConsumir then
      FContenidos.Remove(ARuta);
    Exit;
  end;
  LArchivos := TList<TEntradaDisco>.Create;
  LCarpetas := TList<string>.Create;
  try
    // Con la ruta extendida: sin ella, una carpeta de más de MAX_PATH no se enumera y su rama se pierde sin aviso. Las
    // rutas que se guardan son las normales (el prefijo solo hace falta al llamar a Windows).
    if System.SysUtils.FindFirst(TRutaLarga.Extendida(TPath.Combine(ARuta, '*')), faAnyFile, LBusqueda) = 0 then
      try
        repeat
          if (LBusqueda.Name = '.') or (LBusqueda.Name = '..') then
            Continue;
          // Una unión o un enlace a carpeta (punto de reanclaje) no se sigue: llevaría a lo ya indexado o fuera de la raíz.
          // El atributo viene en la propia enumeración; antes se pedía aparte, dos veces por carpeta (en una unidad de red,
          // 13 ms cada vez: 1 598 carpetas en proyecto-a).
          if (LBusqueda.Attr and faDirectory) <> 0 then
          begin
            if (LBusqueda.Attr and FILE_ATTRIBUTE_REPARSE_POINT) = 0 then
              LCarpetas.Add(TPath.Combine(ARuta, LBusqueda.Name));
          end
          else
          begin
            LEntrada.Ruta := TPath.Combine(ARuta, LBusqueda.Name);
            LEntrada.Tamano := LBusqueda.Size;
            LEntrada.Fecha := LBusqueda.TimeStamp;
            LArchivos.Add(LEntrada);
          end;
        until System.SysUtils.FindNext(LBusqueda) <> 0;
      finally
        System.SysUtils.FindClose(LBusqueda);
      end;
    Result.Archivos := LArchivos.ToArray;
    Result.Carpetas := LCarpetas.ToArray;
  finally
    LCarpetas.Free;
    LArchivos.Free;
  end;
end;

function TMotorIndexador.ContarCandidatos(const ARuta: string): Integer;
var
  LContenido: TContenidoCarpeta;
  LEntrada: TEntradaDisco;
  LCarpeta: string;
begin
  Result := 0;
  // Los mismos cortes que RecorrerCarpeta: si aquí se cuenta lo que allí no se recorre, el total sobra y el trabajo
  // acaba «terminado» con 472/556 (eran las uniones de carpeta, que el recorrido no sigue).
  if (ProfundidadMaxima > 0) and
    (ContarSeparadores(ARuta) - ContarSeparadores(FTrabajo.RutaRaiz) > ProfundidadMaxima) then
    Exit;
  // Una carpeta de otro trabajo: el recorrido la omite entera (RegistrarCarpeta da -1), así que aquí no cuenta.
  if FCarpetasAjenas.ContainsKey(TRutas.Minusculas(ARuta)) then
    Exit;
  try
    LContenido := LeerCarpeta(ARuta, False);
    FContenidos.AddOrSetValue(ARuta, LContenido);
    for LEntrada in LContenido.Archivos do
      if not TExclusiones.EsExcluido(ExtractFileName(LEntrada.Ruta), FTrabajo.Exclusiones) and
        EsIndexable(ExtensionDe(LEntrada.Ruta)) then
        Inc(Result);
    for LCarpeta in LContenido.Carpetas do
      if not TExclusiones.EsExcluidaCarpeta(LCarpeta, FTrabajo.RutaRaiz, FTrabajo.Exclusiones) and
        not TRamas.EstaExcluida(LCarpeta, FRamas) then
        Inc(Result, ContarCandidatos(LCarpeta));
  except
    // Una carpeta sin acceso no cuenta; el recorrido real la registrará como error.
    on E: Exception do
      ;
  end;
end;

procedure TMotorIndexador.ActualizarProgreso;
var
  LProgreso: Integer;
begin
  if FTotal = 0 then
    LProgreso := 100
  else
    LProgreso := Min(100, FProcesados * 100 div FTotal);
  FConexion.ExecSQL('UPDATE trabajos SET archivos_totales = ?, archivos_procesados = ?, progreso = ? WHERE id = ?',
    [FTotal, FProcesados, LProgreso, FTrabajo.Id]);
  // La misma cifra va a la fase de indexado, con el archivo que se está tratando.
  TFasesTrabajo.Progreso(FConexion, FTrabajo.Id, TFasesTrabajo.Indexado, FArchivoActual, FProcesados, FTotal);
end;

function TMotorIndexador.BajoCarpetaFallida(const ARutaMinusculas: string): Boolean;
var
  LCarpeta: string;
begin
  for LCarpeta in FCarpetasFallidas do
    if (ARutaMinusculas = LCarpeta) or ARutaMinusculas.StartsWith(IncludeTrailingPathDelimiter(LCarpeta)) then
      Exit(True);
  Result := False;
end;

procedure TMotorIndexador.EliminarNoVistos;
const
  /// <summary>Filas por paso al borrar: entre un paso y otro se suelta el cerrojo y la web puede seguir.</summary>
  FilasPorPaso = 50;
var
  LIdsArchivos, LIdsCarpetas: TList<Integer>;
  LRutas: TList<string>;
  I, LFin: Integer;
begin
  LIdsArchivos := TList<Integer>.Create;
  LIdsCarpetas := TList<Integer>.Create;
  LRutas := TList<string>.Create;
  try
    // Primero se averigua qué sobra (solo lee, y lo vigilado en memoria no hace falta bajo el cerrojo de otros).
    EnUnidad(procedure
      var
        LConsulta: TFDQuery;
      begin
        LConsulta := Consulta('SELECT id, ruta_minusculas, ruta, carpeta_id FROM archivos WHERE trabajo_id = ?', [FTrabajo.Id]);
        try
          while not LConsulta.Eof do
          begin
            if not FArchivosVistos.ContainsKey(LConsulta.Fields[1].AsString) and
              not BajoCarpetaFallida(LConsulta.Fields[1].AsString) then
            begin
              LIdsArchivos.Add(LConsulta.Fields[0].AsInteger);
              LRutas.Add(LConsulta.Fields[2].AsString);
              FCarpetasTocadas.AddOrSetValue(LConsulta.Fields[3].AsInteger, True);
            end;
            LConsulta.Next;
          end;
        finally
          LConsulta.Close;
          LConsulta.Free;
        end;
        LConsulta := Consulta('SELECT id, ruta_minusculas FROM carpetas WHERE trabajo_id = ?', [FTrabajo.Id]);
        try
          while not LConsulta.Eof do
          begin
            if not FCarpetasVistas.ContainsKey(LConsulta.Fields[1].AsString) and
              not BajoCarpetaFallida(LConsulta.Fields[1].AsString) then
              LIdsCarpetas.Add(LConsulta.Fields[0].AsInteger);
            LConsulta.Next;
          end;
        finally
          LConsulta.Close;
          LConsulta.Free;
        end;
      end);

    // Después se borra en pasos cortos, cada uno en su unidad: borrar dispara los triggers que limpian las tablas FTS
    // y en un trabajo grande es lo más lento de todo el indexado.
    I := 0;
    while I < LIdsArchivos.Count do
    begin
      LFin := I + FilasPorPaso - 1;
      if LFin >= Integer(LIdsArchivos.Count) then
        LFin := Integer(LIdsArchivos.Count) - 1;
      EnUnidad(procedure
        var
          K: Integer;
        begin
          for K := I to LFin do
          begin
            RegistrarCambio(LRutas[K], 'eliminado');
            Inc(FEstadisticas.ArchivosBorrados, FConexion.ExecSQL('DELETE FROM archivos WHERE id = ?', [LIdsArchivos[K]]));
          end;
        end);
      I := LFin + 1;
    end;

    // Borrar una carpeta arrastra en cascada a sus subcarpetas: se cuentan todas las no vistas.
    Inc(FEstadisticas.CarpetasBorradas, LIdsCarpetas.Count);
    I := 0;
    while I < LIdsCarpetas.Count do
    begin
      LFin := I + FilasPorPaso - 1;
      if LFin >= Integer(LIdsCarpetas.Count) then
        LFin := Integer(LIdsCarpetas.Count) - 1;
      EnUnidad(procedure
        var
          K: Integer;
        begin
          for K := I to LFin do
            FConexion.ExecSQL('DELETE FROM carpetas WHERE id = ?', [LIdsCarpetas[K]]);
        end);
      I := LFin + 1;
    end;
  finally
    LRutas.Free;
    LIdsCarpetas.Free;
    LIdsArchivos.Free;
  end;
end;

procedure TMotorIndexador.ActualizarContadores;
const
  TamanoLote = 500;
var
  LPar: TPair<Integer, Boolean>;
  LIds: TList<Integer>;
  LLista: string;
  I, J, LFin: Integer;
begin
  // Solo recalcula las carpetas tocadas: el recuento de las demás no ha cambiado. Por lotes, para no
  // construir una sentencia enorme en trabajos muy grandes.
  LIds := TList<Integer>.Create;
  try
    for LPar in FCarpetasTocadas do
      if LPar.Key > 0 then
        LIds.Add(LPar.Key);
    I := 0;
    while I < LIds.Count do
    begin
      LLista := '';
      LFin := I + TamanoLote;
      if LFin > Integer(LIds.Count) then
        LFin := Integer(LIds.Count);
      for J := I to LFin - 1 do
      begin
        if J > I then
          LLista := LLista + ',';
        LLista := LLista + IntToStr(LIds[J]);
      end;
      FConexion.ExecSQL(
        'UPDATE carpetas SET num_archivos = (SELECT COUNT(*) FROM archivos a WHERE a.carpeta_id = carpetas.id) ' +
        'WHERE id IN (' + LLista + ')');
      I := I + TamanoLote;
    end;
  finally
    LIds.Free;
  end;
end;

end.
