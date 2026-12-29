// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Servidor;

interface

uses
  System.SysUtils,
  IdContext,
  IdHTTPWebBrokerBridge;

type
  /// <summary>
  /// Servidor HTTP integrado (TIdHTTPWebBrokerBridge). El panel escucha solo en 127.0.0.1. Si GuguPuerto está
  /// activado, un segundo listener atiende las parejas en la red local; solo sirve rutas /gugu/* (ver el enrutador).
  /// </summary>
  TServidorWeb = class
  strict private
    FPuerto: Integer;
    FServidor: TIdHTTPWebBrokerBridge;
    FGugu: TIdHTTPWebBrokerBridge;
  public
    constructor Create(APuerto: Integer);
    destructor Destroy; override;
    procedure Iniciar;
    procedure Detener;
    property Puerto: Integer read FPuerto;
    /// <summary>True si el listener de parejas está configurado y escuchando.</summary>
    function GuguActivo: Boolean;
  end;

implementation

uses
  IdCustomHTTPServer,
  Web.WebBroker,
  Web.WebReq,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Enlaces,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Web.Mcp.Flujo,
  MiGuguel.Web.Seguridad,
  MiGuguel.Web.WebModule;

type
  /// <summary>
  /// Listener de parejas: filtra la ruta en el propio servidor, antes de pasar la petición a WebBroker. El filtro del
  /// enrutador compara ARequest.ServerPort, y ese valor Indy lo saca de la cabecera Host: con un Host falseado
  /// («Host: 127.0.0.1:8080») se llegaba al panel completo, y al MCP, desde la red local.
  /// </summary>
  TPuenteParejas = class(TIdHTTPWebBrokerBridge)
  strict private
    function Rechazar(ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo): Boolean;
  protected
    procedure DoCommandGet(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo); override;
    procedure DoCommandOther(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo); override;
  end;

  /// <summary>
  /// Listener del panel: /mcp con ?sse=1 y «Accept: text/event-stream» lo atiende TFlujoMcp escribiendo en la conexión
  /// (WebBroker guarda la respuesta entera y no sirve para un flujo); todo lo demás sigue por WebBroker como siempre.
  /// </summary>
  TPuentePanel = class(TIdHTTPWebBrokerBridge)
  protected
    /// <summary>
    /// Acepta cualquier esquema de «Authorization». Indy solo entiende Basic y respondía 401 «Unsupported authorization
    /// scheme» a todo lo demás: un cliente MCP que manda «Bearer» (un token configurado, un proxy que lo añade) no podía
    /// hablar con el panel. El panel no autentica a nadie (escucha solo en 127.0.0.1): la cabecera se deja como llega.
    /// </summary>
    function DoParseAuthentication(ASender: TIdContext; const AAuthType, AAuthData: string; var VUsername,
      VPassword: string): Boolean; override;
    procedure DoCommandGet(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo); override;
    procedure DoCommandOther(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo); override;
  end;

/// <summary>
/// El flujo SSE no pasa por el enrutador, que es quien fija el idioma de cada petición: se fija aquí igual (con Idioma=auto,
/// el de la cabecera Accept-Language) y se limpia al acabar, porque Indy reutiliza los hilos.
/// </summary>
function AtenderFlujo(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo): Boolean;
begin
  if (TAplicacion.Configuracion <> nil) and (TAplicacion.Configuracion.Idioma = TIdioma.Automatico) then
    TIdioma.FijarHilo(TIdioma.DeCabecera(ARequestInfo.RawHeaders.Values['Accept-Language']))
  else
    TIdioma.FijarHilo('');
  try
    Result := TFlujoMcp.Atender(AContext, ARequestInfo, AResponseInfo);
  finally
    TIdioma.FijarHilo('');
  end;
end;

function TPuentePanel.DoParseAuthentication(ASender: TIdContext; const AAuthType, AAuthData: string; var VUsername,
  VPassword: string): Boolean;
begin
  Result := inherited DoParseAuthentication(ASender, AAuthType, AAuthData, VUsername, VPassword);
  if not Result then
    Result := True;
end;

procedure TPuentePanel.DoCommandGet(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
  AResponseInfo: TIdHTTPResponseInfo);
begin
  if not AtenderFlujo(AContext, ARequestInfo, AResponseInfo) then
    inherited;
end;

procedure TPuentePanel.DoCommandOther(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
  AResponseInfo: TIdHTTPResponseInfo);
begin
  if not AtenderFlujo(AContext, ARequestInfo, AResponseInfo) then
    inherited;
end;

/// <summary>
/// Solo atiende al puerto de parejas a quien llega desde una red privada o de bucle local: otro ordenador de la red local.
/// Una IP pública recibe 403 y queda anotada en el registro.
/// </summary>
function EnRedPrivada(AContext: TIdContext; AResponseInfo: TIdHTTPResponseInfo): Boolean;
begin
  Result := EsIpPrivada(AContext.Binding.PeerIP);
  if not Result then
  begin
    TRegistro.Aviso('Puerto de parejas: petición rechazada desde ' + AContext.Binding.PeerIP + ' (no es red privada).');
    AResponseInfo.ResponseNo := 403;
    AResponseInfo.ContentType := 'text/plain; charset=utf-8';
    AResponseInfo.ContentText := 'Acceso denegado.';
  end;
end;
function TPuenteParejas.Rechazar(ARequestInfo: TIdHTTPRequestInfo; AResponseInfo: TIdHTTPResponseInfo): Boolean;
begin
  Result := not TSeguridadWeb.RutaDeParejas(ARequestInfo.Document);
  if Result then
  begin
    AResponseInfo.ResponseNo := 404;
    AResponseInfo.ContentType := 'text/plain; charset=utf-8';
    AResponseInfo.ContentText := 'No encontrado.';
  end;
end;

procedure TPuenteParejas.DoCommandGet(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
  AResponseInfo: TIdHTTPResponseInfo);
begin
  if not EnRedPrivada(AContext, AResponseInfo) then
    Exit;
  if not Rechazar(ARequestInfo, AResponseInfo) then
    inherited;
end;

procedure TPuenteParejas.DoCommandOther(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
  AResponseInfo: TIdHTTPResponseInfo);
begin
  if not EnRedPrivada(AContext, AResponseInfo) then
    Exit;
  if not Rechazar(ARequestInfo, AResponseInfo) then
    inherited;
end;

constructor TServidorWeb.Create(APuerto: Integer);
begin
  inherited Create;
  FPuerto := APuerto;
  FServidor := TPuentePanel.Create(nil);
  FServidor.Bindings.Clear;
  with FServidor.Bindings.Add do
  begin
    IP := '127.0.0.1';
    Port := Word(FPuerto);
  end;

  if TAplicacion.Configuracion.GuguPuerto > 0 then
  begin
    FGugu := TPuenteParejas.Create(nil);
    FGugu.Bindings.Clear;
    with FGugu.Bindings.Add do
    begin
      // Todas las interfaces: un ordenador de la red local llega aquí, pero solo se atiende a IPs privadas (EnRedPrivada).
      IP := '0.0.0.0';
      Port := Word(TAplicacion.Configuracion.GuguPuerto);
    end;
  end;
end;

destructor TServidorWeb.Destroy;
begin
  FGugu.Free;
  FServidor.Free;
  inherited;
end;

function TServidorWeb.GuguActivo: Boolean;
begin
  Result := Assigned(FGugu) and FGugu.Active;
end;

procedure TServidorWeb.Iniciar;
begin
  WebRequestHandler.WebModuleClass := TWebModuleMiGuguel;
  TFlujoMcp.Activar(True);
  FServidor.Active := True;
  if Assigned(FGugu) then
    FGugu.Active := True;
end;

procedure TServidorWeb.Detener;
begin
  // Los flujos SSE abiertos terminan en un segundo; si no, Active := False esperaría a sus hilos.
  TFlujoMcp.Activar(False);
  if Assigned(FGugu) then
    FGugu.Active := False;
  FServidor.Active := False;
end;

end.
