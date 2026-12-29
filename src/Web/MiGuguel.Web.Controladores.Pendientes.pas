// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Pendientes;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /pendientes?marca=&amp;raiz=&amp;carpeta=&amp;min=0|1&amp;pagina=N: los TODO, FIXME, HACK, XXX y BUG de los comentarios
  /// indexados, agrupados por marca. Los datos vienen de la base; el texto se escapa al construir el HTML.
  /// </summary>
  TControladorPendientes = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Pendientes,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorPendientes = '<!--PENDIENTES-->';

/// <summary>Enlace a la propia página con los filtros dados (sin el ámbito de otra marca).</summary>
function UrlPendientes(const AMarca, ARaiz, ACarpeta: string; AMinusculas: Boolean; APagina: Integer): string;
begin
  Result := '/pendientes?marca=' + TNetEncoding.URL.Encode(AMarca) +
    '&raiz=' + TNetEncoding.URL.Encode(ARaiz) +
    '&carpeta=' + TNetEncoding.URL.Encode(ACarpeta) +
    '&min=' + IfThen(AMinusculas, '1', '0') +
    '&pagina=' + IntToStr(APagina);
end;

/// <summary>Ruta del archivo relativa a su raíz, o la ruta completa si no cuelga de ella.</summary>
function RutaCorta(const ARuta, ARutaRaiz: string): string;
begin
  if (ARutaRaiz <> '') and SameText(Copy(ARuta, 1, Length(ARutaRaiz) + 1), ARutaRaiz + '\') then
    Result := Copy(ARuta, Length(ARutaRaiz) + 2, MaxInt)
  else
    Result := ARuta;
end;

/// <summary>Enlaces de la cabecera: uno por marca con su recuento, y uno para todas.</summary>
function Recuentos(const AResultado: TResultadoPendientes; const AMarca, ARaiz, ACarpeta: string;
  AMinusculas: Boolean): string;
var
  LTotal, I: Integer;
  LClase: string;
begin
  LTotal := 0;
  for I := 0 to Integer(Length(AResultado.Recuentos)) - 1 do
    Inc(LTotal, AResultado.Recuentos[I]);

  LClase := IfThen(AMarca = '', ' class="activa"', '');
  Result := '<a' + LClase + ' href="' + TPlantillas.Escapar(UrlPendientes('', ARaiz, ACarpeta, AMinusculas, 1)) +
    '">' + Tr('Todas') + ' <span>(' + IntToStr(LTotal) + ')</span></a>';

  for I := 0 to Integer(Length(MarcasPendientes)) - 1 do
  begin
    LClase := 'marca-' + LowerCase(MarcasPendientes[I]);
    if AMarca = MarcasPendientes[I] then
      LClase := LClase + ' activa';
    Result := Result + '<a class="' + LClase + '" href="' +
      TPlantillas.Escapar(UrlPendientes(MarcasPendientes[I], ARaiz, ACarpeta, AMinusculas, 1)) + '">' +
      MarcasPendientes[I] + ' <span>(' + IntToStr(AResultado.Recuentos[I]) + ')</span></a>';
  end;
end;

/// <summary>Filtros de la página: raíz, carpeta y casilla de minúsculas. La marca se conserva en un campo oculto.</summary>
function Formulario(const AMarca, ARaiz, ACarpeta: string; AMinusculas: Boolean; const ARaices: TArray<string>): string;
var
  LOpciones: string;
  I: Integer;
begin
  LOpciones := '<option value="">' + Tr('Todas') + '</option>';
  for I := 0 to Integer(Length(ARaices)) - 1 do
  begin
    LOpciones := LOpciones + '<option value="' + TPlantillas.Escapar(ARaices[I]) + '"';
    if SameText(ARaices[I], ARaiz) then
      LOpciones := LOpciones + ' selected';
    LOpciones := LOpciones + '>' + TPlantillas.Escapar(ARaices[I]) + '</option>';
  end;

  Result := '<form class="pendientes-filtros" method="get" action="/pendientes">' +
    '<input type="hidden" name="marca" value="' + TPlantillas.Escapar(AMarca) + '">' +
    '<label>' + Tr('Raíz') + ' <select name="raiz">' + LOpciones + '</select></label>' +
    '<label>' + Tr('Carpeta') + ' <input type="text" name="carpeta" value="' + TPlantillas.Escapar(ACarpeta) +
    '" placeholder="' + Tr('nombre o ruta completa') + '"></label>' +
    '<label class="casilla"><input type="checkbox" name="min" value="1"' + IfThen(AMinusculas, ' checked', '') +
    '> ' + Tr('También en minúsculas') + '</label>' +
    '<button type="submit">' + Tr('Aplicar') + '</button>' +
    '</form>';
end;

/// <summary>Una tarjeta de pendiente: marca, archivo y línea, texto, autor y rutina, con enlace al visor.</summary>
function Tarjeta(const APendiente: TPendiente): string;
var
  LMeta: string;
begin
  LMeta := '';
  if APendiente.Autor <> '' then
    LMeta := TrF('Autor: %s', [APendiente.Autor]);
  if APendiente.Rutina <> '' then
    LMeta := IfThen(LMeta <> '', LMeta + ' · ', '') + TrF('en %s', [APendiente.Rutina]);

  Result := '<li class="pendiente">' +
    '<div class="pendiente-cabecera">' +
    '<span class="pendiente-archivo">' + TPlantillas.Escapar(APendiente.Raiz) + ' · ' +
    TPlantillas.Escapar(RutaCorta(APendiente.Ruta, APendiente.RutaRaiz)) + '</span>' +
    '<span class="pendiente-linea">' + TrF('línea %d', [APendiente.Linea]) + '</span>' +
    '<a class="pendiente-ver" href="/archivo/ver?id=' + IntToStr(APendiente.ArchivoId) +
    '&amp;linea=' + IntToStr(APendiente.Linea) + '#L' + IntToStr(APendiente.Linea) + '">' + Tr('Ver') +
    '</a>' +
    '</div>' +
    IfThen(APendiente.Texto <> '', '<p class="pendiente-texto">' + TPlantillas.Escapar(APendiente.Texto) + '</p>',
      '<p class="pendiente-texto vacio">' + Tr('(sin texto)') + '</p>') +
    IfThen(LMeta <> '', '<p class="pendiente-meta">' + TPlantillas.Escapar(LMeta) + '</p>', '') +
    '</li>';
end;

/// <summary>Lista de pendientes agrupada por marca (un encabezado por cada cambio de marca).</summary>
function Lista(const AItems: TArray<TPendiente>): string;
var
  LMarcaActual: string;
  I: Integer;
begin
  if Length(AItems) = 0 then
    Exit('<p class="resumen">' + Tr('No hay pendientes con estos filtros.') + '</p>');

  Result := '';
  LMarcaActual := '';
  for I := 0 to Integer(Length(AItems)) - 1 do
  begin
    if AItems[I].Marca <> LMarcaActual then
    begin
      if LMarcaActual <> '' then
        Result := Result + '</ol></section>';
      LMarcaActual := AItems[I].Marca;
      Result := Result + '<section class="grupo-marca marca-' + LowerCase(LMarcaActual) + '">' +
        '<h2><span class="marca-etiqueta">' + LMarcaActual + '</span></h2><ol class="pendientes-lista">';
    end;
    Result := Result + Tarjeta(AItems[I]);
  end;
  Result := Result + '</ol></section>';
end;

/// <summary>Navegación anterior / siguiente conservando los filtros.</summary>
function Paginacion(const AMarca, ARaiz, ACarpeta: string; AMinusculas: Boolean; APagina, ATotal: Integer): string;
var
  LPaginas: Integer;
  LAnterior, LSiguiente: string;
begin
  LPaginas := (ATotal + TamanoPaginaPendientes - 1) div TamanoPaginaPendientes;
  if LPaginas <= 1 then
    Exit('');

  if APagina > 1 then
    LAnterior := '<a href="' + TPlantillas.Escapar(UrlPendientes(AMarca, ARaiz, ACarpeta, AMinusculas, APagina - 1)) +
      '">' + Tr('Anterior') + '</a>'
  else
    LAnterior := '<span class="inactivo">' + Tr('Anterior') + '</span>';

  if APagina < LPaginas then
    LSiguiente := '<a href="' + TPlantillas.Escapar(UrlPendientes(AMarca, ARaiz, ACarpeta, AMinusculas, APagina + 1)) +
      '">' + Tr('Siguiente') + '</a>'
  else
    LSiguiente := '<span class="inactivo">' + Tr('Siguiente') + '</span>';

  Result := '<nav class="pendientes-paginas">' + LAnterior + '<span>' + TrF('Página %d de %d', [APagina, LPaginas]) +
    '</span>' + LSiguiente + '</nav>';
end;

class procedure TControladorPendientes.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LFiltro: TFiltroPendientes;
  LResultado: TResultadoPendientes;
  LMinusculas: Boolean;
  LCuerpo, LResumen, LTexto: string;
  LInicio, LFin: Integer;
begin
  LFiltro := Default(TFiltroPendientes);
  LFiltro.Marca := MarcaValida(ParametroConsulta(ARequest, 'marca'));
  LFiltro.Raiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  LFiltro.Carpeta := Trim(ParametroConsulta(ARequest, 'carpeta'));
  LMinusculas := ParametroConsulta(ARequest, 'min') = '1';
  LFiltro.IncluirMinusculas := LMinusculas;
  LFiltro.Pagina := StrToIntDef(ParametroConsulta(ARequest, 'pagina'), 1);
  if LFiltro.Pagina < 1 then
    LFiltro.Pagina := 1;

  LResultado := TBuscadorPendientes.Consultar(LFiltro);

  if LResultado.Total = 0 then
    LResumen := Tr('Ningún pendiente con estos filtros.')
  else
  begin
    LInicio := (LFiltro.Pagina - 1) * TamanoPaginaPendientes + 1;
    LFin := LInicio + Integer(Length(LResultado.Items)) - 1;
    LResumen := TrF('%d pendientes. Mostrando %d–%d.', [LResultado.Total, LInicio, LFin]);
  end;
  if LResultado.Truncado then
    LResumen := LResumen + ' ' + TrF('Aviso: se han leído solo las primeras %d líneas con marca; la lista puede estar ' +
      'incompleta. Acota con una raíz o una carpeta.', [LimiteFilasPendientes]);

  LCuerpo :=
    '<nav class="pendientes-marcas" aria-label="' + Tr('Marcas') + '">' +
    Recuentos(LResultado, LFiltro.Marca, LFiltro.Raiz, LFiltro.Carpeta, LMinusculas) + '</nav>' +
    Formulario(LFiltro.Marca, LFiltro.Raiz, LFiltro.Carpeta, LMinusculas, TBuscadorPendientes.Raices) +
    '<p class="pendientes-total">' + TPlantillas.Escapar(LResumen) + '</p>' +
    Paginacion(LFiltro.Marca, LFiltro.Raiz, LFiltro.Carpeta, LMinusculas, LFiltro.Pagina, LResultado.Total) +
    Lista(LResultado.Items) +
    Paginacion(LFiltro.Marca, LFiltro.Raiz, LFiltro.Carpeta, LMinusculas, LFiltro.Pagina, LResultado.Total);

  LTexto := TPlantillas.Renderizar('pendientes.html').Replace(MarcadorPendientes, LCuerpo);
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := LTexto;
end;

end.
