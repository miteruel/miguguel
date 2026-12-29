// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Visor;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Visor de un archivo indexado: GET /archivo/ver?id=N&amp;linea=L. La ruta se lee de la base de datos
  /// con el id; el cliente nunca envía una ruta.
  /// </summary>
  TControladorVisor = class sealed
  public
    class procedure Ver(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// Enlaces de la cabecera del visor para el archivo AId (ARuta es su ruta en la base). «Mostrar en el Explorador»
    /// va siempre: hace POST a /archivo/abrir con el id, y el servidor saca la ruta de la base. Los de dependencias,
    /// impacto y evaluar solo con el grupo calidad disponible en AModulos. Con APlantillaEditor (la de
    /// TEditorExterno.Plantilla), «Abrir en Delphi» o «Abrir en el IDE», por POST a /archivo/editar con el id y ALinea.
    /// </summary>
    class function Acciones(AId: Integer; const ARuta, AModulos: string; const APlantillaEditor: string = '';
      ALinea: Integer = 0): string; static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.AyudaDelphi,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Clics,
  MiGuguel.Datos.Resumenes,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Editor,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Nucleo.RutaLarga,
{$IFNDEF SIN_CALIDAD}
  MiGuguel.Web.Controladores.Llegada,
{$ENDIF}
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas,
  MiGuguel.Web.ResaltadoPascal;

const
  LimiteBytes = 1024 * 1024;

/// <summary>Página con un mensaje dentro del layout del visor.</summary>
function PaginaMensaje(const ATitulo, AMensaje: string): string;
begin
  Result := TPlantillas.Renderizar('visor.html').Replace('<!--VISOR-->',
    '<article class="visor"><header class="visor-cabecera"><h1>' + TPlantillas.Escapar(ATitulo) + '</h1></header>' +
    '<p class="visor-aviso">' + TPlantillas.Escapar(AMensaje) + ' <a href="/buscar">' + Tr('Volver a la búsqueda') +
    '</a></p></article>');
end;

/// <summary>
/// Resumen automático de la unidad, al final del archivo. Vacío si el archivo no tiene resumen (los genera el indexado
/// con ResumenesActivos=1 y un modelo de chat).
/// </summary>
function ResumenUnidad(AId: Integer): string;
var
  LResumen: string;
begin
  Result := '';
  LResumen := TRepositorioResumenes.DeArchivo(AId);
  if LResumen <> '' then
    Result := '<section class="visor-resumen"><h2>' + Tr('Resumen de la unidad') + '</h2><p>' +
      TPlantillas.Escapar(LResumen) + '</p><p class="meta">' + Tr('Resumen automático: comprueba el código.') +
      '</p></section>';
end;

class function TControladorVisor.Acciones(AId: Integer; const ARuta, AModulos: string; const APlantillaEditor: string;
  ALinea: Integer): string;
var
  LCalidad: Boolean;
begin
  LCalidad := TModulos.Disponible('calidad', AModulos);
  // htmx anula la navegación del enlace; sin JavaScript, «#» no lleva a ninguna parte.
  Result := '<a href="#" hx-post="/archivo/abrir?id=' + IntToStr(AId) + '" hx-swap="none" title="' +
    Tr('Abre el Explorador de Windows con el archivo seleccionado') + '">' + Tr('Mostrar en el Explorador') + '</a>';
  if APlantillaEditor <> '' then
    Result := Result + ' · <a href="#" hx-post="/archivo/editar?id=' + IntToStr(AId) +
      IfThen(ALinea > 0, '&linea=' + IntToStr(ALinea), '') + '" hx-swap="none">' +
      IfThen(TEditorExterno.AbreDelphi(APlantillaEditor), Tr('Abrir en Delphi'), Tr('Abrir en el IDE')) + '</a>';
  // Un .pas es una unidad: su página de dependencias se llama por el nombre de la unidad, sin extensión.
  if SameText(ExtractFileExt(ARuta), '.pas') and LCalidad then
    Result := Result + ' · <a href="/dependencias?unidad=' + TNetEncoding.URL.Encode(ChangeFileExt(ExtractFileName(ARuta), '')) +
      '">' + Tr('Dependencias de esta unidad') + '</a> · <a href="/impacto/archivo?id=' + IntToStr(AId) + '">' +
      Tr('Impacto de este archivo') + '</a>';
  // Cualquier archivo de texto se puede poner delante de varios modelos de Ollama para comparar lo que dicen.
  if LCalidad then
    Result := Result + ' · <a href="/evaluar?archivo=' + IntToStr(AId) + '">' + Tr('Evaluar con modelos') + '</a>';
  Result := '<p class="visor-acciones">' + Result + ' · <a href="/diff?id=' + IntToStr(AId) + '">' +
    Tr('Diferencias (git)') + '</a></p>';
end;

class procedure TControladorVisor.Ver(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LLinea: Integer;
  LRuta, LNombre, LTexto: string;
  LBytes: TBytes;
  LFlujo: TFileStream;
  LCodificacion: TCodificacion;
  LCuerpo, LLegada, LMotivo: string;
  LTotalLineas: Integer;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  LLinea := StrToIntDef(ParametroConsulta(ARequest, 'linea'), 0);

  LRuta := '';
  if LId > 0 then
    LRuta := TBuscador.RutaArchivo(LId);
  if (LRuta = '') or not TRutaLarga.ExisteArchivo(LRuta) then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := PaginaMensaje(Tr('Archivo no encontrado'),
      Tr('El archivo no está en el índice o ya no existe en disco. Vuelve a indexar la carpeta si lo has movido.'));
    Exit;
  end;

  LNombre := ExtractFileName(LRuta);
  // Si llega desde una búsqueda (cabecera Referer con q=), recuerda que este archivo se abrió con esa consulta.
  TClics.Registrar(TClics.ConsultaDeReferer(ARequest.GetFieldByName('Referer')), LId);
  LFlujo := TFileStream.Create(TRutaLarga.Extendida(LRuta), fmOpenRead or fmShareDenyNone);
  try
    if LFlujo.Size > LimiteBytes then
    begin
      AResponse.StatusCode := 200;
      AResponse.ContentType := TipoHtml;
      AResponse.Content := PaginaMensaje(LNombre,
        Tr('El archivo es demasiado grande para verlo aquí (más de 1 MB). Ábrelo con tu editor.'));
      Exit;
    end;
    // Con el límite de 1 MB el tamaño cabe de sobra en un Integer.
    SetLength(LBytes, Integer(LFlujo.Size));
    if Length(LBytes) > 0 then
      LFlujo.ReadBuffer(LBytes[0], Length(LBytes));
  finally
    LFlujo.Free;
  end;

  LCodificacion := TDetectorCodificacion.DetectarParaLeer(LBytes, LTexto);
  if LCodificacion = cdBinario then
  begin
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := PaginaMensaje(LNombre, Tr('Es un archivo binario y no se puede mostrar como texto.'));
    Exit;
  end;

  // Saltos de línea + 1; un texto que termina en salto no cuenta una línea vacía final.
  LTotalLineas := Integer(Length(LTexto.Split([#10])));
  if (Length(LTexto) > 0) and (LTexto[Length(LTexto)] = #10) then
    Dec(LTotalLineas);

  LLegada := '';
  LMotivo := '';
{$IFNDEF SIN_CALIDAD}
  if TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
  begin
    LLegada := TControladorLlegada.Desplegable(LId);
    // visor.js: pulsar un número de línea dice de qué encargo salió.
    LMotivo := ' data-archivo="' + IntToStr(LId) + '"';
  end;
{$ENDIF}
  // visor.js: «Ayuda de Delphi» en el menú de la selección, si está instalada.
  if MatchText(ExtractFileExt(LRuta), ['.pas', '.dpr', '.dpk', '.inc', '.pp', '.lpr']) and (TAyudaDelphi.Carpeta <> '') then
    LMotivo := LMotivo + ' data-ayuda="' + IntToStr(LId) + '"';
  LCuerpo :=
    '<article class="visor"><header class="visor-cabecera"><h1>' + TPlantillas.Escapar(LNombre) + '</h1>' +
    '<p class="migas">' + TPlantillas.Escapar(ExtractFileDir(LRuta)) + '</p>' +
    '<p class="meta">' + TDetectorCodificacion.Nombre(LCodificacion) + ' · ' + TrF('%d líneas', [LTotalLineas]) +
    ' · <a href="/buscar">' + Tr('Volver a la búsqueda') + '</a></p>' + Acciones(LId, LRuta, TAplicacion.Configuracion.Modulos,
    TEditorExterno.Plantilla(TAplicacion.Configuracion.EditorComando, LRuta), LLinea) +
    '</header>' + LLegada + '<div class="codigo"' + LMotivo + ' role="region" aria-label="' + TrF('Código de %s', [TPlantillas.Escapar(LNombre)]) + '">' +
    LineasPascalHtml(LTexto, LLinea) + '</div>' + ResumenUnidad(LId) + '</article>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('visor.html').Replace('<!--VISOR-->', LCuerpo);
end;

end.
