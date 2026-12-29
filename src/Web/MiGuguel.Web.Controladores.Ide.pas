// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Ide;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Lo que pide la extensión de Delphi (carpeta ide\), en JSON. Solo con ExtensionIde=1, desde este ordenador y, si hay
  /// ApiToken, con él en X-Api-Token. No va por MCP: la ficha lleva encargos.
  /// </summary>
  TControladorIde = class sealed
  public
    /// <summary>GET /ide/unidad?ruta=R: la ficha del archivo abierto. La ruta solo se busca en el índice. 404 si no está.</summary>
    class procedure Unidad(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /ide/recoger: el «abre esto aquí» pendiente, o "abrir": null. Es también la señal de vida del IDE.</summary>
    class procedure Recoger(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /ide/usos?nombre=N&amp;ruta=R: dónde se usa N, primero en el trabajo de R.</summary>
    class procedure Usos(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Buscar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Cambios(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Hoy(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Toque(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /ide/nota (ruta, tipo, texto): tipo es nota o decision.</summary>
    class procedure Nota(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /ide/hallazgo (id, estado).</summary>
    class procedure Hallazgo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /ide/ver?ruta=R: lleva al visor del archivo. Lo abre el navegador, así que no pide el token.</summary>
    class procedure Ver(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

/// <summary>¿Se atiende? Si no, ya deja la respuesta puesta. Todo lo que sirve a la extensión empieza por aquí.</summary>
function PermitidoIde(ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
procedure ResponderIde(AResponse: TWebResponse; AEstado: Integer; const AJson: string);
procedure FalloIde(AResponse: TWebResponse; AEstado: Integer; const ATexto: string);

implementation

uses
  System.JSON,
  System.SysUtils,
  MiGuguel.Nucleo.ColaIde,
  MiGuguel.Nucleo.DireccionLocal,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Busqueda.FichaIde,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Busqueda.VistasIde,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Datos.Notas,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Web.Controladores.Api,
  MiGuguel.Web.Parametros;

procedure ResponderIde(AResponse: TWebResponse; AEstado: Integer; const AJson: string);
begin
  AResponse.StatusCode := AEstado;
  AResponse.ContentType := 'application/json; charset=utf-8';
  AResponse.Content := AJson;
end;

procedure FalloIde(AResponse: TWebResponse; AEstado: Integer; const ATexto: string);
var
  LRaiz: TJSONObject;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('error', ATexto);
    ResponderIde(AResponse, AEstado, LRaiz.ToJSON);
  finally
    LRaiz.Free;
  end;
end;

function PermitidoIde(ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := False;
  if not (TDireccionLocal.EsLocal(ARequest.GetFieldByName('Host')) and
    TDireccionLocal.EsLocal(ARequest.GetFieldByName('Origin'))) then
    FalloIde(AResponse, 403, Tr('Origen no permitido: solo se atienden peticiones de este ordenador.'))
  else if not TAplicacion.Configuracion.ExtensionIde then
    FalloIde(AResponse, 403, Tr('Está apagado: pon ExtensionIde=1 en Estado y reinicia el servidor.'))
  else
    Result := TControladorApi.Autorizada(ARequest, AResponse);
end;

class procedure TControladorIde.Unidad(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRuta, LJson: string;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LRuta := Trim(ParametroConsulta(ARequest, 'ruta'));
  if LRuta = '' then
    FalloIde(AResponse, 400, Tr('Falta la ruta del archivo.'))
  else if TFichasIde.PorRuta(LRuta, LJson) then
    ResponderIde(AResponse, 200, LJson)
  else
    FalloIde(AResponse, 404, Tr('Este archivo no está en ningún trabajo de MiGuguel.'));
end;

procedure Hecho(AResponse: TWebResponse; const ATexto: string);
var
  LRaiz: TJSONObject;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('hecho', ATexto);
    ResponderIde(AResponse, 200, LRaiz.ToJSON);
  finally
    LRaiz.Free;
  end;
end;

class procedure TControladorIde.Usos(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LJson: string;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  if TVistasIde.Usos(ParametroConsulta(ARequest, 'nombre'), Trim(ParametroConsulta(ARequest, 'ruta')), LJson) then
    ResponderIde(AResponse, 200, LJson)
  else
    FalloIde(AResponse, 400, Tr('Pon el cursor sobre el nombre de una rutina, una clase o una variable.'));
end;

class procedure TControladorIde.Buscar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTexto: string;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LTexto := Trim(ParametroConsulta(ARequest, 'q'));
  if LTexto = '' then
    FalloIde(AResponse, 400, Tr('Escribe algo que buscar.'))
  else
    ResponderIde(AResponse, 200, TVistasIde.Buscar(LTexto));
end;

class procedure TControladorIde.Cambios(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LJson: string;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  if TVistasIde.Cambios(Trim(ParametroConsulta(ARequest, 'ruta')), LJson) then
    ResponderIde(AResponse, 200, LJson)
  else
    FalloIde(AResponse, 404, Tr('Este archivo no está en ningún trabajo de MiGuguel.'));
end;

class procedure TControladorIde.Hoy(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if PermitidoIde(ARequest, AResponse) then
    ResponderIde(AResponse, 200, TVistasIde.Hoy);
end;

class procedure TControladorIde.Toque(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if PermitidoIde(ARequest, AResponse) then
    ResponderIde(AResponse, 200, TVistasIde.Toque(Trim(ParametroConsulta(ARequest, 'ruta'))));
end;

class procedure TControladorIde.Nota(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo: TArchivoIndexado;
  LTrabajoId: Integer;
  LTrabajo, LTipo: string;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LTipo := ParametroCuerpo(ARequest, 'tipo');
  if (LTipo <> 'nota') and (LTipo <> 'decision') then
  begin
    FalloIde(AResponse, 400, Tr('El tipo tiene que ser nota o decision.'));
    Exit;
  end;
  if not TFichasIde.Localizar(Trim(ParametroCuerpo(ARequest, 'ruta')), LArchivo, LTrabajoId, LTrabajo) then
  begin
    FalloIde(AResponse, 404, Tr('Este archivo no está en ningún trabajo de MiGuguel.'));
    Exit;
  end;
  try
    if LTipo = 'nota' then
    begin
      TNotas.Agregar(LArchivo.Ruta, '', ParametroCuerpo(ARequest, 'texto'), '');
      Hecho(AResponse, Tr('Nota guardada.'));
    end
    else
    begin
      TDecisiones.Agregar(LArchivo.Ruta, ParametroCuerpo(ARequest, 'texto'), '');
      Hecho(AResponse, Tr('Decisión guardada.'));
    end;
  except
    on E: EArgumentException do
      FalloIde(AResponse, 400, E.Message);
  end;
end;

class procedure TControladorIde.Hallazgo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LError: string;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  if THallazgos.Marcar(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0), LowerCase(Trim(ParametroCuerpo(ARequest, 'estado'))), '',
    LError) then
    Hecho(AResponse, Tr('Hallazgo marcado.'))
  else
    FalloIde(AResponse, 400, LError);
end;

class procedure TControladorIde.Recoger(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRuta: string;
  LLinea: Integer;
  LRaiz, LAbrir: TJSONObject;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LRaiz := TJSONObject.Create;
  try
    if TColaIde.Recoger(LRuta, LLinea) then
    begin
      LAbrir := TJSONObject.Create;
      LRaiz.AddPair('abrir', LAbrir);
      LAbrir.AddPair('ruta', LRuta);
      LAbrir.AddPair('linea', TJSONNumber.Create(LLinea));
    end
    else
      LRaiz.AddPair('abrir', TJSONNull.Create);
    ResponderIde(AResponse, 200, LRaiz.ToJSON);
  finally
    LRaiz.Free;
  end;
end;

class procedure TControladorIde.Ver(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
begin
  AResponse.ContentType := 'text/plain; charset=utf-8';
  if not TAplicacion.Configuracion.ExtensionIde then
  begin
    AResponse.StatusCode := 403;
    AResponse.Content := Tr('Está apagado: pon ExtensionIde=1 en Estado y reinicia el servidor.');
    Exit;
  end;
  LId := TNotas.IdArchivo(Trim(ParametroConsulta(ARequest, 'ruta')));
  if LId = 0 then
  begin
    AResponse.StatusCode := 404;
    AResponse.Content := Tr('Este archivo no está en ningún trabajo de MiGuguel.');
    Exit;
  end;
  AResponse.StatusCode := 302;
  AResponse.SetCustomHeader('Location', '/archivo/ver?id=' + IntToStr(LId));
end;

end.
