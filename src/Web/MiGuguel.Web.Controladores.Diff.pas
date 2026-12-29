// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Diff;

// Página /diff?id=ARCHIVO: las diferencias de un archivo indexado respecto a la última confirmación de git, con colores
// (añadido, quitado, tramo y cabecera). El id sale del visor; la ruta se saca de la base, nunca del cliente. Solo lee.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Convierte un diff de texto en HTML con una clase por tipo de línea. Función pura.</summary>
  TDiffWeb = class sealed
  public
    class function Html(const ATexto: string): string; static;
  end;

  /// <summary>Página /diff?id=ARCHIVO.</summary>
  TControladorDiff = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  EstiloDiff =
    '<style>' +
    '.dif{background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);padding:8px 0;' +
    'font-size:13px;overflow-x:auto;margin:8px 0}' +
    '.dif span{display:block;padding:0 12px;white-space:pre}' +
    '.dif-add{background:#e6ffed;color:#1a7f37}' +
    '.dif-del{background:#ffebe9;color:#cf222e}' +
    '.dif-tramo{color:#0550ae;background:#ddf4ff}' +
    '.dif-meta{color:var(--secundario)}' +
    '.dif-ctx{color:var(--texto)}' +
    '</style>';

/// <summary>Clase CSS de una línea de diff, según su primer carácter y su cabecera.</summary>
function ClaseLinea(const ALinea: string): string;
begin
  if StartsStr('+++', ALinea) or StartsStr('---', ALinea) or StartsStr('diff ', ALinea) or StartsStr('index ', ALinea) then
    Result := 'dif-meta'
  else if StartsStr('@@', ALinea) then
    Result := 'dif-tramo'
  else if StartsStr('+', ALinea) then
    Result := 'dif-add'
  else if StartsStr('-', ALinea) then
    Result := 'dif-del'
  else
    Result := 'dif-ctx';
end;

class function TDiffWeb.Html(const ATexto: string): string;
var
  LLineas: TArray<string>;
  LLinea: string;
begin
  Result := '<pre class="dif">';
  LLineas := ATexto.Replace(#13#10, #10).Split([#10]);
  for LLinea in LLineas do
    Result := Result + '<span class="' + ClaseLinea(LLinea) + '">' + TPlantillas.Escapar(LLinea) + '</span>';
  Result := Result + '</pre>';
end;

class procedure TControladorDiff.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LArchivo: TArchivoIndexado;
  LEncontrado: Boolean;
  LCuerpo, LNombre: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  LEncontrado := TLectura.ArchivoPorId(LId, LArchivo);

  if not LEncontrado then
    LCuerpo := '<p class="vacio">' + Tr('No hay ningún archivo indexado con ese identificador.') + '</p>'
  else
  begin
    LNombre := ExtractFileName(LArchivo.Ruta);
    // git se ejecuta fuera de cualquier cerrojo: puede tardar.
    LCuerpo := '<p class="migas">' + TPlantillas.Escapar(LArchivo.Ruta) + ' · <a href="/archivo/ver?id=' +
      IntToStr(LArchivo.Id) + '">' + Tr('Volver al archivo') + '</a></p>' +
      TDiffWeb.Html(TLectura.Diff(LArchivo));
    LCuerpo := EstiloDiff + LCuerpo;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->',
    TrF('Diferencias: %s', [TPlantillas.Escapar(LNombre)])).Replace('<!--CONTENIDO-->', LCuerpo);
end;

end.
