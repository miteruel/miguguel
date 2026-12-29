// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.MakerAi;

// Chat a través de MakerAI (vendor\MakerAi-13): LM Studio, Ollama, OpenAI, Claude, Gemini, Groq, Mistral, DeepSeek o
// cualquier API compatible con OpenAI. Solo en el perfil completo: con -DSIN_MAKERAI (perfil básico) la unidad queda
// vacía y no arrastra la biblioteca. Las claves no se guardan en MiGuguel.ini: MakerAI las lee de variables de entorno
// (por ejemplo OPENAI_API_KEY), que es su comportamiento por defecto para cada driver.

interface

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces;

/// <summary>True si este binario incluye MakerAI (perfil completo).</summary>
function MakerAiDisponible: Boolean;

/// <summary>
/// URL base de un driver de MakerAI, con la barra final. Los drivers añaden la ruta del endpoint sin barra (p. ej.
/// «chat/completions»), así que sin la barra la llamada sale a «.../v1chat/completions». Vacío se devuelve vacío.
/// </summary>
function UrlConBarraFinal(const AUrl: string): string;

/// <summary>
/// Driver de MakerAI para un nombre corto de la configuración (lmstudio, ollama, openai, claude, gemini, groq,
/// mistral, deepseek, generic). Vacío si no existe.
/// </summary>
function DriverMakerAi(const ANombreCorto: string): string;

/// <summary>
/// Proveedor de chat con MakerAI. AUrl vacío usa la URL por defecto del driver. Con AActivo = False no hace ninguna
/// petición (EProveedorDesactivado). Lanza EArgumentException si el perfil no lo incluye. AContexto: con el driver ollama,
/// tokens de contexto (num_ctx) que se piden en cada llamada; 0 deja el de Ollama (4096, con el que un modelo que razona se
/// queda sin sitio para responder). Los demás drivers lo ignoran.
/// </summary>
function CrearProveedorMakerAi(const ANombreCorto, AUrl, AModelo: string; AActivo: Boolean; AContexto: Integer = 0): IProveedorChat;

/// <summary>
/// True si el nombre del modelo parece de embeddings (contiene «embed»). MakerAI no informa de la capacidad de cada modelo,
/// así que es una heurística: un modelo de embeddings no sirve para chat.
/// </summary>
function EsModeloDeEmbeddings(const ANombre: string): Boolean;

/// <summary>
/// Modelos que el driver de MakerAI devuelve para su servidor o su API (GetModels de MakerAI). False con AError si no
/// hay driver, el servidor no responde, o no devuelve modelos (por ejemplo, falta la clave de la nube).
/// </summary>
function ListarModelosMakerAi(const ANombreCorto, AUrl: string; out AModelos: TArray<string>; out AError: string): Boolean;

/// <summary>
/// Saneador de MakerAI (solo perfil completo): texto de datos no fiables listo para el modelo. Ver TSaneadorMakerAi.
/// </summary>
function CrearSaneadorMakerAi: ISaneadorTexto;

implementation

{$IFNDEF SIN_MAKERAI}
uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.SyncObjs,
  MiGuguel.Nucleo.Cancelacion,
  MiGuguel.Semantica.Ollama,
  uMakerAi.Chat.AiConnection,
  // Cada driver se registra en su sección initialization: hay que referenciarlo para que exista.
  uMakerAi.Chat.LMStudio,
  uMakerAi.Chat.Ollama,
  uMakerAi.Chat.OpenAi,
  uMakerAi.Chat.Claude,
  uMakerAi.Chat.Gemini,
  uMakerAi.Chat.Groq,
  uMakerAi.Chat.Mistral,
  uMakerAi.Chat.DeepSeek,
  uMakerAi.Chat.GenericLLM,
  uMakerAi.Chat.Sanitizer,
  MiGuguel.Nucleo.Registro;

type
  /// <summary>
  /// Adaptador de MakerAI a IProveedorChat. Cada Responder empieza una conversación nueva (NewChat): las preguntas son
  /// independientes, igual que con Ollama. Las llamadas se serializan con un cerrojo. Quita los bloques de razonamiento
  /// (&lt;think&gt;) que algunos modelos devuelven, igual que el proveedor de Ollama.
  /// </summary>
  TProveedorMakerAiChat = class(TInterfacedObject, IProveedorChat)
  strict private
    FConexion: TAiChatConnection;
    FNombreCorto: string;
    FDriver: string;
    FUrl: string;
    FModelo: string;
    FActivo: Boolean;
    FCerrojo: TCriticalSection;
  public
    constructor Create(const ANombreCorto, AUrl, AModelo: string; AActivo: Boolean; AContexto: Integer = 0);
    destructor Destroy; override;
    function NombreModelo: string;
    function Responder(const ASistema, APregunta: string): string;
  end;

function QuitarRazonamiento(const ATexto: string): string;
var
  LInicio, LFin: Integer;
begin
  Result := ATexto;
  LInicio := Pos('<think>', Result);
  while LInicio > 0 do
  begin
    LFin := Pos('</think>', Result);
    if LFin = 0 then
      Break;
    Delete(Result, LInicio, LFin + Length('</think>') - LInicio);
    LInicio := Pos('<think>', Result);
  end;
  Result := Trim(Result);
end;

function DriverMakerAi(const ANombreCorto: string): string;
var
  LNombre: string;
begin
  LNombre := LowerCase(Trim(ANombreCorto));
  if LNombre = 'lmstudio' then
    Result := 'LMStudio'
  else if LNombre = 'ollama' then
    Result := 'Ollama'
  else if LNombre = 'openai' then
    Result := 'OpenAi'
  else if LNombre = 'claude' then
    Result := 'Claude'
  else if LNombre = 'gemini' then
    Result := 'Gemini'
  else if LNombre = 'groq' then
    Result := 'Groq'
  else if LNombre = 'mistral' then
    Result := 'Mistral'
  else if LNombre = 'deepseek' then
    Result := 'DeepSeek'
  else if LNombre = 'generic' then
    Result := 'GenericLLM'
  else
    Result := '';
end;

constructor TProveedorMakerAiChat.Create(const ANombreCorto, AUrl, AModelo: string; AActivo: Boolean; AContexto: Integer);
begin
  inherited Create;
  FNombreCorto := ANombreCorto;
  FDriver := DriverMakerAi(ANombreCorto);
  FUrl := AUrl;
  FModelo := AModelo;
  FActivo := AActivo;
  FCerrojo := TCriticalSection.Create;
  FConexion := TAiChatConnection.Create(nil);
  // Si el driver no existe, el error aparece en la primera petición con un mensaje claro: el arranque no falla.
  if FDriver <> '' then
  begin
    // El driver va primero: cambiarlo reinicia los parámetros por defecto del driver.
    FConexion.DriverName := FDriver;
    // El modelo va antes que la URL: asignarlo vuelve a montar los parámetros del driver desde el registro y la URL
    // que se hubiera puesto antes volvía al valor por defecto (MakerAiUrl se ignoraba).
    FConexion.Model := FModelo;
    if FUrl <> '' then
      FConexion.Params.Values['URL'] := UrlConBarraFinal(FUrl);
    // El driver de Ollama no tiene un parámetro de contexto: se sustituye su bloque «options» entero por el mismo con num_ctx.
    // num_predict sube de los 4096 por defecto del driver, que también cortaban a un modelo que razona antes de responder.
    if (FDriver = 'Ollama') and (AContexto > 0) then
      FConexion.ModelConfig.ModelExtraBodyParams := '{"options":{"temperature":0.2,"num_ctx":' + IntToStr(AContexto) +
        ',"num_predict":' + IntToStr(AContexto div 2) + '}}';
  end;
end;

destructor TProveedorMakerAiChat.Destroy;
begin
  FreeAndNil(FConexion);
  FCerrojo.Free;
  inherited;
end;

function TProveedorMakerAiChat.NombreModelo: string;
begin
  Result := FModelo;
end;

function TProveedorMakerAiChat.Responder(const ASistema, APregunta: string): string;
begin
  if not FActivo then
    raise EProveedorDesactivado.Create(Tr('El chat está desactivado en MiGuguel.ini (SemanticaActiva=0).'));
  if FDriver = '' then
    raise EProveedorOllama.Create(TrF('MakerAiDriver «%s» no existe. Usa: lmstudio, ollama, openai, claude, gemini, ' +
      'groq, mistral, deepseek o generic.', [FNombreCorto]));
  if FModelo = '' then
    raise EProveedorOllama.Create(Tr('Falta MakerAiModeloChat en MiGuguel.ini: pon el identificador del modelo.'));

  FCerrojo.Enter;
  try
    try
      // Cancelar el trabajo que espera esta respuesta aborta la llamada de MakerAI en curso.
      Result := TLlamadasCancelables.Ejecutar(
        procedure
        begin
          FConexion.Abort;
        end,
        function: string
        begin
          FConexion.NewChat;
          FConexion.SystemPrompt.Text := ASistema;
          Result := QuitarRazonamiento(FConexion.AddMessageAndRun(APregunta, 'user', []));
          // MakerAI traga los fallos (sin conexión, modelo que no existe...) y devuelve texto vacío; el detalle queda en LastError.
          // Sin esto un fallo se tomaría por «el modelo no tiene nada que decir» (sin hallazgos, resumen que no se guarda).
          if Result = '' then
          begin
            if FConexion.LastError <> '' then
              raise EProveedorOllama.Create(FConexion.LastError);
            raise EProveedorOllama.Create(Tr('la respuesta llegó vacía (con un modelo que razona suele ser que se quedó sin contexto: ' +
              'sube OllamaContextoChat)'));
          end;
        end);
    except
      on EOperacionCancelada do
        raise;
      on E: Exception do
        raise EProveedorOllama.Create(TrF('MakerAI (%s) no respondió: %s', [FDriver, E.Message]));
    end;
  finally
    FCerrojo.Leave;
  end;
end;

function ListarModelosMakerAi(const ANombreCorto, AUrl: string; out AModelos: TArray<string>; out AError: string): Boolean;
var
  LConexion: TAiChatConnection;
  LLista: TStringList;
  I: Integer;
begin
  Result := False;
  AModelos := nil;
  AError := '';
  if DriverMakerAi(ANombreCorto) = '' then
  begin
    AError := Tr('driver no válido');
    Exit;
  end;
  LConexion := TAiChatConnection.Create(nil);
  try
    try
      LConexion.DriverName := DriverMakerAi(ANombreCorto);
      if AUrl <> '' then
        LConexion.Params.Values['URL'] := UrlConBarraFinal(AUrl);
      LLista := LConexion.GetModels;
      try
        SetLength(AModelos, LLista.Count);
        for I := 0 to LLista.Count - 1 do
          AModelos[I] := LLista[I];
      finally
        LLista.Free;
      end;
      if Length(AModelos) = 0 then
        AError := Tr('el servidor no devolvió modelos')
      else
        Result := True;
    except
      on E: Exception do
        AError := E.Message;
    end;
  finally
    LConexion.Free;
  end;
end;

function MakerAiDisponible: Boolean;
begin
  Result := True;
end;

function CrearProveedorMakerAi(const ANombreCorto, AUrl, AModelo: string; AActivo: Boolean; AContexto: Integer): IProveedorChat;
begin
  Result := TProveedorMakerAiChat.Create(ANombreCorto, AUrl, AModelo, AActivo, AContexto);
end;

type
  /// <summary>
  /// Saneador de MakerAI: aplica las etapas 1 a 3 (caracteres invisibles y marcadores falsos) y envuelve el texto. No normaliza homoglifos: su tabla convierte las comillas españolas en signos de menor y mayor
  /// con el aviso de contenido externo. No aplica la etapa 0 (decodificar %XX): en texto libre, código o rutas cambiaría
  /// contenido legítimo. Los patrones de inyección encontrados se registran; no bloquea.
  /// </summary>
  TSaneadorMakerAi = class(TInterfacedObject, ISaneadorTexto)
  public
    function Sanear(const ATexto, AOrigen: string): string;
  end;

function TSaneadorMakerAi.Sanear(const ATexto, AOrigen: string): string;
var
  LQuitados, LNeutralizados: Integer;
  LTexto: string;
  LSospechosos: TArray<TSuspiciousMatch>;
begin
  if ATexto = '' then
  begin
    Result := '';
    Exit;
  end;
  LTexto := StripInvisibleChars(ATexto, LQuitados);
  // Sin normalizar homoglifos: su tabla cambia « » por < > y el texto en español llegaría alterado.
  LTexto := NeutralizeFakeMarkers(LTexto, LNeutralizados);
  LSospechosos := DetectSuspiciousPatterns(LTexto);
  if Length(LSospechosos) > 0 then
    TRegistro.Aviso(Format('Saneador: %d patrón(es) de inyección en %s; el texto va envuelto, no bloqueado.',
      [Length(LSospechosos), AOrigen]));
  Result := WrapForModel(LTexto, AOrigen, '');
end;

function CrearSaneadorMakerAi: ISaneadorTexto;
begin
  Result := TSaneadorMakerAi.Create;
end;

{$ELSE}

uses
  MiGuguel.Nucleo.Idioma;

function MakerAiDisponible: Boolean;
begin
  Result := False;
end;

function DriverMakerAi(const ANombreCorto: string): string;
begin
  Result := '';
end;

function CrearProveedorMakerAi(const ANombreCorto, AUrl, AModelo: string; AActivo: Boolean; AContexto: Integer): IProveedorChat;
begin
  raise EArgumentException.Create(Tr('MakerAI no está en este perfil. Compila sin «basico» para incluirlo.'));
end;

function ListarModelosMakerAi(const ANombreCorto, AUrl: string; out AModelos: TArray<string>; out AError: string): Boolean;
begin
  AModelos := nil;
  AError := Tr('MakerAI no está en este perfil.');
  Result := False;
end;

function CrearSaneadorMakerAi: ISaneadorTexto;
begin
  raise EArgumentException.Create(Tr('MakerAI no está en este perfil. Compila sin «basico» para incluirlo.'));
end;

{$ENDIF}

function EsModeloDeEmbeddings(const ANombre: string): Boolean;
begin
  Result := Pos('embed', LowerCase(ANombre)) > 0;
end;

function UrlConBarraFinal(const AUrl: string): string;
begin
  Result := Trim(AUrl);
  if (Result <> '') and (Result[High(Result)] <> '/') then
    Result := Result + '/';
end;

end.