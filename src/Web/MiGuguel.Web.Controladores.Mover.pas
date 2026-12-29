// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Mover;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Mover una unidad a otra carpeta del mismo trabajo desde la ficha de carpeta. Primero se enseña el plan (qué se
  /// mueve y qué proyectos se actualizan); solo se mueve si se marca la casilla de confirmación.
  /// </summary>
  TControladorMover = class sealed
  public
    /// <summary>GET /mover?archivo=ID&amp;carpeta=ID: vista previa del movimiento.</summary>
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /mover/confirmar: mueve la unidad si la casilla confirmar=1 está marcada, y reindexa el trabajo.</summary>
    class procedure Confirmar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.MoverUnidad,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function Pagina_(const ATitulo, ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', ATitulo)
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

function MensajeError(const AMotivo: string; AArchivo, ACarpeta: Integer): string;
begin
  Result := '<p class="aviso">' + Esc(AMotivo) + '</p>' +
    '<p><a href="/mover?archivo=' + IntToStr(AArchivo) + '&amp;carpeta=' + IntToStr(ACarpeta) + '">' +
    Tr('Volver a la vista previa') + '</a></p>';
end;

class procedure TControladorMover.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo, LCarpeta: Integer;
  LPlan: TPlanMovimiento;
  LMotivo, LCuerpo: string;
  LRuta: string;
begin
  LArchivo := StrToIntDef(ParametroConsulta(ARequest, 'archivo'), 0);
  LCarpeta := StrToIntDef(ParametroConsulta(ARequest, 'carpeta'), 0);
  if not TMoverUnidad.Planificar(LArchivo, LCarpeta, LPlan, LMotivo) then
    LCuerpo := '<h2>' + Tr('No se puede mover') + '</h2>' + MensajeError(LMotivo, LArchivo, LCarpeta)
  else
  begin
    LCuerpo := '<h2>' + Tr('Mover unidad') + '</h2>' +
      '<p>' + TrF('De <code>%s</code>', [Esc(LPlan.Origen)]) + '</p>' +
      '<p>' + TrF('a <code>%s</code>', [Esc(LPlan.Destino)]) + '</p>';
    if Length(LPlan.Proyectos) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ningún proyecto del trabajo la menciona: no se cambia ningún ' +
        'proyecto.') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<p>' + Tr('Se actualizan estos proyectos (antes se guarda una copia en ' +
        '<code>datos\copias-mover\</code>):') + '</p><ul class="lista">';
      for LRuta in LPlan.Proyectos do
        LCuerpo := LCuerpo + '<li><code>' + Esc(LRuta) + '</code></li>';
      LCuerpo := LCuerpo + '</ul>';
    end;
    LCuerpo := LCuerpo + '<form method="post" action="/mover/confirmar" class="buzon-form">' +
      '<input type="hidden" name="archivo" value="' + IntToStr(LArchivo) + '">' +
      '<input type="hidden" name="carpeta" value="' + IntToStr(LCarpeta) + '">' +
      '<label class="casilla"><input type="checkbox" name="confirmar" value="1" required> ' +
      Tr('Confirmo el movimiento y la actualización de los proyectos') + '</label> ' +
      '<button type="submit">' + Tr('Mover') + '</button> <a href="/ficha?carpeta=' + IntToStr(LCarpeta) + '">' +
      Tr('Cancelar') + '</a></form>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := Pagina_(Tr('Mover unidad'), LCuerpo);
end;

class procedure TControladorMover.Confirmar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo, LCarpeta: Integer;
  LPlan: TPlanMovimiento;
  LMotivo: string;
begin
  LArchivo := StrToIntDef(ParametroCuerpo(ARequest, 'archivo'), 0);
  LCarpeta := StrToIntDef(ParametroCuerpo(ARequest, 'carpeta'), 0);
  if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
  begin
    AResponse.StatusCode := 303;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.SetCustomHeader('Location', '/mover?archivo=' + IntToStr(LArchivo) + '&carpeta=' + IntToStr(LCarpeta));
    AResponse.Content := '';
    Exit;
  end;
  // Se planifica otra vez: entre la vista previa y la confirmación pudo cambiar algo.
  if not TMoverUnidad.Planificar(LArchivo, LCarpeta, LPlan, LMotivo) then
  begin
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := Pagina_(Tr('No se ha movido'), '<h2>' + Tr('No se ha movido') + '</h2>' +
      MensajeError(LMotivo, LArchivo, LCarpeta));
    Exit;
  end;
  if not TMoverUnidad.Ejecutar(LPlan, LMotivo) then
  begin
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := Pagina_(Tr('No se ha movido'), '<h2>' + Tr('No se ha movido') + '</h2>' +
      MensajeError(LMotivo, LArchivo, LCarpeta));
    Exit;
  end;
  // El índice tiene que recoger el cambio: se encola la reindexación del trabajo.
  if Assigned(TAplicacion.Gestor) and not TAplicacion.Gestor.EstaActivo(LPlan.TrabajoId) and
    not TAplicacion.Gestor.EnCola(LPlan.TrabajoId) then
    TAplicacion.Gestor.Encolar(LPlan.TrabajoId);
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', '/ficha?carpeta=' + IntToStr(LCarpeta));
  AResponse.Content := '';
end;

end.
