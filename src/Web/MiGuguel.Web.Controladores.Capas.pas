// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Capas;

interface

uses
  Web.HTTPApp;

type
  /// <summary>Página /capas: matriz de dependencias entre capas y las unidades que van hacia arriba.</summary>
  TControladorCapas = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Capas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorCapas = '<!--CAPAS-->';

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function Cuenta(const AArcos: TArray<TArcoCapas>; const ADesde, AHacia: string): Integer;
var
  LArco: TArcoCapas;
begin
  Result := 0;
  for LArco in AArcos do
    if (LArco.Desde = ADesde) and (LArco.Hacia = AHacia) then
      Exit(LArco.Cuenta);
end;

function Matriz(const AResumen: TResumenCapas): string;
var
  LDesde, LHacia: string;
  LValor: Integer;
  LFondo: string;
begin
  Result := '<h2>' + Tr('Dependencias entre capas') + '</h2><p class="meta">' + Tr('Filas: la capa que usa. Columnas: la ' +
    'capa usada. Las celdas en rojo son infracciones: una capa inferior usando una superior.') + '</p>' +
    '<table class="tabla matriz-capas"><thead><tr><th>' + Tr('Usa \ usada') + '</th>';
  for LHacia in AResumen.Orden do
    Result := Result + '<th>' + Esc(LHacia) + '</th>';
  Result := Result + '</tr></thead><tbody>';
  for LDesde in AResumen.Orden do
  begin
    Result := Result + '<tr><th>' + Esc(LDesde) + '</th>';
    for LHacia in AResumen.Orden do
    begin
      LValor := Cuenta(AResumen.Arcos, LDesde, LHacia);
      if LValor = 0 then
        LFondo := ''
      else if TCapas.EsInfraccion(LDesde, LHacia) then
        LFondo := ' class="infraccion"'
      else
        LFondo := ' class="permitida"';
      Result := Result + '<td' + LFondo + '>' + IntToStr(LValor) + '</td>';
    end;
    Result := Result + '</tr>';
  end;
  Result := Result + '</tbody></table>';
end;

function Infracciones(const AResumen: TResumenCapas): string;
var
  LInfraccion: TInfraccionCapas;
begin
  if AResumen.TotalInfracciones = 0 then
    Exit('<p class="vacio">' + Tr('No hay infracciones: ninguna capa inferior usa una superior.') + '</p>');
  Result := '<h2>' + TrF('Infracciones (%d)', [AResumen.TotalInfracciones]) + '</h2>' +
    IfThen(AResumen.TotalInfracciones > Length(AResumen.Infracciones),
      '<p class="meta">' + TrF('Se muestran las primeras %d.', [Length(AResumen.Infracciones)]) + '</p>', '') +
    '<table class="tabla"><thead><tr><th>' + Tr('Unidad que usa') + '</th><th>' + Tr('Capa') + '</th><th>' +
    Tr('Unidad usada') + '</th><th>' + Tr('Capa') + '</th></tr>' +
    '</thead><tbody>';
  for LInfraccion in AResumen.Infracciones do
    Result := Result + '<tr><td><code>' + Esc(LInfraccion.UnidadDesde) + '</code></td><td>' +
      Esc(LInfraccion.CapaDesde) + '</td><td><code>' + Esc(LInfraccion.UnidadHacia) + '</code></td><td>' +
      Esc(LInfraccion.CapaHacia) + '</td></tr>';
  Result := Result + '</tbody></table>';
end;

class procedure TControladorCapas.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LResumen: TResumenCapas;
  LCuerpo: string;
  LTrabajo: Integer;
begin
  // ?trabajo=ID acota la vista a un trabajo; sin él se ven todos los visibles.
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LResumen := TCapas.Analizar(LTrabajo);
  if Length(LResumen.Arcos) = 0 then
    LCuerpo := '<p class="vacio">' + Tr('Todavía no hay dependencias indexadas. Indexa un trabajo con archivos .pas.') +
      '</p>'
  else
    LCuerpo := Matriz(LResumen) + Infracciones(LResumen);
  if LTrabajo > 0 then
    LCuerpo := '<p class="meta">' + TrF('Solo el trabajo %d.', [LTrabajo]) + ' <a href="/capas">' + Tr('Ver todos') +
      '</a></p>' + LCuerpo;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('capas.html').Replace(MarcadorCapas, LCuerpo);
end;

end.
