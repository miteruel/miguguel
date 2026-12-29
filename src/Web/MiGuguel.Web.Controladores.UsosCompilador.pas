// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.UsosCompilador;

// Página /usos-compilador?trabajo=ID&veredicto=...&unidad=...: el último informe de tools\comprobar-uses-compilador.ps1 de
// un trabajo (lo escribe el script comprobar_usos desde /comprobaciones, en la raíz de ese trabajo). Sin trabajo, la lista
// de trabajos. Solo lee el informe; no lo regenera.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Página /usos-compilador?trabajo=ID&amp;veredicto=...&amp;unidad=...</summary>
  TControladorUsosCompilador = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.UsosCompilador,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  // Filas que se muestran como mucho; el total se dice aparte.
  MaximoFilas = 500;
  Veredictos: array[0..4] of string = ('', 'sin_uso_compilador', 'usada', 'revisar_inicializacion', 'no_analizable');

function RutaInforme(const ARutaRaiz: string): string;
begin
  Result := TPath.Combine(ARutaRaiz, 'dcu\usos-compilador\informe.txt');
end;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

/// <summary>Lista de trabajos. Los que ya tienen informe se marcan; el resto dice cómo obtenerlo.</summary>
function Selector: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Tr('Elige un trabajo para ver sus cláusulas uses que el compilador no necesita:') +
    '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/usos-compilador?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) +
      '</a>' + IfThen(TFile.Exists(RutaInforme(LTrabajo.RutaRaiz)), '', ' <span class="meta">' + Tr('(sin informe)') + '</span>') +
      '</li>';
  Result := Result + '</ul>';
end;

/// <summary>Formulario de filtros: veredicto y unidad (la lista de unidades que tiene el informe).</summary>
function Formulario(ATrabajo: Integer; const AFilas: TArray<TFilaUsoCompilador>; const AVeredicto, AUnidad: string): string;
var
  LVeredicto, LUnidad: string;
  LUnidades: TList<string>;
  LFila: TFilaUsoCompilador;
  LOrdenadas: TArray<string>;
begin
  Result := '<form method="get" action="/usos-compilador" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '"><label>' + Tr('Veredicto') + ' <select name="veredicto">';
  for LVeredicto in Veredictos do
    Result := Result + '<option value="' + LVeredicto + '"' + IfThen(SameText(LVeredicto, AVeredicto), ' selected', '') + '>' +
      IfThen(LVeredicto = '', Tr('todos'), LVeredicto) + '</option>';
  Result := Result + '</select></label> <label>' + Tr('Unidad') + ' <select name="unidad"><option value="">' + Tr('todas') +
    '</option>';
  LUnidades := TList<string>.Create;
  try
    for LFila in AFilas do
      if LUnidades.IndexOf(LFila.Unidad) < 0 then
        LUnidades.Add(LFila.Unidad);
    LUnidades.Sort;
    LOrdenadas := LUnidades.ToArray;
  finally
    LUnidades.Free;
  end;
  for LUnidad in LOrdenadas do
    Result := Result + '<option value="' + Esc(LUnidad) + '"' + IfThen(SameText(LUnidad, AUnidad), ' selected', '') + '>' +
      Esc(LUnidad) + '</option>';
  Result := Result + '</select></label> <button type="submit">' + Tr('Filtrar') + '</button></form>';
end;

function Recuento(const AFilas: TArray<TFilaUsoCompilador>): string;
var
  LFila: TFilaUsoCompilador;
  LVeredicto: string;
  LCuenta: Integer;
begin
  Result := '<ul class="meta">';
  for LVeredicto in Veredictos do
  begin
    if LVeredicto = '' then
      Continue;
    LCuenta := 0;
    for LFila in AFilas do
      if SameText(LFila.Veredicto, LVeredicto) then
        Inc(LCuenta);
    Result := Result + '<li>' + LVeredicto + ': ' + IntToStr(LCuenta) + '</li>';
  end;
  Result := Result + '</ul>';
end;

function Tabla(const AFilas: TArray<TFilaUsoCompilador>; ADesde: Integer): string;
var
  I: Integer;
begin
  Result := '<table><thead><tr><th>' + Tr('Veredicto') + '</th><th>' + Tr('Unidad') + '</th><th>' + Tr('Sección') +
    '</th><th>' + Tr('Unidad usada') + '</th><th>' + Tr('Archivo') + '</th></tr></thead><tbody>';
  for I := ADesde to Integer(High(AFilas)) do
  begin
    if I >= ADesde + MaximoFilas then
      Break;
    Result := Result + '<tr><td>' + Esc(AFilas[I].Veredicto) + '</td><td>' + Esc(AFilas[I].Unidad) + '</td><td>' +
      Esc(AFilas[I].Seccion) + '</td><td>' + Esc(AFilas[I].Usa) + '</td><td>' + Esc(AFilas[I].Ruta) + '</td></tr>';
  end;
  Result := Result + '</tbody></table>';
end;

function UrlUsos(ATrabajo: Integer; const AVeredicto, AUnidad: string): string;
begin
  Result := '/usos-compilador?trabajo=' + IntToStr(ATrabajo) + '&veredicto=' + TNetEncoding.URL.Encode(AVeredicto) +
    '&unidad=' + TNetEncoding.URL.Encode(AUnidad);
end;
class procedure TControladorUsosCompilador.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajoId: Integer;
  LTrabajo: TTrabajo;
  LVeredicto, LUnidad, LCuerpo, LFecha, LRuta: string;
  LTodas, LFiltradas: TArray<TFilaUsoCompilador>;
  LPagina, LDesde: Integer;
begin
  LTrabajoId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LVeredicto := Trim(ParametroConsulta(ARequest, 'veredicto'));
  LUnidad := Trim(ParametroConsulta(ARequest, 'unidad'));
  LPagina := StrToIntDef(ParametroConsulta(ARequest, 'pagina'), 1);
  if LPagina < 1 then
    LPagina := 1;
  LDesde := (LPagina - 1) * MaximoFilas;
  LCuerpo := '<h2>' + Tr('Cláusulas uses que el compilador no necesita') + '</h2>' +
    '<p class="meta">' + Tr('Quitar una unidad de un uses sin que compile la unidad no la hace falta. Las de «revisar» ' +
    'tienen initialization o finalization y no se quitan sin mirarlas. Esta página no cambia el código.') + '</p>';
  if LTrabajoId <= 0 then
    LCuerpo := LCuerpo + Selector
  else
  begin
    try
      LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LTrabajoId);
    except
      on ETrabajoInvalido do
      begin
        LCuerpo := LCuerpo + '<p class="aviso">' + Tr('Ese trabajo no existe. Elige otro en <a ' +
          'href="/usos-compilador">la lista</a>.') + '</p>';
        LTrabajoId := -1;
      end;
    end;
    if LTrabajoId > 0 then
    begin
      LRuta := RutaInforme(LTrabajo.RutaRaiz);
      LCuerpo := LCuerpo + '<p class="meta"><a href="/usos-compilador">' + Tr('Otros trabajos') + '</a> · ' +
        Esc(LTrabajo.Nombre) + '</p>';
      if not TFile.Exists(LRuta) then
        LCuerpo := LCuerpo + '<p class="vacio">' + TrF('«%s» no tiene informe. Lánzalo desde <a ' +
          'href="/comprobaciones">Comprobaciones</a> con el script comprobar_usos (tarda unas dos horas; el trabajo debe ' +
          'tener tools\ en su raíz).', [Esc(LTrabajo.Nombre)]) + '</p>'
      else
      begin
        LFecha := FormatDateTime('dd/mm/yyyy hh:nn', TFile.GetLastWriteTime(LRuta));
        LTodas := TUsosCompilador.Leer(LRuta);
        LFiltradas := TUsosCompilador.Filtrar(LTodas, LVeredicto, LUnidad);
        LCuerpo := LCuerpo + '<p class="meta">' + TrF('Informe del %s: %d cláusulas.', [LFecha, Length(LTodas)]) +
          '</p>' + Recuento(LTodas) + Formulario(LTrabajoId, LTodas, LVeredicto, LUnidad) +
          '<p class="meta">' + TrF('%d con este filtro; página %d.', [Length(LFiltradas), LPagina]) + '</p>' +

          Tabla(LFiltradas, LDesde) + TPlantillas.Paginador(UrlUsos(LTrabajoId, LVeredicto, LUnidad), LPagina,
          (LDesde + MaximoFilas) < Length(LFiltradas));
      end;
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Usos del compilador'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

end.
