// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Esquema;

interface

const
  /// <summary>Versión actual del esquema. Se guarda en PRAGMA user_version.</summary>
  VersionEsquemaActual = 66;

/// <summary>
/// Sentencias SQL del esquema, versión 1. Cada elemento es una sentencia completa.
///
/// Convenciones:
/// - Las rutas se guardan normalizadas (absolutas, con '\', sin barra final); ruta_minusculas sirve para buscar.
/// - lineas_fts: rowid = archivo_id * 4194304 + num_linea (así un archivo se borra por rango de rowid).
/// - nombres_fts: rowid = archivo_id * 2 (archivo) o carpeta_id * 2 + 1 (carpeta).
/// - Los triggers de borrado limpian las tablas FTS, que no admiten claves foráneas.
/// </summary>
function SentenciasEsquemaV1: TArray<string>;

/// <summary>Sentencias de la versión 2: progreso de la generación de embeddings en cada trabajo.</summary>
function SentenciasEsquemaV2: TArray<string>;

/// <summary>Sentencias de la versión 3: cada trabajo decide si genera embeddings.</summary>
function SentenciasEsquemaV3: TArray<string>;

/// <summary>
/// Sentencias de la versión 4: cada fragmento puede tener varios vectores, uno por trozo (columna indice).
/// SQLite no cambia una clave primaria con ALTER, así que la tabla se reconstruye. Los vectores antiguos quedan con indice 0.
/// </summary>
function SentenciasEsquemaV4: TArray<string>;

/// <summary>
/// Sentencias de la versión 5: referencias cruzadas (dónde se usa cada identificador) y resumen de cada archivo.
/// Los archivos ya indexados no tienen referencias ni resumen hasta que se reindexan.
/// </summary>
function SentenciasEsquemaV5: TArray<string>;

/// <summary>
/// Sentencias de la versión 6: dependencias entre unidades (cláusulas uses). Vacía las referencias para que la
/// siguiente indexación las recalcule junto con las dependencias en los archivos que no han cambiado.
/// </summary>
function SentenciasEsquemaV6: TArray<string>;

/// <summary>Sentencias de la versión 7: cada trabajo puede vigilar su carpeta y reindexarse al detectar cambios.</summary>
function SentenciasEsquemaV7: TArray<string>;

/// <summary>
/// Sentencias de la versión 8: notas y etiquetas del usuario, archivos ignorados y cambios de la última indexación,
/// y miembros de los proyectos de Delphi. Las notas se anclan a la ruta (no al id) para sobrevivir a un reindexado.
/// </summary>
function SentenciasEsquemaV8: TArray<string>;

/// <summary>
/// Sentencias de la versión 9: índice sobre fragmentos.simbolo_id. Sin él, borrar un símbolo (en cascada al borrar un
/// archivo o un trabajo) recorre toda la tabla fragmentos, y el borrado de un trabajo grande tarda horas con el lock tomado.
/// </summary>
function SentenciasEsquemaV9: TArray<string>;

/// <summary>Sentencias de la versión 10: cada trabajo puede ocultarse de las búsquedas y las relaciones.</summary>
function SentenciasEsquemaV10: TArray<string>;

/// <summary>Sentencias de la versión 11: los archivos que se abren desde una búsqueda, para recordar qué se abrió con cada consulta.</summary>
function SentenciasEsquemaV11: TArray<string>;

/// <summary>Sentencias de la versión 12: ramas (carpetas y su contenido) quitadas del índice, que la indexación no vuelve a incluir.</summary>
function SentenciasEsquemaV12: TArray<string>;

/// <summary>Sentencias de la versión 13: una fotografía del trabajo (archivos, unidades y rutinas) en cada indexación completa.</summary>
function SentenciasEsquemaV13: TArray<string>;

/// <summary>Sentencias de la versión 14: entidades extraídas de los documentos y sus relaciones (opción EntidadesActivas).</summary>
function SentenciasEsquemaV14: TArray<string>;

/// <summary>Sentencias de la versión 15: tipo asignado a mano a una carpeta, por ruta (prioridad sobre el detectado).</summary>
function SentenciasEsquemaV15: TArray<string>;

/// <summary>Sentencias de la versión 16: buzón de mensajes entre sesiones de IA (herramientas MCP enviar y leer_buzon).</summary>
function SentenciasEsquemaV16: TArray<string>;

/// <summary>
/// Sentencias de la versión 17: interruptores de resúmenes y entidades por trabajo; suscripciones de sesiones a
/// unidades y reclamos de archivos (coordinación entre sesiones de IA).
/// </summary>
function SentenciasEsquemaV17: TArray<string>;

/// <summary>Sentencias de la versión 18: parejas de MiGuguel emparejadas («gugu») con este ordenador.</summary>
function SentenciasEsquemaV18: TArray<string>;

/// <summary>Sentencias de la versión 19: estado de cada fase de un trabajo (indexado, resúmenes, entidades, embeddings).</summary>
function SentenciasEsquemaV19: TArray<string>;

/// <summary>Sentencias de la versión 20: decisiones del equipo sobre un archivo («por qué cambió»), en la base de datos.</summary>
function SentenciasEsquemaV20: TArray<string>;

/// <summary>Sentencias de la versión 21: historial de archivos cambiados por cada indexación, para medir cambios juntos.</summary>
function SentenciasEsquemaV21: TArray<string>;

/// <summary>Sentencias de la versión 22: foto de las rutinas tras cada indexación (firma y tests que las llaman).</summary>
function SentenciasEsquemaV22: TArray<string>;

/// <summary>Sentencias de la versión 23: cuántas veces se llama a cada herramienta MCP y cuándo por última vez.</summary>
function SentenciasEsquemaV23: TArray<string>;

/// <summary>Sentencias de la versión 24: ajustes internos de la aplicación (p. ej. la clave que firma los enlaces de revisor).</summary>
/// <summary>Sentencias de la versión 24: ajustes internos de la aplicación (p. ej. la clave que firma los enlaces de revisor).</summary>
function SentenciasEsquemaV24: TArray<string>;

/// <summary>Sentencias de la versión 25: marca los símbolos declarados en la sección interface (visibles desde fuera).</summary>
function SentenciasEsquemaV25: TArray<string>;

/// <summary>Sentencias de la versión 26: avisos de indexación para las parejas, y fallos de la suite por trabajo.</summary>
function SentenciasEsquemaV26: TArray<string>;
/// <summary>Sentencias de la versión 27: bandeja de avisos recibidos de las parejas (con deduplicación).</summary>
function SentenciasEsquemaV27: TArray<string>;
/// <summary>Sentencias de la versión 28: trabajos de parcelas (nombres, metadatos y hash por archivo, firma por carpeta).</summary>
function SentenciasEsquemaV28: TArray<string>;
/// <summary>Sentencias de la versión 29: ultraresumen por carpeta (resumen de los resúmenes de sus unidades y subcarpetas).</summary>
function SentenciasEsquemaV29: TArray<string>;
/// <summary>Sentencias de la versión 30: registro de errores (timeouts, archivos ilegibles, fallos web), consultable desde /errores.</summary>
function SentenciasEsquemaV30: TArray<string>;
/// <summary>Sentencias de la versión 31: historia de los ultraresúmenes (versiones anteriores y qué cambió).</summary>
function SentenciasEsquemaV31: TArray<string>;
/// <summary>Sentencias de la versión 32: vector de cada ultraresumen, para buscar carpetas por significado.</summary>
function SentenciasEsquemaV32: TArray<string>;
/// <summary>Sentencias de la versión 33: sesiones suscritas a la deriva del ultraresumen de una carpeta.</summary>
function SentenciasEsquemaV33: TArray<string>;
/// <summary>Sentencias de la versión 34: historial de tareas largas con su duración, consultable desde /perfil.</summary>
function SentenciasEsquemaV34: TArray<string>;
/// <summary>
/// Sentencias de la versión 35: sesiones registradas del buzón (nombre, tipo, proyecto y última actividad) y, en cada
/// mensaje, a cuál responde.
/// </summary>
function SentenciasEsquemaV35: TArray<string>;
/// <summary>Sentencias de la versión 36: huella (SHA-256) del token con que una sesión del buzón se identifica.</summary>
function SentenciasEsquemaV36: TArray<string>;
/// <summary>Sentencias de la versión 37: columnas de la cabecera de cada CSV o XLSX de un trabajo de estructuras.</summary>
function SentenciasEsquemaV37: TArray<string>;
function SentenciasEsquemaV38: TArray<string>;
function SentenciasEsquemaV39: TArray<string>;
/// <summary>Sentencias de la versión 40: GuGu-LLM (sesiones, sobres firmados y auditoría encadenada).</summary>
function SentenciasEsquemaV40: TArray<string>;
/// <summary>Sentencias de la versión 41: huella (SHA-256) del token de cada parte de una sesión de GuGu-LLM.</summary>
function SentenciasEsquemaV41: TArray<string>;
/// <summary>Sentencias de la versión 42: índice de hallazgos por unidad y registro de los análisis hechos.</summary>
function SentenciasEsquemaV42: TArray<string>;
/// <summary>Sentencias de la versión 43: evaluaciones de modelos sobre un archivo (modelos, prompts, tiempos y hallazgos de cada uno).</summary>
function SentenciasEsquemaV43: TArray<string>;
/// <summary>Sentencias de la versión 44: auditoría de las llamadas al servidor MCP (una fila por tools/call).</summary>
function SentenciasEsquemaV44: TArray<string>;
/// <summary>Sentencias de la versión 45: traza de la generación de resúmenes (una fila por llamada al modelo: tramos y resumen final).</summary>
function SentenciasEsquemaV45: TArray<string>;
/// <summary>
/// Sentencias de la versión 46: categoría normalizada de cada hallazgo (según la tipología de MiGuguel), con la confianza y el
/// modelo de decisión que la puso.
/// </summary>
function SentenciasEsquemaV46: TArray<string>;
/// <summary>
/// Sentencias de la versión 47: pureza de cada rutina (pura, lee_estado o efectos) según un modelo de decisión, con el hash de
/// su código para no repetir la clasificación mientras no cambie.
/// </summary>
function SentenciasEsquemaV47: TArray<string>;
/// <summary>
/// Sentencias de la versión 48: tipos de hallazgo descartados como falso positivo (todos sus hallazgos, los actuales y los
/// que se detecten después).
/// </summary>
function SentenciasEsquemaV48: TArray<string>;
/// <summary>Columna solo_lectura en trabajos: un trabajo de solo lectura no admite cambios desde la web ni desde MCP.</summary>
function SentenciasEsquemaV49: TArray<string>;
function SentenciasEsquemaV50: TArray<string>;
/// <summary>
/// Índices por (trabajo_id, corrida) en las dos tablas de parcelas: la limpieza del final de una pasada busca las filas
/// de corridas anteriores sin recorrer todo el trabajo.
/// </summary>
function SentenciasEsquemaV51: TArray<string>;
/// <summary>
/// Quita las dependencias repetidas (misma unidad, mismo nombre y misma sección en el mismo archivo). Las dejaba el
/// indexador: un .dpr o .dpk sin referencias se «completaba» en cada pasada y volvía a guardar sus dependencias sin
/// borrar las de antes (en proyecto-a, 97 090 filas para 4 243 distintas).
/// </summary>
function SentenciasEsquemaV52: TArray<string>;
/// <summary>
/// referencias.tipo: en «Q.Nombre», el tipo de Q si el analizador lo sabe (vacío si no). Con él, el recuento de usos distingue
/// métodos homónimos de clases distintas. Las filas viejas quedan con '' y los .pas se vuelven a analizar una vez (marca
/// «unidad Pascal v4»).
/// </summary>
function SentenciasEsquemaV53: TArray<string>;
/// <summary>
/// uso_otros_origenes: llamadas a herramientas que no vienen de un agente por MCP (las páginas web y A2A), por herramienta y
/// origen. uso_mcp queda para las de los agentes; hasta ahora lo contaba todo junto.
/// </summary>
function SentenciasEsquemaV54: TArray<string>;
/// <summary>
/// campos_clase: los campos de las clases y records de cada .pas con su tipo (MiGuguel.Parsers.Pascal.Tipos), para que
/// /relaciones separe la composición (la clase guarda una instancia de otra en un campo) de la simple referencia. Se borra
/// con su archivo. Los .pas se vuelven a analizar una vez para rellenarla (marca «unidad Pascal v5»).
/// </summary>
function SentenciasEsquemaV55: TArray<string>;
/// <summary>
/// acciones_agente: la bitácora de lo que hacen los agentes (Claude, Codex) en los repositorios. Cada fila es una acción
/// declarada por el agente (registrar_accion) u observada por el hook de Claude Code (POST /bitacora/evento), con su
/// resultado. El trabajo va por nombre, sin clave foránea: la bitácora sobrevive a borrar el trabajo. Solo se añade;
/// se purga por antigüedad (BitacoraDias).
/// </summary>
function SentenciasEsquemaV56: TArray<string>;
/// <summary>
/// encargos: lo que una persona pide a un agente, con su respuesta (tools\hook-encargo.ps1, solo en los trabajos de
/// EncargosTrabajos). encargo_fotos es el estado de git al empezar, y sobra cuando empieza el siguiente; encargo_archivos y
/// encargo_commits, lo que cambió. Los trabajos van por nombre: el encargo sobrevive a borrar el trabajo.
/// </summary>
function SentenciasEsquemaV57: TArray<string>;
/// <summary>
/// encargo_archivos.sin_confirmar: si al acabar el encargo el archivo tenía cambios sin commit. Con él, «Cómo se llegó aquí»
/// sabe si un commit posterior puede llevar algo suyo. Los encargos de antes quedan con 1: puede que sí.
/// </summary>
function SentenciasEsquemaV58: TArray<string>;
/// <summary>
/// gugu_capturados (también v58): encargos que una persona archivó en GuGu. contenido es el JSON que se resumió en hash, y
/// el registro de gugu_auditoria lleva ese mismo hash. No se borran.
/// </summary>
function SentenciasCapturadosV58: TArray<string>;
/// <summary>
/// encargos.revisado: el fin que tenía el encargo cuando una persona lo dio por revisado en /atencion. Vacío: sin revisar.
/// </summary>
function SentenciasEsquemaV59: TArray<string>;
/// <summary>
/// recetas: los informes que monta la persona en /recetas. definicion es el JSON de MiGuguel.Nucleo.Recetas (sin el trabajo,
/// que se elige al ejecutar); version sube con cada cambio, para no pisar lo guardado desde otra pestaña.
/// </summary>
function SentenciasEsquemaV60: TArray<string>;
/// <summary>
/// recetas_informes y recetas_pasos: cada ejecución de una receta, para compararla con la siguiente (pendiente es el id de
/// resultado_pendiente mientras el paso sigue en segundo plano); recetas_dia: la receta de cada trabajo en «Mi día».
/// </summary>
function SentenciasEsquemaV61: TArray<string>;
/// <summary>decisiones.encargo: de qué encargo salió, o NULL. Si el encargo se borra, la decisión se queda.</summary>
function SentenciasEncargoV61: TArray<string>;
/// <summary>encargo_tokens: lo que gastó cada petición de un encargo, por modelo. Solo cifras.</summary>
function SentenciasEsquemaV62: TArray<string>;
/// <summary>
/// mis_reglas: lo que la persona quiere que se le señale (/mis-reglas). definicion es el JSON de MiGuguel.Nucleo.MisReglas; visto,
/// hasta qué fecha de archivo ha dado por vistos los avisos.
/// </summary>
function SentenciasEsquemaV63: TArray<string>;
/// <summary>parejas_conexion: usuario y puertos con los que la persona abre el escritorio o la consola de cada pareja.</summary>
function SentenciasEsquemaV64: TArray<string>;
/// <summary>
/// encargo_archivos.antes y despues: la huella del contenido que tenía el archivo al empezar y al acabar el encargo, que está en
/// la carpeta de MiGuguel.Datos.FotosEncargo; «borrado» si no existía y vacío si no se guardó o ya caducó.
/// </summary>
function SentenciasEsquemaV65: TArray<string>;

implementation

function SentenciasEsquemaV65: TArray<string>;
begin
  Result := ['ALTER TABLE encargo_archivos ADD COLUMN antes TEXT NOT NULL DEFAULT ''''',
    'ALTER TABLE encargo_archivos ADD COLUMN despues TEXT NOT NULL DEFAULT '''''];
end;

function SentenciasEsquemaV64: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS parejas_conexion (' +
    ' pareja_id INTEGER PRIMARY KEY REFERENCES parejas(id) ON DELETE CASCADE,' +
    ' usuario TEXT NOT NULL,' +
    ' puerto_ventana INTEGER NOT NULL,' +
    ' puerto_consola INTEGER NOT NULL)'];
end;

function SentenciasEsquemaV63: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS mis_reglas (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' nombre TEXT NOT NULL UNIQUE COLLATE NOCASE,' +
    ' definicion TEXT NOT NULL,' +
    ' activa INTEGER NOT NULL DEFAULT 1,' +
    ' version INTEGER NOT NULL DEFAULT 1,' +
    ' visto TEXT NOT NULL DEFAULT '''')'];
end;

function SentenciasEsquemaV62: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS encargo_tokens (' +
    ' encargo_id INTEGER NOT NULL REFERENCES encargos(id) ON DELETE CASCADE,' +
    ' peticion_id TEXT NOT NULL,' +
    ' modelo TEXT NOT NULL COLLATE NOCASE,' +
    ' entrada INTEGER NOT NULL,' +
    ' escritura_5m INTEGER NOT NULL,' +
    ' escritura_1h INTEGER NOT NULL,' +
    ' lectura INTEGER NOT NULL,' +
    ' salida INTEGER NOT NULL,' +
    ' PRIMARY KEY (encargo_id, peticion_id, modelo))'];
end;

function SentenciasEsquemaV10: TArray<string>;
begin
  Result := [
    'ALTER TABLE trabajos ADD COLUMN visible INTEGER NOT NULL DEFAULT 1'];
end;

function SentenciasEsquemaV11: TArray<string>;
begin
  Result := [
    'CREATE TABLE clics (' +
    ' consulta TEXT NOT NULL,' +
    ' archivo_id INTEGER NOT NULL REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' veces INTEGER NOT NULL DEFAULT 0,' +
    ' ultimo TEXT NOT NULL,' +
    ' PRIMARY KEY (consulta, archivo_id))'];
end;

function SentenciasEsquemaV12: TArray<string>;
begin
  Result := [
    'CREATE TABLE ramas_excluidas (' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' ruta_minusculas TEXT NOT NULL,' +
    ' PRIMARY KEY (trabajo_id, ruta_minusculas))'];
end;

function SentenciasEsquemaV13: TArray<string>;
begin
  Result := [
    'CREATE TABLE fotos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' fecha TEXT NOT NULL,' +
    ' archivos INTEGER NOT NULL,' +
    ' unidades INTEGER NOT NULL,' +
    ' rutinas INTEGER NOT NULL)',
    'CREATE INDEX ix_fotos_trabajo ON fotos(trabajo_id)'];
end;

function SentenciasEsquemaV14: TArray<string>;
begin
  Result := [
    // Entidades nombradas de un documento. nombre_minusculas sirve para buscar sin distinguir mayúsculas.
    'CREATE TABLE entidades (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' archivo_id INTEGER NOT NULL REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' nombre TEXT NOT NULL,' +
    ' nombre_minusculas TEXT NOT NULL,' +
    ' tipo TEXT NOT NULL)',
    'CREATE INDEX ix_entidades_nombre ON entidades(nombre_minusculas)',
    'CREATE INDEX ix_entidades_archivo ON entidades(archivo_id)',
    'CREATE TABLE entidades_relaciones (' +
    ' archivo_id INTEGER NOT NULL REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' origen_id INTEGER NOT NULL REFERENCES entidades(id) ON DELETE CASCADE,' +
    ' destino_id INTEGER NOT NULL REFERENCES entidades(id) ON DELETE CASCADE,' +
    ' relacion TEXT NOT NULL)',
    'CREATE INDEX ix_entidades_relaciones_origen ON entidades_relaciones(origen_id)',
    'CREATE INDEX ix_entidades_relaciones_archivo ON entidades_relaciones(archivo_id)',
    // Un archivo ya extraído con este hash. Si el archivo cambia, su hash cambia y se vuelve a extraer.
    'CREATE TABLE entidades_archivos (' +
    ' archivo_id INTEGER PRIMARY KEY REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' hash TEXT NOT NULL,' +
    ' modelo TEXT NOT NULL,' +
    ' fecha TEXT NOT NULL)'];
end;

function SentenciasEsquemaV15: TArray<string>;
begin
  Result := [
    // Clave en minúsculas y sin barra final; ruta conserva la escritura original.
    'CREATE TABLE tipos_manuales (' +
    ' ruta_minusculas TEXT PRIMARY KEY,' +
    ' ruta TEXT NOT NULL,' +
    ' tipo TEXT NOT NULL)'];
end;

function SentenciasEsquemaV16: TArray<string>;
begin
  Result := [
    // Un mensaje por fila. destino y origen son los nombres normalizados; leido queda vacío hasta que se lee.
    'CREATE TABLE buzon (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' destino TEXT NOT NULL,' +
    ' origen TEXT NOT NULL,' +
    ' cuerpo TEXT NOT NULL,' +
    ' creado TEXT NOT NULL,' +
    ' leido TEXT)',
    'CREATE INDEX ix_buzon_destino ON buzon(destino, id)'];
end;

function SentenciasEsquemaV17: TArray<string>;
begin
  Result := [
    // Por defecto 1: los trabajos existentes siguen haciendo lo que hacían. Lo que de verdad se ejecuta depende
    // además de la opción global (ResumenesActivos, EntidadesActivas) y de SemanticaActiva.
    'ALTER TABLE trabajos ADD COLUMN generar_resumenes INTEGER NOT NULL DEFAULT 1',
    'ALTER TABLE trabajos ADD COLUMN extraer_entidades INTEGER NOT NULL DEFAULT 1',
    // Una sesión suscrita a una unidad recibe un aviso en su buzón cuando la indexación detecta un cambio en ella.
    'CREATE TABLE suscripciones (' +
    ' sesion TEXT NOT NULL,' +
    ' unidad TEXT NOT NULL,' +
    ' PRIMARY KEY (sesion, unidad))',
    'CREATE INDEX ix_suscripciones_unidad ON suscripciones(unidad)',
    // Un archivo que una sesión está editando. Caduca a los minutos de TCoordinacion.MinutosReclamo.
    'CREATE TABLE reclamos (' +
    ' ruta_minusculas TEXT PRIMARY KEY,' +
    ' ruta TEXT NOT NULL,' +
    ' sesion TEXT NOT NULL,' +
    ' fecha REAL NOT NULL)'];
end;

function SentenciasEsquemaV18: TArray<string>;
begin
  Result := [
    // nombre es el del otro ordenador; secreto la clave HMAC compartida (se guarda tal cual: es la base local).
    'CREATE TABLE parejas (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' nombre TEXT NOT NULL UNIQUE,' +
    ' url TEXT NOT NULL,' +
    ' secreto TEXT NOT NULL,' +
    ' creado TEXT NOT NULL)'];
end;

function SentenciasEsquemaV19: TArray<string>;
begin
  Result := [
    // Una fila por fase y trabajo. inicio y fin son TDateTime (0 = sin fijar); motivo explica una fase omitida.
    'CREATE TABLE trabajo_fases (' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' fase TEXT NOT NULL,' +
    ' estado TEXT NOT NULL,' +
    ' motivo TEXT NOT NULL DEFAULT '''',' +
    ' elemento TEXT NOT NULL DEFAULT '''',' +
    ' procesados INTEGER NOT NULL DEFAULT 0,' +
    ' total INTEGER NOT NULL DEFAULT 0,' +
    ' inicio REAL NOT NULL DEFAULT 0,' +
    ' fin REAL NOT NULL DEFAULT 0,' +
    ' PRIMARY KEY (trabajo_id, fase))'];
end;

function SentenciasEsquemaV20: TArray<string>;
begin
  Result := [
    // Anclada a la ruta, como las notas: sobrevive a vaciar y reindexar. ruta_minusculas permite buscar sin distinguir mayúsculas.
    'CREATE TABLE decisiones (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' ruta TEXT NOT NULL,' +
    ' ruta_minusculas TEXT NOT NULL,' +
    ' texto TEXT NOT NULL,' +
    ' autor TEXT NOT NULL DEFAULT '''',' +
    ' creada TEXT NOT NULL)',
    'CREATE INDEX ix_decisiones_ruta ON decisiones(ruta_minusculas)'];
end;

function SentenciasEsquemaV21: TArray<string>;
begin
  Result := [
    // Una fila por archivo cambiado en cada indexación. corrida identifica la indexación (fecha y hora de inicio).
    'CREATE TABLE cambios_historial (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' corrida TEXT NOT NULL,' +
    ' ruta TEXT NOT NULL,' +
    ' fecha TEXT NOT NULL)',
    'CREATE INDEX ix_cambios_historial_corrida ON cambios_historial(trabajo_id, corrida)'];
end;

function SentenciasEsquemaV22: TArray<string>;
begin
  Result := [
    // Una fila por rutina y indexación. usos_tests cuenta las llamadas desde archivos de tests: una aproximación de cobertura.
    'CREATE TABLE instantaneas_rutinas (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' corrida TEXT NOT NULL,' +
    ' ruta TEXT NOT NULL,' +
    ' nombre TEXT NOT NULL,' +
    ' nombre_minusculas TEXT NOT NULL,' +
    ' firma TEXT NOT NULL DEFAULT '''',' +
    ' lineas INTEGER NOT NULL,' +
    ' usos_tests INTEGER NOT NULL)',
    'CREATE INDEX ix_instantaneas_nombre ON instantaneas_rutinas(trabajo_id, nombre_minusculas)',
    'CREATE INDEX ix_instantaneas_corrida ON instantaneas_rutinas(trabajo_id, corrida)'];
end;

function SentenciasEsquemaV23: TArray<string>;
begin
  Result := [
    'CREATE TABLE uso_mcp (' +
    ' nombre TEXT PRIMARY KEY,' +
    ' llamadas INTEGER NOT NULL DEFAULT 0,' +
    ' ultimo TEXT NOT NULL)'];
end;

function SentenciasEsquemaV24: TArray<string>;
begin
  Result := [
    'CREATE TABLE ajustes_internos (' +
    ' clave TEXT PRIMARY KEY,' +
    ' valor TEXT NOT NULL)'];
end;

function SentenciasEsquemaV25: TArray<string>;
begin
  // Los símbolos antiguos no saben si son públicos, y el indexador no reanaliza un archivo cuyo tamaño,
  // fecha y hash no han cambiado. Se fuerza la reanálisis con un tamaño imposible y el hash vacío.
  Result := [
    'ALTER TABLE simbolos ADD COLUMN publico INTEGER NOT NULL DEFAULT 0',
    'UPDATE archivos SET tamano = -1, hash = NULL'];
end;

function SentenciasEsquemaV26: TArray<string>;
begin
  Result := [
    'CREATE TABLE gugu_eventos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' creado TEXT NOT NULL,' +
    ' trabajo TEXT NOT NULL,' +
    ' estado TEXT NOT NULL)',
    'CREATE TABLE pruebas_fallos (' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' nombre TEXT NOT NULL,' +
    ' registrado TEXT NOT NULL)',
    'CREATE INDEX ix_pruebas_fallos_trabajo ON pruebas_fallos(trabajo_id)'];
end;

function SentenciasEsquemaV27: TArray<string>;
begin
  Result := [
    'CREATE TABLE avisos_recibidos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' pareja TEXT NOT NULL,' +
    ' trabajo TEXT NOT NULL,' +
    ' estado TEXT NOT NULL,' +
    ' creado TEXT NOT NULL,' +
    ' leido INTEGER NOT NULL DEFAULT 0,' +
    ' UNIQUE (pareja, trabajo, creado))'];
end;



function SentenciasEsquemaV9: TArray<string>;
begin
  Result := [
    'CREATE INDEX ix_fragmentos_simbolo ON fragmentos(simbolo_id)'];
end;

function SentenciasEsquemaV8: TArray<string>;
begin
  Result := [
    'CREATE TABLE notas (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' ruta TEXT NOT NULL,' +
    ' ruta_minusculas TEXT NOT NULL,' +
    ' simbolo TEXT NOT NULL DEFAULT '''',' +
    ' texto TEXT NOT NULL,' +
    ' etiquetas TEXT NOT NULL DEFAULT '''',' +
    ' creada TEXT NOT NULL,' +
    ' modificada TEXT NOT NULL)',
    'CREATE INDEX ix_notas_ruta ON notas(ruta_minusculas)',

    // Lo que la última indexación de un trabajo no pudo o no quiso indexar. Se rehace en cada ejecución.
    'CREATE TABLE ignorados (' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL,' +
    ' motivo TEXT NOT NULL,' +
    ' detalle TEXT NOT NULL DEFAULT '''',' +
    ' fecha TEXT NOT NULL)',
    'CREATE INDEX ix_ignorados_trabajo ON ignorados(trabajo_id)',

    // Archivos nuevos, modificados y eliminados en la última indexación de cada trabajo.
    'CREATE TABLE cambios (' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL,' +
    ' tipo TEXT NOT NULL CHECK (tipo IN (''nuevo'', ''modificado'', ''eliminado'')),' +
    ' fecha TEXT NOT NULL)',
    'CREATE INDEX ix_cambios_trabajo ON cambios(trabajo_id)',

    // Unidades y proyectos que forman cada proyecto. absoluta = ruta resuelta y en minúsculas (para enlazar con archivos).
    'CREATE TABLE proyecto_miembros (' +
    ' archivo_id INTEGER NOT NULL REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL,' +
    ' absoluta TEXT NOT NULL)',
    'CREATE INDEX ix_miembros_archivo ON proyecto_miembros(archivo_id)',
    'CREATE INDEX ix_miembros_absoluta ON proyecto_miembros(absoluta)',
    // Los archivos de proyecto indexados antes no tienen miembros: se recalculan en la siguiente indexación.
    'DELETE FROM referencias'];
end;

function SentenciasEsquemaV7: TArray<string>;
begin
  Result := ['ALTER TABLE trabajos ADD COLUMN vigilar INTEGER NOT NULL DEFAULT 0'];
end;

function SentenciasEsquemaV6: TArray<string>;
begin
  Result := [
    // unidad va en minúsculas (para buscar y enlazar con simbolos.nombre_minusculas); nombre conserva las mayúsculas.
    'CREATE TABLE dependencias (' +
    ' archivo_id INTEGER NOT NULL REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' unidad TEXT NOT NULL,' +
    ' nombre TEXT NOT NULL,' +
    ' seccion TEXT NOT NULL)',
    'CREATE INDEX ix_dependencias_unidad ON dependencias(unidad)',
    'CREATE INDEX ix_dependencias_archivo ON dependencias(archivo_id)',
    'DELETE FROM referencias'];
end;

function SentenciasEsquemaV5: TArray<string>;
begin
  Result := [
    // Una fila por identificador y línea; el nombre va en minúsculas.
    'CREATE TABLE referencias (' +
    ' archivo_id INTEGER NOT NULL REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' nombre TEXT NOT NULL,' +
    ' linea INTEGER NOT NULL)',
    'CREATE INDEX ix_referencias_nombre ON referencias(nombre)',
    'CREATE INDEX ix_referencias_archivo ON referencias(archivo_id)',
    // Resumen en lenguaje natural de cada archivo, generado con el modelo de chat.
    'CREATE TABLE resumenes (' +
    ' archivo_id INTEGER PRIMARY KEY REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' modelo TEXT NOT NULL,' +
    ' texto TEXT NOT NULL,' +
    ' hash TEXT NOT NULL,' +
    ' fecha TEXT NOT NULL)'];
end;

function SentenciasEsquemaV3: TArray<string>;
begin
  Result := [
    'ALTER TABLE trabajos ADD COLUMN generar_embeddings INTEGER NOT NULL DEFAULT 1'];
end;

function SentenciasEsquemaV4: TArray<string>;
begin
  Result := [
    'CREATE TABLE embeddings_nueva (' +
    ' fragmento_id INTEGER NOT NULL REFERENCES fragmentos(id) ON DELETE CASCADE,' +
    ' modelo TEXT NOT NULL,' +
    ' indice INTEGER NOT NULL DEFAULT 0,' +
    ' dimension INTEGER NOT NULL,' +
    ' vector BLOB NOT NULL,' +
    ' fecha TEXT NOT NULL,' +
    ' PRIMARY KEY (fragmento_id, modelo, indice))',
    'INSERT INTO embeddings_nueva (fragmento_id, modelo, indice, dimension, vector, fecha) ' +
    'SELECT fragmento_id, modelo, 0, dimension, vector, fecha FROM embeddings',
    'DROP TABLE embeddings',
    'ALTER TABLE embeddings_nueva RENAME TO embeddings'];
end;

function SentenciasEsquemaV2: TArray<string>;
begin
  Result := [
    // 'fase' indica que el trabajo genera embeddings. No es un estado nuevo porque la columna estado
    // tiene un CHECK que SQLite no permite cambiar sin reconstruir la tabla.
    'ALTER TABLE trabajos ADD COLUMN fase TEXT NOT NULL DEFAULT ''''',
    'ALTER TABLE trabajos ADD COLUMN embeddings_totales INTEGER NOT NULL DEFAULT 0',
    'ALTER TABLE trabajos ADD COLUMN embeddings_procesados INTEGER NOT NULL DEFAULT 0'];
end;

function SentenciasEsquemaV1: TArray<string>;
begin
  Result := [
    'CREATE TABLE trabajos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' nombre TEXT NOT NULL UNIQUE COLLATE NOCASE,' +
    ' ruta_raiz TEXT NOT NULL UNIQUE,' +
    ' extensiones TEXT NOT NULL DEFAULT ''pas'',' +
    ' exclusiones TEXT NOT NULL DEFAULT '''',' +
    ' tamano_max INTEGER NOT NULL DEFAULT 2097152,' +
    ' estado TEXT NOT NULL DEFAULT ''inactivo'' CHECK (estado IN (' +
    '''inactivo'',''en_cola'',''ejecutando'',''pausado'',''cancelado'',' +
    '''terminado'',''interrumpido'',''error'')),' +
    ' progreso INTEGER NOT NULL DEFAULT 0,' +
    ' archivos_totales INTEGER NOT NULL DEFAULT 0,' +
    ' archivos_procesados INTEGER NOT NULL DEFAULT 0,' +
    ' fecha_inicio TEXT,' +
    ' fecha_fin TEXT,' +
    ' ultimo_error TEXT)',

    'CREATE TABLE carpetas (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' carpeta_padre_id INTEGER REFERENCES carpetas(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL UNIQUE,' +
    ' ruta_minusculas TEXT NOT NULL UNIQUE,' +
    ' nombre TEXT NOT NULL,' +
    ' num_archivos INTEGER NOT NULL DEFAULT 0)',
    'CREATE INDEX ix_carpetas_trabajo ON carpetas(trabajo_id)',
    'CREATE INDEX ix_carpetas_padre ON carpetas(carpeta_padre_id)',

    'CREATE TABLE archivos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' carpeta_id INTEGER NOT NULL REFERENCES carpetas(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL UNIQUE,' +
    ' ruta_minusculas TEXT NOT NULL UNIQUE,' +
    ' nombre TEXT NOT NULL,' +
    ' extension TEXT NOT NULL,' +
    ' tamano INTEGER NOT NULL,' +
    ' fecha_modificacion TEXT NOT NULL,' +
    ' hash TEXT,' +
    ' codificacion_detectada TEXT,' +
    ' fecha_indexado TEXT)',
    'CREATE INDEX ix_archivos_trabajo ON archivos(trabajo_id)',
    'CREATE INDEX ix_archivos_carpeta ON archivos(carpeta_id)',

    // Texto de cada línea y sus subpalabras (TMiClaseCliente -> t mi clase cliente).
    'CREATE VIRTUAL TABLE lineas_fts USING fts5(' +
    ' texto, subpalabras, archivo_id UNINDEXED, num_linea UNINDEXED,' +
    ' tokenize = ''unicode61 remove_diacritics 2'')',

    // Nombres de archivo y carpeta; trigram permite buscar subcadenas.
    'CREATE VIRTUAL TABLE nombres_fts USING fts5(' +
    ' nombre, subpalabras, tipo UNINDEXED, ref_id UNINDEXED,' +
    ' tokenize = ''trigram'')',

    'CREATE TABLE simbolos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' archivo_id INTEGER NOT NULL REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' nombre TEXT NOT NULL,' +
    ' nombre_minusculas TEXT NOT NULL,' +
    ' tipo TEXT NOT NULL CHECK (tipo IN (' +
    '''unit'',''clase'',''record'',''interfaz'',''procedure'',''function'',' +
    '''constructor'',''destructor'',''property'',''const'',''type'')),' +
    ' padre TEXT,' +
    ' firma TEXT,' +
    ' linea_inicio INTEGER NOT NULL,' +
    ' linea_fin INTEGER NOT NULL)',
    'CREATE INDEX ix_simbolos_archivo ON simbolos(archivo_id)',
    'CREATE INDEX ix_simbolos_nombre ON simbolos(nombre_minusculas)',

    // Preparado para la búsqueda semántica: se crea, pero el indexador aún no la rellena.
    'CREATE TABLE fragmentos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' archivo_id INTEGER NOT NULL REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' simbolo_id INTEGER REFERENCES simbolos(id) ON DELETE CASCADE,' +
    ' linea_inicio INTEGER NOT NULL,' +
    ' linea_fin INTEGER NOT NULL,' +
    ' texto TEXT NOT NULL,' +
    ' hash TEXT NOT NULL)',
    'CREATE INDEX ix_fragmentos_archivo ON fragmentos(archivo_id)',
    'CREATE TABLE embeddings (' +
    ' fragmento_id INTEGER NOT NULL REFERENCES fragmentos(id) ON DELETE CASCADE,' +
    ' modelo TEXT NOT NULL,' +
    ' dimension INTEGER NOT NULL,' +
    ' vector BLOB NOT NULL,' +
    ' fecha TEXT NOT NULL,' +
    ' PRIMARY KEY (fragmento_id, modelo))',

    // Triggers: las tablas FTS no reciben el borrado en cascada de las claves foráneas.
    'CREATE TRIGGER trg_carpetas_borrado AFTER DELETE ON carpetas BEGIN ' +
    ' DELETE FROM nombres_fts WHERE rowid = OLD.id * 2 + 1; END',
    'CREATE TRIGGER trg_archivos_borrado AFTER DELETE ON archivos BEGIN ' +
    ' DELETE FROM lineas_fts WHERE rowid >= OLD.id * 4194304 AND rowid < (OLD.id + 1) * 4194304;' +
    ' DELETE FROM nombres_fts WHERE rowid = OLD.id * 2; END'
  ];
end;

function SentenciasEsquemaV28: TArray<string>;
begin
  // Un trabajo de parcelas no lee contenido: guarda nombres, tamaño, fecha y hash, y una firma por carpeta.
  // corrida identifica la indexación que escribió cada fila; lo que no se vuelve a ver en una corrida completa se borra.
  Result := [
    'ALTER TABLE trabajos ADD COLUMN tipo TEXT NOT NULL DEFAULT ''codigo''',
    'CREATE TABLE parcelas_archivos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' carpeta TEXT NOT NULL,' +
    ' nombre TEXT NOT NULL,' +
    ' tamano INTEGER NOT NULL,' +
    ' fecha_modificacion TEXT NOT NULL,' +
    ' hash TEXT NOT NULL,' +
    ' corrida TEXT NOT NULL,' +
    ' UNIQUE (trabajo_id, carpeta, nombre))',
    'CREATE INDEX ix_parcelas_archivos_hash ON parcelas_archivos(trabajo_id, hash)',
    'CREATE TABLE parcelas_carpetas (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL,' +
    ' firma TEXT NOT NULL,' +
    ' archivos INTEGER NOT NULL,' +
    ' tamano INTEGER NOT NULL,' +
    ' corrida TEXT NOT NULL,' +
    ' UNIQUE (trabajo_id, ruta))',
    'CREATE INDEX ix_parcelas_carpetas_firma ON parcelas_carpetas(trabajo_id, firma)'
  ];
end;

function SentenciasEsquemaV29: TArray<string>;
begin
  // entradas_hash identifica los resúmenes de unidades y subcarpetas con que se hizo: si cambian, se rehace.
  Result := [
    'CREATE TABLE resumenes_carpetas (' +
    ' carpeta_id INTEGER PRIMARY KEY REFERENCES carpetas(id) ON DELETE CASCADE,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' modelo TEXT NOT NULL,' +
    ' texto TEXT NOT NULL,' +
    ' entradas_hash TEXT NOT NULL,' +
    ' fecha TEXT NOT NULL)',
    'CREATE INDEX ix_resumenes_carpetas_trabajo ON resumenes_carpetas(trabajo_id)'
  ];
end;

function SentenciasEsquemaV30: TArray<string>;
begin
  // origen: indexado, ollama, parcelas, ultraresumen o web. Se recorta a los últimos registros al escribir.
  Result := [
    'CREATE TABLE errores (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' fecha TEXT NOT NULL,' +
    ' origen TEXT NOT NULL,' +
    ' trabajo_id INTEGER REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' ruta TEXT,' +
    ' mensaje TEXT NOT NULL)',
    'CREATE INDEX ix_errores_origen ON errores(origen, id)'
  ];
end;

function SentenciasEsquemaV31: TArray<string>;
begin
  // cambio: frase del modelo sobre lo que cambió de esta versión a la siguiente. Vacío si no se pudo pedir.
  Result := [
    'CREATE TABLE resumenes_carpetas_historial (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' carpeta_id INTEGER NOT NULL REFERENCES carpetas(id) ON DELETE CASCADE,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' texto TEXT NOT NULL,' +
    ' cambio TEXT NOT NULL,' +
    ' modelo TEXT NOT NULL,' +
    ' fecha TEXT NOT NULL)',
    'CREATE INDEX ix_resumenes_historial_carpeta ON resumenes_carpetas_historial(carpeta_id, id)'
  ];
end;

function SentenciasEsquemaV32: TArray<string>;
begin
  // texto_hash identifica el texto del ultraresumen con que se calculó el vector: si cambia, se recalcula.
  Result := [
    'CREATE TABLE embeddings_carpetas (' +
    ' carpeta_id INTEGER PRIMARY KEY REFERENCES carpetas(id) ON DELETE CASCADE,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' modelo TEXT NOT NULL,' +
    ' dimension INTEGER NOT NULL,' +
    ' vector BLOB NOT NULL,' +
    ' texto_hash TEXT NOT NULL,' +
    ' fecha TEXT NOT NULL)',
    'CREATE INDEX ix_embeddings_carpetas_trabajo ON embeddings_carpetas(trabajo_id)'
  ];
end;

function SentenciasEsquemaV33: TArray<string>;
begin
  Result := [
    'CREATE TABLE suscripciones_carpeta (' +
    ' sesion TEXT NOT NULL,' +
    ' carpeta_id INTEGER NOT NULL REFERENCES carpetas(id) ON DELETE CASCADE,' +
    ' PRIMARY KEY (sesion, carpeta_id))',
    'CREATE INDEX ix_suscripciones_carpeta ON suscripciones_carpeta(carpeta_id)'
  ];
end;

function SentenciasEsquemaV34: TArray<string>;
begin
  Result := [
    'CREATE TABLE tareas_perfil (' +
    ' id INTEGER PRIMARY KEY,' +
    ' nombre TEXT NOT NULL,' +
    ' trabajo_id INTEGER REFERENCES trabajos(id) ON DELETE SET NULL,' +
    ' inicio TEXT NOT NULL,' +
    ' duracion_ms REAL NOT NULL)'
  ];
end;

function SentenciasEsquemaV35: TArray<string>;
begin
  Result := [
    'CREATE TABLE sesiones (' +
    ' nombre TEXT PRIMARY KEY,' +
    ' tipo TEXT NOT NULL DEFAULT '''',' +
    ' proyecto TEXT NOT NULL DEFAULT '''',' +
    ' registrada TEXT NOT NULL,' +
    ' actividad TEXT NOT NULL)',
    'ALTER TABLE buzon ADD COLUMN en_respuesta_a INTEGER'
  ];
end;

function SentenciasEsquemaV36: TArray<string>;
begin
  Result := [
    'ALTER TABLE sesiones ADD COLUMN token_hash TEXT'
  ];
end;

function SentenciasEsquemaV37: TArray<string>;
begin
  Result := [
    'CREATE TABLE estructuras (' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL,' +
    ' extension TEXT NOT NULL,' +
    ' columnas TEXT NOT NULL,' +
    ' total_columnas INTEGER NOT NULL,' +
    ' tamano INTEGER NOT NULL,' +
    ' fecha TEXT NOT NULL,' +
    ' PRIMARY KEY (trabajo_id, ruta))',
    'CREATE INDEX ix_estructuras_trabajo ON estructuras(trabajo_id)'
  ];
end;

function SentenciasEsquemaV38: TArray<string>;
begin
  // Cola de tareas que piden las parejas: pendientes de aprobación, en curso o terminadas.
  Result := [
    'CREATE TABLE IF NOT EXISTS tareas_gugu (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' pareja TEXT NOT NULL,' +
    ' tarea TEXT NOT NULL,' +
    ' repo TEXT NOT NULL DEFAULT '''',' +
    ' estado TEXT NOT NULL CHECK (estado IN (''pendiente'', ''en_curso'', ''terminada'', ''fallida'', ''rechazada'')),' +
    ' creada TEXT NOT NULL,' +
    ' resuelta TEXT NOT NULL DEFAULT '''',' +
    ' codigo INTEGER NOT NULL DEFAULT -1,' +
    ' log TEXT NOT NULL DEFAULT '''')',
    'CREATE INDEX IF NOT EXISTS ix_tareas_gugu_estado ON tareas_gugu(estado)'];
end;

function SentenciasEsquemaV39: TArray<string>;
begin
  // Tareas enviadas (copia local de las que pedimos) y el id que les dio la pareja.
  Result := [
    'ALTER TABLE tareas_gugu ADD COLUMN sentido TEXT NOT NULL DEFAULT ''recibida''',
    'ALTER TABLE tareas_gugu ADD COLUMN remoto_id INTEGER NOT NULL DEFAULT 0'];
end;

function SentenciasEsquemaV40: TArray<string>;
begin
  // GuGu-LLM, nivel 1: sesiones entre dos partes, sobres firmados y auditoría encadenada por hashes.
  // La clave de la sesión se guarda protegida con DPAPI (clave_protegida), nunca en claro.
  Result := [
    'CREATE TABLE IF NOT EXISTS gugu_sesiones (' +
    ' id TEXT PRIMARY KEY,' +
    ' titulo TEXT NOT NULL DEFAULT '''',' +
    ' tema TEXT NOT NULL DEFAULT '''',' +
    ' estado TEXT NOT NULL DEFAULT ''activa'' CHECK (estado IN (''activa'', ''cerrada'')),' +
    ' parte_a TEXT NOT NULL,' +
    ' parte_b TEXT NOT NULL,' +
    ' clave_protegida TEXT NOT NULL DEFAULT '''',' +
    ' huella TEXT NOT NULL DEFAULT '''',' +
    ' secuencia_enviada INTEGER NOT NULL DEFAULT 0,' +
    ' secuencia_recibida INTEGER NOT NULL DEFAULT 0,' +
    ' creada TEXT NOT NULL,' +
    ' actualizada TEXT NOT NULL)',
    'CREATE TABLE IF NOT EXISTS gugu_sobres (' +
    ' id TEXT PRIMARY KEY,' +
    ' sesion_id TEXT NOT NULL REFERENCES gugu_sesiones(id) ON DELETE CASCADE,' +
    ' secuencia INTEGER NOT NULL,' +
    ' sentido TEXT NOT NULL CHECK (sentido IN (''enviado'', ''recibido'')),' +
    ' emisor TEXT NOT NULL DEFAULT '''',' +
    ' receptor TEXT NOT NULL DEFAULT '''',' +
    ' intencion TEXT NOT NULL DEFAULT '''',' +
    ' tipo_contenido TEXT NOT NULL DEFAULT '''',' +
    ' resumen TEXT NOT NULL DEFAULT '''',' +
    ' sobre_json TEXT NOT NULL,' +
    ' hash_contenido TEXT NOT NULL DEFAULT '''',' +
    ' firma TEXT NOT NULL DEFAULT '''',' +
    ' valido INTEGER NOT NULL DEFAULT 1,' +
    ' errores TEXT NOT NULL DEFAULT '''',' +
    ' leido INTEGER NOT NULL DEFAULT 0,' +
    ' creado TEXT NOT NULL)',
    'CREATE INDEX IF NOT EXISTS ix_gugu_sobres_sesion ON gugu_sobres(sesion_id, sentido, secuencia)',
    'CREATE TABLE IF NOT EXISTS gugu_auditoria (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' fecha TEXT NOT NULL,' +
    ' evento TEXT NOT NULL,' +
    ' sesion_id TEXT NOT NULL DEFAULT '''',' +
    ' sobre_id TEXT NOT NULL DEFAULT '''',' +
    ' detalle TEXT NOT NULL DEFAULT '''',' +
    ' hash_anterior TEXT NOT NULL,' +
    ' hash TEXT NOT NULL)',
    'CREATE INDEX IF NOT EXISTS ix_gugu_auditoria_sesion ON gugu_auditoria(sesion_id)'];
end;

function SentenciasEsquemaV41: TArray<string>;
begin
  // Token opcional de cada parte: vacío es «sin token» (la parte está abierta). Solo se guarda su SHA-256.
  Result := [
    'ALTER TABLE gugu_sesiones ADD COLUMN token_a TEXT NOT NULL DEFAULT ''''',
    'ALTER TABLE gugu_sesiones ADD COLUMN token_b TEXT NOT NULL DEFAULT '''''];
end;

function SentenciasEsquemaV42: TArray<string>;
begin
  // Índice de hallazgos por unidad (lo que los detectores han visto, con su triaje) y registro de qué archivo se analizó con
  // qué hash y qué familia de detectores, para no repetir el análisis de lo que no ha cambiado.
  Result := [
    'CREATE TABLE IF NOT EXISTS hallazgos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL,' +
    ' unidad TEXT NOT NULL,' +
    ' familia TEXT NOT NULL,' +
    ' fuente TEXT NOT NULL,' +
    ' tipo TEXT NOT NULL,' +
    ' severidad TEXT NOT NULL DEFAULT ''aviso'' CHECK (severidad IN (''info'', ''aviso'', ''grave'')),' +
    ' confianza TEXT NOT NULL DEFAULT ''media'' CHECK (confianza IN (''baja'', ''media'', ''alta'')),' +
    ' linea INTEGER NOT NULL DEFAULT 0,' +
    ' texto TEXT NOT NULL,' +
    ' cita TEXT NOT NULL DEFAULT '''',' +
    ' hash_archivo TEXT NOT NULL DEFAULT '''',' +
    ' estado TEXT NOT NULL DEFAULT ''pendiente'' CHECK (estado IN (''pendiente'', ''confirmado'', ''falso_positivo'', ''arreglado'')),' +
    ' vigente INTEGER NOT NULL DEFAULT 1,' +
    ' huella TEXT NOT NULL,' +
    ' nota TEXT NOT NULL DEFAULT '''',' +
    ' detectado TEXT NOT NULL,' +
    ' actualizado TEXT NOT NULL,' +
    ' UNIQUE (trabajo_id, huella))',
    'CREATE INDEX IF NOT EXISTS ix_hallazgos_unidad ON hallazgos(trabajo_id, unidad)',
    'CREATE INDEX IF NOT EXISTS ix_hallazgos_ruta ON hallazgos(trabajo_id, ruta, familia)',
    'CREATE INDEX IF NOT EXISTS ix_hallazgos_estado ON hallazgos(trabajo_id, estado, vigente)',
    'CREATE TABLE IF NOT EXISTS hallazgos_analisis (' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL,' +
    ' familia TEXT NOT NULL,' +
    ' hash_archivo TEXT NOT NULL,' +
    ' modelo TEXT NOT NULL DEFAULT '''',' +
    ' resultado TEXT NOT NULL DEFAULT '''',' +
    ' fecha TEXT NOT NULL,' +
    ' PRIMARY KEY (trabajo_id, ruta, familia))'];
end;

function SentenciasEsquemaV43: TArray<string>;
begin
  // Una evaluación pone el mismo archivo y los mismos prompts delante de varios modelos de Ollama y guarda, por modelo y prompt,
  // los tiempos (carga, lectura, generación), si falló o contestó vacío, la respuesta y los hallazgos que citó. El «hola» de
  // cada modelo (carga) es un resultado con tipo 'hola' y sin prompt.
  Result := [
    'CREATE TABLE IF NOT EXISTS evaluaciones (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL,' +
    ' unidad TEXT NOT NULL,' +
    ' hash_archivo TEXT NOT NULL DEFAULT '''',' +
    ' modelos TEXT NOT NULL,' +
    ' prompts TEXT NOT NULL,' +
    ' contexto INTEGER NOT NULL DEFAULT 0,' +
    ' estado TEXT NOT NULL DEFAULT ''en marcha'',' +
    ' error TEXT NOT NULL DEFAULT '''',' +
    ' inicio TEXT NOT NULL,' +
    ' fin TEXT NOT NULL DEFAULT '''')',
    'CREATE INDEX IF NOT EXISTS ix_evaluaciones_archivo ON evaluaciones(trabajo_id, ruta, id)',
    'CREATE TABLE IF NOT EXISTS evaluaciones_resultados (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' evaluacion_id INTEGER NOT NULL REFERENCES evaluaciones(id) ON DELETE CASCADE,' +
    ' modelo TEXT NOT NULL,' +
    ' prompt TEXT NOT NULL DEFAULT '''',' +
    ' tipo TEXT NOT NULL DEFAULT ''pregunta'',' +
    ' tramos INTEGER NOT NULL DEFAULT 0,' +
    ' espera_s REAL NOT NULL DEFAULT 0,' +
    ' carga_s REAL NOT NULL DEFAULT 0,' +
    ' entrada_tok INTEGER NOT NULL DEFAULT 0,' +
    ' entrada_s REAL NOT NULL DEFAULT 0,' +
    ' salida_tok INTEGER NOT NULL DEFAULT 0,' +
    ' salida_s REAL NOT NULL DEFAULT 0,' +
    ' razon_fin TEXT NOT NULL DEFAULT '''',' +
    ' vacias INTEGER NOT NULL DEFAULT 0,' +
    ' pensamiento INTEGER NOT NULL DEFAULT 0,' +
    ' error TEXT NOT NULL DEFAULT '''',' +
    ' respuesta TEXT NOT NULL DEFAULT '''',' +
    ' hallazgos INTEGER NOT NULL DEFAULT 0,' +
    ' validos INTEGER NOT NULL DEFAULT 0,' +
    ' inventados INTEGER NOT NULL DEFAULT 0)',
    'CREATE INDEX IF NOT EXISTS ix_evaluaciones_resultados ON evaluaciones_resultados(evaluacion_id, modelo)',
    'CREATE TABLE IF NOT EXISTS evaluaciones_hallazgos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' evaluacion_id INTEGER NOT NULL REFERENCES evaluaciones(id) ON DELETE CASCADE,' +
    ' modelo TEXT NOT NULL,' +
    ' prompt TEXT NOT NULL,' +
    ' linea INTEGER NOT NULL DEFAULT 0,' +
    ' tipo TEXT NOT NULL DEFAULT '''',' +
    ' severidad TEXT NOT NULL DEFAULT '''',' +
    ' texto TEXT NOT NULL DEFAULT '''',' +
    ' cita TEXT NOT NULL DEFAULT '''',' +
    ' valida INTEGER NOT NULL DEFAULT 0)',
    'CREATE INDEX IF NOT EXISTS ix_evaluaciones_hallazgos ON evaluaciones_hallazgos(evaluacion_id, prompt, linea)'];
end;

function SentenciasEsquemaV44: TArray<string>;
begin
  // Auditoría de las llamadas al MCP: una fila por tools/call, siempre activa. Guarda un hash y un resumen redactado de los
  // argumentos, nunca los argumentos completos ni la respuesta.
  Result := [
    'CREATE TABLE IF NOT EXISTS mcp_auditoria (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' fecha TEXT NOT NULL,' +
    ' herramienta TEXT NOT NULL,' +
    ' riesgo TEXT NOT NULL DEFAULT '''',' +
    ' confirmacion TEXT NOT NULL DEFAULT '''',' +
    ' resultado TEXT NOT NULL,' +
    ' motivo TEXT NOT NULL DEFAULT '''',' +
    ' ms INTEGER NOT NULL DEFAULT 0,' +
    ' cliente TEXT NOT NULL DEFAULT '''',' +
    ' trabajo TEXT NOT NULL DEFAULT '''',' +
    ' args_hash TEXT NOT NULL DEFAULT '''',' +
    ' resumen TEXT NOT NULL DEFAULT '''')',
    'CREATE INDEX IF NOT EXISTS ix_mcp_auditoria_fecha ON mcp_auditoria(fecha)',
    'CREATE INDEX IF NOT EXISTS ix_mcp_auditoria_herramienta ON mcp_auditoria(herramienta, id)'];
end;

function SentenciasEsquemaV45: TArray<string>;
begin
  // Una fila por cada llamada al modelo al resumir una unidad: orden 0 es el resumen final y 1..N son los tramos. Guarda lo que se
  // envió (entrada) y lo que devolvió el modelo sin limpiar (respuesta), para revisar después qué vio cada paso.
  Result := [
    'CREATE TABLE IF NOT EXISTS resumenes_pasos (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' archivo_id INTEGER NOT NULL REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' orden INTEGER NOT NULL,' +
    ' total INTEGER NOT NULL DEFAULT 0,' +
    ' lineas_desde INTEGER NOT NULL DEFAULT 0,' +
    ' lineas_hasta INTEGER NOT NULL DEFAULT 0,' +
    ' modelo TEXT NOT NULL DEFAULT '''',' +
    ' prompt TEXT NOT NULL DEFAULT '''',' +
    ' entrada TEXT NOT NULL DEFAULT '''',' +
    ' respuesta TEXT NOT NULL DEFAULT '''',' +
    ' fecha TEXT NOT NULL DEFAULT '''')',
    'CREATE INDEX IF NOT EXISTS ix_resumenes_pasos_archivo ON resumenes_pasos(archivo_id, orden)'];
end;

function SentenciasEsquemaV46: TArray<string>;
begin
  // La columna tipo es la etiqueta libre de cada detector y entra en la huella, así que no se toca. La categoría es aparte: uno de
  // los tipos de la tipología, puesto por un modelo de decisión. Vacía: sin clasificar (o el texto cambió y hay que reclasificar).
  Result := [
    'ALTER TABLE hallazgos ADD COLUMN categoria TEXT NOT NULL DEFAULT ''''',
    'ALTER TABLE hallazgos ADD COLUMN categoria_confianza REAL NOT NULL DEFAULT 0',
    'ALTER TABLE hallazgos ADD COLUMN categoria_modelo TEXT NOT NULL DEFAULT ''''',
    'CREATE INDEX IF NOT EXISTS ix_hallazgos_categoria ON hallazgos(trabajo_id, categoria)'];
end;

function SentenciasEsquemaV47: TArray<string>;
begin
  // Va aparte de simbolos porque esa tabla se rehace en cada reindexación. Se ancla a la ruta, al nombre y a la línea de la
  // rutina; el hash del código permite reutilizar la clase si la rutina solo se movió, y saber cuándo hay que reclasificar.
  Result := [
    'CREATE TABLE IF NOT EXISTS pureza_rutinas (' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' ruta TEXT NOT NULL,' +
    ' rutina TEXT NOT NULL,' +
    ' linea INTEGER NOT NULL DEFAULT 0,' +
    ' hash_codigo TEXT NOT NULL,' +
    ' clase TEXT NOT NULL CHECK (clase IN (''pura'', ''lee_estado'', ''efectos'')),' +
    ' confianza REAL NOT NULL DEFAULT 0,' +
    ' modelo TEXT NOT NULL DEFAULT '''',' +
    ' fecha TEXT NOT NULL,' +
    ' PRIMARY KEY (trabajo_id, ruta, rutina, linea))',
    'CREATE INDEX IF NOT EXISTS ix_pureza_hash ON pureza_rutinas(trabajo_id, ruta, rutina, hash_codigo)',
    'CREATE INDEX IF NOT EXISTS ix_pureza_clase ON pureza_rutinas(trabajo_id, clase)'];
end;

function SentenciasEsquemaV48: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS tipos_hallazgo_descartados (' +
    ' tipo TEXT PRIMARY KEY,' +
    ' fecha TEXT NOT NULL DEFAULT '''')'];
end;

function SentenciasEsquemaV49: TArray<string>;
begin
  Result := [
    'ALTER TABLE trabajos ADD COLUMN solo_lectura INTEGER NOT NULL DEFAULT 0'];
end;

function SentenciasEsquemaV50: TArray<string>;
begin
  // Momento del último avance de cada fase (heartbeat): dice si una fase lleva mucho sin avanzar.
  Result := [
    'ALTER TABLE trabajo_fases ADD COLUMN actualizado REAL NOT NULL DEFAULT 0'];
end;

function SentenciasEsquemaV51: TArray<string>;
begin
  Result := [
    'CREATE INDEX IF NOT EXISTS ix_parcelas_archivos_corrida ON parcelas_archivos(trabajo_id, corrida)',
    'CREATE INDEX IF NOT EXISTS ix_parcelas_carpetas_corrida ON parcelas_carpetas(trabajo_id, corrida)'];
end;

function SentenciasEsquemaV52: TArray<string>;
begin
  Result := [
    'DELETE FROM dependencias WHERE rowid NOT IN ' +
    '(SELECT MIN(rowid) FROM dependencias GROUP BY archivo_id, unidad, nombre, seccion)'];
end;

function SentenciasEsquemaV53: TArray<string>;
begin
  Result := [
    'ALTER TABLE referencias ADD COLUMN tipo TEXT NOT NULL DEFAULT '''''];
end;

function SentenciasEsquemaV54: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS uso_otros_origenes (' +
    ' nombre TEXT NOT NULL,' +
    ' origen TEXT NOT NULL,' +
    ' llamadas INTEGER NOT NULL DEFAULT 0,' +
    ' ultimo TEXT NOT NULL,' +
    ' PRIMARY KEY (nombre, origen))'];
end;

function SentenciasEsquemaV55: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS campos_clase (' +
    ' archivo_id INTEGER NOT NULL REFERENCES archivos(id) ON DELETE CASCADE,' +
    ' clase TEXT NOT NULL,' +
    ' clase_minusculas TEXT NOT NULL,' +
    ' campo TEXT NOT NULL,' +
    ' tipo TEXT NOT NULL,' +
    ' forma TEXT NOT NULL,' +
    ' linea INTEGER NOT NULL)',
    'CREATE INDEX IF NOT EXISTS ix_campos_clase_archivo ON campos_clase(archivo_id)'];
end;

function SentenciasEsquemaV56: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS acciones_agente (' +
    ' id INTEGER PRIMARY KEY,' +
    ' fecha TEXT NOT NULL,' +
    ' origen TEXT NOT NULL CHECK (origen IN (''declarado'', ''observado'')),' +
    ' sesion TEXT NOT NULL,' +
    ' verificada INTEGER NOT NULL DEFAULT 0,' +
    ' cliente TEXT NOT NULL,' +
    ' trabajo TEXT NOT NULL,' +
    ' tipo TEXT NOT NULL,' +
    ' resultado TEXT NOT NULL,' +
    ' resumen TEXT NOT NULL,' +
    ' detalle TEXT NOT NULL,' +
    ' archivos TEXT NOT NULL,' +
    ' commit_git TEXT NOT NULL)',
    'CREATE INDEX IF NOT EXISTS ix_acciones_agente_fecha ON acciones_agente(fecha)',
    'CREATE INDEX IF NOT EXISTS ix_acciones_agente_sesion ON acciones_agente(sesion, fecha)'];
end;

function SentenciasEsquemaV57: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS encargos (' +
    ' id INTEGER PRIMARY KEY,' +
    ' sesion TEXT NOT NULL,' +
    ' peticion_id TEXT NOT NULL,' +
    ' cliente TEXT NOT NULL,' +
    ' carpeta TEXT NOT NULL,' +
    ' inicio TEXT NOT NULL,' +
    ' fin TEXT NOT NULL,' +
    ' estado TEXT NOT NULL CHECK (estado IN (''abierto'', ''cerrado'', ''interrumpido'')),' +
    ' peticion TEXT NOT NULL,' +
    ' respuesta TEXT NOT NULL,' +
    ' trabajos TEXT NOT NULL,' +
    ' avisos TEXT NOT NULL)',
    'CREATE INDEX IF NOT EXISTS ix_encargos_sesion ON encargos(sesion, id)',
    'CREATE INDEX IF NOT EXISTS ix_encargos_inicio ON encargos(inicio)',
    'CREATE TABLE IF NOT EXISTS encargo_fotos (' +
    ' id INTEGER PRIMARY KEY,' +
    ' encargo_id INTEGER NOT NULL REFERENCES encargos(id) ON DELETE CASCADE,' +
    ' trabajo TEXT NOT NULL,' +
    ' raiz TEXT NOT NULL,' +
    ' cabeza TEXT NOT NULL,' +
    ' archivos TEXT NOT NULL)',
    'CREATE INDEX IF NOT EXISTS ix_encargo_fotos_encargo ON encargo_fotos(encargo_id)',
    'CREATE TABLE IF NOT EXISTS encargo_archivos (' +
    ' id INTEGER PRIMARY KEY,' +
    ' encargo_id INTEGER NOT NULL REFERENCES encargos(id) ON DELETE CASCADE,' +
    ' trabajo TEXT NOT NULL,' +
    ' ruta TEXT NOT NULL COLLATE NOCASE,' +
    ' cambio TEXT NOT NULL)',
    'CREATE INDEX IF NOT EXISTS ix_encargo_archivos_encargo ON encargo_archivos(encargo_id)',
    'CREATE INDEX IF NOT EXISTS ix_encargo_archivos_ruta ON encargo_archivos(ruta)',
    'CREATE TABLE IF NOT EXISTS encargo_commits (' +
    ' id INTEGER PRIMARY KEY,' +
    ' encargo_id INTEGER NOT NULL REFERENCES encargos(id) ON DELETE CASCADE,' +
    ' trabajo TEXT NOT NULL,' +
    ' commit_git TEXT NOT NULL,' +
    ' asunto TEXT NOT NULL)',
    'CREATE INDEX IF NOT EXISTS ix_encargo_commits_encargo ON encargo_commits(encargo_id)',
    'CREATE INDEX IF NOT EXISTS ix_encargo_commits_commit ON encargo_commits(commit_git)'];
end;

function SentenciasEsquemaV58: TArray<string>;
begin
  Result := ['ALTER TABLE encargo_archivos ADD COLUMN sin_confirmar INTEGER NOT NULL DEFAULT 1'];
end;

function SentenciasEsquemaV59: TArray<string>;
begin
  Result := ['ALTER TABLE encargos ADD COLUMN revisado TEXT NOT NULL DEFAULT '''''];
end;

function SentenciasEsquemaV60: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS recetas (' +
    ' id INTEGER PRIMARY KEY,' +
    ' nombre TEXT NOT NULL COLLATE NOCASE UNIQUE,' +
    ' descripcion TEXT NOT NULL,' +
    ' definicion TEXT NOT NULL,' +
    ' version INTEGER NOT NULL,' +
    ' cambiada TEXT NOT NULL)'];
end;

function SentenciasEsquemaV61: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS recetas_informes (' +
    ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
    ' receta_id INTEGER NOT NULL REFERENCES recetas(id) ON DELETE CASCADE,' +
    ' trabajo_id INTEGER NOT NULL REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' nombre TEXT NOT NULL,' +
    ' definicion TEXT NOT NULL,' +
    ' idioma TEXT NOT NULL,' +
    ' creado TEXT NOT NULL,' +
    ' total INTEGER NOT NULL)',
    'CREATE INDEX IF NOT EXISTS ix_recetas_informes ON recetas_informes(receta_id, trabajo_id)',
    'CREATE INDEX IF NOT EXISTS ix_recetas_informes_trabajo ON recetas_informes(trabajo_id)',
    'CREATE TABLE IF NOT EXISTS recetas_pasos (' +
    ' informe_id INTEGER NOT NULL REFERENCES recetas_informes(id) ON DELETE CASCADE,' +
    ' paso INTEGER NOT NULL,' +
    ' herramienta TEXT NOT NULL,' +
    ' argumentos TEXT NOT NULL,' +
    ' texto TEXT NOT NULL,' +
    ' fallo INTEGER NOT NULL,' +
    ' pendiente INTEGER NOT NULL,' +
    ' PRIMARY KEY (informe_id, paso))',
    'CREATE TABLE IF NOT EXISTS recetas_dia (' +
    ' trabajo_id INTEGER PRIMARY KEY REFERENCES trabajos(id) ON DELETE CASCADE,' +
    ' receta_id INTEGER NOT NULL REFERENCES recetas(id) ON DELETE CASCADE)',
    'CREATE INDEX IF NOT EXISTS ix_recetas_dia_receta ON recetas_dia(receta_id)'];
end;

function SentenciasEncargoV61: TArray<string>;
begin
  Result := [
    'ALTER TABLE decisiones ADD COLUMN encargo INTEGER REFERENCES encargos(id) ON DELETE SET NULL',
    'CREATE INDEX IF NOT EXISTS ix_decisiones_encargo ON decisiones(encargo)'];
end;

function SentenciasCapturadosV58: TArray<string>;
begin
  Result := [
    'CREATE TABLE IF NOT EXISTS gugu_capturados (' +
    ' id TEXT PRIMARY KEY,' +
    ' inicio TEXT NOT NULL,' +
    ' archivado TEXT NOT NULL,' +
    ' cliente TEXT NOT NULL,' +
    ' trabajos TEXT NOT NULL,' +
    ' contenido TEXT NOT NULL,' +
    ' hash TEXT NOT NULL)',
    'CREATE INDEX IF NOT EXISTS ix_gugu_capturados_inicio ON gugu_capturados(inicio)'];
end;

end.
