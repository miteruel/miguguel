// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Notas;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Notas y etiquetas sobre archivos. /notas lista y filtra todas; el resto son fragmentos htmx que se cargan dentro de
  /// la tarjeta de un resultado (GET /notas/archivo) y la actualizan al guardar (POST /notas) o borrar (POST
  /// /notas/eliminar). El cliente solo manda ids: la ruta del archivo siempre sale de la base de datos.
  /// </summary>
  TControladorNotas = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure DeArchivo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Guardar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Eliminar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.Notas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

procedure Responder(AResponse: TWebResponse; const ACuerpo: string; ACodigo: Integer = 200);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := ACuerpo;
end;

function EtiquetasHtml(const AEtiquetas: TArray<string>): string;
var
  LEtiqueta: string;
begin
  Result := '';
  for LEtiqueta in AEtiquetas do
    Result := Result + '<a class="etiqueta" href="/notas?etiqueta=' + TNetEncoding.URL.Encode(LEtiqueta) + '">' +
      Esc(LEtiqueta) + '</a> ';
end;

/// <summary>Panel de notas de un archivo: la lista, con su botón de borrar, y el formulario para añadir una.</summary>
function PanelArchivo(AArchivoId: Integer; const AError: string): string;
var
  LRuta, LId, LDatalist: string;
  LNotas: TArray<TNota>;
  LNota: TNota;
  LEtiquetas: TArray<TEtiquetaUso>;
  I: Integer;
begin
  LRuta := TBuscador.RutaArchivo(AArchivoId);
  if LRuta = '' then
    Exit('<p class="vacio">' + Tr('El archivo ya no está en el índice.') + '</p>');
  LId := IntToStr(AArchivoId);
  LNotas := TNotas.DeArchivo(LRuta);

  Result := '<div class="notas-panel">';
  if AError <> '' then
    Result := Result + '<p class="error">' + Esc(AError) + '</p>';
  if Length(LNotas) = 0 then
    Result := Result + '<p class="meta">' + Tr('Este archivo no tiene notas.') + '</p>'
  else
  begin
    Result := Result + '<ul class="notas">';
    for LNota in LNotas do
    begin
      Result := Result + '<li>';
      if LNota.Simbolo <> '' then
        Result := Result + '<strong>' + Esc(LNota.Simbolo) + '</strong>: ';
      Result := Result + '<span class="texto-nota">' + Esc(LNota.Texto) + '</span> ' + EtiquetasHtml(LNota.Etiquetas) +
        '<small class="meta">' + Esc(LNota.Modificada) + '</small> ' +
        '<button type="button" class="borrar" aria-label="' + Tr('Borrar la nota') + '" hx-post="/notas/eliminar" ' +
        'hx-vals="{&quot;id&quot;:' + IntToStr(LNota.Id) + ',&quot;archivo&quot;:' + LId + '}" hx-target="#notas-' +
        LId + '" hx-swap="innerHTML" hx-confirm="' + Tr('¿Borrar esta nota?') + '">✕</button></li>';
    end;
    Result := Result + '</ul>';
  end;

  // Etiquetas ya usadas, como ayuda al escribir.
  LDatalist := '';
  LEtiquetas := TNotas.Etiquetas;
  for I := 0 to Integer(Length(LEtiquetas)) - 1 do
    if I < 20 then
      LDatalist := LDatalist + '<option value="' + Esc(LEtiquetas[I].Nombre) + '">';

  Result := Result + '<form class="nueva-nota" hx-post="/notas" hx-target="#notas-' + LId + '" hx-swap="innerHTML">' +
    '<input type="hidden" name="archivo" value="' + LId + '">' +
    '<input name="simbolo" placeholder="' + Tr('Rutina o clase (opcional)') + '" maxlength="' +
    IntToStr(TNotas.MaxSimbolo) + '">' +
    '<textarea name="texto" rows="2" required maxlength="' + IntToStr(TNotas.MaxTexto) +
    '" placeholder="' + Tr('Escribe una nota sobre este archivo') + '"></textarea>' +
    '<input name="etiquetas" list="etiquetas-' + LId + '" placeholder="' +
    Tr('Etiquetas separadas por comas: revisar, urgente') + '">' +
    '<datalist id="etiquetas-' + LId + '">' + LDatalist + '</datalist>' +
    '<button type="submit">' + Tr('Guardar nota') + '</button></form></div>';
end;

class procedure TControladorNotas.DeArchivo(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  Responder(AResponse, PanelArchivo(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0), ''));
end;

class procedure TControladorNotas.Guardar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivoId: Integer;
  LRuta, LError: string;
begin
  LArchivoId := StrToIntDef(ParametroCuerpo(ARequest, 'archivo'), 0);
  LRuta := TBuscador.RutaArchivo(LArchivoId);
  if LRuta = '' then
  begin
    Responder(AResponse, '<p class="error">' + Tr('El archivo ya no está en el índice.') + '</p>', 404);
    Exit;
  end;
  LError := '';
  try
    TNotas.Agregar(LRuta, ParametroCuerpo(ARequest, 'simbolo'), ParametroCuerpo(ARequest, 'texto'),
      ParametroCuerpo(ARequest, 'etiquetas'));
  except
    on E: EArgumentException do
      LError := E.Message;
  end;
  Responder(AResponse, PanelArchivo(LArchivoId, LError));
end;

class procedure TControladorNotas.Eliminar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivoId: Integer;
begin
  TNotas.Eliminar(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0));
  LArchivoId := StrToIntDef(ParametroCuerpo(ARequest, 'archivo'), 0);
  // Desde una tarjeta se repinta su panel; desde la página /notas el elemento se quita y no hay nada que devolver.
  if LArchivoId > 0 then
    Responder(AResponse, PanelArchivo(LArchivoId, ''))
  else
    Responder(AResponse, '');
end;

class procedure TControladorNotas.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTexto, LEtiqueta, LCuerpo, LUrlBase, LRuta: string;
  LPagina, LTotal, LPaginas, LId: Integer;
  LNotas: TArray<TNota>;
  LNota: TNota;
  LEtiquetas: TArray<TEtiquetaUso>;
  LUso: TEtiquetaUso;
begin
  LTexto := Trim(ParametroConsulta(ARequest, 'q'));
  LEtiqueta := Trim(ParametroConsulta(ARequest, 'etiqueta'));
  LPagina := StrToIntDef(ParametroConsulta(ARequest, 'pagina'), 1);
  if LPagina < 1 then
    LPagina := 1;
  LNotas := TNotas.Buscar(LTexto, LEtiqueta, LPagina, LTotal);

  LCuerpo := '<form class="buscar-unidad" action="/notas" method="get"><input type="search" name="q" value="' +
    Esc(LTexto) + '" placeholder="' + Tr('Buscar en las notas') + '" aria-label="' + Tr('Texto') +
    '"><input name="etiqueta" value="' + Esc(LEtiqueta) + '" placeholder="' + Tr('Etiqueta') + '" aria-label="' +
    Tr('Etiqueta') + '"><button type="submit">' + Tr('Filtrar') + '</button></form>';

  LEtiquetas := TNotas.Etiquetas;
  if Length(LEtiquetas) > 0 then
  begin
    LCuerpo := LCuerpo + '<p class="etiquetas-todas">';
    for LUso in LEtiquetas do
      LCuerpo := LCuerpo + '<a class="etiqueta" href="/notas?etiqueta=' + TNetEncoding.URL.Encode(LUso.Nombre) + '">' +
        Esc(LUso.Nombre) + ' <span class="meta">(' + IntToStr(LUso.Usos) + ')</span></a> ';
    LCuerpo := LCuerpo + '</p>';
  end;

  if Length(LNotas) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + IfThen((LTexto <> '') or (LEtiqueta <> ''),
      Tr('No hay notas con ese filtro. Se añaden desde el botón «Notas» de cada resultado de búsqueda.'),
      Tr('No hay notas. Se añaden desde el botón «Notas» de cada resultado de búsqueda.')) + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<p class="resumen">' + TrF('%d notas', [LTotal]) + '</p><ul class="notas lista-notas">';
    for LNota in LNotas do
    begin
      LId := TNotas.IdArchivo(LNota.Ruta);
      if LId > 0 then
        LRuta := '<a href="/archivo/ver?id=' + IntToStr(LId) + '">' + Esc(LNota.Ruta) + '</a>'
      else
        LRuta := Esc(LNota.Ruta) + ' <span class="meta">' + Tr('(ya no está indexado)') + '</span>';
      LCuerpo := LCuerpo + '<li><div class="ruta">' + LRuta + IfThen(LNota.Simbolo <> '', ' · <strong>' +
        Esc(LNota.Simbolo) + '</strong>', '') + '</div><div class="texto-nota">' + Esc(LNota.Texto) + '</div>' +
        EtiquetasHtml(LNota.Etiquetas) + '<small class="meta">' + Esc(LNota.Modificada) + '</small> ' +
        '<button type="button" class="borrar" aria-label="' + Tr('Borrar la nota') + '" hx-post="/notas/eliminar" ' +
        'hx-vals="{&quot;id&quot;:' + IntToStr(LNota.Id) + '}" hx-target="closest li" hx-swap="outerHTML" ' +
        'hx-confirm="' + Tr('¿Borrar esta nota?') + '">✕</button></li>';
    end;
    LCuerpo := LCuerpo + '</ul>';

    LPaginas := (LTotal + TNotas.PorPagina - 1) div TNotas.PorPagina;
    if LPaginas > 1 then
    begin
      LUrlBase := '/notas?q=' + TNetEncoding.URL.Encode(LTexto) + '&etiqueta=' + TNetEncoding.URL.Encode(LEtiqueta);
      LCuerpo := LCuerpo + '<div class="paginas">';
      if LPagina > 1 then
        LCuerpo := LCuerpo + '<a class="accion" href="' + Esc(LUrlBase + '&pagina=' + IntToStr(LPagina - 1)) +
          '">' + Tr('Anterior') + '</a>';
      LCuerpo := LCuerpo + '<span>' + TrF('Página %d de %d', [LPagina, LPaginas]) + '</span>';
      if LPagina < LPaginas then
        LCuerpo := LCuerpo + '<a class="accion" href="' + Esc(LUrlBase + '&pagina=' + IntToStr(LPagina + 1)) +
          '">' + Tr('Siguiente') + '</a>';
      LCuerpo := LCuerpo + '</div>';
    end;
  end;

  Responder(AResponse, TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Notas y etiquetas'))
    .Replace('<!--CONTENIDO-->', LCuerpo));
end;

end.
