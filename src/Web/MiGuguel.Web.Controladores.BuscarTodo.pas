// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.BuscarTodo;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Buscar en todo, para una persona: GET /buscar-todo?q=&amp;fuente=&amp;trabajo=&amp;agente=&amp;dias=. Sin fuente, la página sale enseguida
  /// y cada fuente llega por su lado (GET /buscar-todo/fuente, htmx), para que git no retrase a las demás. Ninguna herramienta
  /// MCP da esto a un agente.
  /// </summary>
  TControladorBuscarTodo = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Fuente(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Busqueda.Todo,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MaxTexto = 200;
  MaxDias = 3650;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function FiltroDe(ARequest: TWebRequest): TFiltroTodo;
begin
  Result := Default(TFiltroTodo);
  Result.Texto := Copy(Trim(ParametroConsulta(ARequest, 'q')), 1, MaxTexto);
  Result.Trabajo := Copy(Trim(ParametroConsulta(ARequest, 'trabajo')), 1, 120);
  Result.Agente := Copy(Trim(ParametroConsulta(ARequest, 'agente')), 1, 120);
  if not TryStrToInt(ParametroConsulta(ARequest, 'dias'), Result.Dias) or (Result.Dias < 0) or (Result.Dias > MaxDias) then
    Result.Dias := 0;
  Result.ConGugu := (TAplicacion.Configuracion <> nil) and TAplicacion.Configuracion.GuguLlm;
end;

function Parametros(const AFiltro: TFiltroTodo; AFuente: TFuenteTodo): string;
begin
  Result := 'q=' + TNetEncoding.URL.Encode(AFiltro.Texto) + '&trabajo=' + TNetEncoding.URL.Encode(AFiltro.Trabajo) + '&agente=' +
    TNetEncoding.URL.Encode(AFiltro.Agente) + '&dias=' + IntToStr(AFiltro.Dias) + '&fuente=' + TBuscadorTodo.Codigo(AFuente);
end;

function Resultados(AFuente: TFuenteTodo; const AFiltro: TFiltroTodo): string;
var
  LRespuesta: TRespuestaTodo;
  LResultado: TResultadoTodo;
  LTitulo: string;
begin
  LRespuesta := TBuscadorTodo.Buscar(AFuente, AFiltro);
  Result := IfThen(LRespuesta.Aviso = '', '', '<p class="meta">' + Esc(LRespuesta.Aviso) + '</p>');
  if Length(LRespuesta.Resultados) = 0 then
    Exit(Result + '<p class="meta">' + Tr('Nada.') + '</p>');
  Result := Result + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' + Tr('Qué es') +
    '</th><th>' + Tr('Resultado') + '</th><th>' + Tr('Trabajo') + '</th></tr></thead><tbody>';
  for LResultado in LRespuesta.Resultados do
  begin
    LTitulo := Esc(IfThen(LResultado.Titulo = '', Tr('(sin texto)'), LResultado.Titulo));
    if LResultado.Enlace <> '' then
      LTitulo := '<a href="' + Esc(LResultado.Enlace) + '">' + LTitulo + '</a>';
    Result := Result + '<tr><td>' + Esc(LResultado.Fecha) + '</td><td>' + Esc(LResultado.Clase) + '</td><td>' + LTitulo +
      IfThen(LResultado.Extracto = '', '', '<br><small>' + Esc(LResultado.Extracto) + '</small>') + IfThen(LResultado.Agente = '',
      '', '<br><small class="meta">' + Esc(LResultado.Agente) + '</small>') + '</td><td>' +
      Esc(LResultado.Trabajo).Replace(#10, '<br>') + '</td></tr>';
  end;
  Result := Result + '</tbody></table></div>';
  if LRespuesta.HayMas then
  begin
    Result := Result + '<p class="meta">' + TrF('Hay más: solo salen los %d más recientes de cada clase. Añade palabras o un filtro.',
      [TBuscadorTodo.MaxPorFuente]);
    if AFuente = ftCodigo then
      Result := Result + ' <a href="/buscar?q=' + TNetEncoding.URL.Encode(AFiltro.Texto) + '">' + Tr('Verlos todos en Buscar') + '</a>';
    Result := Result + '</p>';
  end;
end;

function Formulario(const AFiltro: TFiltroTodo; AHayFuente: Boolean; AFuente: TFuenteTodo): string;
var
  LFuente: TFuenteTodo;
begin
  Result := '<form method="get" action="/buscar-todo" class="ambito"><input type="search" name="q" value="' + Esc(AFiltro.Texto) +
    '" placeholder="' + Esc(Tr('Palabras, o una "frase exacta"')) + '" aria-label="' + Esc(Tr('Buscar')) + '" maxlength="' +
    IntToStr(MaxTexto) + '" autofocus><select name="fuente" aria-label="' + Esc(Tr('Dónde')) + '"><option value="">' +
    Tr('En todo') + '</option>';
  for LFuente := Low(TFuenteTodo) to High(TFuenteTodo) do
    Result := Result + '<option value="' + TBuscadorTodo.Codigo(LFuente) + '"' + IfThen(AHayFuente and (LFuente = AFuente),
      ' selected', '') + '>' + Esc(TBuscadorTodo.Nombre(LFuente)) + '</option>';
  Result := Result + '</select><input type="text" name="trabajo" value="' + Esc(AFiltro.Trabajo) + '" placeholder="' +
    Esc(Tr('Trabajo')) + '" aria-label="' + Esc(Tr('Trabajo')) + '" maxlength="120"><input type="text" name="agente" value="' +
    Esc(AFiltro.Agente) + '" placeholder="' + Esc(Tr('Agente o autor')) + '" aria-label="' + Esc(Tr('Agente o autor')) +
    '" maxlength="120"><input type="number" name="dias" min="0" max="' + IntToStr(MaxDias) + '" value="' +
    IfThen(AFiltro.Dias = 0, '', IntToStr(AFiltro.Dias)) + '" placeholder="' + Esc(Tr('Días')) + '" aria-label="' + Esc(Tr('Días')) +
    '" title="' + Esc(Tr('Días hacia atrás; vacío, sin límite')) + '"> <button type="submit">' + Tr('Buscar') + '</button></form>';
end;

class procedure TControladorBuscarTodo.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LFiltro: TFiltroTodo;
  LFuente, LElegida: TFuenteTodo;
  LHayFuente: Boolean;
  LCuerpo, LRuta: string;
begin
  LFiltro := FiltroDe(ARequest);
  LHayFuente := TBuscadorTodo.DeCodigo(ParametroConsulta(ARequest, 'fuente'), LElegida);
  LCuerpo := '<h2>' + Tr('Buscar en todo') + '</h2><p class="resumen">' + Tr('Por qué se hizo, qué se hizo y dónde está: encargos, ' +
    'decisiones, commits, bitácora, diálogos y código a la vez. Tienen que salir todas las palabras; no importan los acentos ni ' +
    'las mayúsculas (en los commits, los acentos sí).') + '</p>' + Formulario(LFiltro, LHayFuente, LElegida);
  if LFiltro.Texto <> '' then
    for LFuente := Low(TFuenteTodo) to High(TFuenteTodo) do
    begin
      if LHayFuente and (LFuente <> LElegida) then
        Continue;
      LCuerpo := LCuerpo + '<section><h3>' + Esc(TBuscadorTodo.Nombre(LFuente)) + '</h3>';
      if LHayFuente then
        LCuerpo := LCuerpo + Resultados(LFuente, LFiltro)
      else
      begin
        LRuta := Parametros(LFiltro, LFuente);
        // Sin JavaScript queda el enlace, que lleva a la misma búsqueda solo en esa fuente.
        LCuerpo := LCuerpo + '<div hx-get="' + Esc('/buscar-todo/fuente?' + LRuta) + '" hx-trigger="load" hx-swap="innerHTML">' +
          '<p class="meta"><a href="' + Esc('/buscar-todo?' + LRuta) + '">' + Tr('Buscando…') + '</a></p></div>';
      end;
      LCuerpo := LCuerpo + '</section>';
    end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace('<!--PROYECTO-->', LCuerpo);
end;

class procedure TControladorBuscarTodo.Fuente(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LFuente: TFuenteTodo;
begin
  AResponse.ContentType := TipoHtml;
  if TBuscadorTodo.DeCodigo(ParametroConsulta(ARequest, 'fuente'), LFuente) then
  begin
    AResponse.StatusCode := 200;
    AResponse.Content := Resultados(LFuente, FiltroDe(ARequest));
  end
  else
  begin
    AResponse.StatusCode := 400;
    AResponse.Content := '<p class="aviso">' + Tr('Esa fuente no existe.') + '</p>';
  end;
end;

end.
