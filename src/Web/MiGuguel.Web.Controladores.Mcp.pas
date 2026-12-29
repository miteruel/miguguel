// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Mcp;

interface

uses
  Web.HTTPApp;

type
  /// <summary>Punto de entrada HTTP del servidor MCP (POST /mcp). La lógica está en MiGuguel.Web.Mcp.</summary>
  TControladorMcp = class sealed
  public const
    /// <summary>Tamaño máximo del cuerpo de un mensaje, en bytes.</summary>
    MaxCuerpo = 1024 * 1024;
  public
    class procedure Mensaje(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// GET /mcp sin ?sse=1: responde 405 como pide la especificación a un servidor sin flujo. Con ?sse=1 y Accept de SSE
    /// lo atiende antes TFlujoMcp (MiGuguel.Web.Mcp.Flujo) y no llega aquí.
    /// </summary>
    class procedure NoPermitido(AResponse: TWebResponse); static;
    /// <summary>
    /// True si la petición se rechaza antes de procesarla, con el código HTTP y el texto de la respuesta: 403 si Host u
    /// Origin no apuntan a esta máquina, 413 si el cuerpo pasa de MaxCuerpo. Separada de Mensaje para probarla sin red.
    /// </summary>
    class function Rechazo(const AHost, AOrigin: string; ALongitudCuerpo: Integer; out AEstado: Integer;
      out ATexto: string): Boolean; static;
  end;

implementation

uses
  System.Diagnostics,
  System.SysUtils,
  MiGuguel.Nucleo.RegistroMcp,
  MiGuguel.Web.Mcp,
  MiGuguel.Web.Parametros;

class function TControladorMcp.Rechazo(const AHost, AOrigin: string; ALongitudCuerpo: Integer; out AEstado: Integer;
  out ATexto: string): Boolean;
begin
  AEstado := 200;
  ATexto := '';
  // Defensa contra DNS rebinding y contra páginas web que intenten hablar con el servidor desde el navegador:
  // solo se atiende a clientes que se dirigen a esta máquina y no vienen de otro origen.
  if not (TServidorMcp.HostLocal(AHost) and TServidorMcp.HostLocal(AOrigin)) then
  begin
    AEstado := 403;
    ATexto := 'Origen no permitido.';
  end
  else if ALongitudCuerpo > MaxCuerpo then
  begin
    AEstado := 413;
    ATexto := 'Mensaje demasiado grande.';
  end;
  Result := AEstado <> 200;
end;

class procedure TControladorMcp.Mensaje(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LEstado: Integer;
  LCuerpo, LTexto: string;
  LReloj: TStopwatch;
begin
  LReloj := TStopwatch.StartNew;
  if Rechazo(ARequest.GetFieldByName('Host'), ARequest.GetFieldByName('Origin'), Integer(Length(ARequest.RawContent)),
    LEstado, LTexto) then
  begin
    AResponse.StatusCode := LEstado;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := LTexto;
    // También se anotan los rechazos: un cliente que no consigue hablar con el MCP deja rastro.
    if TRegistroMcp.Activo then
      TRegistroMcp.Anotar(TEncoding.UTF8.GetString(ARequest.RawContent), LTexto, LEstado, Integer(LReloj.ElapsedMilliseconds),
        ARequest.RemoteAddr);
    Exit;
  end;

  LCuerpo := TEncoding.UTF8.GetString(ARequest.RawContent);
  // /mcp?modulos=calidad,revision: este cliente solo ve esos grupos (menos descripciones que cargar). Nunca amplía el perfil.
  // El cliente (dirección y agente) queda en la auditoría de cada llamada.
  // /mcp?herramientas=esenciales (o todas): este cliente elige qué se le anuncia, diga lo que diga McpHerramientas.
  AResponse.Content := TServidorMcp.Procesar(LCuerpo, ParametroConsulta(ARequest, 'modulos'),
    ARequest.RemoteAddr + ' · ' + ARequest.UserAgent, ParametroConsulta(ARequest, 'herramientas'), LEstado);
  AResponse.StatusCode := LEstado;
  AResponse.ContentType := 'application/json; charset=utf-8';
  TRegistroMcp.Anotar(LCuerpo, AResponse.Content, LEstado, Integer(LReloj.ElapsedMilliseconds), ARequest.RemoteAddr);
end;

class procedure TControladorMcp.NoPermitido(AResponse: TWebResponse);
begin
  AResponse.StatusCode := 405;
  AResponse.SetCustomHeader('Allow', 'POST');
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.Content := 'Usa POST con un mensaje JSON-RPC.';
end;

end.
