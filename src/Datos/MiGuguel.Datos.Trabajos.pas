// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Trabajos;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client;

const
  EstadoInactivo = 'inactivo';
  EstadoEnCola = 'en_cola';
  EstadoEjecutando = 'ejecutando';
  EstadoPausado = 'pausado';
  EstadoCancelado = 'cancelado';
  EstadoTerminado = 'terminado';
  EstadoInterrumpido = 'interrumpido';
  EstadoError = 'error';

  /// <summary>Fase de un trabajo en ejecución: vacía al indexar, 'embeddings' al generar vectores.</summary>
  FaseIndexado = '';
  FaseEmbeddings = 'embeddings';
  FaseResumenes = 'resumenes';
  /// <summary>Fase de un trabajo que se está vaciando en segundo plano (ver MiGuguel.Datos.Vaciado).</summary>
  FaseVaciando = 'vaciando';

/// <summary>Un trabajo está activo si espera en cola, se ejecuta o está pausado.</summary>
function EsEstadoActivo(const AEstado: string): Boolean;

/// <summary>
/// Condición SQL que deja pasar solo los trabajos visibles. AColumna es la columna trabajo_id de la consulta,
/// con su alias (a.trabajo_id). Las búsquedas y las relaciones la usan para no mostrar los trabajos ocultos.
/// </summary>
function CondicionTrabajoVisible(const AColumna: string): string;

const
  /// <summary>Trabajo de código: indexa el contenido de los archivos (texto, símbolos, búsqueda).</summary>
  TipoTrabajoCodigo = 'codigo';
  /// <summary>Trabajo de parcelas: indexa nombres, metadatos y un hash por archivo, para hallar carpetas duplicadas.</summary>
  TipoTrabajoParcelas = 'parcelas';
  /// <summary>Trabajo de estructuras: lee la cabecera de los CSV y XLSX y agrupa los archivos con la misma estructura.</summary>
  TipoTrabajoEstructuras = 'estructuras';

type
  /// <summary>Se lanza al crear o editar un trabajo con una raíz inexistente o solapada, o sobre un trabajo activo.</summary>
  ETrabajoInvalido = class(Exception);

  /// <summary>Un trabajo es una raíz indexada con sus extensiones, exclusiones y progreso.</summary>
  TTrabajo = record
    Id: Integer;
    Nombre: string;
    RutaRaiz: string;
    Extensiones: TArray<string>;
    Exclusiones: TArray<string>;
    TamanoMax: Int64;
    Estado: string;
    /// <summary>TipoTrabajoCodigo o TipoTrabajoParcelas. No cambia después de crear el trabajo.</summary>
    Tipo: string;
    /// <summary>FaseIndexado o FaseEmbeddings: en qué parte de la ejecución está el trabajo.</summary>
    Fase: string;
    /// <summary>Si el trabajo genera embeddings tras indexar. Desactivado, solo indexa palabras clave.</summary>
    GenerarEmbeddings: Boolean;
    /// <summary>Si el trabajo resume cada unidad con el modelo de chat al indexar. Exige ResumenesActivos=1 en el .ini.</summary>
    GenerarResumenes: Boolean;
    /// <summary>Si el trabajo extrae entidades de sus documentos con el modelo de chat. Exige EntidadesActivas=1 en el .ini.</summary>
    ExtraerEntidades: Boolean;
    /// <summary>Si MiGuguel vigila la carpeta y reindexa el trabajo cuando detecta cambios.</summary>
    Vigilar: Boolean;
    /// <summary>Si el trabajo es de solo lectura: la web y MCP no admiten cambios en él. Lo cambia el propietario.</summary>
    SoloLectura: Boolean;
    /// <summary>Si el trabajo sale en las búsquedas y las relaciones. Oculto, sigue indexado pero no aparece en ellas.</summary>
    Visible: Boolean;
    Progreso: Integer;
    ArchivosTotales: Integer;
    ArchivosProcesados: Integer;
    /// <summary>Fragmentos a los que hay que generar vector, y cuántos llevan ya.</summary>
    EmbeddingsTotales: Integer;
    EmbeddingsProcesados: Integer;
    UltimoError: string;
    FechaInicio: string;
    FechaFin: string;
  end;

  /// <summary>
  /// Operaciones sobre la tabla trabajos. Cada método toma el lock de la conexión compartida,
  /// así que pueden llamarse desde el hilo web, el gestor o los hilos de indexado.
  /// </summary>
  TRepositorioTrabajos = class sealed
  strict private
    class function Leer(AConsulta: TFDQuery): TTrabajo; static;
  public
    /// <summary>Crea un trabajo. Rechaza raíces inexistentes o solapadas con otra raíz.</summary>
    class function Crear(AConexion: TFDConnection; const ANombre, ARutaRaiz: string;
      const AExtensiones, AExclusiones: TArray<string>; ATamanoMax: Int64; AGenerarEmbeddings: Boolean = True; AVigilar: Boolean = False;
      AVisible: Boolean = True; AGenerarResumenes: Boolean = True; AExtraerEntidades: Boolean = True): Integer; static;
    class function Obtener(AConexion: TFDConnection; AId: Integer): TTrabajo; static;
    /// <summary>Marca o desmarca un trabajo como de solo lectura.</summary>
    class procedure FijarSoloLectura(AConexion: TFDConnection; AId: Integer; AValor: Boolean); static;
    class function Listar(AConexion: TFDConnection): TArray<TTrabajo>; static;
    /// <summary>
    /// Los trabajos por nombre, que es el orden de las listas desplegables (como lo ordena la conexión, sin distinguir
    /// mayúsculas). Con ASoloVisibles, solo los que salen en las búsquedas.
    /// </summary>
    class function ListarPorNombre(AConexion: TFDConnection; ASoloVisibles: Boolean): TArray<TTrabajo>; static;
    /// <summary>Id del trabajo al que pertenece una carpeta del índice, o 0 si no existe.</summary>
    class function DeCarpeta(AConexion: TFDConnection; AIdCarpeta: Integer): Integer; static;
    /// <summary>Cambia nombre, raíz, extensiones, exclusiones y tamaño. No toca el estado ni el índice.</summary>
    class procedure Actualizar(AConexion: TFDConnection; const ATrabajo: TTrabajo); static;
    class procedure MarcarInicio(AConexion: TFDConnection; AId: Integer); static;
    class procedure MarcarFin(AConexion: TFDConnection; AId: Integer; const AEstado, AError: string); static;
    class procedure CambiarEstado(AConexion: TFDConnection; AId: Integer; const AEstado: string); static;
    /// <summary>Pasa el trabajo a pausado y deja el motivo en el último error, para que la web lo enseñe.</summary>
    class procedure PausarPorError(AConexion: TFDConnection; AId: Integer; const AError: string); static;
    /// <summary>Borra el último error: se llama al reanudar un trabajo que se pausó por uno.</summary>
    class procedure LimpiarError(AConexion: TFDConnection; AId: Integer); static;
    /// <summary>Pasa el trabajo a la fase de embeddings, con los contadores a cero.</summary>
    class procedure ComenzarEmbeddings(AConexion: TFDConnection; AId: Integer); static;
    /// <summary>Fase de resúmenes de unidades: reutiliza los contadores de progreso de los embeddings.</summary>
    class procedure ComenzarResumenes(AConexion: TFDConnection; AId: Integer); static;
    /// <summary>Borra los vectores de un modelo para todos los fragmentos del trabajo.</summary>
    class procedure BorrarEmbeddings(AConexion: TFDConnection; AId: Integer; const AModelo: string); static;
    /// <summary>Progreso de la fase de embeddings de un trabajo.</summary>
    class procedure ActualizarEmbeddings(AConexion: TFDConnection; AId, AProcesados, ATotal: Integer); static;
    /// <summary>Fija el tipo del trabajo (TipoTrabajoCodigo o TipoTrabajoParcelas). Solo se usa al crearlo.</summary>
    class procedure FijarTipo(AConexion: TFDConnection; AId: Integer; const ATipo: string); static;
    /// <summary>Borra el trabajo y, en cascada, su índice.</summary>
    class procedure Eliminar(AConexion: TFDConnection; AId: Integer); static;
    /// <summary>Borra el índice del trabajo y deja el trabajo para reindexar desde cero.</summary>
    class procedure Vaciar(AConexion: TFDConnection; AId: Integer); static;
    /// <summary>Al arrancar: los trabajos que estaban activos pasan a interrumpido. Devuelve cuántos.</summary>
    class function RecuperarInterrumpidos(AConexion: TFDConnection): Integer; static;
    /// <summary>Lanza ETrabajoInvalido si ARutaRaiz se solapa con la raíz de otro trabajo distinto de AIgnorarId.</summary>
    class procedure ValidarRaiz(AConexion: TFDConnection; const ARutaRaiz: string; AIgnorarId: Integer = 0); static;
    class function NormalizarExtensiones(const AExtensiones: TArray<string>): TArray<string>; static;
    /// <summary>
    /// True si alguna unidad .pas del trabajo AId (de todos los trabajos si AId es 0) se indexó con una versión anterior
    /// del analizador: sus datos (herencia, líneas de fin) no están completos hasta reindexar.
    /// </summary>
    class function PascalAntiguo(AConexion: TFDConnection; AId: Integer): Boolean; static;
    /// <summary>
    /// Sello de la última indexación del trabajo AId: la base, el estado y las fechas de inicio y fin. Cambia cada vez que
    /// el trabajo vuelve a indexarse, así que sirve para saber si un cálculo guardado sobre su índice sigue valiendo.
    /// Vacío si el trabajo no existe o se está indexando (en cola o ejecutando): entonces no hay que guardar nada. Solo
    /// lee, con su propia sección de lectura.
    /// </summary>
    class function SelloIndexacion(AConexion: TFDConnection; AId: Integer): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.IOUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Listas,
  MiGuguel.Nucleo.Rutas;

const
  Columnas = 'id, nombre, ruta_raiz, extensiones, exclusiones, tamano_max, estado, progreso, tipo, ' +
    'archivos_totales, archivos_procesados, embeddings_totales, embeddings_procesados, fase, generar_embeddings, generar_resumenes, extraer_entidades, vigilar, visible, ' +
  'ultimo_error, fecha_inicio, fecha_fin, solo_lectura';

function EsEstadoActivo(const AEstado: string): Boolean;
begin
  Result := (AEstado = EstadoEnCola) or (AEstado = EstadoEjecutando) or (AEstado = EstadoPausado);
end;

function CondicionTrabajoVisible(const AColumna: string): string;
begin
  Result := AColumna + ' IN (SELECT id FROM trabajos WHERE visible = 1)';
end;

class function TRepositorioTrabajos.Leer(AConsulta: TFDQuery): TTrabajo;
begin
  Result.Id := AConsulta.FieldByName('id').AsInteger;
  Result.Nombre := AConsulta.FieldByName('nombre').AsString;
  Result.RutaRaiz := AConsulta.FieldByName('ruta_raiz').AsString;
  Result.Extensiones := TListas.Partir(AConsulta.FieldByName('extensiones').AsString);
  Result.Exclusiones := TListas.Partir(AConsulta.FieldByName('exclusiones').AsString);
  Result.TamanoMax := AConsulta.FieldByName('tamano_max').AsLargeInt;
  Result.Estado := AConsulta.FieldByName('estado').AsString;
  Result.Progreso := AConsulta.FieldByName('progreso').AsInteger;
  Result.Tipo := AConsulta.FieldByName('tipo').AsString;
  Result.ArchivosTotales := AConsulta.FieldByName('archivos_totales').AsInteger;
  Result.ArchivosProcesados := AConsulta.FieldByName('archivos_procesados').AsInteger;
  Result.Fase := AConsulta.FieldByName('fase').AsString;
  Result.GenerarEmbeddings := AConsulta.FieldByName('generar_embeddings').AsInteger <> 0;
  Result.GenerarResumenes := AConsulta.FieldByName('generar_resumenes').AsInteger <> 0;
  Result.ExtraerEntidades := AConsulta.FieldByName('extraer_entidades').AsInteger <> 0;
  Result.Vigilar := AConsulta.FieldByName('vigilar').AsInteger <> 0;
  Result.SoloLectura := AConsulta.FieldByName('solo_lectura').AsInteger <> 0;
  Result.Visible := AConsulta.FieldByName('visible').AsInteger <> 0;
  Result.EmbeddingsTotales := AConsulta.FieldByName('embeddings_totales').AsInteger;
  Result.EmbeddingsProcesados := AConsulta.FieldByName('embeddings_procesados').AsInteger;
  Result.UltimoError := AConsulta.FieldByName('ultimo_error').AsString;
  Result.FechaInicio := AConsulta.FieldByName('fecha_inicio').AsString;
  Result.FechaFin := AConsulta.FieldByName('fecha_fin').AsString;
end;

class function TRepositorioTrabajos.NormalizarExtensiones(const AExtensiones: TArray<string>): TArray<string>;
var
  I: Integer;
begin
  Result := AExtensiones;
  for I := 0 to Integer(Length(Result)) - 1 do
    Result[I] := LowerCase(Result[I].Trim.TrimLeft(['.']));
end;

class procedure TRepositorioTrabajos.ValidarRaiz(AConexion: TFDConnection; const ARutaRaiz: string;
  AIgnorarId: Integer);
var
  LConsulta: TFDQuery;
  LRuta: string;
begin
  TFabricaConexiones.Bloquear;
  try
    LRuta := TRutas.Normalizar(ARutaRaiz);
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := AConexion;
      LConsulta.Open('SELECT id, ruta_raiz FROM trabajos');
      while not LConsulta.Eof do
      begin
        if (LConsulta.Fields[0].AsInteger <> AIgnorarId) and
          TRutas.Solapan(LRuta, LConsulta.Fields[1].AsString) then
          raise ETrabajoInvalido.Create(TrF('La carpeta "%s" se solapa con la raíz indexada "%s".',
            [LRuta, LConsulta.Fields[1].AsString]));
        LConsulta.Next;
      end;
    finally
      LConsulta.Close;
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TRepositorioTrabajos.Crear(AConexion: TFDConnection; const ANombre, ARutaRaiz: string;
  const AExtensiones, AExclusiones: TArray<string>; ATamanoMax: Int64; AGenerarEmbeddings: Boolean; AVigilar: Boolean;
  AVisible, AGenerarResumenes, AExtraerEntidades: Boolean): Integer;
var
  LRuta: string;
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.Bloquear;
  try
    LRuta := TRutas.Normalizar(ARutaRaiz);
    if not TDirectory.Exists(LRuta) then
      raise ETrabajoInvalido.Create(TrF('La carpeta raíz no existe: %s', [LRuta]));
    ValidarRaiz(AConexion, LRuta);

    AConexion.ExecSQL(
      'INSERT INTO trabajos (nombre, ruta_raiz, extensiones, exclusiones, tamano_max, generar_embeddings, ' +
      'generar_resumenes, extraer_entidades, vigilar, visible) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [ANombre, LRuta, TListas.Unir(NormalizarExtensiones(AExtensiones)), TListas.Unir(AExclusiones), ATamanoMax,
       Integer(Ord(AGenerarEmbeddings)), Integer(Ord(AGenerarResumenes)), Integer(Ord(AExtraerEntidades)),
       Integer(Ord(AVigilar)), Integer(Ord(AVisible))]);

    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := AConexion;
      LConsulta.Open('SELECT last_insert_rowid()');
      Result := LConsulta.Fields[0].AsInteger;
    finally
      LConsulta.Close;
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.FijarSoloLectura(AConexion: TFDConnection; AId: Integer; AValor: Boolean);
begin
  AConexion.ExecSQL('UPDATE trabajos SET solo_lectura = ? WHERE id = ?', [Ord(AValor), AId]);
end;

class function TRepositorioTrabajos.Obtener(AConexion: TFDConnection; AId: Integer): TTrabajo;
var
  LConsulta: TFDQuery;
begin
  // Solo lee: por la conexión de lectura, para no esperar al indexador (que tiene el cerrojo de escritura).
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.ParaLeer(AConexion);
      LConsulta.Open('SELECT ' + Columnas + ' FROM trabajos WHERE id = ?', [AId]);
      if LConsulta.Eof then
        raise ETrabajoInvalido.Create(TrF('No existe el trabajo %d.', [AId]));
      Result := Leer(LConsulta);
    finally
      LConsulta.Close;
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TRepositorioTrabajos.Listar(AConexion: TFDConnection): TArray<TTrabajo>;
var
  LConsulta: TFDQuery;
  LLista: TList<TTrabajo>;
begin
  TFabricaConexiones.BloquearLectura;
  try
    LLista := TList<TTrabajo>.Create;
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.ParaLeer(AConexion);
      LConsulta.Open('SELECT ' + Columnas + ' FROM trabajos ORDER BY id');
      while not LConsulta.Eof do
      begin
        LLista.Add(Leer(LConsulta));
        LConsulta.Next;
      end;
      Result := LLista.ToArray;
    finally
      LConsulta.Close;
      LConsulta.Free;
      LLista.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class procedure TRepositorioTrabajos.Actualizar(AConexion: TFDConnection; const ATrabajo: TTrabajo);
var
  LRuta: string;
begin
  TFabricaConexiones.Bloquear;
  try
    LRuta := TRutas.Normalizar(ATrabajo.RutaRaiz);
    if not TDirectory.Exists(LRuta) then
      raise ETrabajoInvalido.Create(TrF('La carpeta raíz no existe: %s', [LRuta]));
    ValidarRaiz(AConexion, LRuta, ATrabajo.Id);
    AConexion.ExecSQL(
      'UPDATE trabajos SET nombre = ?, ruta_raiz = ?, extensiones = ?, exclusiones = ?, tamano_max = ?, ' +
      'generar_embeddings = ?, generar_resumenes = ?, extraer_entidades = ?, vigilar = ?, visible = ? WHERE id = ?',
      [ATrabajo.Nombre, LRuta, TListas.Unir(NormalizarExtensiones(ATrabajo.Extensiones)),
       TListas.Unir(ATrabajo.Exclusiones), ATrabajo.TamanoMax, Integer(Ord(ATrabajo.GenerarEmbeddings)),
       Integer(Ord(ATrabajo.GenerarResumenes)), Integer(Ord(ATrabajo.ExtraerEntidades)),
       Integer(Ord(ATrabajo.Vigilar)), Integer(Ord(ATrabajo.Visible)), ATrabajo.Id]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.FijarTipo(AConexion: TFDConnection; AId: Integer; const ATipo: string);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('UPDATE trabajos SET tipo = ? WHERE id = ?', [ATipo, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.MarcarInicio(AConexion: TFDConnection; AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL(
      'UPDATE trabajos SET estado = ?, fase = ?, progreso = 0, ultimo_error = ?, fecha_inicio = ?, fecha_fin = NULL ' +
      'WHERE id = ?',
      [EstadoEjecutando, FaseIndexado, '', FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.MarcarFin(AConexion: TFDConnection; AId: Integer;
  const AEstado, AError: string);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('UPDATE trabajos SET estado = ?, fase = ?, fecha_fin = ?, ultimo_error = ? WHERE id = ?',
      [AEstado, FaseIndexado, FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), AError, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.CambiarEstado(AConexion: TFDConnection; AId: Integer; const AEstado: string);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('UPDATE trabajos SET estado = ? WHERE id = ?', [AEstado, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.PausarPorError(AConexion: TFDConnection; AId: Integer; const AError: string);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('UPDATE trabajos SET estado = ?, ultimo_error = ? WHERE id = ?', [EstadoPausado, AError, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.LimpiarError(AConexion: TFDConnection; AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('UPDATE trabajos SET ultimo_error = ? WHERE id = ?', ['', AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.ComenzarEmbeddings(AConexion: TFDConnection; AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('UPDATE trabajos SET fase = ?, embeddings_procesados = 0, embeddings_totales = 0 WHERE id = ?',
      [FaseEmbeddings, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.ComenzarResumenes(AConexion: TFDConnection; AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('UPDATE trabajos SET fase = ?, embeddings_procesados = 0, embeddings_totales = 0 WHERE id = ?',
      [FaseResumenes, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.BorrarEmbeddings(AConexion: TFDConnection; AId: Integer; const AModelo: string);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL(
      'DELETE FROM embeddings WHERE modelo = ? AND fragmento_id IN (' +
      'SELECT f.id FROM fragmentos f JOIN archivos a ON a.id = f.archivo_id WHERE a.trabajo_id = ?)',
      [AModelo, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.ActualizarEmbeddings(AConexion: TFDConnection; AId, AProcesados, ATotal: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('UPDATE trabajos SET embeddings_procesados = ?, embeddings_totales = ? WHERE id = ?',
      [AProcesados, ATotal, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.Eliminar(AConexion: TFDConnection; AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('DELETE FROM trabajos WHERE id = ?', [AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRepositorioTrabajos.Vaciar(AConexion: TFDConnection; AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    // Borrar archivos y carpetas dispara los triggers que limpian las tablas FTS.
    AConexion.ExecSQL('DELETE FROM archivos WHERE trabajo_id = ?', [AId]);
    AConexion.ExecSQL('DELETE FROM carpetas WHERE trabajo_id = ?', [AId]);
    AConexion.ExecSQL(
      // Vuelve a estado inactivo, como un trabajo recién creado: sin fecha de fin, para que el botón sea Indexar.
      'UPDATE trabajos SET estado = ?, fecha_fin = NULL, progreso = 0, archivos_totales = 0, archivos_procesados = 0, ' +
      'embeddings_totales = 0, embeddings_procesados = 0, fase = ?, ultimo_error = ? WHERE id = ?',
      [EstadoInactivo, FaseIndexado, '', AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TRepositorioTrabajos.RecuperarInterrumpidos(AConexion: TFDConnection): Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    Result := AConexion.ExecSQL(
      'UPDATE trabajos SET estado = ? WHERE estado IN (?, ?, ?)',
      [EstadoInterrumpido, EstadoEjecutando, EstadoEnCola, EstadoPausado]);
    // Un vaciado que se cortó: queda el trabajo con los archivos que faltaban; volver a vaciarlo lo termina.
    AConexion.ExecSQL('UPDATE trabajos SET fase = ? WHERE fase = ?', [FaseIndexado, FaseVaciando]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TRepositorioTrabajos.PascalAntiguo(AConexion: TFDConnection; AId: Integer): Boolean;
var
  LConsulta: TFDQuery;
  LSql: string;
begin
  // La marca vive en la firma del símbolo «unit» de cada .pas: ver MiGuguel.Parsers.Pascal.pas y el motor.
  LSql := 'SELECT 1 FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
    'WHERE a.ruta_minusculas LIKE ''%.pas'' AND s.tipo = ''unit'' ' +
    'AND (s.firma IS NULL OR s.firma NOT LIKE ''unidad Pascal v5%'')';
  if AId > 0 then
    LSql := LSql + ' AND a.trabajo_id = ' + IntToStr(AId);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      // ParaLeer, no AConexion: quien llama pasa la compartida, y usarla aquí, sin su cerrojo, choca con el indexador
      // (FireDAC rompía su lista de consultas: «List index out of bounds» en TList<TDataSet>).
      LConsulta.Connection := TFabricaConexiones.ParaLeer(AConexion);
      LConsulta.Open(LSql + ' LIMIT 1');
      Result := not LConsulta.Eof;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TRepositorioTrabajos.SelloIndexacion(AConexion: TFDConnection; AId: Integer): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.ParaLeer(AConexion);
      LConsulta.Open('SELECT estado, COALESCE(fecha_inicio, ''''), COALESCE(fecha_fin, '''') FROM trabajos WHERE id = ?',
        [AId]);
      if not LConsulta.Eof and (LConsulta.Fields[0].AsString <> EstadoEjecutando) and
        (LConsulta.Fields[0].AsString <> EstadoEnCola) then
        // Con la base: cambiar de base (las pruebas, o al elegir otra en /estado) no da lo guardado de la anterior.
        Result := TFabricaConexiones.RutaBaseDatos + '|' + LConsulta.Fields[0].AsString + '|' +
          LConsulta.Fields[1].AsString + '|' + LConsulta.Fields[2].AsString;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TRepositorioTrabajos.ListarPorNombre(AConexion: TFDConnection; ASoloVisibles: Boolean): TArray<TTrabajo>;
var
  LConsulta: TFDQuery;
  LLista: TList<TTrabajo>;
  LSql: string;
begin
  LSql := 'SELECT ' + Columnas + ' FROM trabajos';
  if ASoloVisibles then
    LSql := LSql + ' WHERE visible = 1';
  LSql := LSql + ' ORDER BY nombre';
  TFabricaConexiones.BloquearLectura;
  try
    LLista := TList<TTrabajo>.Create;
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.ParaLeer(AConexion);
      LConsulta.Open(LSql);
      while not LConsulta.Eof do
      begin
        LLista.Add(Leer(LConsulta));
        LConsulta.Next;
      end;
      Result := LLista.ToArray;
    finally
      LConsulta.Close;
      LConsulta.Free;
      LLista.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TRepositorioTrabajos.DeCarpeta(AConexion: TFDConnection; AIdCarpeta: Integer): Integer;
var
  LConsulta: TFDQuery;
begin
  Result := 0;
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.ParaLeer(AConexion);
      LConsulta.Open('SELECT trabajo_id FROM carpetas WHERE id = ?', [AIdCarpeta]);
      if not LConsulta.Eof then
        Result := LConsulta.Fields[0].AsInteger;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;
end.
