// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.A2A;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Rutas del servidor A2A de solo lectura: la tarjeta del agente (GET /.well-known/agent-card.json) y el endpoint
  /// JSON-RPC (POST /a2a). La lógica está en MiGuguel.Web.A2A.
  /// </summary>
  TControladorA2A = class sealed
  public
    class procedure Tarjeta(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Mensaje(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Web.A2A;

/// <summary>
/// Dirección con la que se anuncia el agente. Sale de la configuración, no de la cabecera Host: ARequest.Host no trae
/// el puerto (la tarjeta decía http://127.0.0.1/a2a y el cliente no podía conectar) y la cabecera la controla quien pide.
/// </summary>
function BaseAnunciada: string;
begin
  Result := 'http://127.0.0.1:' + IntToStr(TAplicacion.Configuracion.Puerto);
end;

class procedure TControladorA2A.Tarjeta(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'application/json; charset=utf-8';
  AResponse.Content := TServidorA2A.TarjetaAgente(BaseAnunciada);
end;

class procedure TControladorA2A.Mensaje(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LEstado: Integer;
begin
  AResponse.ContentType := 'application/json; charset=utf-8';
  AResponse.Content := TServidorA2A.Procesar(TEncoding.UTF8.GetString(ARequest.RawContent),
    BaseAnunciada, LEstado);
  AResponse.StatusCode := LEstado;
end;

end.