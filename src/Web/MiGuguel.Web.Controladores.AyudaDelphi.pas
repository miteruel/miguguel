// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.AyudaDelphi;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /ayuda-delphi: busca y lee la ayuda de Delphi instalada en este equipo, sin red. El visor pide /nombre desde
  /// el menú de la selección. Solo lee.
  /// </summary>
  TControladorAyudaDelphi = class sealed
  public
    /// <summary>?pagina=libro:archivo enseña una página; ?q=texto busca; sin nada, el buscador.</summary>
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Lo que dice la ayuda de un nombre en un archivo indexado (?archivo=ID&amp;nombre=N), para el visor.</summary>
    class procedure Nombre(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Imagen(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Classes,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.AyudaDelphi,
  MiGuguel.Nucleo.AyudaDelphi,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MaximoResultados = 60;
  MaximoTexto = 100;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function EnlacePagina(const AId, ATexto: string): string;
begin
  Result := '<a href="/ayuda-delphi?pagina=' + TNetEncoding.URL.Encode(AId) + '">' + Esc(ATexto) + '</a>';
end;

procedure Responder(AResponse: TWebResponse; const ATitulo, ACuerpo: string; AEstado: Integer = 200);
begin
  AResponse.StatusCode := AEstado;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(ATitulo))
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

function Formulario(const ATexto: string): string;
begin
  Result := '<form method="get" action="/ayuda-delphi" class="ambito"><input type="search" name="q" required maxlength="' +
    IntToStr(MaximoTexto) + '" value="' + Esc(ATexto) + '" aria-label="' + Esc(Tr('Qué buscar en la ayuda')) +
    '" placeholder="TStringList.Sort"> <button type="submit">' + Tr('Buscar en la ayuda') + '</button></form>';
end;

function Resultados(const ACarpeta, ATexto: string): string;
var
  LHalladas: TArray<TResultadoAyuda>;
  LHallada: TResultadoAyuda;
  LTotal: Integer;
begin
  LHalladas := TAyudaDelphi.Buscar(ACarpeta, ATexto, MaximoResultados, LTotal);
  if LTotal = 0 then
    Exit('<p>' + TrF('Ninguna página de la ayuda tiene «%s» en su nombre. La ayuda está en inglés y aquí se busca en los ' +
      'nombres, no dentro de las páginas.', [Esc(ATexto)]) + '</p>');
  Result := '<p class="meta">' + TrF('%d páginas.', [LTotal]);
  if LTotal > Length(LHalladas) then
    Result := Result + ' ' + TrF('Se enseñan las %d que mejor encajan.', [Integer(Length(LHalladas))]);
  Result := Result + '</p><ul>';
  for LHallada in LHalladas do
    Result := Result + '<li>' + EnlacePagina(LHallada.Id, LHallada.Nombre) + '</li>';
  Result := Result + '</ul>';
end;

function Ficha(const ACandidata: TCandidataAyuda): string;
begin
  Result := '<div lang="en"><p><strong>' + EnlacePagina(ACandidata.Id, ACandidata.Pagina.Titulo) + '</strong></p>' +
    IfThen(ACandidata.Pagina.Declaracion <> '', '<pre>' + Esc(ACandidata.Pagina.Declaracion) + '</pre>') +
    IfThen(ACandidata.Pagina.Resumen <> '', '<p>' + Esc(ACandidata.Pagina.Resumen) + '</p>') + '</div>';
end;

/// <summary>Lo que se enseña de un nombre que va detrás de un punto, diciendo siempre en qué se basa.</summary>
function Miembro(const AMiembro: TMiembroAyuda; const ANombre: string): string;
var
  LDelante, LTipo, LNombre: string;
begin
  LDelante := '<code>' + Esc(AMiembro.Delante) + '</code>';
  LTipo := '<code>' + Esc(AMiembro.Tipo) + '</code>';
  LNombre := '<code>' + Esc(ANombre) + '</code>';
  case AMiembro.Estado of
    emHallado:
      begin
        Result := Ficha(AMiembro.Candidata);
        // «TFile.Exists»: no hace falta decir que TFile es de tipo TFile.
        if not SameText(AMiembro.Delante.Replace('<…>', ''), Copy(AMiembro.Tipo, AMiembro.Tipo.LastIndexOf('.') + 2, MaxInt)) then
          Result := '<p>' + TrF('%s es de tipo %s:', [LDelante, LTipo]) + '</p>' + Result;
      end;
    emNoEsta:
      Result := '<p>' + TrF('%s es de tipo %s, y la ayuda de Delphi no tiene %s en él.', [LDelante, LTipo, LNombre]) + '</p>';
    emOtroTipo:
      Result := '<p>' + TrF('%s es de tipo %s: %s no sale en la ayuda de Delphi, porque ese tipo no está en ella o porque lo ' +
        'declara este archivo.', [LDelante, LTipo, LNombre]) + '</p>';
  else
    Result := '<p>' + TrF('%s va detrás de un punto, y no se puede saber con seguridad de qué tipo es lo que lleva delante.',
      [LNombre]) + '</p>';
  end;
end;

class procedure TControladorAyudaDelphi.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCarpeta, LId, LTexto: string;
  LPagina: TPaginaAyuda;
begin
  LCarpeta := TAyudaDelphi.Carpeta;
  if LCarpeta = '' then
  begin
    Responder(AResponse, Tr('Ayuda de Delphi'), '<p class="aviso">' + Tr('En este equipo no está la ayuda de Delphi. Se ' +
      'instala desde Delphi, en Tools → Manage Platforms.') + '</p>');
    Exit;
  end;
  LId := ParametroConsulta(ARequest, 'pagina');
  if LId <> '' then
  begin
    if TAyudaDelphi.Leer(LCarpeta, LId, LPagina) then
      Responder(AResponse, LPagina.Titulo, Formulario('') + '<article class="manual-texto ayuda-delphi" lang="en">' +
        LPagina.Html + '</article>')
    else
      Responder(AResponse, Tr('Ayuda de Delphi'), Formulario('') + '<p class="aviso">' +
        Tr('Esa página no está en la ayuda instalada.') + '</p>', 404);
    Exit;
  end;
  LTexto := Trim(Copy(ParametroConsulta(ARequest, 'q'), 1, MaximoTexto));
  if LTexto <> '' then
    Responder(AResponse, Tr('Ayuda de Delphi'), Formulario(LTexto) + Resultados(LCarpeta, LTexto))
  else
    Responder(AResponse, Tr('Ayuda de Delphi'), '<p>' + Tr('La ayuda que se instala con Delphi, en inglés y sin conexión. ' +
      'También se abre desde el visor de un archivo: selecciona un nombre de Delphi, como TStringList ' +
      'o Format, y pulsa «Ayuda de Delphi».') +
      '</p>' + Formulario(''));
end;

class procedure TControladorAyudaDelphi.Nombre(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCarpeta, LNombre, LCuerpo, LBuscar: string;
  LCandidatas: TArray<TCandidataAyuda>;
  LCandidata: TCandidataAyuda;
begin
  LNombre := ParametroConsulta(ARequest, 'nombre');
  LCarpeta := TAyudaDelphi.Carpeta;
  AResponse.ContentType := TipoHtml;
  if (Length(LNombre) > MaximoTexto) or not IsValidIdent(LNombre) or (LCarpeta = '') then
  begin
    AResponse.StatusCode := 400;
    AResponse.Content := Tr('No se puede buscar ese nombre en la ayuda.');
    Exit;
  end;
  LBuscar := '<a href="/ayuda-delphi?q=' + TNetEncoding.URL.Encode(LNombre) + '">' +
    TrF('Buscar %s en toda la ayuda', [Esc(LNombre)]) + '</a>';
  if ParametroConsulta(ARequest, 'miembro') = '1' then
    LCuerpo := Miembro(TAyudaDelphi.DeMiembroEnArchivo(LCarpeta, StrToIntDef(ParametroConsulta(ARequest, 'archivo'), 0),
      LNombre, StrToIntDef(ParametroConsulta(ARequest, 'linea'), 0), StrToIntDef(ParametroConsulta(ARequest, 'vez'), 0)),
      LNombre)
  else
  begin
    LCandidatas := TAyudaDelphi.DeNombre(LCarpeta, LNombre,
      TAyudaDelphi.UnidadesDe(StrToIntDef(ParametroConsulta(ARequest, 'archivo'), 0)),
      ParametroConsulta(ARequest, 'generico') = '1');
    if Length(LCandidatas) = 0 then
      LCuerpo := '<p>' + TrF('La ayuda de Delphi no tiene %s en las unidades que usa este archivo.',
        ['<code>' + Esc(LNombre) + '</code>']) + '</p>'
    else if Length(LCandidatas) > 1 then
      LCuerpo := '<p>' + TrF('Está en %d unidades que usa este archivo:', [Integer(Length(LCandidatas))]) + '</p>';
    for LCandidata in LCandidatas do
      LCuerpo := LCuerpo + Ficha(LCandidata);
  end;
  AResponse.StatusCode := 200;
  AResponse.Content := LCuerpo + '<p class="meta">' + LBuscar + '</p>';
end;

class procedure TControladorAyudaDelphi.Imagen(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: string;
  LBytes: TBytes;
begin
  LId := ParametroConsulta(ARequest, 'pagina');
  if not TAyudaDelphi.Imagen(TAyudaDelphi.Carpeta, LId, LBytes) then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Esa imagen no está en la ayuda instalada.');
    Exit;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'image/' + IfThen(LId.EndsWith('.jpg', True), 'jpeg', LowerCase(Copy(ExtractFileExt(LId), 2, 3)));
  AResponse.SetCustomHeader('Cache-Control', 'max-age=86400');
  AResponse.ContentStream := TBytesStream.Create(LBytes);
  AResponse.FreeContentStream := True;
end;

end.
