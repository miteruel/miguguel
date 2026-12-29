// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.GuguLlmEntrega;

// Entrega de un sobre de GuGu-LLM a una pareja por la red local. Lo usan las herramientas MCP y el panel. Se llama sin
// ningún cerrojo de la base tomado: la red puede tardar.

interface

type
  TEntregaGuguLlm = class sealed
  public
    /// <summary>
    /// Entrega a una pareja un sobre ya enviado (por su id). Con ARenovar, antes le pone la fecha de ahora y lo vuelve a
    /// firmar: así un reintento pasados los 5 minutos de la ventana de fecha no lo rechaza la pareja. Devuelve vacío si la
    /// pareja lo tiene (lo aceptó, o ya lo había recibido antes), o el motivo.
    /// </summary>
    class function AParejaPorId(const ANombrePareja, AIdSobre: string; ARenovar: Boolean): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Datos.GuguLlm,
  MiGuguel.Datos.Parejas,
  MiGuguel.Nucleo.GuguCliente,
  MiGuguel.Nucleo.GuguLlmSobre,
  MiGuguel.Nucleo.Servicios;

class function TEntregaGuguLlm.AParejaPorId(const ANombrePareja, AIdSobre: string; ARenovar: Boolean): string;
var
  LPareja: TPareja;
  LAlmacenado: TSobreAlmacenado;
  LSobre: TSobreGuguLlm;
  LError, LRespuesta, LMotivo, LDetalle: string;
begin
  Result := '';
  if not TParejas.BuscarPorNombre(LowerCase(Trim(ANombrePareja)), LPareja) then
    Exit(TrF('No hay ninguna pareja llamada «%s». Mira la herramienta parejas.', [ANombrePareja]));
  if ARenovar then
  begin
    if not TAlmacenGuguLlm.RenovarFecha(AIdSobre, LSobre, LError) then
      Exit(LError);
  end
  else
  begin
    if (not TAlmacenGuguLlm.ObtenerSobre(AIdSobre, LAlmacenado)) or
      (LAlmacenado.Sentido <> TAlmacenGuguLlm.SentidoEnviado) then
      Exit(TrF('No hay ningún sobre enviado con el id %s.', [AIdSobre]));
    if not TSobresGuguLlm.DesdeJson(LAlmacenado.SobreJson, LSobre, LError) then
      Exit(TrF('El sobre guardado no se puede leer: %s', [LError]));
  end;
  try
    LRespuesta := TGuguCliente.Consulta(LPareja, TServicios.Configuracion.NombreGugu, 'sobre',
      [TPair<string, string>.Create('sobre', TSobresGuguLlm.ComoJson(LSobre))]);
  except
    on E: Exception do
      Exit(E.Message);
  end;
  LDetalle := 'pareja ' + LPareja.Nombre;
  if not TAlmacenGuguLlm.RespuestaAceptada(LRespuesta, LMotivo) then
  begin
    // Si la respuesta de una entrega anterior se perdió, la pareja ya lo tiene: eso también es entregado. La respuesta
    // de la pareja es protocolo y va en español: se reconoce por su texto.
    if LMotivo.Contains('El sobre ' + AIdSobre + ' ya se recibió') then
      LDetalle := LDetalle + ' (ya lo tenía)'
    else
      Exit(TrF('«%s» no lo aceptó: %s', [LPareja.Nombre, LMotivo]));
  end;
  TAlmacenGuguLlm.Auditar(TAlmacenGuguLlm.EventoEntregado, LSobre.IdSesion, LSobre.IdSobre, LDetalle);
end;

end.
