// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Ultraresumen;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /resumen?trabajo=ID: el ultraresumen del trabajo, y debajo cada carpeta con su resumen y los resúmenes
  /// de sus unidades. Se genera al indexar con los resúmenes activados.
  /// </summary>
  TControladorUltraresumen = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Resumenes,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProyecto = '<!--PROYECTO-->';
  LimiteCarpetas = 500;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function PaginaUltra(const ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('proyecto.html').Replace(MarcadorProyecto, ACuerpo);
end;

function ListaTrabajos: string;
var
  LTrabajo: TTrabajo;
begin
  Result := '<p class="resumen">' + Tr('Elige un trabajo de código:') + '</p><ul class="lista-trabajos">';
  for LTrabajo in TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, False) do
    if LTrabajo.Tipo <> TipoTrabajoParcelas then
      Result := Result + '<li><a href="/resumen?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

/// <summary>Resúmenes de las unidades de cada carpeta, en una lista HTML por carpeta.</summary>
function UnidadesPorCarpeta(ATrabajoId: Integer): TDictionary<Integer, string>;
var
  LUnidad: TUnidadConResumen;
begin
  Result := TDictionary<Integer, string>.Create;
  for LUnidad in TRepositorioResumenes.DeLasUnidades(ATrabajoId) do
  begin
    if not Result.ContainsKey(LUnidad.CarpetaId) then
      Result.Add(LUnidad.CarpetaId, '');
    Result[LUnidad.CarpetaId] := Result[LUnidad.CarpetaId] + '<li><strong>' + Esc(LUnidad.Nombre) + '</strong>: ' +
      Esc(LUnidad.Texto) + '</li>';
  end;
end;

class procedure TControladorUltraresumen.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LTrabajo: TTrabajo;
  LRaiz, LCarpeta: TUltraresumenCarpeta;
  LUnidades: TDictionary<Integer, string>;
  LCuerpo, LTexto: string;
  LCarpetas: Integer;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LCuerpo := '<h2>' + Tr('Ultraresumen') + '</h2>';
  if LId <= 0 then
    LCuerpo := LCuerpo + ListaTrabajos
  else
  begin
    try
      LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
    except
      on E: ETrabajoInvalido do
      begin
        AResponse.StatusCode := 404;
        AResponse.ContentType := TipoHtml;
        AResponse.Content := PaginaUltra(LCuerpo + '<p class="vacio">' + Esc(E.Message) + '</p>' + ListaTrabajos);
        Exit;
      end;
    end;

    LCuerpo := LCuerpo + '<h3>' + Esc(LTrabajo.Nombre) + '</h3>';
    if not TRepositorioResumenes.DeLaRaiz(LId, LRaiz) then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todavía no hay ultraresumen. Se genera al indexar, con los ' +
        'resúmenes de unidades activados (ResumenesActivos=1 y un modelo de chat).') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<section class="ultraresumen-trabajo"><h2>' + Tr('Resumen del trabajo') + '</h2><p>' +
        Esc(LRaiz.Texto) + '</p><p class="meta">' + TrF('Modelo %s · %s', [Esc(LRaiz.Modelo), Esc(LRaiz.Fecha)]) +
        '</p></section>';
    end;

    LUnidades := UnidadesPorCarpeta(LId);
    try
      LCarpetas := 0;
      for LCarpeta in TRepositorioResumenes.DeLasCarpetas(LId) do
      begin
        // Sin ultraresumen no hay nada que mostrar: las carpetas vacías o sin resúmenes debajo no se listan.
        if LCarpeta.Texto = '' then
          Continue;
        Inc(LCarpetas);
        if LCarpetas > LimiteCarpetas then
          Break;
        // La fecha permite ver cuándo se rehizo: si es antigua, la carpeta no ha vuelto a pedirse al modelo.
        LTexto := '<p>' + Esc(LCarpeta.Texto) + '</p><p class="meta">' + TrF('Generado el %s', [Esc(LCarpeta.Fecha)]) +
          '</p>';
        LCuerpo := LCuerpo + '<details class="ultraresumen-carpeta"><summary><code>' + Esc(LCarpeta.Ruta) + '</code></summary>' +
          LTexto + '<p><a href="/resumen/historia?carpeta=' + IntToStr(LCarpeta.CarpetaId) + '">' + Tr('Ver historia') +
          '</a></p>';
        if LUnidades.ContainsKey(LCarpeta.CarpetaId) then
          LCuerpo := LCuerpo + '<ul class="ultraresumen-unidades">' + LUnidades[LCarpeta.CarpetaId] + '</ul>';
        LCuerpo := LCuerpo + '</details>';
      end;
      if LCarpetas > LimiteCarpetas then
        LCuerpo := LCuerpo + '<p class="aviso">' + TrF('Se muestran las primeras %d carpetas.', [LimiteCarpetas]) + '</p>';
    finally
      LUnidades.Free;
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaUltra(LCuerpo);
end;

end.
