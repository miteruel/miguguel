// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.AsistenteConfig;

// Qué propone el asistente de configuración (/asistente) y por qué. Funciones puras: no leen disco ni red. Quien llama trae la
// situación (qué contesta Ollama, qué hay en MiGuguel.ini) y recibe las opciones de cada paso, con el valor recomendado.

interface

type
  /// <summary>Lo que se sabe de la IA local al preparar las opciones.</summary>
  TSituacionIa = record
    /// <summary>False: la persona no ha pedido mirar Ollama, y no se le ha preguntado.</summary>
    Preguntado: Boolean;
    Responde: Boolean;
    Modelos: TArray<string>;
    /// <summary>False si el chat va por MakerAI: su modelo se elige en Estado.</summary>
    ChatConOllama: Boolean;
  end;

  TOpcionAsistente = record
    Clave: string;
    Titulo: string;
    Que: string;
    PorQue: string;
    /// <summary>Lo que cuesta, o cuándo no conviene.</summary>
    Pega: string;
    Recomendado: string;
    /// <summary>Valores entre los que elegir, si es una lista.</summary>
    Valores: TArray<string>;
    /// <summary>Por qué no se puede activar ahora; vacío si se puede.</summary>
    Impedimento: string;
  end;

  /// <summary>Valor actual de una clave de MiGuguel.ini.</summary>
  TValorDeClave = reference to function(const AClave: string): string;

  TAsistenteConfig = class sealed
  public const
    PasoInicio = 1;
    PasoIa = 2;
    PasoMcp = 3;
    PasoAgentes = 4;
    PasoCuidado = 5;
    PasoRevision = 6;
  public
    /// <summary>Las únicas claves de MiGuguel.ini que el asistente puede cambiar.</summary>
    class function Claves: TArray<string>; static;
    class function Opciones(APaso: Integer; const ASituacion: TSituacionIa; const AActual: TValorDeClave): TArray<TOpcionAsistente>; static;
    /// <summary>False para lo que no sirve sin la búsqueda semántica si va a quedar apagada.</summary>
    class function TieneSentido(const AClave, AValor, ASemanticaFinal: string): Boolean; static;

    /// <summary>Modelo que Ollama ejecuta fuera del equipo: el texto saldría de él.</summary>
    class function EsDeNube(const AModelo: string): Boolean; static;
    class function EsDeVectores(const AModelo: string): Boolean; static;
    class function EsDeDecision(const AModelo: string): Boolean; static;
    /// <summary>El nombre instalado que corresponde a AModelo («llama3.2» es «llama3.2:latest»), o vacío.</summary>
    class function Instalado(const AModelo: string; const AModelos: TArray<string>): string; static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

type
  TFiltroModelo = reference to function(const AModelo: string): Boolean;

class function TAsistenteConfig.EsDeNube(const AModelo: string): Boolean;
begin
  Result := EndsText(':cloud', AModelo) or EndsText('-cloud', AModelo);
end;

class function TAsistenteConfig.EsDeVectores(const AModelo: string): Boolean;
begin
  Result := ContainsText(AModelo, 'embed') or StartsText('bge-', AModelo) or StartsText('all-minilm', AModelo);
end;

class function TAsistenteConfig.EsDeDecision(const AModelo: string): Boolean;
begin
  Result := StartsText('d1:', AModelo) or StartsText('tev1', AModelo) or StartsText('nimble', AModelo) or
    StartsText('strands', AModelo);
end;

class function TAsistenteConfig.Instalado(const AModelo: string; const AModelos: TArray<string>): string;
var
  LModelo: string;
begin
  Result := '';
  if AModelo <> '' then
    for LModelo in AModelos do
      if SameText(LModelo, AModelo) or SameText(LModelo, AModelo + ':latest') then
        Exit(LModelo);
end;

class function TAsistenteConfig.Claves: TArray<string>;
begin
  Result := ['SemanticaActiva', 'OllamaModelo', 'OllamaModeloChat', 'ResumenesActivos', 'EntidadesActivas', 'DecisionActiva',
    'DecisionModelo', 'HallazgosAlIndexar', 'McpHerramientas', 'McpMaxCaracteres', 'BuzonTokens', 'EncargosTrabajos',
    'EncargosFotosDias', 'ScriptsDesdeWeb', 'GuguLlm', 'McpRegistro'];
end;

class function TAsistenteConfig.TieneSentido(const AClave, AValor, ASemanticaFinal: string): Boolean;
begin
  Result := (ASemanticaFinal = '1') or (AValor <> '1') or
    not MatchText(AClave, ['ResumenesActivos', 'EntidadesActivas', 'DecisionActiva']);
end;

function Filtrar(const AModelos: TArray<string>; const AFiltro: TFiltroModelo): TArray<string>;
var
  LModelo: string;
begin
  Result := nil;
  for LModelo in AModelos do
    if not TAsistenteConfig.EsDeNube(LModelo) and AFiltro(LModelo) then
      Result := Result + [LModelo];
end;

/// <summary>El que ya está puesto si sirve; si no, el de fábrica; si no, el primero.</summary>
function Preferido(const AActual, AFabrica: string; const AModelos: TArray<string>): string;
begin
  // El nombre del .ini se deja como está: «llama3.2» y «llama3.2:latest» son el mismo, y no hay nada que cambiar.
  if TAsistenteConfig.Instalado(AActual, AModelos) <> '' then
    Exit(AActual);
  Result := TAsistenteConfig.Instalado(AFabrica, AModelos);
  if (Result = '') and (Length(AModelos) > 0) then
    Result := AModelos[0];
end;

function Opcion(const AClave, ATitulo, AQue, APorQue, APega, ARecomendado, AImpedimento: string): TOpcionAsistente;
begin
  Result := Default(TOpcionAsistente);
  Result.Clave := AClave;
  Result.Titulo := ATitulo;
  Result.Que := AQue;
  Result.PorQue := APorQue;
  Result.Pega := APega;
  Result.Recomendado := ARecomendado;
  Result.Impedimento := AImpedimento;
end;

function OpcionesIa(const ASituacion: TSituacionIa; const AActual: TValorDeClave): TArray<TOpcionAsistente>;
var
  LVectores, LChat, LDecision: TArray<string>;
  LSinOllama, LSinVectores, LSinChat, LSinDecision: string;
  LOpcion: TOpcionAsistente;
begin
  LVectores := Filtrar(ASituacion.Modelos, function(const AModelo: string): Boolean
    begin Result := TAsistenteConfig.EsDeVectores(AModelo); end);
  LChat := Filtrar(ASituacion.Modelos, function(const AModelo: string): Boolean
    begin Result := not TAsistenteConfig.EsDeVectores(AModelo) and not TAsistenteConfig.EsDeDecision(AModelo); end);
  LDecision := Filtrar(ASituacion.Modelos, function(const AModelo: string): Boolean
    begin Result := TAsistenteConfig.EsDeDecision(AModelo); end);

  LSinOllama := '';
  if not ASituacion.Preguntado then
    LSinOllama := Tr('Todavía no se ha mirado si tienes Ollama.')
  else if not ASituacion.Responde then
    LSinOllama := Tr('Ollama no responde.');
  LSinVectores := LSinOllama;
  if (LSinVectores = '') and (Length(LVectores) = 0) then
    LSinVectores := Tr('Falta un modelo de vectores en Ollama.');
  LSinChat := LSinVectores;
  if (LSinChat = '') and ASituacion.ChatConOllama and (Length(LChat) = 0) then
    LSinChat := Tr('Falta un modelo de chat en Ollama.');
  LSinDecision := LSinVectores;
  if (LSinDecision = '') and (Length(LDecision) = 0) then
    LSinDecision := Tr('No tienes ningún modelo de decisión en Ollama. Es prescindible.');

  Result := [Opcion('SemanticaActiva', Tr('Búsqueda por significado'),
    Tr('Encuentra código por lo que hace, aunque no uses sus mismas palabras. Es la llave de todo lo demás de este paso.'),
    Tr('Sin ella, MiGuguel no usa ningún modelo: ni resúmenes ni preguntas al código.'),
    Tr('El primer indexado tarda bastante más. Todo se calcula en tu Ollama.'), '1', LSinVectores)];

  LOpcion := Opcion('OllamaModelo', Tr('Modelo de vectores'),
    Tr('El que convierte cada trozo de código en números para poder compararlo.'),
    Tr('Se propone el que ya usas o, si no lo tienes, uno instalado.'),
    Tr('Si lo cambias, hay que volver a generar todos los vectores.'),
    Preferido(AActual('OllamaModelo'), 'nomic-embed-text', LVectores), LSinVectores);
  LOpcion.Valores := LVectores;
  Result := Result + [LOpcion];

  if ASituacion.ChatConOllama then
  begin
    LOpcion := Opcion('OllamaModeloChat', Tr('Modelo de chat'),
      Tr('El que redacta: responde a tus preguntas sobre el código y escribe los resúmenes.'),
      Tr('Solo salen modelos que se ejecutan en tu Ollama; los que Ollama manda a la nube no se proponen.'),
      Tr('Uno grande responde mejor y va más lento. Para compararlos con tu código está «Evaluar con modelos», en el visor.'),
      Preferido(AActual('OllamaModeloChat'), 'llama3.2', LChat), LSinChat);
    LOpcion.Valores := LChat;
    Result := Result + [LOpcion];
  end;

  Result := Result + [
    Opcion('ResumenesActivos', Tr('Resumen de cada unidad'),
      Tr('Al indexar, el modelo de chat escribe qué hace cada unidad y cada carpeta.'),
      Tr('Ayuda a entender un proyecto que no conoces y mejora la búsqueda por significado.'),
      Tr('Es lo más lento: una llamada al modelo por unidad la primera vez. En un proyecto grande sin GPU pueden ser horas; ' +
        'si es tu caso, déjalo para más adelante.'), '1', LSinChat),
    Opcion('EntidadesActivas', Tr('Personas y temas de los documentos'),
      Tr('Saca de los documentos md, txt y docx las personas, organizaciones y relaciones que nombran.'),
      Tr('Útil si tu proyecto tiene mucha documentación.'),
      Tr('Si apenas tienes documentos, no aporta nada. Cada uno es una llamada al modelo.'), '1', LSinChat),
    Opcion('DecisionActiva', Tr('Clasificar los hallazgos'),
      Tr('Un modelo pequeño ordena por tipo los avisos que MiGuguel encuentra en tu código.'),
      Tr('Es rápido y solo elige entre opciones cerradas.'),
      Tr('A veces se equivoca de tipo: marca como dudoso lo que no ve claro.'), '1', LSinDecision)];
  if LSinDecision = '' then
  begin
    LOpcion := Opcion('DecisionModelo', Tr('Modelo de decisión'), Tr('El que hace esa clasificación.'), '', '',
      Preferido(AActual('DecisionModelo'), 'd1:3b', LDecision), '');
    LOpcion.Valores := LDecision;
    Result := Result + [LOpcion];
  end;
  Result := Result + [Opcion('HallazgosAlIndexar', Tr('Buscar problemas al indexar'),
    Tr('Al terminar de indexar, apunta excepciones silenciadas, código comentado y llamadas dudosas.'),
    Tr('No usa ningún modelo: funciona aunque no tengas Ollama.'),
    Tr('Alarga un poco cada indexado. Son pistas para revisar, no errores seguros.'), '1', '')];
end;

function OpcionesMcp(const AActual: TValorDeClave): TArray<TOpcionAsistente>;
var
  LTope: string;
  LOpcion: TOpcionAsistente;
begin
  LTope := AActual('McpMaxCaracteres');
  if StrToIntDef(LTope, 0) = 0 then
    LTope := '25000';
  LOpcion := Opcion('McpHerramientas', Tr('Qué herramientas ve el agente'),
    Tr('Con «esenciales» ve una lista corta y puede llegar a las demás cuando le hagan falta. Con «todas», las ve todas desde el ' +
      'principio.'),
    Tr('Anunciarlas todas ocupa mucho sitio en cada conversación y, en las pruebas hechas, no dio más aciertos.'),
    Tr('Elige «todas» solo si tu agente no sabe usar catalogo y usar.'), 'esenciales', '');
  LOpcion.Valores := ['esenciales', 'todas'];
  Result := [LOpcion,
    Opcion('McpMaxCaracteres', Tr('Tope de tamaño de cada respuesta'),
      Tr('Recorta las respuestas enormes por una línea entera y avisa de cuánto falta. 0 es sin tope.'),
      Tr('Una sola respuesta gigante puede llenar la conversación del agente y hacerte gastar de más.'),
      Tr('Con un tope muy bajo, el agente tendrá que preguntar más veces.'), LTope, ''),
    Opcion('BuzonTokens', Tr('Proteger el buzón entre agentes'),
      Tr('Cada sesión que se registra recibe un token, y nadie más puede escribir en su nombre ni leer sus mensajes.'),
      Tr('Evita confusiones cuando trabajan a la vez Claude Code y Codex.'), '', '1', '')];
end;

function OpcionesCuidado(const AActual: TValorDeClave): TArray<TOpcionAsistente>;
begin
  // Aquí no se recomienda encender nada: cada una sale como esté.
  Result := [
    Opcion('EncargosFotosDias', Tr('Poder ver qué pasaría si se deshace un encargo'),
      Tr('Guarda, durante los días que pongas, cómo estaban antes y después los archivos que cambia cada encargo. 0 es no guardar nada.'),
      Tr('Con git ya puedes volver a un commit. Esto sirve para lo que aún no tenía commit cuando el agente empezó. Solo enseña qué ' +
        'pasaría: no deshace nada.'),
      Tr('Copia tu código en una carpeta junto a la base de MiGuguel y ocupa. Solo sirve en los trabajos que guardan encargos. Con ' +
        'cientos de archivos sin commit, retrasa unos segundos el inicio y el final de cada encargo. 30 días es un buen comienzo.'),
      AActual('EncargosFotosDias'), ''),
    Opcion('ScriptsDesdeWeb', Tr('Lanzar scripts desde el panel'),
      Tr('Añade botones para poner los hooks en «Registrar agentes» y para lanzar las comprobaciones de los trabajos autorizados.'),
      Tr('Es cómodo si eres la única persona que usa este equipo.'),
      Tr('El panel podrá ejecutar órdenes con tus permisos, solo de una lista cerrada. Sin esto, copias la orden y la lanzas tú.'),
      AActual('ScriptsDesdeWeb'), ''),
    Opcion('GuguLlm', Tr('Sobres firmados entre agentes (GuGu)'),
      Tr('Mensajes firmados entre modelos y un archivo de los encargos que quieras conservar.'),
      Tr('Enciéndelo si necesitas demostrar que un diálogo no ha cambiado desde que lo guardaste.'),
      Tr('Lo que archivas ahí no se puede borrar.'), AActual('GuguLlm'), ''),
    Opcion('McpRegistro', Tr('Guardar cada mensaje del MCP'),
      Tr('Escribe en disco todo lo que preguntan los agentes y todo lo que se les contesta.'),
      Tr('Sirve para investigar un problema concreto.'),
      Tr('Puede contener tu código, y ocupa. La auditoría, que no guarda las respuestas, ya está siempre activa.'),
      AActual('McpRegistro'), '')];
end;

class function TAsistenteConfig.Opciones(APaso: Integer; const ASituacion: TSituacionIa;
  const AActual: TValorDeClave): TArray<TOpcionAsistente>;
begin
  case APaso of
    PasoIa: Result := OpcionesIa(ASituacion, AActual);
    PasoMcp: Result := OpcionesMcp(AActual);
    PasoCuidado: Result := OpcionesCuidado(AActual);
  else
    Result := nil;
  end;
end;

end.
