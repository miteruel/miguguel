// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Entidades;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /entidades: entidades nombradas que el modelo de chat ha extraído de los documentos (md, txt, docx),
  /// con sus relaciones. Con ?q= filtra por nombre. Sin la opción EntidadesActivas explica cómo activarla.
  /// </summary>
  TControladorEntidades = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Entidades,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorEntidades = '<!--ENTIDADES-->';

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function Formulario(const AConsulta: string): string;
begin
  Result := '<form class="buscar-unidad" action="/entidades" method="get">' +
    '<input type="search" name="q" value="' + Esc(AConsulta) + '" placeholder="' + Tr('Nombre de la entidad') +
    '" autocomplete="off" aria-label="' + Tr('Entidad') + '" autofocus>' +
    '<button type="submit">' + Tr('Buscar') + '</button></form>';
end;

/// <summary>Relaciones de la entidad en lenguaje natural: «Esta usa Otra» o «Otra usa esta».</summary>
function Relaciones(AId: Integer; const ANombre: string): string;
var
  LRelaciones: TArray<TRelacionEntidad>;
  LRelacion: TRelacionEntidad;
begin
  LRelaciones := TEntidades.Relaciones(AId);
  if Length(LRelaciones) = 0 then
    Exit('<span class="meta">' + Tr('Sin relaciones') + '</span>');
  Result := '<ul class="relaciones">';
  for LRelacion in LRelaciones do
    if LRelacion.Saliente then
      Result := Result + '<li>' + Esc(ANombre) + ' <em>' + Esc(LRelacion.Relacion) + '</em> ' + Esc(LRelacion.Otra) + '</li>'
    else
      Result := Result + '<li>' + Esc(LRelacion.Otra) + ' <em>' + Esc(LRelacion.Relacion) + '</em> ' + Esc(ANombre) + '</li>';
  Result := Result + '</ul>';
end;

class procedure TControladorEntidades.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LConsulta, LCuerpo: string;
  LEntidades: TArray<TEntidadEncontrada>;
  LEntidad: TEntidadEncontrada;
begin
  LConsulta := Trim(ParametroConsulta(ARequest, 'q'));
  LCuerpo := Formulario(LConsulta);
  if not TAplicacion.Configuracion.EntidadesActivas then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('La extracción de entidades está desactivada. Para activarla, pon ' +
      '<code>SemanticaActiva=1</code> y <code>EntidadesActivas=1</code> en <code>MiGuguel.ini</code> y reinicia el ' +
      'servidor. Necesita un modelo de chat en Ollama (<code>OllamaModeloChat</code>).') + '</p>'
  else
  begin
    LEntidades := TEntidades.Buscar(LConsulta);
    if Length(LEntidades) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ninguna entidad. Se extraen de los documentos <code>md</code>, ' +
        '<code>txt</code> y <code>docx</code> de los trabajos visibles, al indexarlos.') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<table class="tabla"><thead><tr><th>' + Tr('Entidad') + '</th><th>' + Tr('Tipo') +
        '</th><th>' + Tr('Documento') + '</th><th>' + Tr('Relaciones') + '</th></tr></thead><tbody>';
      for LEntidad in LEntidades do
        LCuerpo := LCuerpo + '<tr><td>' + Esc(LEntidad.Nombre) + '</td><td>' + Esc(LEntidad.Tipo) +
          '</td><td><a href="/archivo/ver?id=' + IntToStr(LEntidad.ArchivoId) + '">' + Esc(LEntidad.Ruta) +
          '</a></td><td>' + Relaciones(LEntidad.Id, LEntidad.Nombre) + '</td></tr>';
      LCuerpo := LCuerpo + '</tbody></table>';
      if Length(LEntidades) = TEntidades.MaxResultados then
        LCuerpo := LCuerpo + '<p class="resumen">' + TrF('Se muestran las primeras %d. Filtra por nombre para acotar.',
          [TEntidades.MaxResultados]) + '</p>';
    end;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('entidades.html').Replace(MarcadorEntidades, LCuerpo);
end;

end.
