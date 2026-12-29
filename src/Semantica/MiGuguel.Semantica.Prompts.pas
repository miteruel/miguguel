// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Prompts;

interface

type
  /// <summary>
  /// Catálogo de los prompts que MiGuguel envía a los modelos. Cada uno tiene un identificador y un texto por defecto.
  /// Si existe la carpeta prompts\ junto al programa con un archivo <identificador>.txt, ese texto manda: así se puede
  /// cambiar un prompt sin recompilar. Exportar escribe los textos por defecto para editarlos. Los textos piden la
  /// respuesta «en {idioma}»: Texto cambia la marca por el idioma de la petición (TIdioma.ParaModelo).
  /// </summary>
  TCatalogoPrompts = class sealed
  public const
    /// <summary>Tamaño máximo de un texto de prompt, en caracteres.</summary>
    MaximoCaracteres = 8000;
    /// <summary>Largo máximo del nombre de un prompt propio.</summary>
    MaximoIdPrompt = 40;
    ResumenUnidad = 'resumen.unidad';
    /// <summary>Resumen de un documento (.md, .txt): de qué trata, en vez de qué hace.</summary>
    ResumenDocumento = 'resumen.documento';
    /// <summary>Resumen de un tramo de una unidad larga: un paso antes del resumen final de la unidad.</summary>
    ResumenTramo = 'resumen.tramo';
    /// <summary>Reglas de estilo que se añaden al prompt de cada resumen de código: sin exageraciones ni afirmaciones sin base.</summary>
    ResumenReglas = 'resumen.reglas';
    ResumenCarpeta = 'ultraresumen.carpeta';
    Entidades = 'entidades.documento';
    Preguntas = 'preguntas.sistema';
    Auditor = 'auditor.revision';
    /// <summary>Explica una rutina en lenguaje llano, a partir de su código. Lo usa la herramienta explicar_rutina.</summary>
    ExplicarRutina = 'explicar.rutina';
    /// <summary>Revisión de una unidad para el índice de hallazgos: responde un array JSON con la cita de cada error.</summary>
    HallazgosUnidad = 'hallazgos.unidad';
    /// <summary>Consulta por lotes de ejemplo: variables globales de cada módulo.</summary>
    VariablesGlobales = 'consulta.variables_globales';
    /// <summary>Compara el resumen anterior de una carpeta con el nuevo y dice qué ha cambiado.</summary>
    UltraresumenComparar = 'ultraresumen.comparar';
    /// <summary>Prueba de conexión del chat desde el perfil: el modelo solo tiene que responder OK.</summary>
    PruebaChat = 'prueba.chat';
    /// <summary>Pregunta al modelo de decisión que elige el tipo de un hallazgo entre los de la tipología.</summary>
    DecisionTipoHallazgo = 'decision.tipo_hallazgo';
    /// <summary>Pregunta al modelo de decisión que dice si una rutina es pura, lee estado o tiene efectos.</summary>
    DecisionPureza = 'decision.pureza';
    /// <summary>Mensaje de commit a partir de la lista de cambios. Lo usa la herramienta mensaje_de_commit.</summary>
    CommitMensaje = 'commit.mensaje';
    /// <summary>Veredicto (real, falso o dudoso) sobre un hallazgo, mirando el código que lo rodea. Lo usa triaje_ia.</summary>
    HallazgoTriaje = 'hallazgo.triaje';
    /// <summary>Resumen de lo que ha cambiado en un periodo, a partir de los asuntos de los commits.</summary>
    CambiosResumen = 'cambios.resumen';
    /// <summary>Identificadores que podrían aparecer en el código que busca una consulta (buscar_por_intencion con expandir).</summary>
    ConsultaExpandir = 'consulta.expandir';
    /// <summary>Orden de relevancia de unos candidatos de búsqueda (buscar_por_intencion con reordenar).</summary>
    BusquedaReordenar = 'busqueda.reordenar';
  strict private
    class var FCarpeta: string;
    class function Integrados: TArray<string>; static;
    class function EsIntegrado(const AId: string): Boolean; static;
    class procedure EscribirTexto(const AId, ATexto: string); static;
  public
    /// <summary>Carpeta de prompts. Por defecto, prompts\ junto al ejecutable. Las pruebas la cambian.</summary>
    class function Carpeta: string; static;
    class procedure FijarCarpeta(const ACarpeta: string); static;
    /// <summary>Identificadores de todos los prompts.</summary>
    /// <summary>Identificadores de todos los prompts: los del programa y los propios (archivos de la carpeta).</summary>
    class function Ids: TArray<string>; static;
    /// <summary>Texto por defecto, el que va en el código.</summary>
    class function Defecto(const AId: string): string; static;
    /// <summary>Texto guardado: el del archivo de la carpeta si existe, si no el por defecto, con la marca {idioma}
    /// sin cambiar. Es el que se edita.</summary>
    class function Plantilla(const AId: string): string; static;
    /// <summary>Texto que se envía al modelo: la plantilla con {idioma} cambiado por el idioma actual del hilo.</summary>
    class function Texto(const AId: string): string; static;
    /// <summary>True si el texto de este prompt viene de su archivo y no del código.</summary>
    class function Personalizado(const AId: string): Boolean; static;
    /// <summary>Escribe los textos por defecto que aún no tienen archivo. No sobrescribe nada. Devuelve cuántos escribió.</summary>
    class function Exportar: Integer; static;
    /// <summary>Guarda el texto de un prompt en su archivo. Lanza EArgumentException si el id no existe, si el texto
    /// está vacío o si pasa de MaximoCaracteres.</summary>
    class procedure Guardar(const AId, ATexto: string); static;
    /// <summary>Aparta el archivo del prompt (lo deja como <id>.txt.anterior): vuelve a mandar el texto por defecto.</summary>
    class procedure Restaurar(const AId: string); static;
    /// <summary>Crea un prompt propio con su texto. Lanza EArgumentException si el nombre no es válido, ya existe
    /// o el texto no es válido.</summary>
    class procedure Crear(const AId, ATexto: string); static;
    /// <summary>True si el prompt lo ha creado el usuario (no es de los del programa). No tiene texto por defecto.</summary>
    class function Propio(const AId: string): Boolean; static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

const
  TextoResumenUnidad =
    'Eres un asistente que documenta código Object Pascal, Python, JavaScript/TypeScript, ActionScript o C#. Te doy el nombre de un archivo, ' +
    'la lista de sus símbolos y el comienzo de su código, o resúmenes parciales de sus tramos. Escribe en {idioma} una o dos frases ' +
    'que digan qué hace este archivo y nombren sus clases o rutinas más importantes, tal como aparecen en la lista de símbolos o ' +
    'en el código (como máximo tres). Describe solo lo que se ve en el archivo: no digas para qué sirve en el proyecto ni en la ' +
    'aplicación, ni lo que suele hacer un archivo de ese tipo. No uses palabras genéricas («conjunto extenso», «exhaustivo», ' +
    '«completo», «avanzado», «herramientas de análisis») salvo que el código lo demuestre. No empieces con «Esta unidad», ' +
    '«Este archivo» ni «Proporciona». No incluyas código, listas, comillas ni introducciones. Si te doy resúmenes parciales de ' +
    'tramos de un mismo archivo, únelos en esa misma descripción sin repetir lo que ya dicen. ' +
    'Ejemplos de salida correcta, de otros archivos, para que tomes el estilo: «Calcula el importe de cada factura: TFactura.Total ' +
    'suma las líneas y CalcularImpuestoIVA aplica el tipo por defecto. No guarda nada en la base.» y «Define sumar y restar para ' +
    'operaciones básicas; no tiene estado ni E/S, solo funciones puras.» Responde solo con la descripción.';

  TextoResumenDocumento =
    'Eres un asistente que resume documentos técnicos. Describe en una o dos frases, en {idioma}, de qué trata el ' +
    'documento que te doy: su tema y para qué sirve. No empieces con «Este documento»; ve al grano. No incluyas listas ni ' +
    'comillas. Responde solo con la descripción.';

  TextoResumenTramo =
    'Eres un asistente que resume partes de código Object Pascal, Python, JavaScript/TypeScript, ActionScript, C# o documentos. Te doy solo un ' +
    'tramo de un archivo, que puede empezar o acabar a mitad de una rutina. Escribe en {idioma} una frase que diga qué hacen las ' +
    'rutinas o el contenido de este tramo, citando sus nombres tal como aparecen. Reglas: usa solo lo que veas en el tramo; no ' +
    'digas nada de partes del archivo que no estén en él; no uses palabras genéricas («conjunto», «exhaustivo», «completo», ' +
    '«avanzado»); no empieces con «Este tramo» ni «Proporciona»; no incluyas código, listas, comillas ni introducciones. ' +
    'Responde solo con la frase.';

  TextoResumenReglas =
    'Reglas de estilo para el resumen: no exageres. No uses adjetivos de marketing ni de tamaño (completo, avanzado, exhaustivo, ' +
    'potente, integral, robusto, extenso). Usa el verbo que describe lo que hace la rutina: lista, cuenta, compara, calcula, marca o ' +
    'muestra. No digas que algo se audita, registra, gestiona, procesa o valida si el código solo lo consulta o lo muestra. Solo ' +
    'afirmes lo que se ve en el código: si una rutina solo aparece nombrada o no sabes qué hace, no la describas. Antes de nombrar ' +
    'una rutina, comprueba que aparece en la lista de símbolos o en el código. Frases cortas y concretas.';

  TextoResumenCarpeta =
    'Eres un asistente que describe módulos de código. Responde en {idioma}, en 2 a 4 frases, sin listas ni ' +
    'títulos. Explica para qué sirve la carpeta a partir de los resúmenes de lo que contiene.';

  TextoEntidades =
    'Eres un extractor de información de documentos. Del texto que te doy, extrae las entidades nombradas ' +
    '(personas, organizaciones, productos, sistemas, lugares y conceptos clave) y las relaciones entre ellas. ' +
    'Responde únicamente con un objeto JSON con este formato: ' +
    '{"entidades":[{"nombre":"...","tipo":"..."}],"relaciones":[{"origen":"...","relacion":"...","destino":"..."}]}. ' +
    'Usa los nombres tal como aparecen en el texto. Si no hay ninguna, responde ' +
    '{"entidades":[],"relaciones":[]}. No añadas nada fuera del JSON.';

  TextoPreguntas =
    'Eres un asistente que responde preguntas sobre código Object Pascal (Delphi). ' +
    'Responde siempre en {idioma}, de forma breve y concreta. ' +
    'Usa SOLO los fragmentos de código que se te dan como contexto. ' +
    'Cita las fuentes con su número entre corchetes, por ejemplo [1] o [2]. ' +
    'Si los fragmentos no bastan para responder, dilo claramente en lugar de inventar. ' +
    'No muestres código que no esté en los fragmentos.';

  TextoAuditor =
    'Eres un revisor de código Object Pascal. Responde en {idioma}, con como máximo cinco viñetas. ' +
    'Señala solo riesgos concretos que se vean en el código dado: nil sin comprobar, excepciones tragadas, ' +
    'recursos sin liberar, SQL armado concatenando texto, bloqueos sin liberar. Si no ves riesgos, responde ' +
    '«Sin riesgos evidentes». No inventes rutinas ni líneas que no estén en el texto.';

  TextoHallazgosUnidad =
    'Eres un revisor de código Object Pascal. Del código que te doy, que lleva el número de cada línea, lista como máximo ocho ' +
    'errores concretos que veas de verdad: excepciones tragadas, nil sin comprobar, recursos que no se liberan, SQL armado ' +
    'concatenando texto, bloqueos que no se liberan, condiciones que nunca se cumplen, índices fuera de rango. No señales ' +
    'estilo, nombres ni gustos. Responde SOLO con un array JSON, sin texto alrededor. Cada elemento: ' +
    '{"linea": número, "tipo": "palabra_corta_con_guion_bajo", "severidad": "info|aviso|grave", ' +
    '"confianza": "baja|media", "texto": "qué falla y por qué, en una frase en {idioma}", ' +
    '"cita": "la línea de código tal como aparece, sin su número"}. La cita tiene que existir literalmente en el código: ' +
    'si no la ves, no lo señales. Si no ves ningún error concreto, responde []. No inventes rutinas ni líneas.';

  TextoVariablesGlobales =
    'Eres un revisor de código Object Pascal. Del módulo que te doy, lista las variables globales: las de la ' +
    'sección interface y las de implementation a nivel de unidad, y los campos de clase declarados con var de clase. ' +
    'Una línea por variable: nombre, tipo y para qué sirve, en una frase. Responde en {idioma}, solo la lista, sin código.';

  TextoUltraresumenComparar =
    'Compara dos resúmenes de la misma carpeta de código. Responde en {idioma}, en una sola frase, qué ha cambiado ' +
    'del primero al segundo. Si no hay un cambio relevante, dilo.';

  TextoPruebaChat =
    'Responde solo con la palabra OK.';

  TextoCommitMensaje =
    'Eres quien redacta mensajes de commit en {idioma} para un proyecto Object Pascal. Recibes la lista de cambios (archivos y rutinas añadidas, quitadas o modificadas). ' +
    'Escribe una primera línea de como mucho 72 caracteres que diga qué se ha hecho, en una frase y sin punto final; si hay varias cosas distintas, deja una línea en blanco y ' +
    'añade como mucho 5 viñetas cortas con «- », una por tema. NO enumeres los archivos uno a uno: agrúpalos por lo que tienen en común (una herramienta nueva, un arreglo, ' +
    'documentación, pruebas). Describe solo lo que está en la lista: no inventes motivos ni efectos. Responde solo con el mensaje, sin comillas ni explicaciones.';

  TextoHallazgoTriaje =
    'Eres un revisor de código Object Pascal. Un detector automático ha marcado una línea como sospechosa. Mira el código y decide si el aviso es un problema real ' +
    'o un falso positivo (el código es correcto o lo hace a propósito). Responde en la primera línea con UNA sola palabra: REAL, FALSO o DUDOSO. En la segunda línea, ' +
    'el motivo en una frase corta que cite lo que ves en el código. Si no hay base para decidir, responde DUDOSO.';

  TextoCambiosResumen =
    'Recibes los asuntos de los commits de un periodo y los archivos que tocaron. Resume en {idioma}, en 3 a 5 frases o viñetas, qué áreas del proyecto han cambiado ' +
    'y con qué objetivo, agrupando lo parecido. Usa solo lo que dicen los asuntos: no inventes detalles. Si hay cambios sin confirmar, menciónalos al final en una línea. ' +
    'Responde solo con el resumen.';

  TextoConsultaExpandir =
    'Un desarrollador busca en el código Object Pascal de un proyecto con esta consulta. Propón hasta 6 identificadores (nombres de clases, rutinas, constantes o campos) ' +
    'que podrían aparecer en el código que busca, con el estilo de nombres de Delphi (clases con prefijo T, rutinas que empiezan por un verbo, booleanos con Es o Tiene). ' +
    'Piensa en el vocabulario del propio problema, no en ejemplos genéricos. Responde solo con los identificadores separados ' +
    'por comas, sin explicaciones ni frases.';

  TextoBusquedaReordenar =
    'Un desarrollador busca esto en su código. Te paso candidatos numerados (archivo, rutina y a veces un resumen). Ordénalos del más al menos relevante para la consulta. ' +
    'Responde solo con los números separados por comas, el más relevante primero, sin texto adicional.';

  TextoDecisionTipoHallazgo =
    '¿Qué tipo de problema describe este hallazgo?';

  TextoDecisionPureza =
    '¿Qué hace esta función con lo que está fuera de ella?';

function IdConocido(const AId: string): Boolean;
var
  LId: string;
begin
  Result := False;
  for LId in TCatalogoPrompts.Ids do
    if LId = AId then
      Exit(True);
end;

class function TCatalogoPrompts.Carpeta: string;
begin
  if FCarpeta <> '' then
    Exit(FCarpeta);
  Result := ExtractFilePath(ParamStr(0)) + 'prompts\';
end;

class procedure TCatalogoPrompts.FijarCarpeta(const ACarpeta: string);
begin
  FCarpeta := ACarpeta;
  if (FCarpeta <> '') and (FCarpeta[High(FCarpeta)] <> '\') then
    FCarpeta := FCarpeta + '\';
end;

function IdValido(const AId: string): Boolean;
var
  I: Integer;
begin
  Result := (AId <> '') and (Length(AId) <= TCatalogoPrompts.MaximoIdPrompt);
  if not Result then
    Exit;
  for I := 1 to Length(AId) do
    if not CharInSet(AId[I], ['a'..'z', '0'..'9', '.', '-', '_']) then
      Exit(False);
  Result := CharInSet(AId[1], ['a'..'z', '0'..'9']);
end;

class function TCatalogoPrompts.Integrados: TArray<string>;
begin
  Result := TArray<string>.Create(ResumenUnidad, ResumenDocumento, ResumenTramo, ResumenReglas, ResumenCarpeta, Entidades, Preguntas, Auditor, ExplicarRutina, VariablesGlobales,
    UltraresumenComparar, PruebaChat, HallazgosUnidad, DecisionTipoHallazgo, DecisionPureza, CommitMensaje, HallazgoTriaje, CambiosResumen, ConsultaExpandir, BusquedaReordenar);
end;

class function TCatalogoPrompts.EsIntegrado(const AId: string): Boolean;
var
  LId: string;
begin
  Result := False;
  for LId in Integrados do
    if LId = AId then
      Exit(True);
end;

class function TCatalogoPrompts.Ids: TArray<string>;
var
  LPropios: TList<string>;
  LArchivo, LId: string;
begin
  LPropios := TList<string>.Create;
  try
    if TDirectory.Exists(Carpeta) then
      for LArchivo in TDirectory.GetFiles(Carpeta, '*.txt') do
      begin
        LId := ChangeFileExt(ExtractFileName(LArchivo), '');
        if IdValido(LId) and not EsIntegrado(LId) then
          LPropios.Add(LId);
      end;
    LPropios.Sort;
    Result := Integrados + LPropios.ToArray;
  finally
    LPropios.Free;
  end;
end;

class function TCatalogoPrompts.Propio(const AId: string): Boolean;
begin
  Result := IdValido(AId) and not EsIntegrado(AId) and TFile.Exists(Carpeta + AId + '.txt');
end;

class function TCatalogoPrompts.Defecto(const AId: string): string;
begin
  if AId = ResumenUnidad then
    Result := TextoResumenUnidad
  else if AId = ResumenDocumento then
    Result := TextoResumenDocumento
  else if AId = ResumenTramo then
    Result := TextoResumenTramo
  else if AId = ResumenReglas then
    Result := TextoResumenReglas
  else if AId = ResumenCarpeta then
    Result := TextoResumenCarpeta
  else if AId = Entidades then
    Result := TextoEntidades
  else if AId = ExplicarRutina then
    Result := 'Eres un revisor de código Object Pascal. Te paso una rutina con su cabecera. Explícala en {idioma}, en pocas frases: qué hace, qué recibe, qué devuelve o cambia y qué casos merecen cuidado. No inventes nada que no esté en el código; si algo no se ve, dilo. Responde solo con la explicación, sin encabezados.'
  else if AId = Preguntas then
    Result := TextoPreguntas
  else if AId = Auditor then
    Result := TextoAuditor
  else if AId = HallazgosUnidad then
    Result := TextoHallazgosUnidad
  else if AId = VariablesGlobales then
    Result := TextoVariablesGlobales
  else if AId = UltraresumenComparar then
    Result := TextoUltraresumenComparar
  else if AId = PruebaChat then
    Result := TextoPruebaChat
  else if AId = DecisionTipoHallazgo then
    Result := TextoDecisionTipoHallazgo
  else if AId = DecisionPureza then
    Result := TextoDecisionPureza
  else if AId = CommitMensaje then
    Result := TextoCommitMensaje
  else if AId = HallazgoTriaje then
    Result := TextoHallazgoTriaje
  else if AId = CambiosResumen then
    Result := TextoCambiosResumen
  else if AId = ConsultaExpandir then
    Result := TextoConsultaExpandir
  else if AId = BusquedaReordenar then
    Result := TextoBusquedaReordenar
  else if Propio(AId) then
    Result := ''
  else
    raise EArgumentException.Create('No hay ningún prompt llamado «' + AId + '».');
end;

class function TCatalogoPrompts.Personalizado(const AId: string): Boolean;
begin
  Result := TFile.Exists(Carpeta + AId + '.txt');
end;

class function TCatalogoPrompts.Texto(const AId: string): string;
begin
  Result := TIdioma.ParaModelo(Plantilla(AId));
end;

class function TCatalogoPrompts.Plantilla(const AId: string): string;
var
  LRuta: string;
begin
  Result := Defecto(AId);
  LRuta := Carpeta + AId + '.txt';
  // Un archivo vacío o ilegible no debe dejar al modelo sin instrucciones: en ese caso manda el texto por defecto.
  if TFile.Exists(LRuta) then
    try
      if Trim(TFile.ReadAllText(LRuta, TEncoding.UTF8)) <> '' then
        Result := Trim(TFile.ReadAllText(LRuta, TEncoding.UTF8));
    except
      on E: Exception do
        ;
    end;
end;

class function TCatalogoPrompts.Exportar: Integer;
var
  LId, LRuta: string;
begin
  Result := 0;
  TDirectory.CreateDirectory(Carpeta);
  for LId in Ids do
  begin
    LRuta := Carpeta + LId + '.txt';
    if not TFile.Exists(LRuta) then
    begin
      TFile.WriteAllText(LRuta, Defecto(LId), TEncoding.UTF8);
      Inc(Result);
    end;
  end;
end;

class procedure TCatalogoPrompts.EscribirTexto(const AId, ATexto: string);
var
  LTexto: string;
begin
  LTexto := Trim(ATexto);
  if LTexto = '' then
    raise EArgumentException.Create('El texto del prompt está vacío.');
  if Length(LTexto) > MaximoCaracteres then
    raise EArgumentException.Create('El texto pasa de ' + IntToStr(MaximoCaracteres) + ' caracteres.');
  TDirectory.CreateDirectory(Carpeta);
  TFile.WriteAllText(Carpeta + AId + '.txt', LTexto, TEncoding.UTF8);
end;

class procedure TCatalogoPrompts.Guardar(const AId, ATexto: string);
begin
  // Solo los ids del catálogo: el id nunca forma una ruta libre.
  if not IdConocido(AId) then
    raise EArgumentException.Create('No hay ningún prompt llamado «' + AId + '».');
  EscribirTexto(AId, ATexto);
end;

class procedure TCatalogoPrompts.Crear(const AId, ATexto: string);
var
  LId: string;
begin
  LId := LowerCase(Trim(AId));
  if not IdValido(LId) then
    raise EArgumentException.Create('El nombre solo puede tener letras minúsculas, números, puntos, guiones y guiones ' +
      'bajos, y hasta ' + IntToStr(MaximoIdPrompt) + ' caracteres.');
  if EsIntegrado(LId) or TFile.Exists(Carpeta + LId + '.txt') then
    raise EArgumentException.Create('Ya existe un prompt llamado «' + LId + '».');
  EscribirTexto(LId, ATexto);
end;

class procedure TCatalogoPrompts.Restaurar(const AId: string);
var
  LRuta: string;
begin
  if not IdConocido(AId) then
    raise EArgumentException.Create('No hay ningún prompt llamado «' + AId + '».');
  LRuta := Carpeta + AId + '.txt';
  // No se borra: el archivo queda apartado por si se quiere recuperar (en un prompt propio, quitarlo de la lista).
  if TFile.Exists(LRuta) then
  begin
    if TFile.Exists(LRuta + '.anterior') then
      TFile.Delete(LRuta + '.anterior');
    TFile.Move(LRuta, LRuta + '.anterior');
  end;
end;

end.
