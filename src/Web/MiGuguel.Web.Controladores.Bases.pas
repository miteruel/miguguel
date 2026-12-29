// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Bases;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Cambio de base de datos desde la página de estado: /bases/cambiar (clave de la lista) y /bases/crear (nombre).
  /// La ruta nunca la envía el cliente: sale de la lista del servidor.
  /// </summary>
  TControladorBases = class sealed
  public
    /// <summary>Bloque HTML con la base activa, el selector y el alta de una base nueva. Va en la página de estado.</summary>
    class function Selector: string; static;
    class procedure Cambiar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Crear(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Aplicacion.Bases,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorBases = '<!--BASES-->';

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function PaginaMensaje(const AMensaje: string): string;
begin
  Result := TPlantillas.Renderizar('bases.html').Replace(MarcadorBases,
    '<p class="aviso">' + Esc(AMensaje) + '</p><p><a href="/estado">' + Tr('Volver al estado') + '</a></p>');
end;

class function TControladorBases.Selector: string;
var
  LBases: TArray<TBaseDisponible>;
  LBase: TBaseDisponible;
  LOpciones: string;
begin
  LBases := TBases.Listar;
  LOpciones := '';
  for LBase in LBases do
    LOpciones := LOpciones + '<option value="' + Esc(LBase.Clave) + '"' + IfThen(LBase.Activa, ' selected', '') +
      '>' + Esc(LBase.Clave) + '</option>';
  Result := '<section class="bases"><h2>' + Tr('Base de datos') + '</h2>' +
    '<p>' + TrF('Activa: <code>%s</code>', [Esc(TAplicacion.RutaBaseDatos)]) + '</p>' +
    '<form method="post" action="/bases/cambiar"><label>' + Tr('Cambiar a') + ' <select name="clave">' + LOpciones +
    '</select></label> <button type="submit">' + Tr('Cambiar') + '</button></form>' +
    '<form method="post" action="/bases/crear"><label>' + Tr('Crear una base nueva (vacía)') + ' <input name="nombre" ' +
    'placeholder="' + Tr('por ejemplo trabajo2') + '"></label> <button type="submit">' + Tr('Crear') + '</button></form>' +
    '<p class="meta">' + Tr('No se puede cambiar de base mientras haya indexaciones o vaciados en curso. Las bases nuevas ' +
    'se guardan en datos\bases\.') + '</p></section>';
end;

class procedure TControladorBases.Cambiar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LMensaje: string;
begin
  try
    TBases.Cambiar(ParametroCuerpo(ARequest, 'clave'), LMensaje);
  except
    on E: Exception do
      LMensaje := TrF('No se pudo abrir esa base: %s', [E.Message]);
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaMensaje(LMensaje);
end;

class procedure TControladorBases.Crear(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LMensaje: string;
begin
  try
    TBases.Crear(ParametroCuerpo(ARequest, 'nombre'), LMensaje);
  except
    on E: Exception do
      LMensaje := TrF('No se pudo abrir la base nueva: %s', [E.Message]);
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaMensaje(LMensaje);
end;

end.
