// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Configuracion;

interface

uses
  System.Generics.Collections,
  System.IOUtils,
  System.IniFiles,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos;

type
  /// <summary>Se lanza cuando un valor de MiGuguel.ini no es válido.</summary>
  EConfiguracionInvalida = class(Exception);

  /// <summary>Repositorio que este ordenador comparte con las parejas: nombre con el que se pide y carpeta raíz (git).</summary>
  TRepoGugu = record
    Nombre: string;
    Ruta: string;
  end;

  /// <summary>
  /// Configuración de la aplicación, leída de MiGuguel.ini (sección [General]).
  /// Las rutas relativas se resuelven respecto a la carpeta del .ini.
  /// </summary>
  TConfiguracion = class
  public const
    NombreArchivoIni = 'MiGuguel.ini';
    PuertoDefecto = 8080;
    MaxTrabajosDefecto = 2;
    TamanoMaximoMBDefecto = 2;
    RutaBaseDatosDefecto = 'datos\miguguel.db';
    RutaSQLiteDefecto = 'sqlite3.dll';
    ExclusionesDefecto = '__history,__recovery,Win32,Win64,.git,.svn,node_modules,_Archivados';
    ConsultaLentaMsDefecto = 1000;
  strict private
    FPuerto: Integer;
    FRutaBaseDatos: string;
    FMaxTrabajosSimultaneos: Integer;
    FTamanoMaximoMB: Integer;
    FExclusionesPorDefecto: TArray<string>;
    FRutaSQLite: string;
    FSemanticaActiva: Boolean;
    FOllamaUrl: string;
    FOllamaModelo: string;
    FOllamaModeloChat: string;
    FProveedorChat: string;
    FMakerAiDriver: string;
    FMakerAiUrl: string;
    FMakerAiModeloChat: string;
    FBandeja: Boolean;
    FTrazado: Boolean;
    FResumenesActivos: Boolean;
    FEntidadesActivas: Boolean;
    FApiToken: string;
    FAuditoriaApi: Boolean;
    FSoloLectura: Boolean;
    FMcpTiempoMaximoSeg: Integer;
    FMcpMaxCaracteres: Integer;
    FLectoresParalelos: Integer;
    FLecturaPlazoSeg: Integer;
    FMcpHerramientas: string;
    FBuzonTokens: Boolean;
    FComprobacionTrabajos: string;
    FTuGuguelCarpeta: string;
    FPastreeActivo: Boolean;
    FPastreeExe: string;
    FPastreeTrabajos: string;
    FPastreeTiempoMaxSeg: Integer;
    FPastreeVivoMin: Integer;
    FAtlasActivo: Boolean;
    FAtlasExe: string;
    FAtlasTrabajos: string;
    FAtlasTiempoMaxSeg: Integer;
    FComprobacionMinutosMax: Integer;
    FComprobacionEnfriamientoSeg: Integer;
    FComprobacionNocturna: string;
    FCopiaDiariaCarpeta: string;
    FProyectosWebCarpeta: string;
    FCopiaDiariaDias: Integer;
    FScriptsDesdeWeb: Boolean;
    FPythonExe: string;
    FResumenesDocumentos: Boolean;
    FResumenesPorTramos: Boolean;
    FResumenesMaxTramos: Integer;
    FResumenesTamanoTramo: Integer;
    FResumenesMaxCaracteres: Integer;
    FResumenesRafaga: Integer;
    FHallazgosAlIndexar: Boolean;
    FHallazgosIAMaxUnidades: Integer;
    FHallazgosIAMaxCaracteres: Integer;
    FDecisionActiva: Boolean;
    FDecisionModelo: string;
    FDecisionConfianzaMinima: Integer;
    FResumenesDescansoSeg: Integer;
    FEmbeddingsRafaga: Integer;
    FEmbeddingsDescansoSeg: Integer;
    FMcpRegistro: Boolean;
    FMcpRegistroDias: Integer;
    FMcpRegistroMaxCaracteres: Integer;
    FOllamaSimultaneas: Integer;
    FPresupuestoFaseSegundos: Integer;
    FProfundidadMaxima: Integer;
    FPermitirEjecucion: Boolean;
    FTema: string;
    FIdioma: string;
    FModulos: string;
    FGuguPuerto: Integer;
    FNombreGugu: string;
    FGuguMensajes: Boolean;
    FParejasConexion: Boolean;
    FExtensionIde: Boolean;
    FRdcManagerXExe: string;
    FGuguLlm: Boolean;
    FGuguLlmClaveEnMcp: Boolean;
    FGuguLlmCifrado: Boolean;
    FCarpetaRecepcion: string;
    FTareasAutomaticas: Boolean;
    FTareasGugu: TArray<string>;
    FReposGugu: TArray<TRepoGugu>;
    FVigilanciaEsperaSegundos: Integer;
    FOllamaTiempoChatSegundos: Integer;
    FOllamaContextoChat: Integer;
    FEvaluacionTiempoSegundos: Integer;
    FMcpAuditoriaDias: Integer;
    FBitacoraDias: Integer;
    FEncargosTrabajos: string;
    FEncargosDias: Integer;
    FEncargosFotosDias: Integer;
    FPreciosTokens: string;
    FEditorComando: string;
    FConsultaLentaMs: Integer;
    class function ResolverRuta(const ACarpetaIni, ARuta: string): string; static;
    class function LeerEntero(AIni: TMemIniFile; const AClave: string;
      AMinimo, AMaximo, APorDefecto: Integer): Integer; static;
    procedure Cargar(const ARutaIni: string);
  public
    constructor Create(const ARutaIni: string);
    /// <summary>
    /// Cambia claves de la sección [General] sin tocar el resto del archivo: comentarios, orden, sangría, BOM y
    /// codificación se conservan. Una clave que ya existe cambia solo su valor; una nueva se añade al final de la
    /// sección (o se crea la sección). TMemIniFile.UpdateFile, en cambio, reescribe el archivo y pierde los comentarios.
    /// </summary>
    class procedure GuardarClaves(const ARutaIni: string; const AClaves, AValores: TArray<string>); static;
    function TamanoMaximoBytes: Int64;
    property Puerto: Integer read FPuerto;
    property RutaBaseDatos: string read FRutaBaseDatos;
    property MaxTrabajosSimultaneos: Integer read FMaxTrabajosSimultaneos;
    property TamanoMaximoMB: Integer read FTamanoMaximoMB;
    property ExclusionesPorDefecto: TArray<string> read FExclusionesPorDefecto;
    property RutaSQLite: string read FRutaSQLite;
    /// <summary>Activa el proveedor de embeddings de Ollama. Desactivado por defecto.</summary>
    property SemanticaActiva: Boolean read FSemanticaActiva;
    property OllamaUrl: string read FOllamaUrl;
    property OllamaModelo: string read FOllamaModelo;
    /// <summary>Modelo de chat de Ollama para «Preguntar al código». Distinto del modelo de embeddings.</summary>
    property OllamaModeloChat: string read FOllamaModeloChat;
    /// <summary>Proveedor del chat: ollama (por defecto, nativo) o makerai (driver de MakerAI, solo en el perfil completo).</summary>
    property ProveedorChat: string read FProveedorChat;
    /// <summary>Driver de MakerAI: lmstudio, ollama, openai, claude, gemini, groq, mistral, deepseek o generic.</summary>
    property MakerAiDriver: string read FMakerAiDriver;
    /// <summary>URL del servidor del driver. Vacía: la de por defecto del driver (LM Studio, Ollama…).</summary>
    property MakerAiUrl: string read FMakerAiUrl;
    /// <summary>Identificador del modelo de chat en el driver elegido (tal como lo nombra su servidor o su API).</summary>
    property MakerAiModeloChat: string read FMakerAiModeloChat;
    /// <summary>
    /// True (por defecto): el servidor se controla desde un icono en la bandeja del sistema, sin esperar Intro.
    /// False: modo consola clásico, se detiene pulsando Intro.
    /// </summary>
    property Bandeja: Boolean read FBandeja;
    /// <summary>
    /// 1 (por defecto): trazado de tiempos con log (pasos lentos y estancamientos del cerrojo de la base).
    /// 0: sin trazado ni vigilancia del cerrojo; las cifras de /perfil siguen contando.
    /// </summary>
    property Trazado: Boolean read FTrazado;
    /// <summary>Resumir cada unidad con el modelo de chat al indexar. Exige SemanticaActiva=1.</summary>
    property ResumenesActivos: Boolean read FResumenesActivos;
    /// <summary>Extraer entidades y relaciones de los documentos md, txt y docx con el modelo de chat. Exige SemanticaActiva=1.</summary>
    property EntidadesActivas: Boolean read FEntidadesActivas;
    /// <summary>Token que deben enviar en la cabecera X-Api-Token las peticiones a /api. Vacío: sin comprobación.</summary>
    property ApiToken: string read FApiToken;
    /// <summary>Anota en datos\auditoria-api.log cada petición a /api (fecha, método, ruta, código, duración). Sin token ni cuerpo. Por defecto no.</summary>
    property AuditoriaApi: Boolean read FAuditoriaApi;
    /// <summary>
    /// Modo solo lectura: se rechazan las peticiones que cambian algo (POST, PUT, DELETE...), el emparejamiento
    /// y las herramientas MCP que escriben. Por defecto no.
    /// </summary>
    property SoloLectura: Boolean read FSoloLectura;
    /// <summary>Segundos máximos que puede tardar una herramienta MCP antes de responder con error (0: sin límite).</summary>
    property McpTiempoMaximoSeg: Integer read FMcpTiempoMaximoSeg;
    /// <summary>
    /// Caracteres como mucho en el texto de una respuesta de herramienta MCP; lo que pasa se recorta por la última línea
    /// entera y se avisa. 0 (por defecto): sin tope.
    /// </summary>
    property McpMaxCaracteres: Integer read FMcpMaxCaracteres;
    /// <summary>
    /// Cuántas lecturas de la base pueden ir a la vez (1 a 8). Con 1, el valor por defecto, van en fila: una lectura
    /// lenta hace esperar a las demás. Con más, cada una usa su conexión de solo lectura.
    /// </summary>
    property LectoresParalelos: Integer read FLectoresParalelos;
    /// <summary>
    /// Segundos que espera una lectura por una conexión libre antes de responder «base ocupada» (0 a 600). 0, el
    /// valor por defecto: espera lo que haga falta.
    /// </summary>
    property LecturaPlazoSeg: Integer read FLecturaPlazoSeg;
    /// <summary>
    /// Qué herramientas anuncia tools/list: «todas» (por defecto) o «esenciales» (unas veinte; el resto se ejecuta con la
    /// herramienta usar). Un cliente puede pedir lo contrario con /mcp?herramientas=todas o esenciales.
    /// </summary>
    property McpHerramientas: string read FMcpHerramientas;
    /// <summary>
    /// Con True (por defecto), registrar_sesion da un token a la sesión y enviar como ella o leer su buzón lo exige. Con
    /// False, las sesiones se registran sin token y el buzón es abierto, como antes.
    /// </summary>
    property BuzonTokens: Boolean read FBuzonTokens;
    /// <summary>
    /// Nombres de los trabajos (separados por comas) en los que la herramienta MCP comprobar_proyecto puede lanzar
    /// tools\comprobar-todo.ps1. Vacío (por defecto): la comprobación desde MCP está apagada.
    /// </summary>
    property ComprobacionTrabajos: string read FComprobacionTrabajos;
    /// <summary>
    /// Carpeta donde TuGuguel crea los proyectos (tuguguel_crear y la página /tuguguel), resuelta respecto a la
    /// carpeta del .ini. Vacía (por defecto): la de siempre, E:\proyectos-tuguguel. Una copia aislada pone aquí una
    /// carpeta suya para no escribir fuera de ella.
    /// </summary>
    property TuGuguelCarpeta: string read FTuGuguelCarpeta;
    /// <summary>
    /// Plugin opcional pastree (índice semántico de Delphi que se ejecuta como proceso aparte). Apagado por defecto: sin PastreeActivo=1,
    /// PastreeExe y el trabajo en PastreeTrabajos, ninguna herramienta pastree_* lanza nada.
    /// </summary>
    property PastreeActivo: Boolean read FPastreeActivo;
    property PastreeExe: string read FPastreeExe;
    property PastreeTrabajos: string read FPastreeTrabajos;
    property PastreeTiempoMaxSeg: Integer read FPastreeTiempoMaxSeg;
    /// <summary>
    /// Minutos que un proceso de pastree sigue abierto sin uso, para que la llamada siguiente no tenga que analizar el proyecto
    /// otra vez (cada proceso ocupa unos 200 MB). 0: un proceso por llamada, como antes. Por defecto 10.
    /// </summary>
    property PastreeVivoMin: Integer read FPastreeVivoMin;
    /// <summary>
    /// Plugin opcional Atlas (linter de Delphi, AtlasServer.exe como proceso aparte). Apagado por defecto: sin AtlasActivo=1, AtlasExe y el
    /// trabajo en AtlasTrabajos, atlas_revisar no lanza nada.
    /// </summary>
    property AtlasActivo: Boolean read FAtlasActivo;
    property AtlasExe: string read FAtlasExe;
    property AtlasTrabajos: string read FAtlasTrabajos;
    property AtlasTiempoMaxSeg: Integer read FAtlasTiempoMaxSeg;
    /// <summary>True si el nombre está en PastreeTrabajos (separados por comas, sin distinguir mayúsculas).</summary>
    function TrabajoAutorizadoParaPastree(const ATrabajo: string): Boolean;
    /// <summary>Minutos máximos de una comprobación completa; pasado ese tiempo se mata. 1 a 240; por defecto 20.</summary>
    property ComprobacionMinutosMax: Integer read FComprobacionMinutosMax;
    /// <summary>Segundos que deben pasar desde que acaba una comprobación hasta lanzar otra del mismo trabajo. 0 a 3600; por defecto 60.</summary>
    property ComprobacionEnfriamientoSeg: Integer read FComprobacionEnfriamientoSeg;
    /// <summary>Hora HH:MM de la comprobación nocturna de ComprobacionTrabajos. Vacía = apagada.</summary>
    property ComprobacionNocturna: string read FComprobacionNocturna;
    /// <summary>Dónde se guardan los proyectos traídos de GitHub (/proyectos-web). Vacía: apagado, y no se pregunta a GitHub.</summary>
    property ProyectosWebCarpeta: string read FProyectosWebCarpeta;
    /// <summary>Carpeta de la copia diaria de los datos propios (TCopiaDiaria), ya completa. Vacía = apagada.</summary>
    property CopiaDiariaCarpeta: string read FCopiaDiariaCarpeta;
    /// <summary>Días de los que se conserva la copia diaria, además de una por mes. 1 a 365; por defecto 14.</summary>
    property CopiaDiariaDias: Integer read FCopiaDiariaDias;
    /// <summary>
    /// True permite lanzar scripts de la lista cerrada desde la página /comprobaciones, además de por MCP. Solo vale para los
    /// trabajos de ComprobacionTrabajos. Por defecto False: la web no lanza ningún proceso.
    /// </summary>
    property ScriptsDesdeWeb: Boolean read FScriptsDesdeWeb;
    /// <summary>
    /// Intérprete de Python con que se lanzan los scripts de la lista cerrada (generar_libro...). Vacía (por defecto): el
    /// python.exe que encuentre el servidor, que depende del PATH con que arrancó. Una ruta relativa se toma desde la carpeta
    /// del .ini.
    /// </summary>
    property PythonExe: string read FPythonExe;
    /// <summary>True si el nombre está en ComprobacionTrabajos (separados por comas, sin distinguir mayúsculas).</summary>
    function TrabajoAutorizadoParaComprobar(const ATrabajo: string): Boolean;
    /// <summary>
    /// Resume también los documentos (.md, .markdown, .txt, .rst) y no solo el código, con su propio prompt. Por defecto
    /// no: son más archivos que pasar por el modelo. Solo cuenta con los resúmenes activados.
    /// </summary>
    property ResumenesDocumentos: Boolean read FResumenesDocumentos;
    /// <summary>True: las unidades largas se resumen por tramos y luego en un resumen final. Por defecto, no.</summary>
    property ResumenesPorTramos: Boolean read FResumenesPorTramos;
    /// <summary>Tramos como mucho por unidad al resumir por tramos. 2 a 30; por defecto 8.</summary>
    property ResumenesMaxTramos: Integer read FResumenesMaxTramos;
    /// <summary>Caracteres de código de cada tramo al resumir por tramos. 500 a 10000; por defecto 2500.</summary>
    property ResumenesTamanoTramo: Integer read FResumenesTamanoTramo;
    /// <summary>Longitud máxima de los resúmenes de unidades y carpetas, en caracteres. 200 a 2000; por defecto 400.</summary>
    property ResumenesMaxCaracteres: Integer read FResumenesMaxCaracteres;
    /// <summary>
    /// Llamadas seguidas al modelo de chat (resúmenes, ultraresúmenes, entidades) antes de descansar. 0: sin ráfagas,
    /// las llamadas van seguidas. Reparte la carga de Ollama y de la red en los procesos largos.
    /// </summary>
    property ResumenesRafaga: Integer read FResumenesRafaga;
    /// <summary>True: al terminar de indexar un trabajo se actualiza el índice de hallazgos estáticos (sin IA). Apagado por defecto.</summary>
    property HallazgosAlIndexar: Boolean read FHallazgosAlIndexar;
    /// <summary>Unidades como máximo que analiza el modelo en una pasada del índice de hallazgos (1 a 500, 25 por defecto).</summary>
    property HallazgosIAMaxUnidades: Integer read FHallazgosIAMaxUnidades;
    /// <summary>Tamaño máximo, en caracteres, de una unidad que se manda al modelo (2000 a 100000, 20000 por defecto).</summary>
    property HallazgosIAMaxCaracteres: Integer read FHallazgosIAMaxCaracteres;
    /// <summary>
    /// True: se pueden usar modelos de decisión de Ollama (clasificar hallazgos por tipo). Apagado por defecto; además exige
    /// SemanticaActiva.
    /// </summary>
    property DecisionActiva: Boolean read FDecisionActiva;
    /// <summary>Modelo de decisión de Ollama (d1:3b por defecto). Se llama con /v1/systemone, no con el chat.</summary>
    property DecisionModelo: string read FDecisionModelo;
    /// <summary>Confianza (0 a 100) por debajo de la cual una clasificación se muestra como dudosa. 55 por defecto.</summary>
    property DecisionConfianzaMinima: Integer read FDecisionConfianzaMinima;
    /// <summary>Segundos de descanso entre ráfagas del modelo de chat (1 a 3600, 30 por defecto).</summary>
    property ResumenesDescansoSeg: Integer read FResumenesDescansoSeg;
    /// <summary>Fragmentos de embeddings seguidos antes de descansar. 0: sin ráfagas. Se cuenta por lotes de 16.</summary>
    property EmbeddingsRafaga: Integer read FEmbeddingsRafaga;
    /// <summary>Segundos de descanso entre ráfagas de embeddings (1 a 3600, 30 por defecto).</summary>
    property EmbeddingsDescansoSeg: Integer read FEmbeddingsDescansoSeg;
    /// <summary>
    /// Guarda cada mensaje MCP que llega y su respuesta en datos\mcp\mcp-AAAAMMDD.jsonl. Por defecto no: lo que pasa por
    /// el MCP puede incluir código y rutas.
    /// </summary>
    property McpRegistro: Boolean read FMcpRegistro;
    /// <summary>Días que se conservan los archivos del registro MCP (1 a 3650, 30 por defecto).</summary>
    property McpRegistroDias: Integer read FMcpRegistroDias;
    /// <summary>Caracteres máximos que se guardan de cada mensaje y de cada respuesta (200 a 1000000, 20000 por defecto).</summary>
    property McpRegistroMaxCaracteres: Integer read FMcpRegistroMaxCaracteres;
    /// <summary>Llamadas simultáneas a Ollama (embeddings y chat juntas), para no saturar el equipo. 1 a 8; 2 por defecto.</summary>
    property OllamaSimultaneas: Integer read FOllamaSimultaneas;
    /// <summary>Tiempo esperado máximo de una fase o tarea larga, en segundos. Si se supera, el log avisa. 0 = sin aviso.</summary>
    property PresupuestoFaseSegundos: Integer read FPresupuestoFaseSegundos;
    /// <summary>Niveles de carpetas que se recorren bajo la raíz de un trabajo. 0 = sin límite.</summary>
    property ProfundidadMaxima: Integer read FProfundidadMaxima;
    /// <summary>
    /// Permite ejecutar desde la ficha de proyecto los comandos que detecta (instalar, compilar, arrancar).
    /// Desactivado por defecto: ejecuta procesos del sistema a partir de peticiones web.
    /// </summary>
    property PermitirEjecucion: Boolean read FPermitirEjecucion;
    /// <summary>
    /// Tema con el que se abre el panel: auto (sigue al sistema, por defecto), claro u oscuro. El botón de la
    /// página sigue pudiendo cambiarlo; su elección queda guardada en el navegador.
    /// </summary>
    property Tema: string read FTema;
    /// <summary>
    /// Idioma de la interfaz y de los textos: es (por defecto), el código de un catálogo de idioma\ (en) o auto, que
    /// deja a cada petición web elegir por su cabecera Accept-Language (el resto, en español).
    /// </summary>
    property Idioma: string read FIdioma;
    /// <summary>Grupos de funcionalidad activos: todos (por defecto) o una lista como revision,calidad. basico siempre está.</summary>
    property Modulos: string read FModulos;
    /// <summary>
    /// Puerto del listener de parejas («gugu») en la red local. 0 (por defecto): desactivado. Solo atiende /gugu/*;
    /// el panel sigue escuchando únicamente en 127.0.0.1.
    /// </summary>
    property GuguPuerto: Integer read FGuguPuerto;
    /// <summary>Nombre con el que este ordenador se presenta a sus parejas (letras sin acento, números, guion, punto).</summary>
    property NombreGugu: string read FNombreGugu;
    /// <summary>True si las parejas pueden dejar mensajes en el buzón de este ordenador. Por defecto no.</summary>
    property GuguMensajes: Boolean read FGuguMensajes;
    /// <summary>True si /parejas ofrece abrir el escritorio remoto o una consola SSH de la pareja. Por defecto no.</summary>
    property ParejasConexion: Boolean read FParejasConexion;
    /// <summary>True si se atiende a la extensión de Delphi (carpeta ide\). Por defecto no.</summary>
    property ExtensionIde: Boolean read FExtensionIde;
    /// <summary>RDCManagerX.exe elegido por la persona, para abrir en él la lista de parejas. Vacío: no se ofrece.</summary>
    property RdcManagerXExe: string read FRdcManagerXExe;
    /// <summary>True si GuGu-LLM (sobres firmados entre modelos) está activo. Apagado por defecto.</summary>
    property GuguLlm: Boolean read FGuguLlm;
    /// <summary>True si gugu_abrir_sesion puede mostrar la clave de una sesión y unirse con ella. Apagado por defecto.</summary>
    property GuguLlmClaveEnMcp: Boolean read FGuguLlmClaveEnMcp;
    /// <summary>
    /// Nivel 2 de GuGu-LLM: los sobres que se envían van cifrados con AES-256-GCM y se aceptan los que lleguen cifrados. Las dos
    /// partes tienen que tenerlo. Apagado por defecto: sin él, un sobre cifrado se rechaza.
    /// </summary>
    property GuguLlmCifrado: Boolean read FGuguLlmCifrado;
    /// <summary>Carpeta donde llegan los repositorios de las parejas (zip, descomprimido en su subcarpeta). Vacía: no se reciben.</summary>
    property CarpetaRecepcion: string read FCarpetaRecepcion;
    /// <summary>Si es True, las tareas que piden las parejas se ejecutan sin aprobación. Por defecto False: hay que aprobarlas.</summary>
    property TareasAutomaticas: Boolean read FTareasAutomaticas;
    /// <summary>Tareas que las parejas pueden pedir (lista blanca). Vacía por defecto.</summary>
    property TareasGugu: TArray<string> read FTareasGugu;
    /// <summary>Repositorios que este ordenador comparte con las parejas (nombre y carpeta raíz).</summary>
    property ReposGugu: TArray<TRepoGugu> read FReposGugu;
    /// <summary>Segundos sin cambios en una carpeta vigilada antes de reindexarla (1 a 300).</summary>
    property VigilanciaEsperaSegundos: Integer read FVigilanciaEsperaSegundos;
    /// <summary>Segundos que espera cada respuesta del modelo de chat (resúmenes, ultraresúmenes, preguntas).</summary>
    property OllamaTiempoChatSegundos: Integer read FOllamaTiempoChatSegundos;
    /// <summary>Tokens de contexto (num_ctx) que se piden a Ollama en cada llamada de chat.</summary>
    property OllamaContextoChat: Integer read FOllamaContextoChat;
    /// <summary>Segundos que espera cada respuesta de un modelo al evaluar modelos (cambiar de modelo tarda).</summary>
    property EvaluacionTiempoSegundos: Integer read FEvaluacionTiempoSegundos;
    /// <summary>Días que se conserva la auditoría de las llamadas al MCP.</summary>
    property McpAuditoriaDias: Integer read FMcpAuditoriaDias;
    /// <summary>Días que se conserva la bitácora de los agentes (registrar_accion y el hook); lo anterior se purga.</summary>
    property BitacoraDias: Integer read FBitacoraDias;
    /// <summary>
    /// Trabajos (separados por comas) en los que se guardan los encargos a los agentes: el texto de lo que se pide y de lo que
    /// contestan, y los archivos que cambian. Vacío por defecto: no se guarda nada.
    /// </summary>
    property EncargosTrabajos: string read FEncargosTrabajos;
    /// <summary>Días que se conservan los encargos; lo anterior se purga.</summary>
    property EncargosDias: Integer read FEncargosDias;
    /// <summary>
    /// Días que se conserva el contenido de los archivos de antes y de después de cada encargo. 0, de fábrica: no se guarda.
    /// </summary>
    property EncargosFotosDias: Integer read FEncargosFotosDias;
    /// <summary>Como los lee TTokens.LeerPrecios, ya comprobado. Vacío: no se estima ningún coste.</summary>
    property PreciosTokens: string read FPreciosTokens;
    /// <summary>Comando para abrir un archivo en el IDE o editor, con {archivo} (o {ruta}) y {linea}. Vacío: no se ofrece el botón.</summary>
    property EditorComando: string read FEditorComando;
    /// <summary>Duración en milisegundos a partir de la cual una búsqueda se registra como lenta (50 a 600000).</summary>
    property ConsultaLentaMs: Integer read FConsultaLentaMs;
  end;

implementation

uses
  System.Classes,
  System.RegularExpressions,
  MiGuguel.Nucleo.EscrituraSegura,
  MiGuguel.Nucleo.Listas,
  MiGuguel.Nucleo.Tokens;

const
  Seccion = 'General';

function ParsearRepos(const ATexto: string): TArray<TRepoGugu>;
var
  LLista: TList<TRepoGugu>;
  LItem: string;
  LRepo: TRepoGugu;
  P: Integer;
begin
  LLista := TList<TRepoGugu>.Create;
  try
    for LItem in ATexto.Split([';']) do
    begin
      if Trim(LItem) = '' then
        Continue;
      P := Pos('=', LItem);
      if P = 0 then
        raise EConfiguracionInvalida.Create(TrF('ReposGugu: cada entrada es nombre=ruta (entrada: %s).', [Trim(LItem)]));
      LRepo.Nombre := LowerCase(Trim(Copy(LItem, 1, P - 1)));
      LRepo.Ruta := Trim(Copy(LItem, P + 1, MaxInt));
      if not TRegEx.IsMatch(LRepo.Nombre, '^[a-z0-9_.\-]{1,40}$') then
        raise EConfiguracionInvalida.Create(TrF('ReposGugu: el nombre «%s» solo admite letras sin acento, números, guion, punto y guion bajo (hasta 40).', [LRepo.Nombre]));
      if not TPath.IsPathRooted(LRepo.Ruta) then
        raise EConfiguracionInvalida.Create(TrF('ReposGugu: la ruta de «%s» debe ser completa.', [LRepo.Nombre]));
      LLista.Add(LRepo);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class procedure TConfiguracion.GuardarClaves(const ARutaIni: string; const AClaves, AValores: TArray<string>);
var
  LBytes, LSalida: TBytes;
  LCodificacion: TEncoding;
  LConBom, LEnSeccion, LEncontrada: Boolean;
  LLineas: TStringList;
  LInicio, I, K, LFinSeccion, LIgual: Integer;
  LLinea, LTexto, LSeparador: string;
begin
  if Length(AClaves) <> Length(AValores) then
    raise EArgumentException.Create('GuardarClaves: hay distinto número de claves que de valores.');
  LCodificacion := TEncoding.UTF8;
  LConBom := False;
  LLineas := TStringList.Create;
  try
    if TFile.Exists(ARutaIni) then
    begin
      LBytes := TFile.ReadAllBytes(ARutaIni);
      LInicio := 0;
      if (Length(LBytes) >= 3) and (LBytes[0] = $EF) and (LBytes[1] = $BB) and (LBytes[2] = $BF) then
      begin
        LConBom := True;
        LInicio := 3;
      end;
      LTexto := TEncoding.UTF8.GetString(LBytes, LInicio, Integer(Length(LBytes)) - LInicio);
      // Si no es UTF-8 válido (un .ini guardado en ANSI), decodificarlo como UTF-8 lo estropearía al reescribirlo.
      if not LConBom and (Length(TEncoding.UTF8.GetBytes(LTexto)) <> Length(LBytes)) then
      begin
        LCodificacion := TEncoding.ANSI;
        LTexto := TEncoding.ANSI.GetString(LBytes);
      end;
      LLineas.Text := LTexto;
    end;

    for K := 0 to Integer(High(AClaves)) do
    begin
      LEnSeccion := False;
      LEncontrada := False;
      LFinSeccion := -1;
      for I := 0 to LLineas.Count - 1 do
      begin
        LLinea := Trim(LLineas[I]);
        if LLinea.StartsWith('[') then
        begin
          if LEnSeccion then
            Break;
          LEnSeccion := SameText(LLinea, '[' + Seccion + ']');
          if LEnSeccion then
            LFinSeccion := I;
          Continue;
        end;
        if not LEnSeccion then
          Continue;
        if LLinea <> '' then
          LFinSeccion := I;
        if LLinea.StartsWith(';') or LLinea.StartsWith('#') then
          Continue;
        LIgual := Pos('=', LLineas[I]);
        if (LIgual > 0) and SameText(Trim(Copy(LLineas[I], 1, LIgual - 1)), AClaves[K]) then
        begin
          // Se conserva lo que hay hasta el '=' (sangría, mayúsculas) y el espacio de después, si lo había.
          LSeparador := '';
          if (LIgual < Length(LLineas[I])) and (LLineas[I][LIgual + 1] = ' ') then
            LSeparador := ' ';
          LLineas[I] := Copy(LLineas[I], 1, LIgual) + LSeparador + AValores[K];
          LEncontrada := True;
          Break;
        end;
      end;
      if LEncontrada then
        Continue;
      if LFinSeccion < 0 then
      begin
        LLineas.Add('[' + Seccion + ']');
        LLineas.Add(AClaves[K] + '=' + AValores[K]);
      end
      else
        LLineas.Insert(LFinSeccion + 1, AClaves[K] + '=' + AValores[K]);
    end;

    LSalida := LCodificacion.GetBytes(LLineas.Text);
    if LConBom then
      LSalida := TBytes.Create($EF, $BB, $BF) + LSalida;
    // Un corte a mitad no puede dejar la configuración incompleta.
    TEscrituraSegura.Bytes(ARutaIni, LSalida);
  finally
    LLineas.Free;
  end;
end;

constructor TConfiguracion.Create(const ARutaIni: string);
begin
  inherited Create;
  Cargar(ARutaIni);
end;

procedure TConfiguracion.Cargar(const ARutaIni: string);
var
  LIni: TMemIniFile;
  LCarpeta, LMalPrecio: string;
  LPrecios: TArray<TPrecioModelo>;
begin
  if not TFile.Exists(ARutaIni) then
    TFile.WriteAllLines(ARutaIni, [
      '[' + Seccion + ']',
      'Puerto=' + IntToStr(PuertoDefecto),
      'RutaBaseDatos=' + RutaBaseDatosDefecto,
      'MaxTrabajosSimultaneos=' + IntToStr(MaxTrabajosDefecto),
      'TamanoMaximoMB=' + IntToStr(TamanoMaximoMBDefecto),
      'Exclusiones=' + ExclusionesDefecto,
      'RutaSQLite=' + RutaSQLiteDefecto],
      TEncoding.UTF8);

  LCarpeta := ExtractFilePath(TPath.GetFullPath(ARutaIni));
  // TMemIniFile y no TIniFile: TIniFile usa la API de Windows, que no admite el BOM UTF-8.
  LIni := TMemIniFile.Create(ARutaIni, TEncoding.UTF8);
  try
    FPuerto := LeerEntero(LIni, 'Puerto', 1, 65535, PuertoDefecto);
    FRutaBaseDatos := ResolverRuta(LCarpeta,
      LIni.ReadString(Seccion, 'RutaBaseDatos', RutaBaseDatosDefecto));
    // 0 = automático: la mitad de los núcleos del equipo, entre 1 y 8.
    FMaxTrabajosSimultaneos := LeerEntero(LIni, 'MaxTrabajosSimultaneos', 0, 16, MaxTrabajosDefecto);
    if FMaxTrabajosSimultaneos = 0 then
    begin
      FMaxTrabajosSimultaneos := TThread.ProcessorCount div 2;
      if FMaxTrabajosSimultaneos < 1 then
        FMaxTrabajosSimultaneos := 1;
      if FMaxTrabajosSimultaneos > 8 then
        FMaxTrabajosSimultaneos := 8;
    end;
    FTamanoMaximoMB := LeerEntero(LIni, 'TamanoMaximoMB', 1, 1024, TamanoMaximoMBDefecto);
    FExclusionesPorDefecto := TListas.Partir(LIni.ReadString(Seccion, 'Exclusiones', ExclusionesDefecto));
    FRutaSQLite := ResolverRuta(LCarpeta,
      LIni.ReadString(Seccion, 'RutaSQLite', RutaSQLiteDefecto));
    FSemanticaActiva := LIni.ReadBool(Seccion, 'SemanticaActiva', False);
    FOllamaUrl := LIni.ReadString(Seccion, 'OllamaUrl', 'http://localhost:11434');
    FOllamaModelo := LIni.ReadString(Seccion, 'OllamaModelo', 'nomic-embed-text');
    FOllamaModeloChat := LIni.ReadString(Seccion, 'OllamaModeloChat', 'llama3.2');
    FProveedorChat := LowerCase(Trim(LIni.ReadString(Seccion, 'ProveedorChat', 'ollama')));
    if FProveedorChat <> 'makerai' then
      FProveedorChat := 'ollama';
    FMakerAiDriver := LowerCase(Trim(LIni.ReadString(Seccion, 'MakerAiDriver', '')));
    FMakerAiUrl := Trim(LIni.ReadString(Seccion, 'MakerAiUrl', ''));
    FMakerAiModeloChat := Trim(LIni.ReadString(Seccion, 'MakerAiModeloChat', ''));
    FBandeja := LIni.ReadBool(Seccion, 'Bandeja', True);
    FTrazado := LIni.ReadBool(Seccion, 'Trazado', True);
    FResumenesActivos := LIni.ReadBool(Seccion, 'ResumenesActivos', False);
    FEntidadesActivas := LIni.ReadBool(Seccion, 'EntidadesActivas', False);
    FApiToken := Trim(LIni.ReadString(Seccion, 'ApiToken', ''));
    if (FApiToken <> '') and (Length(FApiToken) < 16) then
      raise EConfiguracionInvalida.Create(Tr('ApiToken debe tener al menos 16 caracteres (o dejarse vacío).'));
    FAuditoriaApi := LIni.ReadBool(Seccion, 'AuditoriaApi', False);
    FSoloLectura := LIni.ReadBool(Seccion, 'SoloLectura', False);
    FMcpTiempoMaximoSeg := LeerEntero(LIni, 'McpTiempoMaximoSeg', 0, 3600, 60);
    FMcpMaxCaracteres := LeerEntero(LIni, 'McpMaxCaracteres', 0, 2000000, 0);
    FLectoresParalelos := LeerEntero(LIni, 'LectoresParalelos', 1, 8, 1);
    FLecturaPlazoSeg := LeerEntero(LIni, 'LecturaPlazoSeg', 0, 600, 0);
    FMcpHerramientas := LowerCase(Trim(LIni.ReadString(Seccion, 'McpHerramientas', 'esenciales')));
    if (FMcpHerramientas <> 'todas') and (FMcpHerramientas <> 'esenciales') then
      raise EConfiguracionInvalida.Create(TrF('El valor de McpHerramientas debe ser todas o esenciales (valor leído: %s).',
        [FMcpHerramientas]));
    FBuzonTokens := LIni.ReadBool(Seccion, 'BuzonTokens', True);
    FComprobacionTrabajos := Trim(LIni.ReadString(Seccion, 'ComprobacionTrabajos', ''));
    FTuGuguelCarpeta := Trim(LIni.ReadString(Seccion, 'TuGuguelCarpeta', ''));
    if FTuGuguelCarpeta <> '' then
      FTuGuguelCarpeta := ResolverRuta(LCarpeta, FTuGuguelCarpeta);
    FPastreeActivo := LIni.ReadBool(Seccion, 'PastreeActivo', False);
    FPastreeExe := Trim(LIni.ReadString(Seccion, 'PastreeExe', ''));
    FPastreeTrabajos := Trim(LIni.ReadString(Seccion, 'PastreeTrabajos', ''));
    FPastreeTiempoMaxSeg := LeerEntero(LIni, 'PastreeTiempoMaxSeg', 10, 900, 120);
    FPastreeVivoMin := LeerEntero(LIni, 'PastreeVivoMin', 0, 120, 10);
    FAtlasActivo := LIni.ReadBool(Seccion, 'AtlasActivo', False);
    FAtlasExe := Trim(LIni.ReadString(Seccion, 'AtlasExe', ''));
    FAtlasTrabajos := Trim(LIni.ReadString(Seccion, 'AtlasTrabajos', ''));
    FAtlasTiempoMaxSeg := LeerEntero(LIni, 'AtlasTiempoMaxSeg', 10, 1800, 300);
    FComprobacionMinutosMax := LeerEntero(LIni, 'ComprobacionMinutosMax', 1, 240, 20);
    FComprobacionEnfriamientoSeg := LeerEntero(LIni, 'ComprobacionEnfriamientoSeg', 0, 3600, 60);
    FComprobacionNocturna := Trim(LIni.ReadString(Seccion, 'ComprobacionNocturna', ''));
    FCopiaDiariaCarpeta := Trim(LIni.ReadString(Seccion, 'CopiaDiariaCarpeta', ''));
    if FCopiaDiariaCarpeta <> '' then
      FCopiaDiariaCarpeta := ResolverRuta(LCarpeta, FCopiaDiariaCarpeta);
    FProyectosWebCarpeta := Trim(LIni.ReadString(Seccion, 'ProyectosWebCarpeta', ''));
    if FProyectosWebCarpeta <> '' then
      FProyectosWebCarpeta := ResolverRuta(LCarpeta, FProyectosWebCarpeta);
    FCopiaDiariaDias := LeerEntero(LIni, 'CopiaDiariaDias', 1, 365, 14);
    FScriptsDesdeWeb := LIni.ReadBool(Seccion, 'ScriptsDesdeWeb', False);
    FPythonExe := Trim(LIni.ReadString(Seccion, 'PythonExe', ''));
    if FPythonExe <> '' then
      FPythonExe := ResolverRuta(LCarpeta, FPythonExe);
    FResumenesDocumentos := LIni.ReadBool(Seccion, 'ResumenesDocumentos', False);
    FResumenesPorTramos := LIni.ReadBool(Seccion, 'ResumenesPorTramos', False);
    FResumenesMaxTramos := LeerEntero(LIni, 'ResumenesMaxTramos', 2, 30, 8);
    FResumenesTamanoTramo := LeerEntero(LIni, 'ResumenesTamanoTramo', 500, 10000, 2500);
    FResumenesMaxCaracteres := LeerEntero(LIni, 'ResumenesMaxCaracteres', 200, 2000, 400);
    FResumenesRafaga := LeerEntero(LIni, 'ResumenesRafaga', 0, 1000000, 0);
    FHallazgosAlIndexar := LIni.ReadBool(Seccion, 'HallazgosAlIndexar', False);
    FHallazgosIAMaxUnidades := LeerEntero(LIni, 'HallazgosIAMaxUnidades', 1, 500, 25);
    FHallazgosIAMaxCaracteres := LeerEntero(LIni, 'HallazgosIAMaxCaracteres', 2000, 100000, 20000);
    FDecisionActiva := LIni.ReadBool(Seccion, 'DecisionActiva', False);
    FDecisionModelo := Trim(LIni.ReadString(Seccion, 'DecisionModelo', 'd1:3b'));
    if FDecisionModelo = '' then
      FDecisionModelo := 'd1:3b';
    FDecisionConfianzaMinima := LeerEntero(LIni, 'DecisionConfianzaMinima', 0, 100, 55);
    FResumenesDescansoSeg := LeerEntero(LIni, 'ResumenesDescansoSeg', 1, 3600, 30);
    FEmbeddingsRafaga := LeerEntero(LIni, 'EmbeddingsRafaga', 0, 1000000, 0);
    FEmbeddingsDescansoSeg := LeerEntero(LIni, 'EmbeddingsDescansoSeg', 1, 3600, 30);
    FMcpRegistro := LIni.ReadBool(Seccion, 'McpRegistro', False);
    FMcpRegistroDias := LeerEntero(LIni, 'McpRegistroDias', 1, 3650, 30);
    FMcpRegistroMaxCaracteres := LeerEntero(LIni, 'McpRegistroMaxCaracteres', 200, 1000000, 20000);
    // 1 por defecto: con 2, la segunda petición llegaba a una Ollama que atiende de una en una y su espera en la cola
    // contaba contra el tiempo de respuesta («no respondió en 120 s»). Subir solo si Ollama tiene paralelismo real.
    FOllamaSimultaneas := LeerEntero(LIni, 'OllamaSimultaneas', 1, 8, 1);
    FPresupuestoFaseSegundos := LeerEntero(LIni, 'PresupuestoFaseSegundos', 0, 86400, 3600);
    FProfundidadMaxima := LeerEntero(LIni, 'ProfundidadMaxima', 0, 64, 0);
    FPermitirEjecucion := LIni.ReadBool(Seccion, 'PermitirEjecucion', False);
    FTema := LowerCase(Trim(LIni.ReadString(Seccion, 'Tema', 'auto')));
    if (FTema <> 'auto') and (FTema <> 'claro') and (FTema <> 'oscuro') then
      raise EConfiguracionInvalida.Create(TrF('El valor de Tema debe ser auto, claro u oscuro (valor leído: %s).', [FTema]));
    FIdioma := LowerCase(Trim(LIni.ReadString(Seccion, 'Idioma', TIdioma.Base)));
    if not TIdioma.ValorClaveValido(FIdioma) then
      raise EConfiguracionInvalida.Create(TrF('El valor de Idioma debe ser auto o un código de dos o tres letras ' +
        'minúsculas, como es o en (valor leído: %s).', [FIdioma]));
    FModulos := LowerCase(Trim(LIni.ReadString(Seccion, 'Modulos', TModulos.Todos)));
    if TModulos.ErrorConfiguracion(FModulos) <> '' then
      raise EConfiguracionInvalida.Create(TModulos.ErrorConfiguracion(FModulos));
    FGuguPuerto := LeerEntero(LIni, 'GuguPuerto', 0, 65535, 0);
    FGuguMensajes := LIni.ReadBool(Seccion, 'GuguMensajes', False);
    FParejasConexion := LIni.ReadBool(Seccion, 'ParejasConexion', False);
    FExtensionIde := LIni.ReadBool(Seccion, 'ExtensionIde', False);
    FRdcManagerXExe := Trim(LIni.ReadString(Seccion, 'RdcManagerXExe', ''));
    if FRdcManagerXExe <> '' then
      FRdcManagerXExe := ResolverRuta(LCarpeta, FRdcManagerXExe);
    FGuguLlm := LIni.ReadBool(Seccion, 'GuguLlm', False);
    FGuguLlmClaveEnMcp := LIni.ReadBool(Seccion, 'GuguLlmClaveEnMcp', False);
    FGuguLlmCifrado := LIni.ReadBool(Seccion, 'GuguLlmCifrado', False);
    FCarpetaRecepcion := Trim(LIni.ReadString(Seccion, 'CarpetaRecepcion', ''));
    if (FCarpetaRecepcion <> '') and not TPath.IsPathRooted(FCarpetaRecepcion) then
      raise EConfiguracionInvalida.Create(TrF('CarpetaRecepcion debe ser una ruta completa (valor leído: %s).', [FCarpetaRecepcion]));
    FTareasAutomaticas := LIni.ReadBool(Seccion, 'TareasAutomaticas', False);
    FTareasGugu := TListas.Partir(LIni.ReadString(Seccion, 'TareasGugu', ''));
    FReposGugu := ParsearRepos(LIni.ReadString(Seccion, 'ReposGugu', ''));
    if (FGuguPuerto = FPuerto) and (FGuguPuerto <> 0) then
      raise EConfiguracionInvalida.Create(Tr('GuguPuerto debe ser distinto de Puerto.'));
    FNombreGugu := Trim(LIni.ReadString(Seccion, 'NombreGugu', GetEnvironmentVariable('COMPUTERNAME')));
    if FNombreGugu = '' then
      FNombreGugu := 'miguguel';
    FNombreGugu := LowerCase(FNombreGugu);
    if (Length(FNombreGugu) > 40) or (not TRegEx.IsMatch(FNombreGugu, '^[a-z0-9_.\-]+$')) then
      raise EConfiguracionInvalida.Create(TrF('NombreGugu solo admite letras sin acento, números, guion, punto y guion bajo, hasta 40 caracteres (valor leído: %s).', [FNombreGugu]));
    FVigilanciaEsperaSegundos := LeerEntero(LIni, 'VigilanciaEsperaSegundos', 1, 300, 5);
    FOllamaTiempoChatSegundos := LeerEntero(LIni, 'OllamaTiempoChatSegundos', 30, 7200, 600);
    FOllamaContextoChat := LeerEntero(LIni, 'OllamaContextoChat', 2048, 131072, 16384);
    FEvaluacionTiempoSegundos := LeerEntero(LIni, 'EvaluacionTiempoSegundos', 60, 14400, 3600);
    FMcpAuditoriaDias := LeerEntero(LIni, 'McpAuditoriaDias', 1, 3650, 90);
    FBitacoraDias := LeerEntero(LIni, 'BitacoraDias', 1, 3650, 90);
    FEncargosTrabajos := Trim(LIni.ReadString(Seccion, 'EncargosTrabajos', ''));
    FEncargosDias := LeerEntero(LIni, 'EncargosDias', 1, 3650, 365);
    FEncargosFotosDias := LeerEntero(LIni, 'EncargosFotosDias', 0, 365, 0);
    FPreciosTokens := Trim(LIni.ReadString(Seccion, 'PreciosTokens', ''));
    if not TTokens.LeerPrecios(FPreciosTokens, LPrecios, LMalPrecio) then
      raise EConfiguracionInvalida.Create(TrF('PreciosTokens: cada entrada es modelo=entrada/caché 5 min/caché 1 h/lectura de ' +
        'caché/salida, con punto decimal (entrada: %s).', [LMalPrecio]));
    FEditorComando := Trim(LIni.ReadString(Seccion, 'EditorComando', ''));
    FConsultaLentaMs := LeerEntero(LIni, 'ConsultaLentaMs', 50, 600000, ConsultaLentaMsDefecto);
  finally
    LIni.Free;
  end;
end;

class function TConfiguracion.LeerEntero(AIni: TMemIniFile; const AClave: string;
  AMinimo, AMaximo, APorDefecto: Integer): Integer;
begin
  Result := AIni.ReadInteger(Seccion, AClave, APorDefecto);
  if (Result < AMinimo) or (Result > AMaximo) then
    raise EConfiguracionInvalida.Create(TrF(
      'El valor de %s debe estar entre %d y %d (valor leído: %d).',
      [AClave, AMinimo, AMaximo, Result]));
end;

class function TConfiguracion.ResolverRuta(const ACarpetaIni, ARuta: string): string;
begin
  if TPath.IsPathRooted(ARuta) then
    Result := ARuta
  else
    Result := TPath.Combine(ACarpetaIni, ARuta);
  Result := TPath.GetFullPath(Result);
end;

function TConfiguracion.TamanoMaximoBytes: Int64;
begin
  Result := Int64(FTamanoMaximoMB) * 1024 * 1024;
end;

function TConfiguracion.TrabajoAutorizadoParaPastree(const ATrabajo: string): Boolean;
var
  LNombre: string;
begin
  Result := False;
  for LNombre in FPastreeTrabajos.Split([',']) do
    if (Trim(LNombre) <> '') and SameText(Trim(LNombre), ATrabajo) then
      Exit(True);
end;

function TConfiguracion.TrabajoAutorizadoParaComprobar(const ATrabajo: string): Boolean;
var
  LNombre: string;
begin
  Result := False;
  for LNombre in FComprobacionTrabajos.Split([',']) do
    if (Trim(LNombre) <> '') and SameText(Trim(LNombre), ATrabajo) then
      Exit(True);
end;

end.
