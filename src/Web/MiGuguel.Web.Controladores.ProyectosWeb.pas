// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.ProyectosWeb;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /proyectos-web: busca proyectos Pascal en GitHub y trae el que se elija como un trabajo más. Apagada sin
  /// ProyectosWebCarpeta. Solo pregunta a GitHub al pulsar un botón, y pide confirmación antes de bajar nada.
  /// </summary>
  TControladorProyectosWeb = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Confirmar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Lo que se está trayendo, o cómo acabó lo último. Se pide solo mientras está en marcha.</summary>
    class procedure Estado(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Traer(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Dejar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Math,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Aplicacion.ProyectosWeb,
  MiGuguel.Busqueda.ProyectosWeb,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.ProyectosWeb,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  /// <summary>Lo que se teclea en «orden» y va en la dirección, en el orden de TOrdenProyectos.</summary>
  Ordenes: array[TOrdenProyectos] of string = ('relevancia', 'estrellas', 'recientes');

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

procedure Responder(AResponse: TWebResponse; const ATitulo, ACuerpo: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(ATitulo))
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

procedure AlPrincipio(AResponse: TWebResponse);
begin
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', '/proyectos-web');
  AResponse.Content := '';
end;

function Volver: string;
begin
  Result := '<p><a href="/proyectos-web">' + Tr('Volver a buscar proyectos') + '</a></p>';
end;

function Aviso(const ATexto: string): string;
begin
  Result := '<p class="aviso">' + Esc(ATexto) + '</p>';
end;

function Apagado: string;
begin
  Result := '<p class="aviso">' + TrF('Está apagado. Para usarlo, escribe en %s la carpeta donde guardar los proyectos ' +
    '(en %s → Configuración) y reinicia MiGuguel.', ['<code>ProyectosWebCarpeta</code>', '<a href="/estado">' +
    Tr('Estado') + '</a>']) + '</p>';
end;

function EnMB(ABytes: Int64): string;
begin
  // Un proyecto de 20 KB no pesa «0,0 MB».
  if (ABytes > 0) and (ABytes < 100 * 1024) then
    Exit(IntToStr(Max(1, ABytes div 1024)) + ' KB');
  Result := FormatFloat('0.0', ABytes / (1024 * 1024)) + ' MB';
end;

function OrdenDe(const ATexto: string): TOrdenProyectos;
begin
  for Result := Low(TOrdenProyectos) to High(TOrdenProyectos) do
    if SameText(Ordenes[Result], ATexto) then
      Exit;
  Result := opRelevancia;
end;

function Opcion(AOrden, AElegido: TOrdenProyectos; const ATexto: string): string;
begin
  Result := '<option value="' + Ordenes[AOrden] + '"' + IfThen(AOrden = AElegido, ' selected') + '>' + Esc(ATexto) +
    '</option>';
end;

function Formulario(const ATexto: string; AOrden: TOrdenProyectos): string;
begin
  Result := '<form method="get" action="/proyectos-web" class="ambito"><input type="search" name="q" required ' +
    'maxlength="' + IntToStr(TProyectosWeb.MaximoTexto) + '" value="' + Esc(ATexto) + '" aria-label="' +
    Esc(Tr('Qué buscar')) + '" placeholder="' + Esc(Tr('sqlite, pdf, gráficos…')) + '"> <label>' + Tr('Orden') +
    ' <select name="orden">' + Opcion(opRelevancia, AOrden, Tr('Lo que mejor encaja')) +
    Opcion(opEstrellas, AOrden, Tr('Más estrellas')) + Opcion(opRecientes, AOrden, Tr('Cambios más recientes')) +
    '</select></label> <button type="submit">' + Tr('Buscar en GitHub') + '</button></form>';
end;

/// <summary>Una celda que no se parte y que en el móvil lleva delante su nombre.</summary>
function Celda(const AEtiqueta, AContenido: string): string;
begin
  Result := '<td data-etiqueta="' + Esc(AEtiqueta) + '" style="white-space:nowrap">' + AContenido + '</td>';
end;

function Fila(const AProyecto: TProyectoWeb): string;
var
  LAccion, LLicencia: string;
begin
  if TProyectosTraidos.YaEsta(AProyecto.Nombre) then
    LAccion := '<span class="meta">' + Tr('Ya lo tienes') + '</span>'
  else
    LAccion := '<a href="/proyectos-web/confirmar?nombre=' + Esc(AProyecto.Nombre) + '">' + Tr('Traer…') + '</a>';
  LLicencia := Esc(AProyecto.Licencia);
  if LLicencia = '' then
    LLicencia := '<span class="meta">' + Tr('sin indicar') + '</span>';
  Result := '<tr><td><a href="' + Esc(AProyecto.Url) + '" target="_blank" rel="noopener noreferrer">' +
    Esc(AProyecto.Nombre) + '</a>' + IfThen(AProyecto.Archivado, ' <span class="meta">[' + Tr('archivado') + ']</span>') +
    IfThen(AProyecto.Descripcion <> '', '<br><span class="meta">' + Esc(AProyecto.Descripcion) + '</span>') +
    '</td>' + Celda(Tr('Estrellas'), IntToStr(AProyecto.Estrellas)) + Celda(Tr('Último cambio'), Esc(AProyecto.Cambio)) +
    Celda(Tr('Licencia'), LLicencia) + Celda(Tr('Tamaño'), EnMB(AProyecto.TamanoKB * 1024)) + '<td>' + LAccion + '</td></tr>';
end;

function Resultados(const ATexto: string; AOrden: TOrdenProyectos; APagina: Integer): string;
var
  LProyectos: TArray<TProyectoWeb>;
  LProyecto: TProyectoWeb;
  LTotal, LPaginas: Integer;
  LBase: string;
begin
  try
    LProyectos := TBuscadorProyectos.Buscar(ATexto, AOrden, APagina, LTotal);
  except
    on E: EProyectosWeb do
      Exit(Aviso(E.Message));
  end;
  if Length(LProyectos) = 0 then
    Exit('<p class="vacio">' + Tr('GitHub no encuentra ningún proyecto Pascal con eso.') + '</p>');
  LPaginas := (Min(LTotal, TProyectosWeb.MaximoResultados) + TProyectosWeb.PorPagina - 1) div TProyectosWeb.PorPagina;
  Result := '<p class="resumen">' + TrF('%d proyectos. Página %d de %d.', [LTotal, APagina, LPaginas]) + '</p>' +
    '<table class="tabla"><thead><tr><th>' + Tr('Proyecto') + '</th><th>' + Tr('Estrellas') + '</th><th>' +
    Tr('Último cambio') + '</th><th>' + Tr('Licencia') + '</th><th title="' +
    Esc(Tr('Con toda su historia: lo que se baja suele ser menos.')) + '">' + Tr('Tamaño') + '</th><th>' + Tr('Acción') +
    '</th></tr></thead><tbody>';
  for LProyecto in LProyectos do
    Result := Result + Fila(LProyecto);
  Result := Result + '</tbody></table><p>';
  LBase := '<a href="/proyectos-web?q=' + TNetEncoding.URL.Encode(ATexto) + '&amp;orden=' + Ordenes[AOrden] +
    '&amp;pagina=';
  if APagina > 1 then
    Result := Result + LBase + IntToStr(APagina - 1) + '">' + Tr('Anterior') + '</a> ';
  if APagina < LPaginas then
    Result := Result + LBase + IntToStr(APagina + 1) + '">' + Tr('Siguiente') + '</a>';
  Result := Result + '</p>';
end;

function BloqueEstado: string;
var
  LEstado: TEstadoTraer;
  LTexto: string;
begin
  LEstado := TProyectosTraidos.Estado;
  if LEstado.EnMarcha then
  begin
    if LEstado.Fase = ftBajando then
      LTexto := TrF('Bajando %s: %s.', [Esc(LEstado.Nombre), EnMB(LEstado.Bytes)])
    else
      LTexto := TrF('Sacando el código de %s.', [Esc(LEstado.Nombre)]);
    Exit('<div id="trayendo" hx-get="/proyectos-web/estado" hx-trigger="load delay:1s" hx-swap="outerHTML">' +
      '<form method="post" action="/proyectos-web/dejar"><p class="resumen" role="status">' + LTexto +
      ' <button type="submit">' + Tr('Dejarlo') + '</button></p></form></div>');
  end;
  case LEstado.Fase of
    ftHecho:
      begin
        LTexto := TrF('%s ya está aquí, con %d archivos de código. Se está indexando: míralo en %s.',
          [Esc(LEstado.Nombre), LEstado.Archivos, '<a href="/trabajos">' + Tr('Trabajos') + '</a>']);
        if LEstado.Saltados > 0 then
          LTexto := LTexto + ' ' + TrF('Se saltaron %d archivos enormes o con una ruta demasiado larga.', [LEstado.Saltados]);
        Result := '<p class="resumen">' + LTexto + '</p>';
      end;
    ftFallo: Result := '<p class="aviso">' + TrF('No se pudo traer %s: %s', [Esc(LEstado.Nombre), Esc(LEstado.Error)]) + '</p>';
    ftDejado: Result := '<p class="resumen">' + TrF('Se dejó de traer %s. No ha quedado nada suyo.', [Esc(LEstado.Nombre)]) + '</p>';
  else
    Result := '';
  end;
end;

class procedure TControladorProyectosWeb.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTexto, LCuerpo: string;
  LOrden: TOrdenProyectos;
begin
  if TProyectosTraidos.Carpeta = '' then
  begin
    Responder(AResponse, Tr('Buscar proyectos Pascal'), Apagado);
    Exit;
  end;
  LTexto := Trim(ParametroConsulta(ARequest, 'q'));
  LOrden := OrdenDe(ParametroConsulta(ARequest, 'orden'));
  LCuerpo := '<p class="resumen">' + Tr('Busca proyectos Pascal publicados en GitHub y trae el que quieras para buscar ' +
    'en su código. GitHub recibe lo que escribas aquí, y solo cuando pulsas el botón.') + '</p>' + BloqueEstado +
    Formulario(LTexto, LOrden);
  if LTexto <> '' then
    LCuerpo := LCuerpo + Resultados(LTexto, LOrden, EnsureRange(StrToIntDef(ParametroConsulta(ARequest, 'pagina'), 1), 1,
      TProyectosWeb.MaximoResultados div TProyectosWeb.PorPagina));
  Responder(AResponse, Tr('Buscar proyectos Pascal'), LCuerpo);
end;

class procedure TControladorProyectosWeb.Confirmar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LProyecto: TProyectoWeb;
  LCuerpo: string;
begin
  if TProyectosTraidos.Carpeta = '' then
    LCuerpo := Apagado
  else
    try
      LProyecto := TBuscadorProyectos.Ficha(ParametroConsulta(ARequest, 'nombre'));
      LCuerpo := '<p><strong>' + Esc(LProyecto.Nombre) + '</strong> · ' + Esc(LProyecto.Descripcion) + '</p><ul><li>' +
        TrF('Licencia: %s', [Esc(IfThen(LProyecto.Licencia <> '', LProyecto.Licencia,
        Tr('sin indicar. Puedes leerlo; para reutilizarlo hace falta permiso de su autor.')))]) + '</li><li>' +
        TrF('Tamaño en GitHub: %s, con toda su historia. Lo que se baja suele ser menos.', [EnMB(LProyecto.TamanoKB * 1024)]) +
        '</li><li>' + TrF('Se guarda en %s.', ['<code>' + Esc(TProyectosWeb.Ruta(TProyectosTraidos.Carpeta,
        LProyecto.Nombre)) + '</code>']) + '</li></ul><p class="resumen">' + Tr('Se guardan solo el código Pascal, los ' +
        'formularios, la licencia y el léame, y se crea un trabajo visible, sin IA. No se ejecuta nada. Es código de ' +
        'otras personas: míralo antes de compilarlo.') + '</p>';
      if TProyectosTraidos.YaEsta(LProyecto.Nombre) then
        LCuerpo := LCuerpo + Aviso(Tr('Esa carpeta ya existe: ya lo tienes.'))
      else
        LCuerpo := LCuerpo + '<form method="post" action="/proyectos-web/traer"><input type="hidden" name="nombre" value="' +
          Esc(LProyecto.Nombre) + '"><input type="hidden" name="confirmar" value="1"><button type="submit">' +
          Tr('Traer el proyecto') + '</button></form>';
    except
      on E: EProyectosWeb do
        LCuerpo := Aviso(E.Message);
    end;
  Responder(AResponse, Tr('Traer un proyecto de GitHub'), LCuerpo + Volver);
end;

class procedure TControladorProyectosWeb.Estado(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := BloqueEstado;
end;

class procedure TControladorProyectosWeb.Traer(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LError: string;
begin
  LError := '';
  if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    LError := Tr('Falta la confirmación: usa el botón de la pantalla de confirmación.')
  else
    try
      TProyectosTraidos.Iniciar(ParametroCuerpo(ARequest, 'nombre'));
    except
      on E: EProyectosWeb do
        LError := E.Message;
      on E: ETrabajoInvalido do
        LError := E.Message;
    end;
  if LError = '' then
    AlPrincipio(AResponse)
  else
    Responder(AResponse, Tr('Traer un proyecto de GitHub'), Aviso(LError) + Volver);
end;

class procedure TControladorProyectosWeb.Dejar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  TProyectosTraidos.Dejar;
  AlPrincipio(AResponse);
end;

end.
