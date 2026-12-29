// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Custom.Codigo;

// Rutas de los proyectos custom de TuGuguel para moverse por el código indexado:
// - /archivo?id=N: un archivo del índice con sus números de línea (se pide por id, nunca por ruta).
// - /dependencias?unidad=X: qué usa una unidad y quién la usa, con enlaces para seguir.
// - /api/buscar, /api/usos y /api/dependencias: lo mismo en JSON, para scripts.
// - POST /mcp: el servidor MCP del proyecto (MiGuguel.Web.Custom.Mcp), solo para clientes locales y, si custom.ini tiene
//   McpToken, solo con «Authorization: Bearer <token>».
// Se registra sola en el enrutador mínimo (TRegistroRutas). No se enlaza en MiGuguel.dpr: su registro taparía rutas de
// MiGuguel con el mismo patrón.

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesCodigo: TArray<TDefinicionRuta>;
function DespacharCodigo(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  System.JSON,
  System.NetEncoding,
  System.SysUtils,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Nucleo.DireccionLocal,
  MiGuguel.Web.Custom.Arranque,
  MiGuguel.Web.Custom.Consultas,
  MiGuguel.Web.Custom.Mcp,
  MiGuguel.Web.Custom.Pagina,
  MiGuguel.Web.Parametros;

const
  TipoJson = 'application/json; charset=utf-8';

procedure ResponderHtml(const ATitulo, ACuerpo, AActiva: string; AResponse: TWebResponse; AEstado: Integer = 200);
begin
  AResponse.StatusCode := AEstado;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaMinima(ATitulo, ACuerpo, AActiva);
end;

procedure ResponderJson(AObjeto: TJSONObject; AResponse: TWebResponse);
begin
  try
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoJson;
    AResponse.Content := AObjeto.ToJSON;
  finally
    AObjeto.Free;
  end;
end;

function Url(const ATexto: string): string;
begin
  Result := TNetEncoding.URL.Encode(ATexto);
end;

procedure PaginaArchivo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LLeido: TArchivoLeido;
  LCuerpo: string;
  LLinea, I: Integer;
  LTexto: TStringBuilder;
begin
  LLeido := TConsultasCustom.LeerArchivo(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0));
  if LLeido.Motivo <> '' then
  begin
    ResponderHtml('Archivo', '<p class="vacio-minimo">' + EscaparHtml(LLeido.Motivo) + '</p>', '', AResponse, 404);
    Exit;
  end;
  LLinea := StrToIntDef(ParametroConsulta(ARequest, 'linea'), 0);
  LTexto := TStringBuilder.Create;
  try
    LTexto.Append('<section class="panel-minimo"><p><code>').Append(EscaparHtml(LLeido.Ruta)).Append('</code></p>')
      .Append('<p class="ayuda">').Append(Length(LLeido.Lineas)).Append(' líneas.</p></section>')
      .Append('<ol class="lineas-minimas">');
    for I := 0 to High(LLeido.Lineas) do
    begin
      LTexto.Append('<li id="l').Append(I + 1).Append('"');
      if I + 1 = LLinea then
        LTexto.Append(' class="linea-marcada"');
      LTexto.Append('><span class="numero-linea">').Append(I + 1).Append('</span><code>')
        .Append(EscaparHtml(LLeido.Lineas[I])).Append('</code></li>');
    end;
    LTexto.Append('</ol>');
    LCuerpo := LTexto.ToString;
  finally
    LTexto.Free;
  end;
  ResponderHtml(ExtractFileName(LLeido.Ruta), LCuerpo, '', AResponse);
end;

function ListaRelaciones(const ATitulo, AVacio: string; const ARelaciones: TArray<TRelacionUnidad>): string;
var
  LRelacion: TRelacionUnidad;
begin
  Result := '<section class="panel-minimo"><h2>' + EscaparHtml(ATitulo) + ' (' + IntToStr(Length(ARelaciones)) + ')</h2>';
  if Length(ARelaciones) = 0 then
    Exit(Result + '<p class="vacio-minimo">' + EscaparHtml(AVacio) + '</p></section>');
  Result := Result + '<ul>';
  for LRelacion in ARelaciones do
  begin
    Result := Result + '<li><a href="/dependencias?unidad=' + EscaparHtml(Url(LRelacion.Nombre)) + '">' +
      EscaparHtml(LRelacion.Nombre) + '</a> <span class="ayuda">' + EscaparHtml(LRelacion.Seccion) + '</span>';
    if LRelacion.ArchivoId > 0 then
      Result := Result + ' · <a href="/archivo?id=' + IntToStr(LRelacion.ArchivoId) + '">ver archivo</a>'
    else
      Result := Result + ' <span class="ayuda">(no indexada)</span>';
    Result := Result + '</li>';
  end;
  Result := Result + '</ul></section>';
end;

procedure PaginaDependencias(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LUnidad, LCuerpo: string;
  LUsa, LUsadaPor: TArray<TRelacionUnidad>;
begin
  LUnidad := Trim(ParametroConsulta(ARequest, 'unidad'));
  LCuerpo := '<section class="panel-minimo"><form class="formulario-minimo" method="get" action="/dependencias">' +
    '<label>Unidad<input type="search" name="unidad" value="' + EscaparHtml(LUnidad) + '" autofocus ' +
    'placeholder="Nombre de la unidad, también con puntos"></label>' +
    '<button class="boton-minimo" type="submit">Ver</button></form>' +
    '<p class="ayuda">Qué unidades usa (sus cláusulas uses) y cuáles la usan. Pulsa un nombre para seguir.</p></section>';
  if LUnidad = '' then
    LCuerpo := LCuerpo + '<p class="vacio-minimo">Escribe el nombre de una unidad.</p>'
  else
  begin
    TConsultasCustom.Dependencias(LUnidad, LUsa, LUsadaPor);
    LCuerpo := LCuerpo + ListaRelaciones('Usa', 'No usa ninguna unidad, o no está en el índice.', LUsa) +
      ListaRelaciones('La usan', 'Ninguna unidad indexada la usa.', LUsadaPor);
  end;
  ResponderHtml('Dependencias', LCuerpo, '/dependencias', AResponse);
end;

function Limite(ARequest: TWebRequest): Integer;
begin
  Result := StrToIntDef(ParametroConsulta(ARequest, 'limit'), 20);
end;

procedure Mcp(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRespuesta: string;
begin
  if not (TDireccionLocal.EsLocal(ARequest.GetFieldByName('Host')) and
    TDireccionLocal.EsLocal(ARequest.GetFieldByName('Origin'))) then
  begin
    AResponse.StatusCode := 403;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := 'Origen no permitido.';
    Exit;
  end;
  if not TMcpCustom.TokenValido(ARequest.GetFieldByName('Authorization'), TArranqueCustom.McpToken) then
  begin
    AResponse.StatusCode := 401;
    AResponse.SetCustomHeader('WWW-Authenticate', 'Bearer');
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := 'Falta el token del MCP de este proyecto (McpToken de custom.ini): Authorization: Bearer <token>.';
    Exit;
  end;
  if Length(ARequest.RawContent) > TMcpCustom.MaxCuerpo then
  begin
    AResponse.StatusCode := 413;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := 'Mensaje demasiado grande.';
    Exit;
  end;
  LRespuesta := TMcpCustom.Procesar(TEncoding.UTF8.GetString(ARequest.RawContent));
  if LRespuesta = '' then
  begin
    // Notificación: aceptada, sin cuerpo.
    AResponse.StatusCode := 202;
    AResponse.Content := '';
    Exit;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoJson;
  AResponse.Content := LRespuesta;
end;

procedure McpGet(AResponse: TWebResponse);
begin
  // Sin flujo SSE: el cliente debe usar POST.
  AResponse.StatusCode := 405;
  AResponse.SetCustomHeader('Allow', 'POST');
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.Content := 'El servidor MCP de este proyecto solo atiende POST /mcp.';
end;

function DefinicionesCodigo: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/archivo', rwCustomArchivo),
    Definir('GET', '/dependencias', rwCustomDependencias),
    Definir('GET', '/api/buscar', rwCustomApiBuscar),
    Definir('GET', '/api/usos', rwCustomApiUsos),
    Definir('GET', '/api/dependencias', rwCustomApiDependencias),
    Definir('POST', '/mcp', rwCustomMcp),
    Definir('GET', '/mcp', rwCustomMcpGet)
  ];
end;

function DespacharCodigo(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwCustomArchivo: PaginaArchivo(ARequest, AResponse);
    rwCustomDependencias: PaginaDependencias(ARequest, AResponse);
    rwCustomApiBuscar: ResponderJson(TConsultasCustom.BuscarJson(ParametroConsulta(ARequest, 'q'), Limite(ARequest)), AResponse);
    rwCustomApiUsos: ResponderJson(TConsultasCustom.UsosJson(ParametroConsulta(ARequest, 'nombre'), Limite(ARequest)), AResponse);
    rwCustomApiDependencias: ResponderJson(TConsultasCustom.DependenciasJson(ParametroConsulta(ARequest, 'unidad')), AResponse);
    rwCustomMcp: Mcp(ARequest, AResponse);
    rwCustomMcpGet: McpGet(AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesCodigo, DespacharCodigo);

end.
