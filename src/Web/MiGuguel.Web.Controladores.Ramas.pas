// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Ramas;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Ramas quitadas del índice: listado, confirmación antes de quitar una carpeta y volver a incluir una rama.
  /// Solo se toca la base de datos; los archivos del disco no se modifican.
  /// </summary>
  TControladorRamas = class sealed
  public
    class procedure Listar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /ramas/quitar?carpeta=N: muestra qué se quitaría y pide confirmación.</summary>
    class procedure Confirmar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /ramas/quitar (carpeta, confirmar=1): quita la rama del índice.</summary>
    class procedure Quitar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /ramas/incluir (id): vuelve a permitir la rama en la siguiente indexación.</summary>
    class procedure Incluir(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Ramas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorRamas = '<!--RAMAS-->';

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function PaginaRamas(const ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('ramas.html').Replace(MarcadorRamas, ACuerpo);
end;

function IdParametro(ARequest: TWebRequest; const ANombre: string; APorCuerpo: Boolean): Integer;
var
  LTexto: string;
begin
  if APorCuerpo then
    LTexto := ParametroCuerpo(ARequest, ANombre)
  else
    LTexto := ParametroConsulta(ARequest, ANombre);
  Result := StrToIntDef(LTexto, 0);
end;

function ListadoRamas: string;
var
  LRamas: TArray<TRamaExcluida>;
  LRama: TRamaExcluida;
begin
  LRamas := TRamas.Listar(TFabricaConexiones.Conexion);
  Result := '<p class="meta">' + Tr('Estas ramas no están en el índice y la indexación las ignora. Los archivos del ' +
    'disco no se han tocado. Para que vuelvan a entrar, inclúyelas y vuelve a indexar el trabajo.') + '</p>';
  if Length(LRamas) = 0 then
    Exit(Result + '<p class="vacio">' + Tr('No hay ramas quitadas del índice.') + '</p>');
  Result := Result + '<table class="tabla"><thead><tr><th>' + Tr('Trabajo') + '</th><th>' + Tr('Rama') +
    '</th><th></th></tr></thead><tbody>';
  for LRama in LRamas do
    Result := Result + '<tr><td>' + Esc(LRama.Trabajo) + '</td><td><code>' + Esc(LRama.Ruta) + '</code></td>' +
      '<td><form method="post" action="/ramas/incluir"><input type="hidden" name="id" value="' +
      IntToStr(LRama.Id) + '"><button type="submit">' + Tr('Volver a incluir') + '</button></form></td></tr>';
  Result := Result + '</tbody></table>';
end;

class procedure TControladorRamas.Listar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaRamas(ListadoRamas);
end;

class procedure TControladorRamas.Confirmar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRuta, LTrabajo, LMensaje, LCuerpo: string;
  LArchivos: Integer;
begin
  LArchivos := TRamas.Describir(TFabricaConexiones.Conexion, IdParametro(ARequest, 'carpeta', False), LRuta, LTrabajo,
    LMensaje);
  LCuerpo := '<p><a href="/ramas">' + Tr('Ver las ramas quitadas') + '</a></p>';
  if LArchivos < 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Esc(LMensaje) + '</p>'
  else
    LCuerpo := LCuerpo + '<h2>' + Tr('Quitar esta rama del índice') + '</h2>' +
      '<p>' + TrF('Trabajo <strong>%s</strong>, rama <code>%s</code>: se quitan %d archivos del índice.',
      [Esc(LTrabajo), Esc(LRuta), LArchivos]) + '</p>' +
      '<p class="aviso">' + Tr('Los archivos del disco no se tocan. La rama no volverá a indexarse hasta que la incluyas ' +
      'desde «Ramas quitadas».') + '</p>' +
      '<form method="post" action="/ramas/quitar"><input type="hidden" name="carpeta" value="' +
      IntToStr(IdParametro(ARequest, 'carpeta', False)) + '"><input type="hidden" name="confirmar" value="1">' +
      '<button type="submit" class="peligro">' + Tr('Quitar del índice') + '</button> <a href="/explorar">' +
      Tr('Cancelar') + '</a></form>';
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaRamas(LCuerpo);
end;

class procedure TControladorRamas.Quitar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivos: Integer;
  LMensaje, LCuerpo: string;
begin
  LCuerpo := '<p><a href="/ramas">' + Tr('Ver las ramas quitadas') + '</a></p>';
  if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Falta la confirmación: no se ha quitado nada.') + '</p>'
  else
  begin
    LArchivos := TRamas.Quitar(TFabricaConexiones.Conexion, IdParametro(ARequest, 'carpeta', True), LMensaje);
    if LArchivos < 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Esc(LMensaje) + '</p>'
    else
      LCuerpo := LCuerpo + '<p>' + TrF('Se han quitado %d archivos del índice. Los del disco no se han tocado.',
        [LArchivos]) + '</p>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaRamas(LCuerpo);
end;

class procedure TControladorRamas.Incluir(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCuerpo: string;
begin
  if TRamas.Incluir(TFabricaConexiones.Conexion, IdParametro(ARequest, 'id', True)) then
    LCuerpo := '<p class="aviso">' + Tr('La rama vuelve a estar permitida. Vuelve a indexar el trabajo para que entre.') +
      '</p>'
  else
    LCuerpo := '<p class="vacio">' + Tr('Esa rama ya no estaba quitada.') + '</p>';
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaRamas(LCuerpo + ListadoRamas);
end;

end.
