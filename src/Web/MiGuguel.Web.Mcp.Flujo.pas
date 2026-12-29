// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Flujo;

// Prototipo del transporte «Streamable HTTP» con SSE para /mcp, como alternativa al JSON de siempre. Solo se usa si el
// cliente lo pide a la vez con ?sse=1 y con «Accept: text/event-stream»; cualquier otra petición sigue por WebBroker
// igual que antes. Escribe directamente en la conexión de Indy porque WebBroker guarda la respuesta entera antes de
// mandarla. Las cabeceras van a mano: con AResponseInfo.WriteHeader Indy añade un cuerpo y un Content-Length que cortan
// el flujo (visto en UMakerAi.MCPServer.SSE).
//
// - POST /mcp?sse=1: procesa el mensaje en un hilo aparte y, mientras tanto, cada SegundosProgreso manda
//   notifications/progress si la petición trae params._meta.progressToken (o un comentario si no). Al final manda la
//   respuesta JSON-RPC como evento «message» y cierra. El progreso es el tiempo transcurrido, no un avance real.
// - GET /mcp?sse=1: flujo largo para lo que el servidor quiera avisar (Publicar), con un latido cada SegundosLatido.
//   Como mucho MaxFlujosAbiertos a la vez: cada uno ocupa un hilo de Indy.
// - initialize por SSE anuncia capabilities.tools.listChanged, y AvisarCambioHerramientas manda
//   notifications/tools/list_changed por los flujos GET (hoy, al encender o apagar pastree o Atlas desde /estado, que
//   cambia la descripción de sus herramientas). Sin ?sse=1 no se anuncia: ese cliente no tiene por dónde recibirlo.

interface

uses
  IdContext,
  IdCustomHTTPServer;

type
  TFlujoMcp = class sealed
  public const
    SegundosProgreso = 5;
    SegundosLatido = 15;
    MaxFlujosAbiertos = 4;
    /// <summary>Mensajes en cola por flujo GET: si un cliente no lee, lo que pase de aquí se pierde.</summary>
    MaxEnCola = 64;
  public
    /// <summary>True si la petición pide SSE: el parámetro sse vale 1 (o true) y Accept admite text/event-stream.</summary>
    class function PideFlujo(const ASse, AAccept: string): Boolean; static;
    /// <summary>Un evento SSE: «event:» si AEvento no está vacío, una línea «data:» por cada línea de ADatos y una en blanco.</summary>
    class function Evento(const AEvento, ADatos: string): string; static;
    /// <summary>El params._meta.progressToken del mensaje, tal cual en JSON (cadena con comillas o número); vacío si no hay.</summary>
    class function TokenDeProgreso(const ACuerpo: string): string; static;
    /// <summary>Notificación notifications/progress con AToken (ya en JSON) y los segundos que lleva en marcha.</summary>
    class function Progreso(const AToken: string; ASegundos: Integer): string; static;
    /// <summary>
    /// notifications/progress con el avance real que informó la herramienta (TAvance): AValor de ATotal y qué está haciendo.
    /// </summary>
    class function ProgresoReal(const AToken: string; AValor, ATotal: Int64; const AMensaje: string): string; static;
    /// <summary>True si el cuerpo es una petición JSON-RPC (objeto con method e id): las notificaciones no esperan respuesta.</summary>
    class function EsPeticion(const ACuerpo: string): Boolean; static;
    /// <summary>
    /// Atiende /mcp con SSE si la petición lo pide y devuelve True. Con False no ha tocado nada y la petición sigue por
    /// WebBroker. Se llama desde el hilo de Indy de la conexión.
    /// </summary>
    class function Atender(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo): Boolean; static;
    /// <summary>Envía AJson a todos los flujos GET abiertos (por ejemplo notifications/tools/list_changed).</summary>
    class procedure Publicar(const AJson: string); static;
    /// <summary>Avisa a los flujos GET de que la lista de herramientas ha cambiado: el cliente vuelve a pedir tools/list.</summary>
    class procedure AvisarCambioHerramientas; static;
    /// <summary>
    /// La respuesta de initialize con capabilities.tools.listChanged a true. Cualquier otra respuesta (o un JSON que no
    /// se entiende) sale tal cual.
    /// </summary>
    class function AnunciarListChanged(const ARespuesta: string): string; static;
    class function FlujosAbiertos: Integer; static;
    /// <summary>Con False, los flujos GET terminan en un segundo y no se abren más. El servidor lo llama al pararse.</summary>
    class procedure Activar(AActivo: Boolean); static;
  end;

implementation

uses
  System.Classes,
  System.Diagnostics,
  System.Generics.Collections,
  System.JSON,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  IdGlobal,
  MiGuguel.Nucleo.Avance,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.RegistroMcp,
  MiGuguel.Web.Controladores.Mcp,
  MiGuguel.Web.Mcp;

var
  GCerrojo: TCriticalSection;
  GColas: TList<TThreadedQueue<string>>;
  GActivo: Boolean = True;

class function TFlujoMcp.PideFlujo(const ASse, AAccept: string): Boolean;
begin
  Result := MatchText(Trim(ASse), ['1', 'true']) and ContainsText(AAccept, 'text/event-stream');
end;

class function TFlujoMcp.Evento(const AEvento, ADatos: string): string;
var
  LLinea: string;
  LBuilder: TStringBuilder;
begin
  LBuilder := TStringBuilder.Create;
  try
    if AEvento <> '' then
      LBuilder.Append('event: ').Append(AEvento).Append(#10);
    if ADatos = '' then
      LBuilder.Append('data: ').Append(#10)
    else
      for LLinea in ADatos.Replace(#13#10, #10).Replace(#13, #10).Split([#10]) do
        LBuilder.Append('data: ').Append(LLinea).Append(#10);
    LBuilder.Append(#10);
    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

class function TFlujoMcp.TokenDeProgreso(const ACuerpo: string): string;
var
  LRaiz, LToken: TJSONValue;
  LParams, LMeta: TJSONValue;
begin
  Result := '';
  LRaiz := TJSONObject.ParseJSONValue(ACuerpo);
  try
    if not (LRaiz is TJSONObject) then
      Exit;
    LParams := TJSONObject(LRaiz).GetValue('params');
    if not (LParams is TJSONObject) then
      Exit;
    LMeta := TJSONObject(LParams).GetValue('_meta');
    if not (LMeta is TJSONObject) then
      Exit;
    LToken := TJSONObject(LMeta).GetValue('progressToken');
    if (LToken is TJSONString) or (LToken is TJSONNumber) then
      Result := LToken.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TFlujoMcp.Progreso(const AToken: string; ASegundos: Integer): string;
var
  LParametros: TJSONObject;
begin
  // El mensaje va traducido y escapado como JSON (TJSONObject), por si una traducción lleva comillas.
  LParametros := TJSONObject.Create;
  try
    LParametros.AddPair('progress', TJSONNumber.Create(ASegundos));
    LParametros.AddPair('message', TrF('En marcha: %d s', [ASegundos]));
    Result := '{"jsonrpc":"2.0","method":"notifications/progress","params":{"progressToken":' + AToken + ',' +
      Copy(LParametros.ToJSON, 2, MaxInt) + '}';
  finally
    LParametros.Free;
  end;
end;

class function TFlujoMcp.ProgresoReal(const AToken: string; AValor, ATotal: Int64; const AMensaje: string): string;
var
  LParametros: TJSONObject;
begin
  LParametros := TJSONObject.Create;
  try
    LParametros.AddPair('progress', TJSONNumber.Create(AValor));
    LParametros.AddPair('total', TJSONNumber.Create(ATotal));
    LParametros.AddPair('message', AMensaje);
    // El token va tal cual (ya es JSON: una cadena con comillas o un número).
    Result := '{"jsonrpc":"2.0","method":"notifications/progress","params":{"progressToken":' + AToken + ',' +
      Copy(LParametros.ToJSON, 2, MaxInt) + '}';
  finally
    LParametros.Free;
  end;
end;

class function TFlujoMcp.EsPeticion(const ACuerpo: string): Boolean;
var
  LRaiz: TJSONValue;
begin
  LRaiz := TJSONObject.ParseJSONValue(ACuerpo);
  try
    Result := (LRaiz is TJSONObject) and (TJSONObject(LRaiz).GetValue('method') <> nil) and
      (TJSONObject(LRaiz).GetValue('id') <> nil);
  finally
    LRaiz.Free;
  end;
end;

class function TFlujoMcp.FlujosAbiertos: Integer;
begin
  GCerrojo.Enter;
  try
    Result := Integer(GColas.Count);
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TFlujoMcp.Publicar(const AJson: string);
var
  LCola: TThreadedQueue<string>;
begin
  GCerrojo.Enter;
  try
    // PushTimeout 0: si un cliente no lee y su cola está llena, el mensaje se pierde para él en vez de bloquear.
    for LCola in GColas do
      LCola.PushItem(AJson);
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TFlujoMcp.AvisarCambioHerramientas;
begin
  Publicar('{"jsonrpc":"2.0","method":"notifications/tools/list_changed"}');
end;

class function TFlujoMcp.AnunciarListChanged(const ARespuesta: string): string;
var
  LRaiz, LResultado, LCapacidades, LHerramientas: TJSONValue;
begin
  Result := ARespuesta;
  if not ContainsText(ARespuesta, '"capabilities"') then
    Exit;
  LRaiz := TJSONObject.ParseJSONValue(ARespuesta);
  try
    if not (LRaiz is TJSONObject) then
      Exit;
    LResultado := TJSONObject(LRaiz).GetValue('result');
    if not (LResultado is TJSONObject) then
      Exit;
    LCapacidades := TJSONObject(LResultado).GetValue('capabilities');
    if not (LCapacidades is TJSONObject) then
      Exit;
    LHerramientas := TJSONObject(LCapacidades).GetValue('tools');
    if not (LHerramientas is TJSONObject) then
      Exit;
    TJSONObject(LHerramientas).RemovePair('listChanged').Free;
    TJSONObject(LHerramientas).AddPair('listChanged', TJSONBool.Create(True));
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class procedure TFlujoMcp.Activar(AActivo: Boolean);
begin
  GActivo := AActivo;
end;

procedure Escribir(AContext: TIdContext; const ATexto: string);
begin
  AContext.Connection.IOHandler.Write(ToBytes(ATexto, IndyTextEncoding_UTF8));
end;

procedure EscribirCabeceras(AContext: TIdContext; AResponseInfo: TIdHTTPResponseInfo);
begin
  Escribir(AContext, 'HTTP/1.1 200 OK'#13#10 +
    'Content-Type: text/event-stream; charset=utf-8'#13#10 +
    'Cache-Control: no-cache'#13#10 +
    'Connection: close'#13#10 +
    'X-Accel-Buffering: no'#13#10#13#10);
  // Que Indy no escriba sus cabeceras al volver, y que cierre: sin Content-Length, el flujo acaba al cerrar.
  AResponseInfo.HeaderHasBeenWritten := True;
  AResponseInfo.CloseConnection := True;
end;

procedure Responder(AResponseInfo: TIdHTTPResponseInfo; AEstado: Integer; const ATexto: string);
begin
  AResponseInfo.ResponseNo := AEstado;
  AResponseInfo.ContentType := 'text/plain; charset=utf-8';
  AResponseInfo.ContentText := ATexto;
end;

function LeerCuerpo(ARequestInfo: TIdHTTPRequestInfo): string;
var
  LBytes: TBytes;
begin
  Result := '';
  if not Assigned(ARequestInfo.PostStream) or (ARequestInfo.PostStream.Size = 0) then
    Exit;
  ARequestInfo.PostStream.Position := 0;
  SetLength(LBytes, Integer(ARequestInfo.PostStream.Size));
  ARequestInfo.PostStream.ReadBuffer(LBytes[0], Integer(Length(LBytes)));
  ARequestInfo.PostStream.Position := 0;
  Result := TEncoding.UTF8.GetString(LBytes);
end;

function AtenderPost(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo): Boolean;
var
  LCuerpo, LTexto, LToken, LModulos, LCliente, LHerramientas: string;
  LEstado, LSegundos: Integer;
  LReloj: TStopwatch;
  LTerminado: TEvent;
  LResultado: string;
  LEstadoProceso: Integer;
  LConectado, LConAvance, LEnviado: Boolean;
  LAvance: IAvance;
  LMilesimas, LMilisegundos: Integer;
  LValor, LUltimoValor: Int64;
  LMensaje: string;
begin
  LReloj := TStopwatch.StartNew;
  LCuerpo := LeerCuerpo(ARequestInfo);
  if TControladorMcp.Rechazo(ARequestInfo.Host, ARequestInfo.RawHeaders.Values['Origin'], Integer(Length(LCuerpo)),
    LEstado, LTexto) then
  begin
    Responder(AResponseInfo, LEstado, LTexto);
    if TRegistroMcp.Activo then
      TRegistroMcp.Anotar(LCuerpo, LTexto, LEstado, Integer(LReloj.ElapsedMilliseconds), AContext.Binding.PeerIP);
    Exit(True);
  end;
  // Una notificación o una respuesta del cliente no espera nada: va por el camino de siempre (202 sin cuerpo).
  if not TFlujoMcp.EsPeticion(LCuerpo) then
    Exit(False);

  LToken := TFlujoMcp.TokenDeProgreso(LCuerpo);
  LModulos := ARequestInfo.Params.Values['modulos'];
  LHerramientas := ARequestInfo.Params.Values['herramientas'];
  LCliente := AContext.Binding.PeerIP + ' · ' + ARequestInfo.UserAgent;
  LResultado := '';
  LEstadoProceso := 200;
  LAvance := TAvanceCompartido.Create;
  LTerminado := TEvent.Create(nil, True, False, '');
  try
    // El hilo habla el idioma de la petición, que TPuentePanel fijó en este.
    TThread.CreateAnonymousThread(TIdioma.ConElActual(
      procedure
      begin
        // La herramienta informa de su avance por aquí (TAvance.Informar), y este hilo lo manda al cliente.
        TAvance.Fijar(LAvance);
        try
          try
            LResultado := TServidorMcp.Procesar(LCuerpo, LModulos, LCliente, LHerramientas, LEstadoProceso);
          except
            on Exception do
              LResultado := '{"jsonrpc":"2.0","id":null,"error":{"code":-32603,"message":"Error interno"}}';
          end;
        finally
          TAvance.Fijar(nil);
          LTerminado.SetEvent;
        end;
      end)).Start;

    LConectado := True;
    try
      EscribirCabeceras(AContext, AResponseInfo);
    except
      LConectado := False;
    end;
    // Se espera siempre al hilo, también si el cliente se ha ido: comparte LTerminado y LResultado con él. Cada segundo se mira
    // el avance real; si cambió, se manda (progress en millonésimas, que no retroceden). Sin avance real, cada SegundosProgreso
    // va el tiempo que lleva, como antes; el valor que se manda solo crece (MCP lo exige), así que un avance real menor que los
    // segundos ya enviados espera a superarlos.
    LSegundos := 0;
    LMilisegundos := 0;
    LUltimoValor := -1;
    LConAvance := False;
    while LTerminado.WaitFor(1000) = wrTimeout do
    begin
      Inc(LMilisegundos, 1000);
      LEnviado := False;
      if LAvance.Leer(LMilesimas, LMensaje) and (LToken <> '') and LConectado then
      begin
        LConAvance := True;
        LValor := Int64(LMilesimas) * 1000;
        if LValor > LUltimoValor then
          try
            Escribir(AContext, TFlujoMcp.Evento('message', TFlujoMcp.ProgresoReal(LToken, LValor, 1000000,
              LMensaje + ' (' + IntToStr(LMilesimas div 10) + ' %)')));
            LUltimoValor := LValor;
            LEnviado := True;
          except
            LConectado := False;
          end;
      end;
      if LEnviado or (LMilisegundos < TFlujoMcp.SegundosProgreso * 1000) then
        Continue;
      LMilisegundos := 0;
      Inc(LSegundos, TFlujoMcp.SegundosProgreso);
      if LConectado then
        try
          if (LToken <> '') and not LConAvance and (LSegundos > LUltimoValor) then
          begin
            Escribir(AContext, TFlujoMcp.Evento('message', TFlujoMcp.Progreso(LToken, LSegundos)));
            LUltimoValor := LSegundos;
          end
          else
            Escribir(AContext, ': en marcha ' + IntToStr(LSegundos) + ' s'#10#10);
        except
          LConectado := False;
        end;
    end;
    // Quien llega por SSE puede abrir el GET y recibir el aviso: se le anuncia (solo cambia la respuesta de initialize).
    LResultado := TFlujoMcp.AnunciarListChanged(LResultado);
    if LConectado and (LResultado <> '') then
      try
        Escribir(AContext, TFlujoMcp.Evento('message', LResultado));
      except
        // El cliente se fue justo al final: la llamada queda igualmente en el registro.
      end;
  finally
    LTerminado.Free;
  end;
  TRegistroMcp.Anotar(LCuerpo, LResultado, LEstadoProceso, Integer(LReloj.ElapsedMilliseconds), AContext.Binding.PeerIP);
  Result := True;
end;

function AtenderGet(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo): Boolean;
var
  LEstado, LEspera: Integer;
  LTexto, LMensaje: string;
  LCola: TThreadedQueue<string>;
begin
  Result := True;
  if TControladorMcp.Rechazo(ARequestInfo.Host, ARequestInfo.RawHeaders.Values['Origin'], 0, LEstado, LTexto) then
  begin
    Responder(AResponseInfo, LEstado, LTexto);
    Exit;
  end;
  if not GActivo then
  begin
    Responder(AResponseInfo, 503, Tr('El servidor se está parando.'));
    Exit;
  end;
  // PopTimeout de un segundo: así el bucle mira cada segundo si el servidor se para.
  LCola := TThreadedQueue<string>.Create(TFlujoMcp.MaxEnCola, 0, 1000);
  GCerrojo.Enter;
  try
    if GColas.Count >= TFlujoMcp.MaxFlujosAbiertos then
    begin
      LCola.Free;
      Responder(AResponseInfo, 503, TrF('Hay %d flujos abiertos, el máximo.', [TFlujoMcp.MaxFlujosAbiertos]));
      AResponseInfo.CustomHeaders.Values['Retry-After'] := '30';
      Exit;
    end;
    GColas.Add(LCola);
  finally
    GCerrojo.Leave;
  end;
  try
    try
      EscribirCabeceras(AContext, AResponseInfo);
      LEspera := 0;
      while GActivo and AContext.Connection.Connected do
        case LCola.PopItem(LMensaje) of
          wrSignaled:
            Escribir(AContext, TFlujoMcp.Evento('message', LMensaje));
          wrTimeout:
            begin
              Inc(LEspera);
              if LEspera >= TFlujoMcp.SegundosLatido then
              begin
                Escribir(AContext, ': latido'#10#10);
                LEspera := 0;
              end;
            end;
        else
          Break;
        end;
    except
      // El cliente se ha ido o el servidor se para: se cierra el flujo sin más.
    end;
  finally
    GCerrojo.Enter;
    try
      GColas.Remove(LCola);
    finally
      GCerrojo.Leave;
    end;
    LCola.Free;
  end;
end;

class function TFlujoMcp.Atender(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
  AResponseInfo: TIdHTTPResponseInfo): Boolean;
begin
  Result := False;
  if not SameText(ARequestInfo.Document, '/mcp') then
    Exit;
  if not PideFlujo(ARequestInfo.Params.Values['sse'], ARequestInfo.Accept) then
    Exit;
  if SameText(ARequestInfo.Command, 'POST') then
    Result := AtenderPost(AContext, ARequestInfo, AResponseInfo)
  else if SameText(ARequestInfo.Command, 'GET') then
    Result := AtenderGet(AContext, ARequestInfo, AResponseInfo);
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GColas := TList<TThreadedQueue<string>>.Create;

finalization
  GColas.Free;
  GCerrojo.Free;

end.
