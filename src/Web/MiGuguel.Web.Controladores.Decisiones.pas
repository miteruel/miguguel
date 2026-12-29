// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Decisiones;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Diario de decisiones (/decisiones): por qué cambió o se dejó un archivo. Recibe ids de archivo, nunca rutas: la
  /// ruta sale de la base de datos.
  /// </summary>
  TControladorDecisiones = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Nueva(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Eliminar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.DecisionesAbiertas,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Notas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorDecisiones = '<!--DECISIONES-->';

procedure Responder(AResponse: TWebResponse; const AHtml: string; ACodigo: Integer = 200);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := AHtml;
end;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

/// <summary>
/// Lista de decisiones. Con AArchivo, las de ese archivo; sin él, las más recientes de todo el índice. La que se guardó desde un
/// encargo para varios archivos sale una vez, con todos.
/// </summary>
function ListaDecisiones(const ADecisiones: TArray<TDecision>; AArchivo: Integer): string;
var
  LDecision, LAnterior: TDecision;
begin
  if Length(ADecisiones) = 0 then
    Exit('<p class="resumen">' + Tr('Todavía no hay decisiones registradas.') + '</p>');
  Result := '';
  LAnterior := Default(TDecision);
  for LDecision in ADecisiones do
  begin
    if (LDecision.Encargo = 0) or (LDecision.Encargo <> LAnterior.Encargo) or (LDecision.Texto <> LAnterior.Texto) then
      Result := Result + IfThen(Result = '', '', '</article>') + '<article class="decision"><p style="white-space:pre-wrap">' +
        Esc(LDecision.Texto) + '</p>';
    LAnterior := LDecision;
    Result := Result + '<p class="ruta">#' + IntToStr(LDecision.Id) + ' · ' + Esc(LDecision.Ruta) + ' · ' + Esc(LDecision.Autor) +
      ' · ' + Esc(LDecision.Creada) + ' ' + IfThen(LDecision.Encargo = 0, '', '· <a href="/encargo?id=' +
      IntToStr(LDecision.Encargo) + '">' + TrF('Encargo %d', [LDecision.Encargo]) + '</a> ') +
      '<form class="en-linea" hx-post="/decisiones/eliminar" hx-target="#decisiones" hx-swap="outerHTML">' +
      '<input type="hidden" name="id" value="' + IntToStr(LDecision.Id) + '">' +
      '<input type="hidden" name="archivo" value="' + IntToStr(AArchivo) + '">' +
      '<button type="submit" class="boton-enlace">' + Tr('Borrar') + '</button></form></p>';
  end;
  Result := Result + '</article>';
end;

/// <summary>Panel del archivo: formulario para una decisión nueva y sus decisiones.</summary>
function PanelDecisiones(AArchivo: Integer; const AAviso: string): string;
var
  LRuta: string;
begin
  LRuta := TBuscador.RutaArchivo(AArchivo);
  if LRuta = '' then
    Exit('<p class="aviso">' + Tr('El archivo ya no está en el índice.') + '</p>');
  Result := '<section id="decisiones" class="decisiones"><h2>' + Esc(LRuta) + '</h2>';
  if AAviso <> '' then
    Result := Result + '<p class="aviso">' + Esc(AAviso) + '</p>';
  // Las plantillas dan a todas las decisiones la misma forma, así se pueden comparar entre archivos.
  Result := Result +
    '<p class="plantillas-decision">' + Tr('Plantilla:') + ' ' +
    '<button type="button" class="boton-enlace" onclick="document.getElementById(''texto-decision'').value=' +
    '''' + Tr('Motivo: \n\nAlternativa descartada: \n\nRiesgo: ') + '''">' + Tr('Motivo, alternativa y riesgo') +
    '</button> ' +
    '<button type="button" class="boton-enlace" onclick="document.getElementById(''texto-decision'').value=' +
    '''' + Tr('Cambio: \n\nPor qué ahora: \n\nQuién lo revisa: ') + '''">' + Tr('Cambio y revisión') + '</button> ' +
    '<button type="button" class="boton-enlace" onclick="document.getElementById(''texto-decision'').value=' +
    '''[abierta] ''" title="' + Tr('Queda esperando a una persona hasta que otra decisión la cierre con [cerrada #id]') +
    '">' + Tr('Dejar abierta') + '</button></p>' +
    '<form hx-post="/decisiones/nueva" hx-target="#decisiones" hx-swap="outerHTML" class="decision-nueva">' +
    '<input type="hidden" name="archivo" value="' + IntToStr(AArchivo) + '">' +
    '<label>' + Tr('Decisión') + '<textarea id="texto-decision" name="texto" rows="3" maxlength="' + IntToStr(TDecisiones.MaxTexto) +
    '" required></textarea></label>' +
    '<label>' + Tr('Quién decide') + '<input type="text" name="autor" maxlength="' + IntToStr(TDecisiones.MaxAutor) +
    '"></label>' +
    '<button type="submit">' + Tr('Guardar decisión') + '</button></form>' +
    ListaDecisiones(TDecisiones.DeArchivo(LRuta), AArchivo) + '</section>';
end;

/// <summary>
/// Las decisiones que esperan a una persona (las que empiezan por [abierta] y no tienen cierre), de todo el índice, con desde cuándo
/// y de cuántos archivos depende su unidad. Lo mismo que la herramienta MCP decisiones_abiertas.
/// </summary>
function SeccionAbiertas: string;
const
  MaxMostradas = 40;
var
  LAbiertas: TArray<TDecisionAbierta>;
  LAbierta: TDecisionAbierta;
  LNumero, LDependientes: Integer;
begin
  Result := '<h2>' + Tr('Decisiones abiertas') + '</h2><p class="meta">' + Tr('Esperan a una persona. Una decisión se ' +
    'abre con un texto que empiece por <code>[abierta]</code> y se cierra con otra sobre el mismo archivo que empiece por ' +
    '<code>[cerrada #id]</code> (esa) o <code>[cerrada]</code> (todas las abiertas anteriores del archivo).') + '</p>';
  LAbiertas := TDecisionesAbiertas.Abiertas(TDecisiones.Todas, Now);
  if Length(LAbiertas) = 0 then
    Exit(Result + '<p class="resumen">' + Tr('No hay decisiones abiertas.') + '</p>');
  LNumero := 0;
  for LAbierta in LAbiertas do
  begin
    Inc(LNumero);
    if LNumero > MaxMostradas then
      Break;
    LDependientes := TDecisionesAbiertas.ContarDependientes(0, LAbierta.Ruta);
    Result := Result + '<article class="decision"><p>' + Esc(LAbierta.Texto) + '</p><p class="ruta">#' + IntToStr(LAbierta.Id) +
      ' · <a href="/decisiones?ruta=' + TNetEncoding.URL.Encode(LAbierta.Ruta) + '">' + Esc(LAbierta.Ruta) + '</a>' +
      IfThen(LAbierta.Autor <> '', ' · ' + Esc(LAbierta.Autor), '') + ' · ' + TrF('desde %s (%d días)',
      [Esc(Copy(LAbierta.Creada, 1, 10)), LAbierta.Dias]) +
      IfThen(LDependientes > 0, ' · ' + TrF('de ella dependen %d archivos que usan su unidad', [LDependientes]), '') +
      '</p></article>';
  end;
  if Length(LAbiertas) > MaxMostradas then
    Result := Result + '<p class="meta">' + TrF('... y %d más.', [Length(LAbiertas) - MaxMostradas]) + '</p>';
end;

class procedure TControladorDecisiones.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo: Integer;
  LCuerpo, LRuta: string;
begin
  LArchivo := StrToIntDef(ParametroConsulta(ARequest, 'archivo'), 0);
  // Una ruta escrita a mano (la de search_code): se busca el archivo indexado con esa ruta exacta.
  LRuta := Trim(ParametroConsulta(ARequest, 'ruta'));
  if (LArchivo <= 0) and (LRuta <> '') then
    LArchivo := TNotas.IdArchivo(LRuta);
  if LArchivo > 0 then
    LCuerpo := PanelDecisiones(LArchivo, '')
  else
  begin
    LCuerpo := '<section id="decisiones" class="decisiones">' +
      '<form method="get" action="/decisiones" class="decision-nueva"><label>' + Tr('Ruta de un archivo indexado') + ' ' +
      '<input type="text" name="ruta" size="60" value="' + Esc(LRuta) + '" required></label> ' +
      '<button type="submit">' + Tr('Abrir decisiones del archivo') + '</button></form>';
    if (LRuta <> '') and (LArchivo <= 0) then
      LCuerpo := LCuerpo + '<p class="aviso">' + TrF('No hay ningún archivo indexado con la ruta «%s».', [Esc(LRuta)]) +
        '</p>';
    LCuerpo := LCuerpo + SeccionAbiertas + '<h2>' + Tr('Últimas decisiones') + '</h2>' +
      ListaDecisiones(TDecisiones.Recientes, 0) + '</section>';
  end;
  Responder(AResponse, TPlantillas.Renderizar('decisiones.html').Replace(MarcadorDecisiones, LCuerpo));
end;

class procedure TControladorDecisiones.Nueva(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo: Integer;
  LRuta, LAviso: string;
begin
  LArchivo := StrToIntDef(ParametroCuerpo(ARequest, 'archivo'), 0);
  LRuta := TBuscador.RutaArchivo(LArchivo);
  if LRuta = '' then
  begin
    Responder(AResponse, '<p class="aviso">' + Tr('El archivo ya no está en el índice.') + '</p>', 404);
    Exit;
  end;
  LAviso := '';
  try
    TDecisiones.Agregar(LRuta, ParametroCuerpo(ARequest, 'texto'), ParametroCuerpo(ARequest, 'autor'));
  except
    on E: EArgumentException do
      LAviso := E.Message;
  end;
  Responder(AResponse, PanelDecisiones(LArchivo, LAviso));
end;

class procedure TControladorDecisiones.Eliminar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo: Integer;
begin
  TDecisiones.Eliminar(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0));
  LArchivo := StrToIntDef(ParametroCuerpo(ARequest, 'archivo'), 0);
  // Desde la lista general (sin archivo) se repinta esa lista, no el panel de un archivo.
  if LArchivo > 0 then
    Responder(AResponse, PanelDecisiones(LArchivo, ''))
  else
    Responder(AResponse, '<section id="decisiones" class="decisiones"><h2>' + Tr('Últimas decisiones') + '</h2>' +
      ListaDecisiones(TDecisiones.Recientes, 0) + '</section>');
end;

end.
