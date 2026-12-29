// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.OllamaChat;

interface

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>
  /// Chat con un modelo de Ollama: POST {UrlBase}/api/chat sin streaming. Desactivado por defecto: con
  /// SemanticaActiva=0 lanza EProveedorDesactivado y no hace ninguna petición.
  /// </summary>
  TProveedorOllamaChat = class(TInterfacedObject, IProveedorChat, IProveedorChatMedido, IProveedorChatJson)
  strict private
    FUrlBase: string;
    FModelo: string;
    FActivo: Boolean;
    FTiempoRespuestaMs: Integer;
    FContexto: Integer;
    FTemperatura: Double;
    FSemilla: Integer;
    FClaveTiempo: string;
  public
    /// <summary>
    /// ATiempoRespuestaMs: cuánto espera una respuesta del modelo antes de dar error. AContexto: tokens de contexto (num_ctx)
    /// que se piden a Ollama; 0 no lo envía y Ollama usa el suyo (4096 por defecto), con el que un modelo que razona agota el
    /// contexto antes de escribir la respuesta.
    /// </summary>
    constructor Create(const AUrlBase, AModelo: string; AActivo: Boolean; ATiempoRespuestaMs: Integer = 300000;
      AContexto: Integer = 0);
    function NombreModelo: string;
    /// <summary>Cambia el modelo sin reiniciar. Las peticiones en curso terminan con el anterior.</summary>
    procedure FijarModelo(const AModelo: string);
    function Responder(const ASistema, APregunta: string): string;
    function ResponderMedido(const ASistema, APregunta: string; AMaxTokens: Integer; out AMedidas: TMedidasChat): string;
    /// <summary>Como ResponderMedido, pero con un esquema JSON (AFormato) que Ollama fuerza en la respuesta. Vacío: sin esquema.</summary>
    function ResponderConFormato(const ASistema, APregunta, AFormato: string; AMaxTokens: Integer; out AMedidas: TMedidasChat): string;
    function ResponderJson(const ASistema, APregunta, AEsquemaJson: string): string;
    procedure Descargar;
    /// <summary>Temperatura de las respuestas (0,2 por defecto). Una evaluación la pone a 0 para que se repita.</summary>
    property Temperatura: Double read FTemperatura write FTemperatura;
    /// <summary>Semilla (0, ninguna): con temperatura 0 y la misma semilla, Ollama responde casi siempre igual.</summary>
    property Semilla: Integer read FSemilla write FSemilla;
    /// <summary>Clave de MiGuguel.ini que se nombra en el error de tiempo agotado (OllamaTiempoChatSegundos por defecto).</summary>
    property ClaveTiempo: string read FClaveTiempo write FClaveTiempo;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Cancelacion,
  MiGuguel.Nucleo.Perfil,
  System.Classes,
  System.JSON,
  System.Net.HttpClient,
  System.Diagnostics,
  MiGuguel.Semantica.Ollama;

const
  TimeoutConexionMs = 5000;
  TemperaturaPorDefecto = 0.2;

/// <summary>Quita los bloques de razonamiento (&lt;think&gt;...&lt;/think&gt;) que algunos modelos incluyen en la respuesta.</summary>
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

constructor TProveedorOllamaChat.Create(const AUrlBase, AModelo: string; AActivo: Boolean; ATiempoRespuestaMs: Integer;
  AContexto: Integer);
begin
  inherited Create;
  FUrlBase := AUrlBase;
  FModelo := AModelo;
  FActivo := AActivo;
  FTiempoRespuestaMs := ATiempoRespuestaMs;
  FContexto := AContexto;
  FTemperatura := TemperaturaPorDefecto;
  FClaveTiempo := 'OllamaTiempoChatSegundos';
end;

function TProveedorOllamaChat.NombreModelo: string;
begin
  TMonitor.Enter(Self);
  try
    Result := FModelo;
  finally
    TMonitor.Exit(Self);
  end;
end;

procedure TProveedorOllamaChat.FijarModelo(const AModelo: string);
begin
  TMonitor.Enter(Self);
  try
    FModelo := AModelo;
  finally
    TMonitor.Exit(Self);
  end;
end;

function TProveedorOllamaChat.ResponderMedido(const ASistema, APregunta: string; AMaxTokens: Integer;
  out AMedidas: TMedidasChat): string;
begin
  Result := ResponderConFormato(ASistema, APregunta, '', AMaxTokens, AMedidas);
end;

function TProveedorOllamaChat.ResponderConFormato(const ASistema, APregunta, AFormato: string; AMaxTokens: Integer;
  out AMedidas: TMedidasChat): string;
var
  LCuerpoJson, LOpciones, LMensajeSistema, LMensajeUsuario: TJSONObject;
  LMensajes: TJSONArray;
  LCuerpo: TStringStream;
  LRespuesta: IHTTPResponse;
  LJson: TJSONValue;
  LMensaje: TJSONValue;
  LContenido: TJSONValue;
  LPensamiento: TJSONValue;
  LFinal: TJSONValue;
  LMedida: IMedida;
  LPermiso: IInterface;
  LModelo: string;
  LReloj: TStopwatch;
  LFormatoJson: TJSONValue;
begin
  AMedidas := Default(TMedidasChat);
  // El modelo se fija al empezar la petición: un cambio a mitad no mezcla dos modelos en una misma respuesta.
  LModelo := NombreModelo;
  LPermiso := TLimiteOllama.Permiso;
  // Por modelo y por tamaño de entrada (en miles de caracteres).
  LMedida := TPerfil.Medir('ollama.chat ' + LModelo + ' entrada=' +
    IntToStr((Length(ASistema) + Length(APregunta)) div 1000) + 'k');
  if not FActivo then
    raise EProveedorDesactivado.Create(Tr('El chat de Ollama está desactivado en MiGuguel.ini (SemanticaActiva=0).'));

  LCuerpoJson := TJSONObject.Create;
  try
    LCuerpoJson.AddPair('model', LModelo);
    LCuerpoJson.AddPair('stream', TJSONBool.Create(False));
    if AFormato <> '' then
    begin
      LFormatoJson := TJSONObject.ParseJSONValue(AFormato);
      if LFormatoJson = nil then
        raise EProveedorOllama.Create(Tr('El esquema JSON de la respuesta no es válido.'));
      LCuerpoJson.AddPair('format', LFormatoJson);
    end;
    LOpciones := TJSONObject.Create;
    LOpciones.AddPair('temperature', TJSONNumber.Create(FTemperatura));
    if FContexto > 0 then
      LOpciones.AddPair('num_ctx', TJSONNumber.Create(FContexto));
    if FSemilla > 0 then
      LOpciones.AddPair('seed', TJSONNumber.Create(FSemilla));
    if AMaxTokens > 0 then
      LOpciones.AddPair('num_predict', TJSONNumber.Create(AMaxTokens));
    LCuerpoJson.AddPair('options', LOpciones);

    LMensajes := TJSONArray.Create;
    if ASistema <> '' then
    begin
      LMensajeSistema := TJSONObject.Create;
      LMensajeSistema.AddPair('role', 'system');
      LMensajeSistema.AddPair('content', ASistema);
      LMensajes.AddElement(LMensajeSistema);
    end;
    LMensajeUsuario := TJSONObject.Create;
    LMensajeUsuario.AddPair('role', 'user');
    LMensajeUsuario.AddPair('content', APregunta);
    LMensajes.AddElement(LMensajeUsuario);
    LCuerpoJson.AddPair('messages', LMensajes);

    LCuerpo := TStringStream.Create(LCuerpoJson.ToJSON, TEncoding.UTF8);
  finally
    LCuerpoJson.Free;
  end;

  LReloj := TStopwatch.StartNew;
  try
    try
      // Cancelable: si se cancela el trabajo mientras el modelo piensa, la llamada se aborta al momento.
      LRespuesta := TLlamadasCancelables.Post(FUrlBase + '/api/chat', LCuerpo, TimeoutConexionMs, FTiempoRespuestaMs);
    except
      on EOperacionCancelada do
        raise;
      on E: Exception do
        raise EProveedorOllama.Create(MensajeFalloOllama(FUrlBase, E.Message, FTiempoRespuestaMs,
          FClaveTiempo));
    end;
  finally
    LCuerpo.Free;
  end;
  AMedidas.EsperaS := LReloj.Elapsed.TotalSeconds;

  if LRespuesta.StatusCode <> 200 then
    raise EProveedorOllama.Create(TrF('Ollama respondió %d: %s', [LRespuesta.StatusCode, LRespuesta.ContentAsString]));

  LJson := TJSONObject.ParseJSONValue(LRespuesta.ContentAsString);
  try
    if not (LJson is TJSONObject) then
      raise EProveedorOllama.Create(Tr('Respuesta de Ollama no válida.'));
    LMensaje := TJSONObject(LJson).GetValue('message');
    if not (LMensaje is TJSONObject) then
      raise EProveedorOllama.Create(Tr('La respuesta de Ollama no trae mensaje.'));
    LContenido := TJSONObject(LMensaje).GetValue('content');
    if LContenido = nil then
      raise EProveedorOllama.Create(Tr('La respuesta de Ollama no trae contenido.'));
    Result := QuitarRazonamiento(LContenido.Value);
    // Los tiempos que da Ollama vienen en nanosegundos.
    AMedidas.CargaS := TJSONObject(LJson).GetValue<Int64>('load_duration', 0) / 1e9;
    AMedidas.EntradaTok := TJSONObject(LJson).GetValue<Integer>('prompt_eval_count', 0);
    AMedidas.EntradaS := TJSONObject(LJson).GetValue<Int64>('prompt_eval_duration', 0) / 1e9;
    AMedidas.SalidaTok := TJSONObject(LJson).GetValue<Integer>('eval_count', 0);
    AMedidas.SalidaS := TJSONObject(LJson).GetValue<Int64>('eval_duration', 0) / 1e9;
    LFinal := TJSONObject(LJson).GetValue('done_reason');
    if LFinal <> nil then
      AMedidas.RazonFin := LFinal.Value;
    LPensamiento := TJSONObject(LMensaje).GetValue('thinking');
    if LPensamiento <> nil then
      AMedidas.CaracteresPensamiento := Length(LPensamiento.Value);
  finally
    LJson.Free;
  end;
end;

function TProveedorOllamaChat.ResponderJson(const ASistema, APregunta, AEsquemaJson: string): string;
var
  LMedidas: TMedidasChat;
begin
  Result := ResponderConFormato(ASistema, APregunta, AEsquemaJson, 0, LMedidas);
end;

function TProveedorOllamaChat.Responder(const ASistema, APregunta: string): string;
var
  LMedidas: TMedidasChat;
begin
  Result := ResponderMedido(ASistema, APregunta, 0, LMedidas);
  // Un modelo que razona gasta el contexto pensando y puede cortarse sin escribir nada: sin este aviso la respuesta vacía se
  // tomaría por «no hay nada que decir» (sin hallazgos, resumen que no se guarda).
  if (Result = '') and (LMedidas.RazonFin = 'length') then
    raise EProveedorOllama.Create(TrF('El modelo %s se quedó sin contexto antes de responder (suele pasar con modelos que ' +
      'razonan). Sube OllamaContextoChat en MiGuguel.ini o usa un modelo sin razonamiento.', [NombreModelo]));
end;

procedure TProveedorOllamaChat.Descargar;
var
  LCuerpo: TStringStream;
  LJson: TJSONObject;
begin
  if not FActivo then
    Exit;
  // keep_alive 0 sin pregunta: Ollama saca el modelo de memoria. Si falla no importa: se descarga solo al cabo de unos minutos.
  LJson := TJSONObject.Create;
  try
    LJson.AddPair('model', NombreModelo);
    LJson.AddPair('keep_alive', TJSONNumber.Create(0));
    LCuerpo := TStringStream.Create(LJson.ToJSON, TEncoding.UTF8);
  finally
    LJson.Free;
  end;
  try
    try
      TLlamadasCancelables.Post(FUrlBase + '/api/generate', LCuerpo, TimeoutConexionMs, 120000);
    except
      on EOperacionCancelada do
        raise;
      on Exception do
        ;
    end;
  finally
    LCuerpo.Free;
  end;
end;

end.
