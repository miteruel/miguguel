// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Inicio;

interface

uses
  System.Classes,
  Web.HTTPApp;

type
  /// <summary>
  /// Datos del parcial de estadísticas. WebStencils lee las propiedades publicadas por RTTI,
  /// así que en la plantilla se usa como @Estadisticas.Raices, etc.
  /// </summary>
  TEstadisticasPagina = class(TComponent)
  strict private
    FRaices: Int64;
    FCarpetas: Int64;
    FArchivos: Int64;
    FLineas: Int64;
  published
    property Raices: Int64 read FRaices write FRaices;
    property Carpetas: Int64 read FCarpetas write FCarpetas;
    property Archivos: Int64 read FArchivos write FArchivos;
    property Lineas: Int64 read FLineas write FLineas;
  end;

  /// <summary>Controlador de la página de inicio y de su parcial de estadísticas.</summary>
  TControladorInicio = class sealed
  public
    class procedure Pagina(AResponse: TWebResponse); static;
    class procedure Estadisticas(AResponse: TWebResponse); static;
    class procedure CambiosRecientes(AResponse: TWebResponse); static;
  end;

implementation

uses
  MiGuguel.Web.Parametros,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.CambiosRecientes,
  MiGuguel.Datos.Estadisticas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.RutasPropias,
  MiGuguel.Web.Plantillas;

class procedure TControladorInicio.Pagina(AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('inicio.html');
end;

class procedure TControladorInicio.Estadisticas(AResponse: TWebResponse);
var
  LResumen: TResumenEstadisticas;
  LPagina: TEstadisticasPagina;
begin
  LResumen := TRepositorioEstadisticas.Obtener(TFabricaConexiones.Conexion);
  LPagina := TEstadisticasPagina.Create(nil);
  try
    LPagina.Raices := LResumen.Raices;
    LPagina.Carpetas := LResumen.Carpetas;
    LPagina.Archivos := LResumen.Archivos;
    LPagina.Lineas := LResumen.Lineas;
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := TPlantillas.Renderizar('parciales\estadisticas.html', 'Estadisticas', LPagina);
  finally
    LPagina.Free;
  end;
end;


/// <summary>Los últimos archivos cambiados: cada uno una vez, y sin los que escribe MiGuguel en datos\.</summary>
function CambiosParaElPanel: TArray<TCambioReciente>;
const
  CantidadPanel = 10;
  /// Se piden más de los que se enseñan: un archivo suele cambiar varias veces seguidas.
  CantidadLeida = 200;
var
  LFila, LPuesta: TCambioReciente;
  LSobra: Boolean;
begin
  Result := [];
  for LFila in TRepositorioCambiosRecientes.Ultimos(TFabricaConexiones.Conexion, CantidadLeida) do
  begin
    LSobra := TRutasPropias.EsPropia(LFila.Ruta);
    for LPuesta in Result do
      LSobra := LSobra or SameText(LPuesta.Ruta, LFila.Ruta);
    if not LSobra then
      Result := Result + [LFila];
    if Length(Result) = CantidadPanel then
      Break;
  end;
end;

class procedure TControladorInicio.CambiosRecientes(AResponse: TWebResponse);
var
  LFilas: TArray<TCambioReciente>;
  LFila: TCambioReciente;
  LSalida: TStringBuilder;
begin
  LFilas := CambiosParaElPanel;
  LSalida := TStringBuilder.Create;
  try
    LSalida.Append('<h2>' + Tr('Últimos cambios indexados') + '</h2>');
    if Length(LFilas) = 0 then
      LSalida.Append('<p class="vacio">' + Tr('Todavía no hay cambios: indexa un trabajo.') + '</p>')
    else
    begin
      LSalida.Append('<ol class="cambios-recientes">');
      for LFila in LFilas do
      begin
        LSalida.Append('<li><span class="fecha">' + TPlantillas.Escapar(Copy(LFila.Fecha, 1, 16)) + '</span> ');
        LSalida.Append('<span class="trabajo">' + TPlantillas.Escapar(LFila.TrabajoNombre) + '</span> ');
        // Un archivo que sigue en el índice enlaza a su visor (por id, nunca por ruta); uno quitado ya no se puede ver.
        if LFila.Existe then
          LSalida.Append('<a href="/archivo/ver?id=' + IntToStr(LFila.ArchivoId) + '">' + TPlantillas.Escapar(LFila.Ruta) + '</a>')
        else
          LSalida.Append(TPlantillas.Escapar(LFila.Ruta) + ' <em>' + Tr('(quitado)') + '</em>');
        LSalida.Append('</li>');
      end;
      LSalida.Append('</ol>');
    end;
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

end.
