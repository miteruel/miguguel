// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Multimedia;

// Visor multimedia: /multimedia?trabajo=ID enseña las imágenes, los vídeos y los sonidos que hay en la carpeta de un
// trabajo, con reproductor. /multimedia/archivo sirve cada fichero con soporte de rangos (Range) para poder saltar
// dentro de un vídeo. El cliente envía una ruta relativa a la raíz del trabajo, que TMultimedia.ResolverRuta valida.
// Solo lee.

interface

uses
  Web.HTTPApp;

type
  TControladorMultimedia = class sealed
  public
    /// <summary>
    /// El cuerpo de la página para un trabajo (0: la lista de trabajos). Aparte de Pagina para poder probarlo sin las
    /// plantillas, que necesitan la aplicación arrancada.
    /// </summary>
    class function Cuerpo(ATrabajo: Integer): string; static;
    /// <summary>GET /multimedia?trabajo=ID.</summary>
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /multimedia/archivo?trabajo=ID&amp;ruta=RELATIVA.</summary>
    class procedure Archivo(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Classes,
  System.Math,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Multimedia,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Formato,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  // Cuántos ficheros se enseñan por sección: cada vídeo o imagen es una petición más.
  MaximoPorSeccion = 60;
  // Una petición de rango sin final no lee más que esto de golpe; el navegador pide el resto.
  MaximoTrozo = 8 * 1024 * 1024;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

procedure ResponderTexto(AResponse: TWebResponse; ACodigo: Integer; const ATexto: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.Content := ATexto;
end;

function BuscarTrabajo(AId: Integer; out ATrabajo: TTrabajo): Boolean;
var
  LTrabajo: TTrabajo;
begin
  Result := False;
  for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
    if LTrabajo.Id = AId then
    begin
      ATrabajo := LTrabajo;
      Exit(True);
    end;
end;

function UrlArchivo(ATrabajo: Integer; const ARuta: string): string;
begin
  Result := '/multimedia/archivo?trabajo=' + IntToStr(ATrabajo) + '&ruta=' + TNetEncoding.URL.Encode(ARuta);
end;

/// <summary>Lista de trabajos con un enlace a su visor. Sin trabajo elegido, es lo primero que se ve.</summary>
function Selector: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Tr('Elige un trabajo para ver las imágenes, los vídeos y los sonidos de su carpeta:') +
    '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/multimedia?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

function Pie(const AMedia: TArchivoMedia): string;
begin
  Result := '<span class="medio-nombre">' + Esc(AMedia.Nombre) + '</span> <span class="meta">' + Esc(TFormato.Tamano(AMedia.Bytes)) +
    IfThen(ExtractFilePath(AMedia.Ruta) <> '', ' · ' + Esc(ExtractFilePath(AMedia.Ruta)), '') + '</span>';
end;

function Seccion(ATrabajo: Integer; const ATitulo: string; ATipo: TTipoMedia; const AMedios: TArray<TArchivoMedia>): string;
var
  LMedia: TArchivoMedia;
  LTotal, LMostrados: Integer;
  LUrl, LHtml: string;
begin
  LTotal := 0;
  for LMedia in AMedios do
    if LMedia.Tipo = ATipo then
      Inc(LTotal);
  if LTotal = 0 then
    Exit('');
  LHtml := '';
  LMostrados := 0;
  for LMedia in AMedios do
  begin
    if LMedia.Tipo <> ATipo then
      Continue;
    if LMostrados >= MaximoPorSeccion then
      Break;
    Inc(LMostrados);
    LUrl := Esc(UrlArchivo(ATrabajo, LMedia.Ruta));
    case ATipo of
      tmVideo:
        // #t=0.1 hace que el navegador pinte un fotograma en lugar de una caja negra antes de dar a reproducir.
        LHtml := LHtml + '<figure class="medio medio-video"><video controls preload="metadata" src="' + LUrl +
          '#t=0.1">' + Tr('Tu navegador no reproduce este vídeo.') + '</video><figcaption>' + Pie(LMedia) + ' · <a href="' +
          LUrl + '">' + Tr('Abrir') + '</a></figcaption></figure>';
      tmAudio:
        LHtml := LHtml + '<div class="medio medio-audio"><div>' + Pie(LMedia) + '</div><audio controls preload="metadata" src="' +
          LUrl + '">' + Tr('Tu navegador no reproduce este sonido.') + '</audio></div>';
    else
      LHtml := LHtml + '<figure class="medio medio-imagen"><a href="' + LUrl + '" target="_blank" rel="noopener"><img loading="lazy" src="' +
        LUrl + '" alt="' + Esc(LMedia.Nombre) + '"></a><figcaption>' + Pie(LMedia) + '</figcaption></figure>';
    end;
  end;
  Result := '<section class="medios"><h2>' + Esc(ATitulo) + ' (' + IntToStr(LTotal) + ')</h2><div class="medios-lista">' + LHtml +
    '</div>';
  if LTotal > LMostrados then
    Result := Result + '<p class="meta">' + TrF('Se enseñan los primeros %d de %d.', [MaximoPorSeccion, LTotal]) + '</p>';
  Result := Result + '</section>';
end;

class function TControladorMultimedia.Cuerpo(ATrabajo: Integer): string;
var
  LId: Integer;
  LTrabajo: TTrabajo;
  LMedios: TArray<TArchivoMedia>;
  LCuerpo: string;
begin
  LId := ATrabajo;
  if LId <= 0 then
    LCuerpo := Selector
  else if not BuscarTrabajo(LId, LTrabajo) then
    LCuerpo := '<p class="vacio">' + Tr('No hay ningún trabajo con ese número.') + ' <a href="/multimedia">' +
      Tr('Ver todos los trabajos') + '</a></p>'
  else
  begin
    LMedios := TMultimedia.Buscar(LTrabajo.RutaRaiz, LTrabajo.Exclusiones);
    LCuerpo := '<p class="meta">' + TrF('Trabajo «%s».', [Esc(LTrabajo.Nombre)]) + ' <a href="/multimedia">' +
      Tr('Ver todos los trabajos') + '</a></p>';
    if Length(LMedios) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay imágenes, vídeos ni sonidos en la carpeta de este trabajo.') +
        '</p>'
    else
      LCuerpo := LCuerpo + Seccion(LId, Tr('Vídeos'), tmVideo, LMedios) + Seccion(LId, Tr('Sonidos'), tmAudio, LMedios) +
        Seccion(LId, Tr('Imágenes'), tmImagen, LMedios);
    if Length(LMedios) >= TMultimedia.MaximoMedia then
      LCuerpo := LCuerpo + '<p class="meta">' + TrF('La carpeta tiene muchos ficheros: se han mirado los primeros %d.',
        [TMultimedia.MaximoMedia]) + '</p>';
  end;
  Result := LCuerpo;
end;

class procedure TControladorMultimedia.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', 'Multimedia')
    .Replace('<!--CONTENIDO-->', Cuerpo(StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0)));
end;

class procedure TControladorMultimedia.Archivo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LRuta, LExtension: string;
  LFlujo: TFileStream;
  LTrozo: TMemoryStream;
  LTamano, LInicio, LFin: Int64;
begin
  if not BuscarTrabajo(StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0), LTrabajo) then
  begin
    ResponderTexto(AResponse, 404, Tr('No hay ese trabajo.'));
    Exit;
  end;
  // La ruta que llega es relativa a la raíz del trabajo y se valida: nunca se abre tal cual.
  if not TMultimedia.ResolverRuta(LTrabajo.RutaRaiz, LTrabajo.Exclusiones, ParametroConsulta(ARequest, 'ruta'), LRuta) then
  begin
    ResponderTexto(AResponse, 404, Tr('No existe ese fichero multimedia.'));
    Exit;
  end;
  try
    LFlujo := TFileStream.Create(LRuta, fmOpenRead or fmShareDenyNone);
  except
    on EFOpenError do
    begin
      ResponderTexto(AResponse, 404, Tr('No existe ese fichero multimedia.'));
      Exit;
    end;
  end;
  LExtension := ExtractFileExt(LRuta);
  LTamano := LFlujo.Size;
  AResponse.ContentType := TMultimedia.TipoMime(LExtension);
  AResponse.SetCustomHeader('Accept-Ranges', 'bytes');
  AResponse.SetCustomHeader('X-Content-Type-Options', 'nosniff');
  // Un SVG puede llevar scripts: si alguien lo abre directamente, no puede ejecutar nada ni cargar nada.
  if SameText(LExtension, '.svg') then
    AResponse.SetCustomHeader('Content-Security-Policy', 'default-src ''none''; style-src ''unsafe-inline''; sandbox');

  case TMultimedia.Rango(ARequest.GetFieldByName('Range'), LTamano, LInicio, LFin) of
    rrNoSatisfacible:
      begin
        LFlujo.Free;
        AResponse.StatusCode := 416;
        AResponse.SetCustomHeader('Content-Range', 'bytes */' + IntToStr(LTamano));
        AResponse.ContentType := 'text/plain; charset=utf-8';
        AResponse.Content := Tr('Rango no satisfacible.');
      end;
    rrValido:
      begin
        try
          // Un trozo acotado: un vídeo largo no se carga entero en memoria por una petición de rango.
          LFin := Min(LFin, LInicio + MaximoTrozo - 1);
          LTrozo := TMemoryStream.Create;
          try
            LFlujo.Position := LInicio;
            LTrozo.CopyFrom(LFlujo, LFin - LInicio + 1);
            LTrozo.Position := 0;
          except
            LTrozo.Free;
            raise;
          end;
        finally
          LFlujo.Free;
        end;
        AResponse.StatusCode := 206;
        AResponse.SetCustomHeader('Content-Range', 'bytes ' + IntToStr(LInicio) + '-' + IntToStr(LFin) + '/' + IntToStr(LTamano));
        // El flujo lo libera el enrutador (FreeContentStream).
        AResponse.ContentStream := LTrozo;
        AResponse.FreeContentStream := True;
      end;
  else
    AResponse.StatusCode := 200;
    AResponse.ContentStream := LFlujo;
    AResponse.FreeContentStream := True;
  end;
end;

end.
