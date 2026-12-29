// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Errores;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /errores: registro de errores de la aplicación (timeouts de Ollama, archivos ilegibles o dañados,
  /// fallos de la web), con filtros por origen y por trabajo. Los más recientes primero.
  /// </summary>
  TControladorErrores = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.NetEncoding,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Errores,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProyecto = '<!--PROYECTO-->';
  LimiteFilas = 300;
  OrigenesConocidos: array[0..5] of string = ('indexado', 'ollama', 'parcelas', 'ultraresumen', 'web', '');

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function PaginaErrores(const ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('proyecto.html').Replace(MarcadorProyecto, ACuerpo);
end;

function NombreOrigen(const AOrigen: string): string;
begin
  if AOrigen = '' then
    Result := Tr('Todos')
  else if AOrigen = 'indexado' then
    Result := Tr('Indexado')
  else if AOrigen = 'ollama' then
    Result := Tr('Ollama (modelos)')
  else if AOrigen = 'parcelas' then
    Result := Tr('Parcelas')
  else if AOrigen = 'ultraresumen' then
    Result := Tr('Ultraresumen')
  else
    Result := 'Web';
end;

/// <summary>Número de errores por origen, para el resumen de arriba.</summary>
function Recuentos(ATrabajo: Integer): string;
var
  LCuenta: TCuentaOrigen;
begin
  Result := '';
  for LCuenta in TErrores.ContarPorOrigen(ATrabajo) do
    Result := Result + '<span class="chip">' + Esc(NombreOrigen(LCuenta.Origen)) + ': ' + IntToStr(LCuenta.Total) + '</span> ';
end;

function FormularioFiltros(const AOrigen: string; ATrabajo: Integer): string;
var
  LTrabajo: TTrabajo;
  LOrigen: string;
  LSeleccionado: string;
begin
  Result := '<form method="get" action="/errores" class="ambito"><select name="origen" aria-label="' +
    Tr('Origen') + '">';
  for LOrigen in OrigenesConocidos do
  begin
    if LOrigen = AOrigen then
      LSeleccionado := ' selected'
    else
      LSeleccionado := '';
    Result := Result + '<option value="' + LOrigen + '"' + LSeleccionado + '>' + Esc(NombreOrigen(LOrigen)) +
      '</option>';
  end;
  Result := Result + '</select><select name="trabajo" aria-label="' + Tr('Trabajo') + '"><option value="">' +
    Tr('Todos los trabajos') + '</option>';
  for LTrabajo in TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, False) do
  begin
    if LTrabajo.Id = ATrabajo then
      LSeleccionado := ' selected'
    else
      LSeleccionado := '';
    Result := Result + '<option value="' + IntToStr(LTrabajo.Id) + '"' + LSeleccionado + '>' + Esc(LTrabajo.Nombre) + '</option>';
  end;
  Result := Result + '</select> <button type="submit">' + Tr('Filtrar') + '</button></form>';
end;

function UrlErrores(const AOrigen: string; ATrabajo: Integer): string;
begin
  Result := '/errores?origen=' + TNetEncoding.URL.Encode(AOrigen) + '&trabajo=' + IntToStr(ATrabajo);
end;
class procedure TControladorErrores.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LOrigen: string;
  LTrabajo: Integer;
  LErrores: TArray<TErrorRegistrado>;
  LError: TErrorRegistrado;
  LTotal, LPagina, LDesde: Integer;
  LHayMas: Boolean;
  LCuerpo: string;
begin
  LOrigen := Trim(ParametroConsulta(ARequest, 'origen'));
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LPagina := StrToIntDef(ParametroConsulta(ARequest, 'pagina'), 1);
  if LPagina < 1 then
    LPagina := 1;
  LDesde := (LPagina - 1) * LimiteFilas;
  LErrores := TErrores.ListarPagina(LOrigen, LTrabajo, LDesde, LimiteFilas + 1);
  LHayMas := Length(LErrores) > LimiteFilas;
  if LHayMas then
    SetLength(LErrores, LimiteFilas);
  LTotal := TErrores.Contar(LOrigen, LTrabajo);

  LCuerpo := '<h2>' + Tr('Registro de errores') + '</h2>' +
    '<p class="resumen">' + TrF('Errores que han ocurrido al indexar, al hablar con Ollama o en la web, con su archivo ' +
    'y su trabajo. Se conservan los últimos %d.', [TErrores.MaximoRegistros]) + '</p>' +
    '<p>' + Recuentos(LTrabajo) + '</p>' + FormularioFiltros(LOrigen, LTrabajo);

  if Length(LErrores) > 0 then
    LCuerpo := LCuerpo + '<p class="meta">' + TrF('Mostrando %d a %d de %d errores con estos filtros.',
      [LDesde + 1, LDesde + Length(LErrores), LTotal]) + '</p>';
  if Length(LErrores) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay errores con esos filtros.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' +
      Tr('Origen') + '</th><th>' + Tr('Trabajo') + '</th><th>' + Tr('Archivo o carpeta') + '</th><th>' + Tr('Mensaje') +
      '</th></tr></thead><tbody>';
    for LError in LErrores do
      LCuerpo := LCuerpo + '<tr><td>' + Esc(LError.Fecha) + '</td><td>' + Esc(NombreOrigen(LError.Origen)) +
        '</td><td>' + Esc(LError.Trabajo) + '</td><td class="ruta">' + Esc(LError.Ruta) + '</td><td class="error">' +
        Esc(LError.Mensaje) + '</td></tr>';
    LCuerpo := LCuerpo + '</tbody></table></div>' + TPlantillas.Paginador(UrlErrores(LOrigen, LTrabajo), LPagina, LHayMas);
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaErrores(LCuerpo);
end;

end.
