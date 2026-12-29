// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.ClavesIni;

// Las claves de MiGuguel.ini con su tipo, rango, opciones y valor por defecto. La pantalla de Estado genera el
// formulario desde aquí y valida lo que llega antes de escribir el archivo. Funciones puras: no tocan disco.

interface

type
  TTipoClave = (tcEntero, tcBooleano, tcTexto, tcSecreto);

  TClaveIni = record
    Nombre: string;
    Grupo: string;
    Tipo: TTipoClave;
    Minimo: Int64;
    Maximo: Int64;
    Defecto: string;
    /// <summary>Valores permitidos separados por «;» (vacío: cualquier texto).</summary>
    Opciones: string;
    Ayuda: string;
  end;

  TClavesIni = class sealed
  public
    /// <summary>Todas las claves de MiGuguel.ini, agrupadas por grupo.</summary>
    class function Todas: TArray<TClaveIni>; static;
    /// <summary>Busca una clave por su nombre (sin distinguir mayúsculas).</summary>
    class function Buscar(const ANombre: string; out AClave: TClaveIni): Boolean; static;
    /// <summary>True si el valor vale para la clave. Si no vale, AMotivo dice por qué.</summary>
    class function Valido(const AClave: TClaveIni; const AValor: string; out AMotivo: string): Boolean; static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

function Entero(const ANombre, AGrupo, ADefecto: string; AMinimo, AMaximo: Int64; const AAyuda: string): TClaveIni;
begin
  Result := Default(TClaveIni);
  Result.Nombre := ANombre;
  Result.Grupo := AGrupo;
  Result.Tipo := tcEntero;
  Result.Minimo := AMinimo;
  Result.Maximo := AMaximo;
  Result.Defecto := ADefecto;
  Result.Ayuda := AAyuda;
end;

function Booleano(const ANombre, AGrupo, ADefecto, AAyuda: string): TClaveIni;
begin
  Result := Default(TClaveIni);
  Result.Nombre := ANombre;
  Result.Grupo := AGrupo;
  Result.Tipo := tcBooleano;
  Result.Defecto := ADefecto;
  Result.Ayuda := AAyuda;
end;

function Texto(const ANombre, AGrupo, ADefecto, AOpciones, AAyuda: string): TClaveIni;
begin
  Result := Default(TClaveIni);
  Result.Nombre := ANombre;
  Result.Grupo := AGrupo;
  Result.Tipo := tcTexto;
  Result.Defecto := ADefecto;
  Result.Opciones := AOpciones;
  Result.Ayuda := AAyuda;
end;

function Secreto(const ANombre, AGrupo, AAyuda: string): TClaveIni;
begin
  Result := Default(TClaveIni);
  Result.Nombre := ANombre;
  Result.Grupo := AGrupo;
  Result.Tipo := tcSecreto;
  Result.Ayuda := AAyuda;
end;

class function TClavesIni.Todas: TArray<TClaveIni>;
var
  Servidor, Copias, Indice, Semantica, Resumenes, Rafagas, Coordinacion, Tareas, GuguLlm, Seguridad, Mcp, Comprobaciones,
    Pastree, Atlas, Diagnostico: string;
begin
  // Los nombres de los grupos se leen en el idioma del hilo: el formulario de Estado solo los usa para agrupar.
  Servidor := Tr('Servidor');
  Indice := Tr('Índice');
  Copias := Tr('Copia diaria');
  Semantica := Tr('Búsqueda semántica (Ollama o MakerAI)');
  Resumenes := Tr('Resúmenes y entidades');
  Rafagas := Tr('Ráfagas del modelo');
  Coordinacion := Tr('Coordinación y parejas');
  Tareas := Tr('Tareas entre parejas');
  GuguLlm := Tr('GuGu-LLM (sobres entre modelos)');
  Seguridad := Tr('Seguridad y API');
  Mcp := Tr('Servidor MCP');
  Comprobaciones := Tr('Comprobaciones');
  Pastree := Tr('pastree (índice semántico de Delphi, opcional)');
  Atlas := Tr('Atlas (linter de Delphi, opcional)');
  Diagnostico := Tr('Diagnóstico');
  Result := TArray<TClaveIni>.Create(
    Entero('Puerto', Servidor, '8080', 1, 65535,
      Tr('Puerto del servidor en 127.0.0.1. Hace falta reiniciar.')),
    Booleano('Bandeja', Servidor, '1',
      Tr('1: icono en la bandeja del sistema. 0: modo consola, se detiene con Intro.')),
    Texto('Tema', Servidor, 'auto', 'auto;claro;oscuro', Tr('Tema visual de las páginas.')),
    Texto('Idioma', Servidor, 'es', '',
      Tr('Idioma de las páginas y los textos: es, en (o el de otro catálogo de idioma\) o auto, que sigue al ' +
          'navegador. Hace falta reiniciar.')),

    Texto('CopiaDiariaCarpeta', Copias, '', '',
      Tr('Carpeta donde se guarda cada día un zip con lo que no se puede rehacer: encargos, bitácora, decisiones, notas, ' +
          'recetas... Mejor en otro disco. No va cifrado. Vacía: apagada. Hace falta reiniciar.')),
    Entero('CopiaDiariaDias', Copias, '14', 1, 365,
      Tr('Días de los que se conserva la copia diaria. Además queda una de cada mes, hasta 12. Hace falta reiniciar.')),

    Texto('ProyectosWebCarpeta', Indice, '', '',
      Tr('Carpeta donde se guardan los proyectos que traes de GitHub desde «Buscar proyectos Pascal». Mejor fuera de ' +
          'las carpetas ya indexadas. Vacía: apagado, y no se pregunta nada a GitHub. Hace falta reiniciar.')),
    Texto('RutaBaseDatos', Indice, 'datos\miguguel.db', '', Tr('Dónde guarda el índice. Hace falta reiniciar.')),
    Entero('MaxTrabajosSimultaneos', Indice, '2', 0, 16,
      Tr('Trabajos que se indexan a la vez. 0: la mitad de los núcleos (entre 1 y 8).')),
    Entero('TamanoMaximoMB', Indice, '2', 1, 1024, Tr('Tamaño máximo de un archivo que se indexa, en MB.')),
    Entero('LectoresParalelos', Indice, '1', 1, 8,
      Tr('Cuántas lecturas de la base pueden ir a la vez. Con 1 van en fila; con 4, una página lenta no para a las ' +
          'demás. Hace falta reiniciar.')),
    Entero('LecturaPlazoSeg', Indice, '0', 0, 600,
      Tr('Segundos que espera una lectura por una conexión libre antes de responder «base ocupada». 0: espera lo que ' +
          'haga falta. Hace falta reiniciar.')),
    Texto('Exclusiones', Indice, '__history,__recovery,Win32,Win64,.git,.svn,node_modules,_Archivados', '',
      Tr('Carpetas o archivos que se ignoran. Admite * y ?.')),
    Texto('RutaSQLite', Indice, 'sqlite3.dll', '', Tr('La DLL de SQLite que se usa.')),
    Entero('ProfundidadMaxima', Indice, '0', 0, 64,
      Tr('Niveles de carpetas que se recorren bajo la raíz de un trabajo. 0: sin límite.')),
    Entero('VigilanciaEsperaSegundos', Indice, '5', 1, 300,
      Tr('Segundos sin cambios en una carpeta vigilada antes de reindexarla.')),
    Texto('Modulos', Indice, 'todos', '', Tr('Grupos de funciones activos: todos, basico o una lista separada por ' +
        'comas.')),

    Booleano('SemanticaActiva', Semantica, '0', Tr('1 activa la búsqueda semántica.')),
    Texto('OllamaUrl', Semantica, 'http://localhost:11434', '', Tr('Dirección de Ollama.')),
    Texto('OllamaModelo', Semantica, 'nomic-embed-text', '', Tr('Modelo de Ollama que genera los vectores.')),
    Texto('OllamaModeloChat', Semantica, 'llama3.2', '', Tr('Modelo de chat de Ollama.')),
    Entero('OllamaSimultaneas', Semantica, '1', 1, 8,
      Tr('Llamadas simultáneas a Ollama. Súbelo solo si tu Ollama atiende varias a la vez.')),
    Entero('OllamaTiempoChatSegundos', Semantica, '600', 30, 7200,
      Tr('Segundos que se espera una respuesta del chat antes de dar error.')),
    Entero('EvaluacionTiempoSegundos', Semantica, '3600', 60, 14400,
      Tr('Segundos que se espera cada respuesta de un modelo al evaluar modelos. Es alto a propósito: cambiar de ' +
          'modelo tarda.')),
    Entero('OllamaContextoChat', Semantica, '16384', 2048, 131072,
      Tr('Tokens de contexto que se piden a Ollama en cada llamada de chat (num_ctx). Ollama usa 4096 si no se dice ' +
          'nada, y un modelo que razona agota eso y devuelve la respuesta vacía.')),
    Texto('ProveedorChat', Semantica, 'ollama', 'ollama;makerai',
      Tr('Proveedor del chat: ollama (nativo) o makerai.')),
    Texto('MakerAiDriver', Semantica, '', 'lmstudio;ollama;openai;claude;gemini;groq;mistral;deepseek;generic',
      Tr('Driver de MakerAI. Obligatorio con ProveedorChat=makerai.')),
    Texto('MakerAiUrl', Semantica, '', '', Tr('Dirección del servidor del driver. Vacía: la del driver.')),
    Texto('MakerAiModeloChat', Semantica, '', '', Tr('Modelo de chat con MakerAI. Obligatorio con ' +
        'ProveedorChat=makerai.')),

    Booleano('ResumenesActivos', Resumenes, '0',
      Tr('Resume cada unidad al indexar con el modelo de chat. Exige SemanticaActiva=1.')),
    Booleano('EntidadesActivas', Resumenes, '0',
      Tr('Extrae entidades de los documentos md, txt y docx. Exige SemanticaActiva=1.')),
    Booleano('ResumenesDocumentos', Resumenes, '0',
      Tr('Resume también los documentos (md, rst, txt) con su propio prompt.')),
    Booleano('ResumenesPorTramos', Resumenes, '0',
      Tr('Resume las unidades largas por tramos (un resumen por tramo y luego uno final). Más llamadas al modelo.')),
    Entero('ResumenesMaxTramos', Resumenes, '8', 2, 30,
      Tr('Tramos como mucho por unidad al resumir por tramos. Lo que pase de ahí no se resume.')),
    Entero('ResumenesTamanoTramo', Resumenes, '2500', 500, 10000,
      Tr('Caracteres de código de cada tramo al resumir por tramos.')),
    Entero('ResumenesMaxCaracteres', Resumenes, '400', 200, 2000,
      Tr('Longitud máxima de cada resumen de unidad o de carpeta. Un resumen más largo se corta menos, pero ocupa ' +
          'más en la búsqueda.')),

    Booleano('HallazgosAlIndexar', Resumenes, '0',
      Tr('Al terminar de indexar, actualiza el índice de hallazgos por unidad con los detectores estáticos (sin IA).')),
    Entero('HallazgosIAMaxUnidades', Resumenes, '25', 1, 500,
      Tr('Unidades como máximo que revisa el modelo en cada pasada del índice de hallazgos (analizar_hallazgos ' +
          'modo=ia).')),
    Entero('HallazgosIAMaxCaracteres', Resumenes, '20000', 2000, 100000,
      Tr('Tamaño máximo de una unidad que se manda al modelo en el índice de hallazgos; las más grandes se omiten.')),
    Booleano('DecisionActiva', Resumenes, '0',
      Tr('Permite usar un modelo de decisión de Ollama para clasificar los hallazgos por tipo. Exige ' +
          'SemanticaActiva=1.')),
    Texto('DecisionModelo', Resumenes, 'd1:3b', '',
      Tr('Modelo de decisión de Ollama (d1:3b, tev1...). No es un modelo de chat: elige entre opciones cerradas.')),
    Entero('DecisionConfianzaMinima', Resumenes, '55', 0, 100,
      Tr('Confianza, en porcentaje, por debajo de la cual una clasificación se marca como dudosa.')),

    Entero('ResumenesRafaga', Rafagas, '0', 0, 1000000,
      Tr('Llamadas seguidas del chat (resúmenes y entidades) antes de descansar. 0: sin ráfagas.')),
    Entero('ResumenesDescansoSeg', Rafagas, '30', 1, 3600, Tr('Segundos de descanso entre ráfagas del chat.')),
    Entero('EmbeddingsRafaga', Rafagas, '0', 0, 1000000,
      Tr('Fragmentos seguidos antes de descansar al generar embeddings. 0: sin ráfagas.')),
    Entero('EmbeddingsDescansoSeg', Rafagas, '30', 1, 3600, Tr('Segundos de descanso entre ráfagas de embeddings.')),

    Booleano('BuzonTokens', Coordinacion, '1',
      Tr('1: registrar_sesion da un token y nadie más puede enviar como tú ni leer tu buzón.')),
    Texto('NombreGugu', Coordinacion, '', '', Tr('Nombre de este ordenador para las parejas. Vacío: el del equipo.')),
    Entero('GuguPuerto', Coordinacion, '0', 0, 65535,
      Tr('Puerto de las parejas en la red local. 0: apagado. Hace falta reiniciar.')),
    Booleano('GuguMensajes', Coordinacion, '0', Tr('1 acepta mensajes de las parejas en el buzón local.')),
    Booleano('ParejasConexion', Coordinacion, '0',
      Tr('1 pone en Parejas botones para abrir el escritorio remoto o una consola SSH de la otra máquina.')),
    Texto('RdcManagerXExe', Coordinacion, '', '',
      Tr('Ruta de RDCManagerX.exe, para abrir en él la lista de parejas. No viene con MiGuguel. Requiere ParejasConexion=1.')),
    Texto('ReposGugu', Coordinacion, '', '', Tr('Repositorios que compartes, como nombre=ruta separados por «;».')),

    Booleano('PermitirEjecucion', Tareas, '0', Tr('1 permite ejecutar tareas que pidan las parejas.')),
    Texto('CarpetaRecepcion', Tareas, '', '', Tr('Carpeta donde llegan los repositorios que te envían.')),
    Texto('TareasGugu', Tareas, '', '',
      Tr('Tareas que las parejas pueden pedirte, separadas por comas. Requiere PermitirEjecucion=1.')),
    Booleano('TareasAutomaticas', Tareas, '0',
      Tr('1: las tareas de las parejas se ejecutan sin aprobación. 0: quedan pendientes en /tareas.')),
    Texto('EditorComando', Tareas, '', '', Tr('Plantilla para «Abrir en el IDE», con {archivo} y {linea}.')),
    Booleano('ExtensionIde', Tareas, '0',
      Tr('1 atiende a la extensión de Delphi: una ventana con lo que se sabe de la unidad abierta, y abrir en la línea exacta.')),

    Booleano('GuguLlm', GuguLlm, '0',
      Tr('1 activa los sobres firmados de GuGu-LLM (nivel 1: firmados, sin cifrar). Necesita el grupo gugullm.')),
    Booleano('GuguLlmCifrado', GuguLlm, '0',
      Tr('1 cifra los sobres de GuGu-LLM con AES-256-GCM (nivel 2) y acepta los cifrados. Las dos partes tienen que ' +
          'tenerlo.')),
    Booleano('GuguLlmClaveEnMcp', GuguLlm, '0',
      Tr('1 deja que las herramientas MCP muestren la clave de una sesión y se unan con ella. Con 0 la clave solo la ' +
          've una persona en el panel.')),

    Secreto('ApiToken', Seguridad,
      Tr('Token que deben enviar las peticiones a /api (cabecera X-Api-Token). Vacío: sin comprobación. Mínimo 16 ' +
          'caracteres.')),
    Booleano('SoloLectura', Seguridad, '0',
      Tr('1: se rechazan las peticiones que cambian algo (web, emparejamiento, herramientas MCP que escriben).')),
    Booleano('AuditoriaApi', Seguridad, '0', Tr('1 anota cada petición a /api en el registro (sin token ni cuerpo).')),

    Texto('McpHerramientas', Mcp, 'esenciales', 'esenciales;todas',
      Tr('Qué herramientas se anuncian a los clientes MCP: solo las esenciales (el resto se ejecuta con la herramienta ' +
          'usar), o todas.')),
    Entero('McpTiempoMaximoSeg', Mcp, '60', 0, 3600,
      Tr('Segundos que puede tardar una herramienta MCP antes de responder con error. 0: sin límite.')),
    Entero('McpMaxCaracteres', Mcp, '0', 0, 2000000,
      Tr('Caracteres como mucho por respuesta de una herramienta MCP; lo que pasa se recorta con un aviso. 0: sin ' +
          'tope. Recomendado: 25000.')),
    Booleano('McpRegistro', Mcp, '0',
      Tr('1 guarda cada mensaje MCP y su respuesta en datos\mcp. Puede incluir código. Hace falta reiniciar.')),
    Entero('McpRegistroDias', Mcp, '30', 1, 3650, Tr('Días que se conservan los archivos del registro MCP.')),
    Entero('McpAuditoriaDias', Mcp, '90', 1, 3650,
      Tr('Días que se conserva la auditoría de las llamadas al MCP (siempre activa; no se puede apagar).')),
    Entero('BitacoraDias', Mcp, '90', 1, 3650,
      Tr('Días que se conserva la bitácora de lo que hacen los agentes (registrar_accion y el hook de Claude Code); lo ' +
          'anterior se borra solo.')),
    Texto('EncargosTrabajos', Mcp, '', '',
      Tr('Trabajos en los que se guarda lo que pides a los agentes, lo que contestan y los archivos que cambian, para verlo ' +
          'en /encargos (separados por comas). Vacío: no se guarda nada.')),
    Entero('EncargosDias', Mcp, '365', 1, 3650,
      Tr('Días que se conservan los encargos a los agentes; lo anterior se borra solo.')),
    Entero('EncargosFotosDias', Mcp, '0', 0, 365,
      Tr('Días que se guarda el contenido de los archivos de antes y de después de cada encargo, para ver qué pasaría si se ' +
          'deshace. Va sin cifrar en una carpeta junto a la base. 0: no se guarda. Hace falta reiniciar.')),
    Texto('PreciosTokens', Mcp, '', '',
      Tr('Precios para estimar lo que cuesta cada encargo, en dólares por millón de tokens: ' +
          'modelo=entrada/caché 5 min/caché 1 h/lectura de caché/salida, separados por comas y con punto decimal. Por ejemplo ' +
          'claude-opus-5-6=4/5/8/0.20/20. Vacía: solo se ven los tokens.')),
    Entero('McpRegistroMaxCaracteres', Mcp, '20000', 200, 1000000,
      Tr('Caracteres que se guardan de cada mensaje y de cada respuesta.')),

    Texto('ComprobacionNocturna', Comprobaciones, '', '',
      Tr('Hora HH:MM (por ejemplo 02:00) para lanzar una comprobación al día. Vacía: apagada.')),
    Texto('TuGuguelCarpeta', Comprobaciones, '', '',
      Tr('Carpeta donde TuGuguel crea los proyectos. Vacía: E:\proyectos-tuguguel. Una ruta relativa se toma desde ' +
          'la carpeta del .ini.')),
    Booleano('PastreeActivo', Pastree, '0',
      Tr('1 permite las herramientas pastree_* (referencias, renombrado e impacto por identidad de símbolo). Hace ' +
          'falta PastreeExe y PastreeTrabajos.')),
    Texto('PastreeExe', Pastree, '', '',
      Tr('Ruta de pastree-mcp.exe. No viene con MiGuguel: se compila aparte desde el repositorio de pastree-mcp (ver ' +
          'docs\MANUAL_IA_AVANZADO.md).')),
    Texto('PastreeTrabajos', Pastree, '', '',
      Tr('Trabajos en los que las herramientas pastree_* pueden analizar el proyecto (separados por comas).')),
    Entero('PastreeTiempoMaxSeg', Pastree, '120', 10, 900,
      Tr('Segundos máximos de una llamada a pastree; pasado el tiempo se corta el proceso.')),
    Entero('PastreeVivoMin', Pastree, '10', 0, 120,
      Tr('Minutos que pastree sigue abierto sin uso para responder deprisa la siguiente vez (unos 200 MB cada uno). ' +
          '0: uno por llamada.')),
    Booleano('AtlasActivo', Atlas, '0',
      Tr('1 permite la herramienta atlas_revisar (reglas del linter de Atlas que acertaron sobre MiGuguel). Hace ' +
          'falta AtlasExe y AtlasTrabajos.')),
    Texto('AtlasExe', Atlas, '', '',
      Tr('Ruta de AtlasServer.exe. No viene con MiGuguel: se compila aparte desde el repositorio de Atlas IDE Expert ' +
          '(ver docs\MANUAL_IA_AVANZADO.md).')),
    Texto('AtlasTrabajos', Atlas, '', '',
      Tr('Trabajos en los que atlas_revisar puede analizar el proyecto (separados por comas).')),
    Entero('AtlasTiempoMaxSeg', Atlas, '300', 10, 1800,
      Tr('Segundos máximos de una llamada a Atlas; pasado el tiempo se corta el proceso. El proyecto entero de ' +
          'MiGuguel tarda unos 3 minutos.')),
    Texto('ComprobacionTrabajos', Comprobaciones, '', '',
      Tr('Trabajos en los que las herramientas MCP pueden lanzar comprobar-todo.ps1 (separados por comas).')),
    Entero('ComprobacionMinutosMax', Comprobaciones, '20', 1, 240, Tr('Minutos máximos de una comprobación.')),
    Entero('ComprobacionEnfriamientoSeg', Comprobaciones, '60', 0, 3600,
      Tr('Segundos desde que acaba una comprobación hasta poder lanzar otra del mismo trabajo.')),
    Booleano('ScriptsDesdeWeb', Comprobaciones, '0',
      Tr('1 deja lanzar scripts de la lista cerrada desde la página Comprobaciones, en los trabajos de ' +
          'ComprobacionTrabajos, y poner o quitar los hooks de los agentes desde Registrar agentes.')),
    Texto('PythonExe', Comprobaciones, '', '',
      Tr('Ruta de python.exe para los scripts de Python (generar_libro). Vacía: el que encuentre el servidor en su ' +
          'PATH.')),

    Booleano('Trazado', Diagnostico, '1', Tr('1 escribe en el log los pasos lentos y los estancamientos del cerrojo.')),
    Entero('PresupuestoFaseSegundos', Diagnostico, '3600', 0, 86400,
      Tr('Tiempo máximo esperado de una fase. Si se supera, el log avisa. 0: sin aviso.')),
    Entero('ConsultaLentaMs', Diagnostico, '1000', 50, 600000,
      Tr('Milisegundos a partir de los que una consulta se considera lenta.'))
  );
end;

class function TClavesIni.Buscar(const ANombre: string; out AClave: TClaveIni): Boolean;
var
  LClave: TClaveIni;
begin
  Result := False;
  for LClave in Todas do
    if SameText(LClave.Nombre, ANombre) then
    begin
      AClave := LClave;
      Exit(True);
    end;
end;

/// <summary>True si el texto es una hora HH:MM con horas de 00 a 23 y minutos de 00 a 59.</summary>
function EsHoraValida(const ATexto: string): Boolean;
var
  LHoras, LMinutos: Integer;
begin
  Result := (Length(ATexto) = 5) and (ATexto[3] = ':') and TryStrToInt(Copy(ATexto, 1, 2), LHoras) and
    TryStrToInt(Copy(ATexto, 4, 2), LMinutos) and (LHoras >= 0) and (LHoras <= 23) and (LMinutos >= 0) and
    (LMinutos <= 59);
end;

class function TClavesIni.Valido(const AClave: TClaveIni; const AValor: string; out AMotivo: string): Boolean;
var
  LNumero: Int64;
  LValor: string;
begin
  AMotivo := '';
  LValor := Trim(AValor);
  if (Pos(#13, AValor) > 0) or (Pos(#10, AValor) > 0) then
  begin
    AMotivo := Tr('no puede tener saltos de línea');
    Exit(False);
  end;
  case AClave.Tipo of
    tcEntero:
      begin
        if not TryStrToInt64(LValor, LNumero) then
        begin
          AMotivo := Tr('debe ser un número entero');
          Exit(False);
        end;
        if (LNumero < AClave.Minimo) or (LNumero > AClave.Maximo) then
        begin
          AMotivo := TrF('debe estar entre %d y %d', [AClave.Minimo, AClave.Maximo]);
          Exit(False);
        end;
      end;
    tcBooleano:
      if (LValor <> '0') and (LValor <> '1') then
      begin
        AMotivo := Tr('debe ser 0 o 1');
        Exit(False);
      end;
    tcTexto:
      begin
        if (AClave.Opciones <> '') and not MatchText(LValor, SplitString(AClave.Opciones, ';')) and (LValor <> '') then
        begin
          AMotivo := TrF('debe ser una de: %s', [ReplaceStr(AClave.Opciones, ';', ', ')]);
          Exit(False);
        end;
        if Length(LValor) > 1000 then
        begin
          AMotivo := Tr('es demasiado largo (máximo 1000 caracteres)');
          Exit(False);
        end;
        if SameText(AClave.Nombre, 'Idioma') and not TIdioma.ValorClaveValido(LValor) then
        begin
          AMotivo := Tr('debe ser auto o un código de dos o tres letras minúsculas, como es o en');
          Exit(False);
        end;
        if SameText(AClave.Nombre, 'ComprobacionNocturna') and (LValor <> '') and not EsHoraValida(LValor) then
        begin
          AMotivo := Tr('debe ser una hora HH:MM, por ejemplo 02:00');
          Exit(False);
        end;
      end;
    tcSecreto:
      // Vacío: no se cambia. Si se escribe, debe tener al menos 16 caracteres.
      if (LValor <> '') and (Length(LValor) < 16) then
      begin
        AMotivo := Tr('debe tener al menos 16 caracteres');
        Exit(False);
      end;
  end;
  Result := True;
end;

end.
