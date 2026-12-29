// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Ayuda;

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

type
  /// <summary>
  /// Página /ayuda: todas las rutas de la tabla de definiciones, agrupadas, con método, camino y una descripción corta.
  /// La lista sale de las definiciones compiladas, así que las rutas de un grupo que no está en el binario no aparecen.
  /// Las descripciones están en una tabla fija; una ruta sin descripción muestra solo su camino.
  /// </summary>
  TControladorAyuda = class sealed
  public
    /// <summary>Descripción de una ruta, buscada por «METODO /camino» y, si no existe, por «/camino». '' si no tiene.</summary>
    class function Descripcion(const AMetodo, ACamino: string): string; static;
    /// <summary>Cuerpo HTML de la lista (sin el layout) a partir de las definiciones dadas.</summary>
    class function Cuerpo(const ADefiniciones: TArray<TDefinicionRuta>): string; static;
    class procedure Pagina(const ADefiniciones: TArray<TDefinicionRuta>; AResponse: TWebResponse); static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Web.Plantillas;

type
  TDescripcionRuta = record
    Clave: string;
    Texto: string;
  end;

  TGrupoAyuda = (gaPaginas, gaAcciones, gaParciales, gaApi);

/// <summary>
/// Una entrada de la tabla. La clave es el camino («/buscar») o, si el método cambia el sentido, «METODO /camino»
/// («POST /trabajos»), que tiene prioridad. Las rutas que no están aquí se listan solo con su camino.
/// </summary>
function Par(const AClave, ATexto: string): TDescripcionRuta;
begin
  Result.Clave := AClave;
  Result.Texto := ATexto;
end;

/// <summary>
/// Tabla de descripciones en el idioma de la petición. Se construye en cada llamada, porque el idioma cambia de una
/// petición a otra; quien la consulta muchas veces (Cuerpo) la pide una vez y la reutiliza.
/// </summary>
function Descripciones: TArray<TDescripcionRuta>;
begin
  Result := [
    Par('/', Tr('Inicio: estado del índice y acceso a lo principal.')),
    Par('/parciales/estadisticas', Tr('Cifras del índice, en fragmento para refrescar el inicio.')),
    Par('/parciales/cambios-recientes', Tr('Los últimos cambios indexados de todos los trabajos, en fragmento para la portada.')),
    Par('/trabajos', Tr('Trabajos: las carpetas indexadas, su estado y sus acciones.')),
    Par('POST /trabajos', Tr('Crea un trabajo con los datos del formulario.')),
    Par('POST /trabajos/pausar-todos', Tr('Pausa todos los trabajos en marcha.')),
    Par('POST /trabajos/reanudar-todos', Tr('Reanuda todos los trabajos pausados.')),
    Par('/log', Tr('Registro de la aplicación.')),
    Par('/trabajos/informe', Tr('Informe HTML de un trabajo.')),
    Par('/trabajos/lista', Tr('Lista de trabajos en fragmento, para refrescar la página.')),
    Par('/trabajos/nuevo', Tr('Formulario para crear un trabajo.')),
    Par('/trabajos/{id}/editar', Tr('Formulario para editar un trabajo.')),
    Par('POST /trabajos/{id}/guardar', Tr('Guarda los cambios de un trabajo.')),
    Par('POST /trabajos/{id}/indexar', Tr('Indexa o reindexa un trabajo.')),
    Par('POST /trabajos/{id}/pausar', Tr('Pausa un trabajo en marcha.')),
    Par('POST /trabajos/{id}/reanudar', Tr('Reanuda un trabajo pausado.')),
    Par('POST /trabajos/{id}/cancelar', Tr('Cancela un trabajo.')),
    Par('POST /trabajos/{id}/vaciar', Tr('Vacía el índice de un trabajo.')),
    Par('POST /trabajos/{id}/parar-vaciado', Tr('Detiene un vaciado en curso.')),
    Par('POST /trabajos/{id}/eliminar', Tr('Elimina un trabajo.')),
    Par('/trabajos/exportar', Tr('Exporta los trabajos para importarlos en otra instalación.')),
    Par('POST /trabajos/importar', Tr('Importa trabajos exportados antes.')),
    Par('/buscar', Tr('Búsqueda de contenido, archivos, carpetas, usos, semántica y preguntas.')),
    Par('/exportar', Tr('Exporta los resultados de una búsqueda.')),
    Par('/carpetas/sugerir', Tr('Sugerencias de carpetas mientras se escribe en la búsqueda.')),
    Par('POST /archivo/abrir', Tr('Abre un archivo en el Explorador de Windows (por id).')),
    Par('/archivo/ver', Tr('Visor de un archivo indexado, con sus líneas.')),
    Par('POST /carpeta/abrir', Tr('Abre una carpeta en el Explorador de Windows (por id).')),
    Par('/manual', Tr('Índice de los manuales.')),
    Par('/manual/{nombre}', Tr('Un manual: usuario, programador, pantalla, ia, claude, hooks o libro (y libro-<capítulo>).')),
    Par('/manual/imagen/{nombre}', Tr('Una imagen del libro.')),
    Par('/ayuda-delphi', Tr('Ayuda de Delphi instalada en este equipo: buscar por nombre y leer una página.')),
    Par('/ayuda-delphi/nombre', Tr('Lo que dice la ayuda de Delphi de un nombre en un archivo (para el visor).')),
    Par('/ayuda-delphi/imagen', Tr('Una imagen de la ayuda de Delphi.')),
    Par('POST /mcp', Tr('Servidor MCP (JSON-RPC) para los clientes de IA.')),
    Par('GET /mcp', Tr('Aviso: el MCP solo acepta POST.')),
    Par('/api', Tr('Índice de la API JSON.')),
    Par('/api/trabajos', Tr('Trabajos en JSON.')),
    Par('/api/buscar', Tr('Búsqueda en JSON, para scripts.')),
    Par('/api/usos', Tr('Usos de un identificador en JSON.')),
    Par('/api/dependencias', Tr('Dependencias de una unidad en JSON.')),
    Par('/api/archivo', Tr('Datos de un archivo en JSON.')),
    Par('/asistente?paso=…', Tr('Asistente que configura por pasos la IA local, el MCP y el registro de los agentes, y explica cada opción.')),
    Par('POST /asistente/guardar', Tr('Escribe en MiGuguel.ini los cambios confirmados en el último paso del asistente.')),
    Par('/recetas', Tr('Tus informes: herramientas de solo lectura encadenadas con bloques, para ejecutarlas sobre un trabajo.')),
    Par('/recetas/editar?id=…', Tr('Editor de bloques de una receta. También ?plantilla=…, para empezar por un ejemplo.')),
    Par('POST /recetas/guardar', Tr('Guarda una receta, tras comprobar que solo usa herramientas que leen.')),
    Par('POST /recetas/borrar', Tr('Borra una receta.')),
    Par('POST /recetas/ejecutar', Tr('Empieza un informe de una receta sobre un trabajo y lleva a él.')),
    Par('/recetas/informe?informe=…', Tr('Un informe guardado, con lo que cambió desde el anterior. Si le faltan pasos, los ejecuta.')),
    Par('POST /recetas/paso', Tr('Ejecuta un paso de un informe y lo guarda, para la página del informe.')),
    Par('/estado', Tr('Diagnóstico de la aplicación, la base de datos y Ollama.')),
    Par('/ramas', Tr('Carpetas quitadas del índice, y cómo volver a incluirlas.')),
    Par('GET /ramas/quitar', Tr('Confirmación antes de quitar una carpeta del índice.')),
    Par('POST /ramas/quitar', Tr('Quita una carpeta del índice.')),
    Par('POST /ramas/incluir', Tr('Vuelve a incluir una carpeta quitada.')),
    Par('/tablas', Tr('Editor de tablas: filtra, exporta y consulta las tablas del índice.')),
    Par('/csv', Tr('Análisis de CSV: perfil de cada columna de un CSV o TSV indexado.')),
    Par('/publicar', Tr('Publicar repositorio: crea un repositorio nuevo y limpio con las partes que elijas.')),
    Par('/esquema', Tr('Esquema de datos: registros de cada tabla, sus campos y las relaciones entre ellas.')),
    Par('/glosario', Tr('Glosario: clases, records e interfaces del código, de los más usados a los menos.')),
    Par('/incorporacion', Tr('Incorporación: documento para entrar en un proyecto ajeno, con por dónde empezar.')),
    Par('/calidad', Tr('Calidad: puntos de entrada, unidades sin prueba, código difícil y unidades «dios».')),
    Par('/migracion', Tr('Migración: inventario de unidades y dependencias externas, agrupado para migrar.')),
    Par('/reglas-arquitectura', Tr('Reglas de arquitectura: las reglas de reglas-arquitectura.txt y sus infracciones.')),
    Par('/sentencias-with', Tr('Sentencias with del código Delphi, primero las más difíciles de leer (trabajo y, opcional, archivo).')),
    Par('/estilo', Tr('Estilo: una pestaña por revisión de estilo y de nombres del trabajo.')),
    Par('/comparar', Tr('Comparar trabajos: qué difiere entre dos copias y cuál es más reciente.')),
    Par('/tablas/exportar', Tr('Exporta una tabla.')),
    Par('POST /tablas/borrar', Tr('Borra filas de una tabla de datos del usuario.')),
    Par('GET /tablas/editar', Tr('Formulario para editar una fila.')),
    Par('POST /tablas/editar', Tr('Guarda una fila editada.')),
    Par('POST /bases/cambiar', Tr('Cambia la base de datos activa.')),
    Par('POST /bases/crear', Tr('Crea una base de datos nueva.')),
    Par('GET /notas', Tr('Notas y etiquetas sobre archivos y rutinas.')),
    Par('/notas/archivo', Tr('Panel de notas de un archivo.')),
    Par('POST /notas', Tr('Guarda una nota.')),
    Par('POST /notas/eliminar', Tr('Elimina una nota.')),
    Par('POST /archivo/editar', Tr('Abre el archivo en el editor configurado (EditorComando), en la línea indicada.')),
    Par('/salud', Tr('Salud del índice: archivos ignorados, errores y cobertura de vectores.')),
    Par('GET /.well-known/agent-card.json', Tr('Tarjeta del agente A2A de solo lectura: habilidades que ofrece MiGuguel.')),
    Par('POST /a2a', Tr('Endpoint A2A (JSON-RPC: message/send, tasks/get, tasks/cancel) para las habilidades de solo lectura.')),
    Par('POST /estado/guardar', Tr('Escribe en MiGuguel.ini los ajustes de proveedor, modelos, resúmenes, entidades y trazado. Copia el fichero antes.')),
    Par('GET /estado/modelos', Tr('Modelos que devuelve el driver de MakerAI elegido, para el desplegable del modelo.')),
    Par('POST /estado/ajuste', Tr('Cambia en caliente el proveedor de chat, los resúmenes, las entidades o el trazado. Sin reiniciar.')),
    Par('/procesos', Tr('Panel de procesos IA: consultas por lotes, modelo en uso y avisos del buzón.')),
    Par('POST /ollama/modelo-chat', Tr('Cambia el modelo de chat de Ollama sin reiniciar. Solo modelos ya descargados.')),
    Par('/cambios', Tr('Qué añadió, cambió o quitó la última indexación.')),
    Par('/proyectos', Tr('Unidades de cada .dpr o .dproj, y unidades huérfanas.')),
    Par('/herramientas', Tr('Menú de herramientas, agrupado por para qué sirven.')),
    Par('/explorar', Tr('Árbol de carpetas indexadas, con el número de archivos.')),
    Par('/explorar/hijos', Tr('Subcarpetas de una carpeta del árbol, en fragmento.')),
    Par('/ficha', Tr('Ficha de una unidad o de una rutina.')),
    Par('POST /ficha/ejecutar', Tr('Ejecuta en segundo plano un comando de la ficha de una carpeta. Solo con PermitirEjecucion=1.')),
    Par('POST /explorar/tipo', Tr('Asigna a mano el tipo de una carpeta del árbol; vacío lo quita.')),
    Par('POST /trabajos/progreso/tipos', Tr('Añade una extensión al trabajo y reindexa.')),
    Par('POST /trabajos/{id}/regenerar', Tr('Borra los vectores del modelo actual y reindexa para generarlos de nuevo. Solo con búsqueda semántica.')),
    Par('GET /mapa', Tr('Mapa de capas de un trabajo: unidades por capa, dependencias y ciclos.')),
    Par('GET /gemelas/parche', Tr('Las diferencias entre dos archivos gemelos como texto descargable.')),
    Par('/descargas/paquete', Tr('Descarga el instalador para otro ordenador.')),
    Par('/trabajos/progreso', Tr('Progreso de la indexación en curso.')),
    Par('/trabajos/progreso/fragmento', Tr('Fragmento de progreso que se refresca solo.')),
    Par('/sugerir/simbolos', Tr('Sugerencias de símbolos mientras se escribe.')),
    Par('GET /copias', Tr('Copias de seguridad de la base de datos.')),
    Par('POST /copias', Tr('Crea una copia de seguridad.')),
    Par('POST /copias/eliminar', Tr('Elimina una copia de seguridad.')),
    Par('/copias/descargar', Tr('Descarga una copia de seguridad.')),
    Par('POST /copias/compactar', Tr('Compacta la base de datos.')),
    Par('POST /copias/diaria', Tr('Hace ahora la copia diaria de tus datos.')),
    Par('/copias/diaria/ver', Tr('Qué trae una copia diaria, comparado con lo que hay ahora.')),
    Par('POST /copias/diaria/recuperar', Tr('Recupera una copia diaria en una base nueva.')),
    Par('/perfil', Tr('Tiempos y llamadas de la indexación, la IA y los análisis largos.')),
    Par('POST /perfil/reiniciar', Tr('Pone a cero las medidas del perfil.')),
    Par('/perfil/exportar', Tr('Exporta las medidas del perfil.')),
    Par('/perfil/informe', Tr('Informe de las medidas del perfil.')),
    Par('/ollama/probar', Tr('Comprueba si Ollama responde.')),
    Par('/proyectos-web', Tr('Busca proyectos Pascal en GitHub y trae el que elijas.')),
    Par('/proyectos-web/confirmar', Tr('Ficha de un proyecto de GitHub, antes de traerlo.')),
    Par('/proyectos-web/estado', Tr('Cómo va el proyecto que se está trayendo.')),
    Par('POST /proyectos-web/traer', Tr('Trae un proyecto de GitHub y lo indexa.')),
    Par('POST /proyectos-web/dejar', Tr('Deja de traer el proyecto que está en marcha.')),
    Par('/repos', Tr('Estado de los repositorios git de las carpetas indexadas.')),
    Par('/repos/detalle', Tr('Detalle de un repositorio git.')),
    Par('/repos/confirmar', Tr('Confirmación antes de crear o actualizar un repositorio.')),
    Par('POST /repos/iniciar', Tr('Crea un repositorio git en una carpeta indexada.')),
    Par('POST /repos/actualizar', Tr('Actualiza un repositorio git.')),
    Par('/decisiones', Tr('Por qué cambió cada archivo, con plantillas para compararlas.')),
    Par('POST /decisiones/nueva', Tr('Registra una decisión sobre un cambio.')),
    Par('POST /decisiones/eliminar', Tr('Elimina una decisión.')),
    Par('/cochange', Tr('Archivos que suelen cambiar juntos.')),
    Par('/informe', Tr('Informe de revisión del trabajo.')),
    Par('/revision', Tr('Revisión compartida, abierta desde un enlace firmado.')),
    Par('/analisis', Tr('Estadísticas del código: líneas, rutinas largas, clases grandes.')),
    Par('/dependencias', Tr('Qué unidades usa una unidad y cuáles la usan, con grafo.')),
    Par('/dependencias/exportar', Tr('Exporta el grafo de dependencias.')),
    Par('/duplicados', Tr('Copias exactas y rutinas muy parecidas.')),
    Par('/semantica', Tr('Archivos agrupados por lo que hacen, y los más parecidos a cada uno aunque no se usen entre sí.')),
    Par('/gemelas', Tr('Carpetas con archivos del mismo nombre, iguales o muy parecidos.')),
    Par('/gemelas/pareja', Tr('Comparación de dos carpetas gemelas.')),
    Par('/gemelas/comparar', Tr('Compara dos archivos gemelos lado a lado.')),
    Par('POST /gemelas/eliminar', Tr('Elimina archivos gemelos sobrantes.')),
    Par('/reglas', Tr('Incumplimientos de CLAUDE.md detectables en el índice.')),
    Par('/capas', Tr('Qué capa usa a cuál, y las unidades que van hacia arriba.')),
    Par('/calor', Tr('Carpetas con más cambios en los últimos días.')),
    Par('/evolucion', Tr('Cómo crece cada trabajo, indexación a indexación.')),
    Par('/impacto/archivo', Tr('Qué archivos y tests dependen de un archivo.')),
    Par('/zombis', Tr('Archivos zombi: sin cambios, sin tests y con rutinas sin usos.')),
    Par('POST /zombis/archivar', Tr('Archiva archivos zombi en _Archivados.')),
    Par('GET /archivados', Tr('Historial de lo archivado, por trabajo, con casillas para restaurarlo.')),
    Par('POST /archivados/restaurar', Tr('Devuelve a su sitio lo archivado que se marque, con vista previa.')),
    Par('GET /comprobaciones', Tr('Comprobaciones completas lanzadas por MCP: estado, fallos y salida.')),
    Par('POST /comprobaciones/cancelar', Tr('Cancela una comprobación en marcha.')),
    Par('POST /evaluar/continuar', Tr('Continúa una evaluación de modelos cortada: repite solo lo que faltaba o había fallado, en la misma evaluación.')),
    Par('POST /comprobaciones/lanzar', Tr('Lanza un script de la lista cerrada en un trabajo autorizado (solo con ScriptsDesdeWeb=1), con vista previa y confirmación.')),
    Par('/parcelas', Tr('Carpetas con contenido idéntico en los trabajos de parcelas.')),
    Par('POST /parcelas/eliminar', Tr('Quita carpetas duplicadas de los trabajos de parcelas.')),
    Par('/parcelas/vacias', Tr('Ramas sin archivos en los trabajos de parcelas.')),
    Par('POST /parcelas/vacias/eliminar', Tr('Quita las ramas vacías de los trabajos de parcelas.')),
    Par('/parcelas/cubiertas', Tr('Carpetas cuyos archivos tienen todos copia en otro sitio, aunque repartida.')),
    Par('POST /parcelas/cubiertas/eliminar', Tr('Quita carpetas cubiertas, tras comprobarlo otra vez en el índice y en el disco.')),
    Par('/resumen', Tr('Ultraresumen: resumen de cada carpeta y del trabajo.')),
    Par('/errores', Tr('Registro de errores: Ollama, archivos ilegibles o dañados, fallos de la web.')),
    Par('/compartido', Tr('Carpetas con el mismo contenido en varios trabajos.')),
    Par('/ruta', Tr('Orden sugerido para leer un trabajo de código.')),
    Par('/resumen/historia', Tr('Cómo han cambiado los resúmenes de una carpeta.')),
    Par('/carpetas/buscar', Tr('Busca carpetas por lo que hacen, según su ultraresumen.')),
    Par('/boletin', Tr('Qué ha cambiado en los ultraresúmenes en los últimos días. Descarga Markdown.')),
    Par('POST /resumen/suscribir', Tr('Suscribe al boletín de resúmenes.')),
    Par('POST /resumen/desuscribir', Tr('Cancela la suscripción al boletín de resúmenes.')),
    Par('/riesgo', Tr('Carpetas que conviene revisar antes de tocar algo.')),
    Par('/borrador-revision', Tr('Qué cambia en la última indexación y en qué orden leerlo. Descarga Markdown.')),
    Par('/muertas', Tr('Rutinas sin usos: candidatas a código muerto.')),
    Par('/pendientes', Tr('Comentarios TODO, FIXME, HACK, XXX y BUG.')),
    Par('/hallazgos', Tr('Índice de hallazgos por unidad: pistas de los detectores, con su cita, para revisar y marcar.')),
    Par('/uso-mcp', Tr('Uso y auditoría del MCP: últimas llamadas con su riesgo y resultado, uso de cada herramienta y las que no se han usado.')),
    Par('/bitacora', Tr('Bitácora de los agentes: lo que declararon con registrar_accion y lo que observó el hook, con el contraste entre las dos cosas.')),
    Par('/bitacora/exportar', Tr('La bitácora con los mismos filtros, en JSONL.')),
    Par('/registrar-agentes?trabajo=…', Tr('Qué hooks tiene un trabajo en Claude Code y Codex, si se guardan sus encargos y qué ha llegado.')),
    Par('POST /registrar-agentes/hacer', Tr('Pone o quita esos hooks en una carpeta del trabajo (solo con ScriptsDesdeWeb=1), con vista previa y confirmación.')),
    Par('/atencion', Tr('Qué necesita tu atención: cambios sin commit, commits sin subir, encargos por revisar y código cambiado después de las últimas pruebas.')),
    Par('/mis-reglas', Tr('Tus reglas: lo que quieres que MiGuguel te señale en el código o en los encargos.')),
    Par('/mis-reglas/editar?id=…', Tr('Editor de bloques de una regla. También ?plantilla=… o ?sobre=codigo o encargos.')),
    Par('/mis-reglas/resultado?id=…', Tr('Qué cumple ahora una regla, en fragmento.')),
    Par('POST /mis-reglas/guardar', Tr('Guarda una regla.')),
    Par('POST /mis-reglas/borrar', Tr('Borra una regla.')),
    Par('POST /mis-reglas/visto', Tr('Da por vistos los archivos que una regla enseña en /atencion.')),
    Par('/atencion/contenido', Tr('Lo mismo, sin esperar aparte: es lo que carga /atencion.')),
    Par('/atencion/resumen', Tr('Los números de la portada de atención, en fragmento para el inicio. Con git=1, los de los repositorios.')),
    Par('/atencion/numero', Tr('Cuántos encargos hay por revisar, en fragmento para el menú.')),
    Par('/mi-dia?fecha=…&dias=…', Tr('Los encargos de un día (dias=1) o de una semana (dias=7), por trabajo, con lo que quedó a medias.')),
    Par('/mi-dia/exportar?fecha=…', Tr('Lo mismo en Markdown. Con solo=hecho, sin fallos ni lo que quedó a medias.')),
    Par('/fallos-repetidos', Tr('Los errores que salen más de una vez y qué vino después (trabajo=, dias=).')),
    Par('/archivos-conflictivos', Tr('Los archivos que más encargos cambian y los que volvieron a fallar (trabajo=, dias=, todos=1).')),
    Par('/archivo/linea?id=…&linea=…', Tr('Qué commit y qué encargo cambiaron por última vez una línea.')),
    Par('POST /encargos/revisado', Tr('Da por revisado un encargo, o todos los terminados hasta una fecha.')),
    Par('/encargos', Tr('Encargos a los agentes: qué pediste, qué contestaron y qué archivos cambiaron, con buscador.')),
    Par('/encargo?id=…', Tr('Un encargo entero: petición, archivos, commits, respuesta y acciones vistas.')),
    Par('POST /encargo/decision', Tr('Guarda como decisión el porqué de un encargo, en los archivos marcados.')),
    Par('/encargo/cambios?id=…&ruta=…', Tr('Las líneas que cambiaron en un archivo de un encargo, con lo añadido y lo quitado.')),
    Par('/encargo/deshacer?id=…', Tr('Qué pasaría con cada archivo si se deshiciera un encargo. Solo lo enseña: no cambia nada (requiere EncargosFotosDias).')),
    Par('/encargo/deshacer/lineas?id=…&ruta=…', Tr('Las líneas que cambiarían en un archivo al deshacer un encargo.')),
    Par('/archivo/historia?id=…', Tr('Cómo se llegó aquí: encargos, commits, decisiones, notas y experimentos de un archivo.')),
    Par('/ide/unidad?ruta=…', Tr('Lo que se sabe de un archivo, para la extensión de Delphi. Requiere ExtensionIde=1.')),
    Par('/ide/ver?ruta=…', Tr('Lleva al visor del archivo abierto en Delphi. Requiere ExtensionIde=1.')),
    Par('/ide/usos?nombre=…&ruta=…', Tr('Dónde se usa un nombre, primero en el trabajo de ese archivo. Requiere ExtensionIde=1.')),
    Par('/ide/buscar?q=…', Tr('La búsqueda, para la extensión de Delphi. Requiere ExtensionIde=1.')),
    Par('/ide/cambios?ruta=…', Tr('Las líneas cambiadas de un archivo desde el último commit. Requiere ExtensionIde=1.')),
    Par('/ide/hoy', Tr('Lo que pide atención y los encargos de hoy, para la extensión de Delphi. Requiere ExtensionIde=1.')),
    Par('/ide/toque?ruta=…', Tr('El último cambio de un agente en un archivo. Requiere ExtensionIde=1.')),
    Par('POST /ide/nota', Tr('Guarda una nota o una decisión del archivo abierto en Delphi. Requiere ExtensionIde=1.')),
    Par('POST /ide/hallazgo', Tr('Marca un hallazgo desde Delphi. Requiere ExtensionIde=1.')),
    Par('/ide/marcas?ruta=…', Tr('Las líneas que la extensión de Delphi marca en el margen. Requiere ExtensionIde=1.')),
    Par('/ide/linea?ruta=…&linea=…', Tr('Quién cambió una línea, en qué commit y qué se había pedido. Requiere ExtensionIde=1.')),
    Par('/ide/revision?ruta=…', Tr('Todo lo que hay sin commit en el repositorio de un archivo. Requiere ExtensionIde=1.')),
    Par('/ide/llamadas?ruta=…&linea=…', Tr('Quién llama a la rutina de una línea y a quién llama. Requiere ExtensionIde=1.')),
    Par('/ide/ejemplos?nombre=…', Tr('Cómo se usa un nombre en los demás proyectos. Requiere ExtensionIde=1.')),
    Par('/ide/error?texto=…', Tr('Qué quiere decir un error del compilador y si ya pasó. Requiere ExtensionIde=1.')),
    Par('POST /ide/pruebas', Tr('Ejecuta las pruebas de una unidad. Requiere ExtensionIde=1 y el trabajo en ComprobacionTrabajos.')),
    Par('/ide/pruebas/estado?id=…', Tr('Cómo van esas pruebas y cuáles fallan. Requiere ExtensionIde=1.')),
    Par('POST /ide/explicar', Tr('Explica una rutina con el modelo de tu red. Requiere ExtensionIde=1 y SemanticaActiva=1.')),
    Par('/ide/explicar/estado?id=…', Tr('La explicación, cuando el modelo termina. Requiere ExtensionIde=1.')),
    Par('POST /ide/recoger', Tr('Por donde la extensión de Delphi recoge qué archivo abrir y en qué línea. Requiere ExtensionIde=1.')),
    Par('/buscar-todo?q=…', Tr('Buscar en todo: encargos, decisiones, commits, bitácora, diálogos y código (fuente=, trabajo=, agente=, dias=).')),
    Par('POST /encargos/borrar', Tr('Borra un encargo con su texto y sus acciones.')),
    Par('POST /encargos/evento', Tr('Por donde el hook tools\hook-encargo.ps1 manda la petición y el final.')),
    Par('POST /bitacora/evento', Tr('Por donde el hook de Claude Code (tools\hook-bitacora.ps1) anota lo que observa.')),
    Par('POST /hallazgos/marcar', Tr('Marca un hallazgo como confirmado, falso positivo o arreglado.')),
    Par('POST /hallazgos/tipo', Tr('Descarta un tipo de hallazgo como falso positivo (o lo restaura).')),
    Par('POST /hallazgos/analizar', Tr('Pone al día los hallazgos de los detectores estáticos de un trabajo.')),
    Par('/sobres-gugu', Tr('GuGu-LLM: sesiones, sobres, claves y tokens, para una persona (requiere GuguLlm=1).')),
    Par('/dialogos', Tr('GuGu como archivo de diálogos: los encargos archivados y los sobres firmados (requiere GuguLlm=1).')),
    Par('/dialogo?id=…', Tr('Un encargo archivado en GuGu, con la comprobación de que no ha cambiado.')),
    Par('POST /dialogos/archivar', Tr('Archiva en GuGu un encargo terminado. La copia no se puede borrar.')),
    Par('POST /sobres-gugu/crear', Tr('Crea una sesión de GuGu-LLM y muestra su clave.')),
    Par('POST /sobres-gugu/unirse', Tr('Se une a la sesión de otra parte con su id y su clave.')),
    Par('POST /sobres-gugu/enviar', Tr('Envía un sobre en una sesión, y opcionalmente lo entrega a una pareja.')),
    Par('POST /sobres-gugu/token', Tr('Emite un token para una parte de una sesión.')),
    Par('/atlas', Tr('Plugin Atlas: revisión del código con el linter (reglas fiables), con archivo y línea. Requiere el plugin activo en /estado.')),
    Par('POST /atlas/revisar', Tr('Lanza Atlas sobre un trabajo autorizado (campos trabajo, regla, unidad y proyecto) y enseña los hallazgos.')),
    Par('/pastree', Tr('Plugin pastree: referencias, llamadores, impacto, plan de renombrado, formularios y qué se recompila, por identidad de símbolo. Requiere el plugin activo en /estado.')),
    Par('POST /pastree/consultar', Tr('Lanza pastree sobre un trabajo autorizado (campos trabajo, consulta, simbolo, nuevo, profundidad y proyecto) y enseña la respuesta.')),
    Par('/auditoria-gugu', Tr('Auditoría de GuGu-LLM: sesiones, sobres y estado de la cadena de hashes (requiere GuguLlm=1).')),
    Par('/auditoria-gugu/exportar', Tr('Descarga la auditoría de GuGu-LLM en JSON o NDJSON (formato=json|ndjson, sesion=...).')),
    Par('/parejas', Tr('Emparejar con otros MiGuguel de la red local y ver su estado.')),
    Par('POST /parejas/codigo', Tr('Genera el código para emparejar con otro MiGuguel.')),
    Par('POST /parejas/nueva', Tr('Registra una pareja con su código.')),
    Par('/parejas/estado', Tr('Estado de las parejas emparejadas.')),
    Par('/parejas/buscar', Tr('Busca código en este ordenador y en los emparejados.')),
    Par('POST /parejas/borrar', Tr('Quita una pareja.')),
    Par('GET /parejas/ajustes', Tr('Usuario y puertos para conectar con una pareja. Requiere ParejasConexion=1.')),
    Par('POST /parejas/ajustes', Tr('Guarda el usuario y los puertos de una pareja. Requiere ParejasConexion=1.')),
    Par('POST /parejas/conectar', Tr('Abre el escritorio remoto o una consola SSH de una pareja. Requiere ParejasConexion=1.')),
    Par('POST /parejas/rdcmanagerx', Tr('Abre la lista de parejas en RDCManagerX. Requiere ParejasConexion=1 y RdcManagerXExe.')),
    Par('POST /gugu/emparejar', Tr('Empareja con otro MiGuguel (puerto de parejas, firmado).')),
    Par('/gugu/estado', Tr('Estado del puerto de parejas (firmado).')),
    Par('POST /gugu/buscar', Tr('Búsqueda que atiende una pareja (firmada).')),
    Par('POST /gugu/consulta', Tr('Consulta de una pareja (firmada).')),
    Par('/entidades', Tr('Personas, organizaciones y relaciones de documentos. Requiere EntidadesActivas=1.')),
    Par('GET /calibracion', Tr('Mide la calidad de la búsqueda con tus consultas.')),
    Par('POST /calibracion', Tr('Ejecuta la calibración de la búsqueda.')),
    Par('/documentacion', Tr('Arquitectura de un trabajo en Markdown, por capas.')),
    Par('/ayuda', Tr('Esta página: todas las rutas web de la instalación.'))
  ];
end;

/// <summary>Busca en ATabla por «METODO /camino» y, si no está, por «/camino». '' si no tiene.</summary>
function BuscarDescripcion(const ATabla: TArray<TDescripcionRuta>; const AMetodo, ACamino: string): string;
var
  LDescripcion: TDescripcionRuta;
begin
  Result := '';
  for LDescripcion in ATabla do
    if SameText(LDescripcion.Clave, AMetodo + ' ' + ACamino) then
      Exit(LDescripcion.Texto);
  for LDescripcion in ATabla do
    if LDescripcion.Clave = ACamino then
      Exit(LDescripcion.Texto);
end;

/// <summary>Grupo de una ruta para la página: páginas GET, acciones (resto de métodos), parciales y API.</summary>
function GrupoDe(const ADefinicion: TDefinicionRuta): TGrupoAyuda;
begin
  if (ADefinicion.Patron = '/api') or ADefinicion.Patron.StartsWith('/api/') then
    Result := gaApi
  else if ADefinicion.Patron.StartsWith('/parciales/') then
    Result := gaParciales
  else if SameText(ADefinicion.Metodo, 'GET') then
    Result := gaPaginas
  else
    Result := gaAcciones;
end;

function TituloGrupo(AGrupo: TGrupoAyuda): string;
begin
  case AGrupo of
    gaPaginas: Result := Tr('Páginas (GET)');
    gaAcciones: Result := Tr('Acciones (POST y otros métodos)');
    gaParciales: Result := Tr('Parciales (fragmentos de /parciales/...)');
  else
    Result := Tr('API JSON (/api/...)');
  end;
end;

class function TControladorAyuda.Descripcion(const AMetodo, ACamino: string): string;
begin
  Result := BuscarDescripcion(Descripciones, AMetodo, ACamino);
end;

/// <summary>Una fila: método, camino (enlace si es una página sin parámetros) y descripción. Todo escapado.</summary>
function Fila(const ATabla: TArray<TDescripcionRuta>; const ADefinicion: TDefinicionRuta; AGrupo: TGrupoAyuda): string;
var
  LCamino: string;
begin
  LCamino := TBuscador.EscaparHtml(ADefinicion.Patron);
  // Las páginas sin parámetros son enlaces. Los fragmentos y los POST no se abren desde aquí.
  if (ADefinicion.Metodo = 'GET') and (AGrupo in [gaPaginas, gaApi]) and (Pos('{', ADefinicion.Patron) = 0) then
    LCamino := '<a href="' + LCamino + '">' + LCamino + '</a>'
  else
    LCamino := '<code>' + LCamino + '</code>';
  Result := '<tr><td><span class="metodo">' + TBuscador.EscaparHtml(ADefinicion.Metodo) + '</span></td><td>' + LCamino +
    '</td><td>' + TBuscador.EscaparHtml(BuscarDescripcion(ATabla, ADefinicion.Metodo, ADefinicion.Patron)) + '</td></tr>';
end;

class function TControladorAyuda.Cuerpo(const ADefiniciones: TArray<TDefinicionRuta>): string;
var
  LGrupo: TGrupoAyuda;
  LDefinicion: TDefinicionRuta;
  LSecciones: TStringBuilder;
  LFilas: TStringBuilder;
  LTotal, LConDescripcion: Integer;
  LTabla: TArray<TDescripcionRuta>;
begin
  LTabla := Descripciones;
  LTotal := Integer(Length(ADefiniciones));
  LConDescripcion := 0;
  for LDefinicion in ADefiniciones do
    if BuscarDescripcion(LTabla, LDefinicion.Metodo, LDefinicion.Patron) <> '' then
      Inc(LConDescripcion);

  LSecciones := TStringBuilder.Create;
  try
    for LGrupo := Low(TGrupoAyuda) to High(TGrupoAyuda) do
    begin
      LFilas := TStringBuilder.Create;
      try
        for LDefinicion in ADefiniciones do
          if GrupoDe(LDefinicion) = LGrupo then
            LFilas.Append(Fila(LTabla, LDefinicion, LGrupo));
        if LFilas.Length > 0 then
          LSecciones.Append('<section class="grupo-ayuda"><h2>' + TituloGrupo(LGrupo) + '</h2>' +
            '<table class="rutas"><thead><tr><th>' + Tr('Método') + '</th><th>' + Tr('Camino') + '</th><th>' +
            Tr('Descripción') + '</th></tr></thead><tbody>' +
            LFilas.ToString + '</tbody></table></section>');
      finally
        LFilas.Free;
      end;
    end;
    Result := '<p class="resumen">' + TrF('%d rutas web de esta instalación. Las rutas con {id} o {nombre} muestran el ' +
      'patrón tal cual; sustitúyelo por tu valor. Descripciones: %d de %d.', [LTotal, LConDescripcion, LTotal]) + '</p>' +
      LSecciones.ToString;
  finally
    LSecciones.Free;
  end;
end;

class procedure TControladorAyuda.Pagina(const ADefiniciones: TArray<TDefinicionRuta>; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->',
    TBuscador.EscaparHtml(Tr('Ayuda de rutas'))).Replace('<!--CONTENIDO-->', Cuerpo(ADefiniciones));
end;

end.
