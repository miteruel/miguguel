// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Herramientas;

interface

uses
  System.SysUtils;

type
  /// <summary>Rasgos de una herramienta MCP. Dan sus anotaciones (readOnlyHint...) y su trato en modo SoloLectura.</summary>
  TRasgoHerramienta = (
    /// <summary>Escribe algo (base, buzón, índice, disco o red de pareja): readOnlyHint=false y bloqueada en SoloLectura.</summary>
    rhEscribe,
    /// <summary>Borra datos del usuario: destructiveHint=true. Solo cuenta si además escribe.</summary>
    rhDestructiva,
    /// <summary>Repetida, añade algo otra vez: idempotentHint=false.</summary>
    rhNoIdempotente,
    /// <summary>Llama a Ollama o a otra máquina por la red (según argumentos o configuración): openWorldHint=true.</summary>
    rhRed);
  TRasgosHerramienta = set of TRasgoHerramienta;

  /// <summary>
  /// Riesgo de una herramienta (los seis niveles de MCP-first, regla R16). low: lee. medium: escribe en el índice o en
  /// los datos de MiGuguel. high: cambia cosas difíciles de deshacer o da acceso. critical: ejecuta código, escribe en
  /// otra máquina, actúa en bloque sobre archivos o borra en bloque. restricted y forbidden: ninguna herramienta lo es
  /// hoy; lo prohibido no se expone (editar la configuración, apagar el registro, leer secretos).
  /// </summary>
  TRiesgoHerramienta = (rrLow, rrMedium, rrHigh, rrCritical, rrRestricted, rrForbidden);

  /// <summary>
  /// Qué confirmación pide una herramienta antes de actuar. cfNinguna: ninguna. cfParametro: el argumento confirmar=1, que
  /// manda el propio agente (una vista previa, no una persona). cfHumana: una persona aprueba en otro sitio (el panel).
  /// </summary>
  TConfirmacionHerramienta = (cfNinguna, cfParametro, cfHumana);

  /// <summary>Ficha de una herramienta MCP: su grupo de Modulos, sus rasgos, su riesgo, su confirmación y sus permisos.</summary>
  TFichaHerramienta = record
    Nombre: string;
    Grupo: string;
    Rasgos: TRasgosHerramienta;
    Riesgo: TRiesgoHerramienta;
    Confirmacion: TConfirmacionHerramienta;
    /// <summary>True si puede ejecutarse sin confirmar: riesgo low o medium. Alto y crítico no deberían ir sin confirmación.</summary>
    Autonoma: Boolean;
    /// <summary>Ámbitos que usa, separados por coma (indice:leer, indice:escribir, disco:escribir, proceso:ejecutar...).</summary>
    Permisos: string;
  end;

  /// <summary>
  /// Catálogo de las herramientas MCP: una ficha por herramienta, en un solo sitio. De aquí salen el grupo (Modulos),
  /// las anotaciones MCP y el bloqueo en SoloLectura. Una herramienta nueva necesita su descriptor y su rama de
  /// despacho en su unidad MiGuguel.Web.Mcp.*, y una línea aquí; una prueba comprueba que las dos listas coinciden.
  /// </summary>
  TCatalogoHerramientas = class sealed
  public
    /// <summary>True y la ficha si la herramienta está en el catálogo.</summary>
    class function Buscar(const ANombre: string; out AFicha: TFichaHerramienta): Boolean; static;
    /// <summary>Grupo de la herramienta. «basico» si no está en el catálogo.</summary>
    class function Grupo(const ANombre: string): string; static;
    /// <summary>True si la herramienta está en el catálogo con ese rasgo.</summary>
    class function Tiene(const ANombre: string; ARasgo: TRasgoHerramienta): Boolean; static;
    /// <summary>Todas las fichas, en el orden del catálogo.</summary>
    class function Todas: TArray<TFichaHerramienta>; static;
    /// <summary>Nombre del nivel de riesgo, como sale en tools/list: low, medium, high, critical, restricted, forbidden.</summary>
    class function NombreRiesgo(ARiesgo: TRiesgoHerramienta): string; static;
    /// <summary>Nombre de la confirmación, como sale en tools/list: ninguna, parametro, humana.</summary>
    class function NombreConfirmacion(AConfirmacion: TConfirmacionHerramienta): string; static;
    /// <summary>
    /// Las herramientas que se anuncian con McpHerramientas=esenciales: entrada (catalogo, ayuda_herramienta, usar, perfil_de_trabajo), situarse,
    /// buscar y leer, antes y después de un cambio, errores y buzón. El resto sigue existiendo y se ejecuta con «usar».
    /// </summary>
    class function Esenciales: TArray<string>; static;
    class function EsEsencial(const ANombre: string): Boolean; static;
    /// <summary>
    /// Herramientas de operación o de emergencia: se llaman cuando algo va mal (un trabajo atascado, la base que crece,
    /// una fuga), así que no usarlas en semanas no dice que sobren. La página /uso-mcp las marca entre las sin usar.
    /// </summary>
    class function DeOperacion: TArray<string>; static;
    class function EsDeOperacion(const ANombre: string): Boolean; static;
    /// <summary>
    /// True si solo lee: ni escribe, ni ejecuta procesos (tampoco con confirmar), ni ejecuta otra herramienta. Es lo que se
    /// admite sin preguntar en /herramienta, en las recetas y a un cliente de /mcp?herramientas=lectura.
    /// </summary>
    class function SoloLee(const AFicha: TFichaHerramienta): Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils;

var
  GFichas: TList<TFichaHerramienta>;
  GPorNombre: TDictionary<string, Integer>;

procedure Ficha(const ANombre, AGrupo: string; ARasgos: TRasgosHerramienta; ARiesgo: TRiesgoHerramienta;
  AConfirmacion: TConfirmacionHerramienta; const APermisos: string);
var
  LFicha: TFichaHerramienta;
begin
  if GPorNombre.ContainsKey(ANombre) then
    raise EArgumentException.Create('Herramienta repetida en el catálogo: ' + ANombre);
  LFicha.Nombre := ANombre;
  LFicha.Grupo := AGrupo;
  LFicha.Rasgos := ARasgos;
  LFicha.Riesgo := ARiesgo;
  LFicha.Confirmacion := AConfirmacion;
  LFicha.Autonoma := ARiesgo in [rrLow, rrMedium];
  LFicha.Permisos := APermisos;
  GPorNombre.Add(ANombre, Integer(GFichas.Add(LFicha)));
end;

/// <summary>Una ficha por herramienta: nombre, grupo de Modulos, rasgos, riesgo, confirmación y permisos.</summary>
procedure Cargar;
begin
  // BÃ¡sico: siempre activo
  Ficha('search_code', 'basico', [rhRed],
    rrLow, cfNinguna, 'indice:leer,modelo:usar');
  Ficha('ayuda_herramienta', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('resultado_pendiente', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('perfil_de_trabajo', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  // «usar» ejecuta otra herramienta: el riesgo, la confirmación y los permisos que cuentan son los de esa otra.
  Ficha('usar', 'basico', [rhEscribe, rhRed],
    rrMedium, cfNinguna, 'indice:leer');
  // find_usages lanza pastree (proceso:ejecutar) solo con motor=pastree y confirmar=1, con el plugin encendido, su ejecutable y
  // el trabajo autorizado, y nunca en SoloLectura. Por defecto solo lee el índice. Excepción apuntada en la prueba de contrato.
  Ficha('find_usages', 'basico', [],
    rrLow, cfParametro, 'indice:leer,proceso:ejecutar');
  Ficha('impact', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('unit_dependencies', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('camino', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('leer_archivo', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('leer_rutina', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('ficha_unidad', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('notas_de_codigo', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('reindexar_trabajo', 'basico', [rhEscribe, rhRed],
    rrMedium, cfNinguna, 'indice:escribir,modelo:usar');
  Ficha('controlar_trabajo', 'basico', [rhEscribe],
    rrHigh, cfParametro, 'indice:escribir');
  Ficha('buscar_firma', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('compactar_base', 'basico', [rhEscribe],
    rrHigh, cfParametro, 'base:mantenimiento');
  Ficha('tuguguel_proyectos', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('tuguguel_crear', 'basico', [rhEscribe],
    rrMedium, cfNinguna, 'disco:escribir');
  Ficha('tuguguel_compilar', 'basico', [rhEscribe],
    rrHigh, cfParametro, 'proceso:ejecutar');
  Ficha('tuguguel_estado', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('modulos_activos', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('estado_indice', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('catalogo', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('diagnostico', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('perfil', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('por_que_lento', 'basico', [],
    rrLow, cfNinguna, 'disco:leer');
  Ficha('bloqueos', 'basico', [],
    rrLow, cfNinguna, 'indice:leer');
  // RevisiÃ³n
  Ficha('reglas', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('capas', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('proyecto_resumen', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('riesgo_cambio', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('cambios_pendientes', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('puerta_de_commit', 'revision', [],
    rrLow, cfNinguna, 'indice:leer,disco:leer');
  Ficha('registrar_decision', 'revision', [rhEscribe, rhNoIdempotente],
    rrMedium, cfNinguna, 'indice:escribir');
  Ficha('decisiones_de', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('cambios_juntos', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('mapa_capas', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('enlace_revision', 'revision', [rhEscribe],
    rrCritical, cfNinguna, 'indice:leer,acceso:compartir');
  Ficha('resumen_semanal', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('recorrido', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('cuaderno_sesion', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('carnet_proyecto', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('diagrama_llamadas', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('capsula_ticket', 'revision', [rhRed],
    rrLow, cfNinguna, 'indice:leer,modelo:usar');
  Ficha('rastro_rutina', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('preguntas_revision', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('ejemplos_de_uso', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('verificar_afirmacion', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('donde_va_esto', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('diff_semantico', 'revision', [],
    rrLow, cfNinguna, 'indice:leer,disco:leer');
  Ficha('cobertura_de_cambio', 'revision', [],
    rrLow, cfNinguna, 'indice:leer,disco:leer');
  Ficha('plan_de_cambio', 'revision', [],
    rrLow, cfNinguna, 'indice:leer,disco:leer');
  Ficha('contexto_inicial', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('antes_de_cambiar', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('glosario', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('informe_revision', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('anotar', 'revision', [rhEscribe, rhNoIdempotente],
    rrMedium, cfNinguna, 'indice:escribir');
  Ficha('reutilizable', 'revision', [],
    rrLow, cfNinguna, 'indice:leer');
  // Calidad
  Ficha('frescura', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('comprobar_cambio', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('acoplamiento', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('tendencias', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('esqueleto_tests', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('tablas_sql', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('verificar_esquema', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('unidades_fuera_de_lugar', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('incorporacion', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('secretos', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('explicar_rutina', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('estado_de_cambios', 'calidad', [],
    rrLow, cfNinguna, 'disco:leer');
  Ficha('uso_herramientas', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('auditoria_mcp', 'calidad', [],
    rrLow, cfNinguna, 'auditoria:leer');
  Ficha('auditar_sesion', 'calidad', [],
    rrLow, cfNinguna, 'auditoria:leer');
  Ficha('registrar_accion', 'calidad', [rhEscribe, rhNoIdempotente],
    rrMedium, cfNinguna, 'bitacora:escribir');
  Ficha('bitacora', 'calidad', [],
    rrLow, cfNinguna, 'bitacora:leer');
  Ficha('hallazgos', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('marcar_hallazgo', 'calidad', [rhEscribe],
    rrMedium, cfNinguna, 'indice:escribir');
  Ficha('importar_hallazgos', 'calidad', [rhEscribe],
    rrMedium, cfParametro, 'disco:leer,indice:escribir');
  Ficha('analizar_hallazgos', 'calidad', [rhEscribe, rhRed],
    rrMedium, cfParametro, 'indice:escribir,modelo:usar');
  Ficha('pureza_rutinas', 'calidad', [rhEscribe, rhRed],
    rrMedium, cfParametro, 'indice:escribir,modelo:usar');
  Ficha('bloques_comentados', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('auditoria_completa', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('arbol_clases', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('reanalizar_codigo', 'calidad', [rhEscribe],
    rrMedium, cfNinguna, 'indice:escribir');
  Ficha('limpiar_historial_resumenes', 'calidad', [rhEscribe, rhDestructiva],
    rrCritical, cfParametro, 'indice:escribir');
  Ficha('traspaso', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('configuracion_trabajo', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('siguiente_paso', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('pedir_revision', 'coordinacion', [rhEscribe],
    rrMedium, cfNinguna, 'buzon:escribir');
  Ficha('explicar_error', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('excepciones_vacias', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('anidamiento', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('aridad_llamadas', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('cadenas_heredadas', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('mezcla_indentacion', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('prever_indexacion', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('pantallas', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('sin_prueba', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('constantes_repetidas', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('copias_entre_proyectos', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('atajos_busqueda', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('unidades_dios', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('nombres_mejorables', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('cobertura_tests', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('pruebas_de_unidad', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('puntos_entrada', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('codigo_dificil', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('comparar_trabajos', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('muertas_confianza', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('analizar_estructuras', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('modelos_makerai', 'calidad', [rhRed],
    rrLow, cfNinguna, 'indice:leer,modelo:usar');
  Ficha('prompts_listar', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('consulta_lote', 'calidad', [rhEscribe],
    rrMedium, cfNinguna, 'indice:leer,disco:escribir,modelo:usar');
  Ficha('consulta_vigencia', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('bom_revisar', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('bom_corregir', 'calidad', [rhEscribe],
    rrCritical, cfParametro, 'disco:escribir');
  Ficha('archivar_archivos', 'calidad', [rhEscribe],
    rrCritical, cfParametro, 'disco:escribir');
  Ficha('desarchivar_archivos', 'calidad', [rhEscribe],
    rrCritical, cfParametro, 'disco:escribir');
  Ficha('comprobar_proyecto', 'calidad', [rhEscribe, rhNoIdempotente],
    rrHigh, cfParametro, 'proceso:ejecutar');
  Ficha('ejecutar_script', 'calidad', [rhEscribe, rhNoIdempotente],
    rrCritical, cfParametro, 'proceso:ejecutar,disco:escribir');
  Ficha('pruebas_de', 'calidad', [rhEscribe, rhNoIdempotente],
    rrHigh, cfParametro, 'proceso:ejecutar');
  Ficha('reproducir_llamada', 'calidad', [],
    rrLow, cfNinguna, 'disco:leer');
  Ficha('fugas_de', 'calidad', [rhEscribe, rhNoIdempotente],
    rrHigh, cfParametro, 'proceso:ejecutar');
  Ficha('refactor_seguro', 'calidad', [rhEscribe, rhNoIdempotente],
    rrCritical, cfParametro, 'proceso:ejecutar,disco:escribir');
  Ficha('compilar_unidad', 'calidad', [rhEscribe, rhNoIdempotente],
    rrHigh, cfParametro, 'proceso:ejecutar');
  Ficha('perfiles_afectados', 'calidad', [],
    rrLow, cfNinguna, 'disco:leer');
  Ficha('copia_aislada', 'calidad', [rhEscribe, rhNoIdempotente],
    rrCritical, cfParametro, 'proceso:ejecutar,disco:escribir');
  Ficha('estado_comprobacion', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('cancelar_comprobacion', 'calidad', [rhEscribe],
    rrMedium, cfNinguna, 'proceso:ejecutar');
  Ficha('impacto_cambios', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('unidades_repetidas', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('resumen_carpeta', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer'); // registrada en Mcp.Documentacion
  Ficha('errores_recientes', 'calidad', [],
    rrLow, cfNinguna, 'indice:leer'); // registrada en Mcp.Documentacion
  // Equipo (parejas)
  Ficha('reindexar_en_pareja', 'equipo', [rhEscribe, rhRed],
    rrCritical, cfNinguna, 'red:pareja');
  Ficha('parejas', 'equipo', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('estado_pareja', 'equipo', [rhRed],
    rrLow, cfNinguna, 'indice:leer,red:pareja');
  Ficha('tareas_pendientes', 'equipo', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('tarea_aprobar', 'equipo', [rhEscribe],
    rrCritical, cfParametro, 'proceso:ejecutar,red:pareja');
  Ficha('tarea_rechazar', 'equipo', [rhEscribe],
    rrMedium, cfNinguna, 'red:pareja');
  Ficha('tarea_cancelar', 'equipo', [rhEscribe],
    rrHigh, cfParametro, 'red:pareja');
  Ficha('tarea_pedir', 'equipo', [rhEscribe, rhRed],
    rrCritical, cfHumana, 'red:pareja');
  Ficha('tarea_estado_pareja', 'equipo', [rhRed],
    rrLow, cfNinguna, 'indice:leer,red:pareja');
  Ficha('docker_estado', 'equipo', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('docker_de_pareja', 'equipo', [rhRed],
    rrLow, cfNinguna, 'indice:leer,red:pareja');
  Ficha('repos_de_pareja', 'equipo', [rhRed],
    rrLow, cfNinguna, 'indice:leer,red:pareja');
  Ficha('recibir_repo', 'equipo', [rhEscribe, rhRed],
    rrCritical, cfNinguna, 'red:pareja,disco:escribir');
  // CoordinaciÃ³n entre sesiones
  Ficha('enviar', 'coordinacion', [rhEscribe, rhNoIdempotente, rhRed],
    rrCritical, cfNinguna, 'buzon:escribir');
  Ficha('leer_buzon', 'coordinacion', [rhEscribe],
    rrMedium, cfNinguna, 'buzon:leer');
  Ficha('participantes', 'coordinacion', [],
    rrLow, cfNinguna, 'buzon:leer');
  Ficha('registrar_sesion', 'coordinacion', [rhEscribe],
    rrMedium, cfNinguna, 'buzon:escribir');
  Ficha('reclamar', 'coordinacion', [rhEscribe],
    rrMedium, cfNinguna, 'buzon:escribir');
  Ficha('quien_edita', 'coordinacion', [rhRed],
    rrLow, cfNinguna, 'buzon:leer');
  // GuGu-LLM (sobres firmados)
  Ficha('gugu_abrir_sesion', 'gugullm', [rhEscribe, rhNoIdempotente],
    rrMedium, cfNinguna, 'gugu:sobres');
  Ficha('gugu_cerrar_sesion', 'gugullm', [rhEscribe],
    rrMedium, cfNinguna, 'gugu:sobres');
  Ficha('gugu_sesiones', 'gugullm', [],
    rrLow, cfNinguna, 'gugu:sobres');
  Ficha('gugu_enviar_sobre', 'gugullm', [rhEscribe, rhNoIdempotente, rhRed],
    rrCritical, cfNinguna, 'gugu:sobres,red:pareja');
  Ficha('gugu_entregar_sobre', 'gugullm', [rhEscribe, rhRed],
    rrCritical, cfNinguna, 'gugu:sobres,red:pareja');
  Ficha('gugu_recibir_sobres', 'gugullm', [rhEscribe],
    rrMedium, cfNinguna, 'gugu:sobres');
  Ficha('gugu_validar_sobre', 'gugullm', [],
    rrLow, cfNinguna, 'gugu:sobres');
  Ficha('gugu_auditoria', 'gugullm', [],
    rrLow, cfNinguna, 'gugu:sobres');
  // IA
  Ficha('buscar_por_intencion', 'ia', [rhRed],
    rrLow, cfNinguna, 'indice:leer,modelo:usar');
  Ficha('ask_code', 'ia', [rhRed],
    rrLow, cfNinguna, 'indice:leer,modelo:usar');
  Ficha('mensaje_de_commit', 'ia', [rhRed],
    rrLow, cfNinguna, 'indice:leer,modelo:usar');
  // pastree (plugin opcional: índice semántico de Delphi, proceso aparte)
  Ficha('pastree_referencias', 'pastree', [rhEscribe],
    rrHigh, cfParametro, 'proceso:ejecutar,indice:leer');
  Ficha('pastree_renombrar', 'pastree', [rhEscribe],
    rrHigh, cfParametro, 'proceso:ejecutar,indice:leer');
  Ficha('pastree_impacto', 'pastree', [rhEscribe],
    rrHigh, cfParametro, 'proceso:ejecutar,indice:leer');
  Ficha('pastree_consultar', 'pastree', [rhEscribe],
    rrHigh, cfParametro, 'proceso:ejecutar,indice:leer');
  // Atlas (plugin opcional: linter de Delphi, proceso aparte)
  Ficha('atlas_revisar', 'atlas', [rhEscribe],
    rrHigh, cfParametro, 'proceso:ejecutar,indice:leer');
  // DocumentaciÃ³n
  Ficha('documentacion_huerfana', 'documentacion', [],
    rrLow, cfNinguna, 'indice:leer');
  Ficha('documentacion_arquitectura', 'documentacion', [],
    rrLow, cfNinguna, 'indice:leer');
end;

class function TCatalogoHerramientas.NombreRiesgo(ARiesgo: TRiesgoHerramienta): string;
const
  Nombres: array[TRiesgoHerramienta] of string = ('low', 'medium', 'high', 'critical', 'restricted', 'forbidden');
begin
  Result := Nombres[ARiesgo];
end;

class function TCatalogoHerramientas.NombreConfirmacion(AConfirmacion: TConfirmacionHerramienta): string;
const
  Nombres: array[TConfirmacionHerramienta] of string = ('ninguna', 'parametro', 'humana');
begin
  Result := Nombres[AConfirmacion];
end;

class function TCatalogoHerramientas.Buscar(const ANombre: string; out AFicha: TFichaHerramienta): Boolean;
var
  LIndice: Integer;
begin
  Result := GPorNombre.TryGetValue(ANombre, LIndice);
  if Result then
    AFicha := GFichas[LIndice];
end;

class function TCatalogoHerramientas.Grupo(const ANombre: string): string;
var
  LFicha: TFichaHerramienta;
begin
  if Buscar(ANombre, LFicha) then
    Result := LFicha.Grupo
  else
    Result := 'basico';
end;

class function TCatalogoHerramientas.Tiene(const ANombre: string; ARasgo: TRasgoHerramienta): Boolean;
var
  LFicha: TFichaHerramienta;
begin
  Result := Buscar(ANombre, LFicha) and (ARasgo in LFicha.Rasgos);
end;

class function TCatalogoHerramientas.Todas: TArray<TFichaHerramienta>;
begin
  Result := GFichas.ToArray;
end;

class function TCatalogoHerramientas.Esenciales: TArray<string>;
begin
  Result := ['catalogo', 'ayuda_herramienta', 'usar', 'perfil_de_trabajo', 'contexto_inicial', 'estado_indice', 'search_code', 'find_usages',
    'leer_archivo', 'leer_rutina', 'unit_dependencies', 'ficha_unidad', 'antes_de_cambiar', 'impact', 'compilar_unidad',
    'pruebas_de', 'puerta_de_commit', 'explicar_error', 'hallazgos', 'registrar_accion', 'registrar_sesion', 'enviar', 'leer_buzon'];
end;

class function TCatalogoHerramientas.EsEsencial(const ANombre: string): Boolean;
var
  LNombre: string;
begin
  Result := False;
  for LNombre in Esenciales do
    if LNombre = ANombre then
      Exit(True);
end;

class function TCatalogoHerramientas.DeOperacion: TArray<string>;
begin
  Result := ['controlar_trabajo', 'compactar_base', 'por_que_lento', 'cancelar_comprobacion', 'tarea_cancelar', 'fugas_de',
    'copia_aislada', 'bom_corregir', 'recibir_repo'];
end;

class function TCatalogoHerramientas.SoloLee(const AFicha: TFichaHerramienta): Boolean;
begin
  Result := not (rhEscribe in AFicha.Rasgos) and (AFicha.Riesgo < rrCritical) and (AFicha.Nombre <> 'usar') and
    not ContainsText(AFicha.Permisos, 'proceso:ejecutar');
end;

class function TCatalogoHerramientas.EsDeOperacion(const ANombre: string): Boolean;
var
  LNombre: string;
begin
  Result := False;
  for LNombre in DeOperacion do
    if LNombre = ANombre then
      Exit(True);
end;

initialization
  GFichas := TList<TFichaHerramienta>.Create;
  GPorNombre := TDictionary<string, Integer>.Create;
  Cargar;

finalization
  GPorNombre.Free;
  GFichas.Free;

end.
