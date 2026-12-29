// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Reglas;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /reglas: incumplimientos de las reglas de CLAUDE.md que se pueden comprobar sobre el índice.
  /// </summary>
  TControladorReglas = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Reglas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorReglas = '<!--REGLAS-->';

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

class procedure TControladorReglas.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LInfracciones: TArray<TInfraccion>;
  LInfraccion: TInfraccion;
  LCuerpo, LCodigoActual: string;
  LTrabajo: Integer;
begin
  // ?trabajo=ID acota la vista a un trabajo; sin él se ven todos los visibles.
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LInfracciones := TReglas.Evaluar(LTrabajo);
  LCuerpo := '<p class="resumen">' + Tr('Comprobaciones sobre el índice de las reglas de CLAUDE.md. Las de «aviso» son ' +
    'heurísticas: revisa cada caso antes de cambiar nada.') + '</p>';
  if LTrabajo > 0 then
    LCuerpo := LCuerpo + '<p class="meta">' + TrF('Solo el trabajo %d.', [LTrabajo]) + ' <a href="/reglas">' +
      Tr('Ver todos') + '</a></p>';
  if Length(LInfracciones) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay incumplimientos. (Si no hay proyectos indexados, la regla de ' +
      'unidades sin registrar no se comprueba.)') + '</p>'
  else
  begin
    LCodigoActual := '';
    for LInfraccion in LInfracciones do
    begin
      if LInfraccion.Codigo <> LCodigoActual then
      begin
        if LCodigoActual <> '' then
          LCuerpo := LCuerpo + '</tbody></table>';
        LCodigoActual := LInfraccion.Codigo;
        LCuerpo := LCuerpo + '<h2>' + Esc(LInfraccion.Titulo) + ' <span class="meta">(' + LInfraccion.Severidad +
          ')</span></h2><table class="tabla"><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Línea') + '</th><th>' +
          Tr('Detalle') + '</th></tr></thead><tbody>';
      end;
      LCuerpo := LCuerpo + '<tr><td><code>' + Esc(LInfraccion.Ruta) + '</code></td><td>' +
        IntToStr(LInfraccion.Linea) + '</td><td>' + Esc(LInfraccion.Detalle) + '</td></tr>';
    end;
    LCuerpo := LCuerpo + '</tbody></table>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('reglas.html').Replace(MarcadorReglas, LCuerpo);
end;

end.
