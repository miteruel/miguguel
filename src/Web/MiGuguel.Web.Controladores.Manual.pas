// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Manual;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Los manuales de docs\ vistos desde el panel. Los ficheros se leen de una lista fija de nombres:
  /// el nombre de la URL nunca se usa como ruta. Si la petición es en otro idioma y el manual tiene traducción
  /// (docs\<idioma>\<archivo>, TIdioma.ArchivoTraducido), se sirve la traducción; si no, el español con un aviso.
  /// </summary>
  TControladorManual = class sealed
  public
    class procedure Indice(AResponse: TWebResponse); static;
    /// <summary>Un manual, el índice del libro («libro») o uno de sus capítulos («libro-05-usos-y-firmas»).</summary>
    class procedure Pagina(AResponse: TWebResponse; const ANombre: string); static;
    /// <summary>Una imagen del libro, por su nombre de archivo (sin carpetas).</summary>
    class procedure Imagen(AResponse: TWebResponse; const ANombre: string); static;
    /// <summary>
    /// El Markdown de un manual listo para el panel: sin la primera línea de una traducción (el comentario con su
    /// original y su huella, que se vería como texto), con los enlaces entre manuales y a las capturas cambiados por
    /// sus rutas web, y con los demás enlaces relativos como texto, porque el panel no sirve esos ficheros.
    /// </summary>
    class function TextoParaPanel(const ATexto: string): string; static;
  end;

implementation

uses
  MiGuguel.Web.Parametros,
  System.Classes,
  System.IOUtils,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Libro,
  MiGuguel.Web.Markdown,
  MiGuguel.Web.Plantillas;

/// <summary>Fichero y título de un manual por su nombre de URL. Fichero vacío si el nombre no es conocido.</summary>
function ManualPorNombre(const ANombre: string; out ATitulo: string): string;
begin
  Result := '';
  ATitulo := '';
  if ANombre = 'usuario' then
  begin
    ATitulo := Tr('Manual de usuario');
    Result := TPath.Combine(TAplicacion.RutaBase, 'docs\MANUAL_USUARIO.md');
  end
  else if ANombre = 'programador' then
  begin
    ATitulo := Tr('Manual para programadores');
    Result := TPath.Combine(TAplicacion.RutaBase, 'docs\MANUAL_PROGRAMADOR.md');
  end
  else if ANombre = 'pantalla' then
  begin
    ATitulo := Tr('Manual de pantallas');
    Result := TPath.Combine(TAplicacion.RutaBase, 'docs\MANUAL_PANTALLA.md');
  end
  else if ANombre = 'ia' then
  begin
    ATitulo := Tr('Manual de IA avanzado');
    Result := TPath.Combine(TAplicacion.RutaBase, 'docs\MANUAL_IA_AVANZADO.md');
  end
  else if ANombre = 'claude' then
  begin
    ATitulo := Tr('Manual de Claude Code');
    Result := TPath.Combine(TAplicacion.RutaBase, 'docs\MANUAL_CLAUDE_CODE.md');
  end
  else if ANombre = 'hooks' then
  begin
    ATitulo := Tr('Manual de hooks');
    Result := TPath.Combine(TAplicacion.RutaBase, 'docs\MANUAL_HOOKS.md');
  end;
end;

class function TControladorManual.TextoParaPanel(const ATexto: string): string;
begin
  Result := TRegEx.Replace(ATexto, '\A<!--[^\r\n]*-->[ \t]*\r?\n', '');
  // Los enlaces entre manuales y a las capturas apuntan a ficheros del repositorio: en el panel, a sus rutas web.
  Result := Result.Replace('(../estaticos/manual/pantallas/', '(/estaticos/manual/pantallas/')
    .Replace('](imagenes/', '](/manual/imagen/')
    .Replace('](generado/paginas/', '](/manual/imagen/')
    .Replace('(MANUAL_USUARIO.md)', '(/manual/usuario)')
    .Replace('(MANUAL_PROGRAMADOR.md)', '(/manual/programador)')
    .Replace('(MANUAL_PANTALLA.md)', '(/manual/pantalla)')
    .Replace('(MANUAL_IA_AVANZADO.md)', '(/manual/ia)')
    .Replace('(MANUAL_CLAUDE_CODE.md)', '(/manual/claude)')
    .Replace('(MANUAL_HOOKS.md)', '(/manual/hooks)');
  // Cualquier otro enlace relativo (../MANUAL_USUARIO.md, CLIENTES_MCP.md) daría 404: queda su texto.
  Result := TRegEx.Replace(Result, '(?<!!)\[([^\]\r\n]+)\]\((?!https?:|mailto:|/|#)[^)\s]*\)', '$1');
end;

/// <summary>Página completa con la barra de navegación entre manuales.</summary>
function Envolver(const ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('manual.html').Replace('<!--MANUAL-->',
    '<nav class="indice-manual"><a href="/manual">' + Tr('Índice') + '</a><a href="/manual/usuario">' +
    Tr('Manual de usuario') + '</a>' +
    '<a href="/manual/programador">' + Tr('Manual para programadores') + '</a><a href="/manual/pantalla">' +
    Tr('Manual de pantallas') + '</a>' +
    '<a href="/manual/ia">' + Tr('Manual de IA avanzado') + '</a><a href="/manual/claude">' + Tr('Manual de Claude Code') +
    '</a><a href="/manual/hooks">' + Tr('Manual de hooks') + '</a>' +
    '<a href="/manual/libro">' + Tr('El libro') + '</a>' +
    '</nav>' + ACuerpo);
end;

class procedure TControladorManual.Indice(AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := Envolver(
    '<article class="manual-texto"><h1>' + Tr('Manuales de MiGuguel') + '</h1>' +
    '<ul><li>' + Tr('<a href="/manual/usuario">Manual de usuario</a>: instalar, configurar, indexar y buscar.') + '</li>' +
    '<li>' + Tr('<a href="/manual/programador">Manual para programadores</a>: arquitectura, datos, indexado, ' +
    'búsqueda, web y cómo ampliar el proyecto.') + '</li>' +
    '<li>' + Tr('<a href="/manual/pantalla">Manual de pantallas</a>: recorrido visual de cada pantalla del panel, con ' +
    'capturas.') + '</li>' +
    '<li>' + Tr('<a href="/manual/ia">Manual de IA avanzado</a>: herramientas MCP para modelos de lenguaje, con ejemplos y ' +
    'contextos de uso.') + '</li>' +
    '<li>' + Tr('<a href="/manual/claude">Manual de Claude Code</a>: los hooks, el perfil de herramientas, las skills y el ' +
    'subagente del proyecto, y por dentro la evaluación de modelos, la ficha de riesgo de cada herramienta y la auditoría ' +
    'del MCP.') + '</li>' +
    '<li>' + Tr('<a href="/manual/hooks">Manual de hooks</a>: cómo saber qué hace un agente y ponerle límites, en Claude ' +
    'Code y en Codex, y en qué se diferencia del MCP.') + '</li>' +
    '<li>' + Tr('<a href="/manual/libro">El libro</a>: para qué sirve cada herramienta y cuándo no usarla, contado por ' +
    'capítulos y con ejemplos.') + '</li>' +
    '</ul></article>');
end;

function CarpetaLibro: string;
begin
  Result := TPath.Combine(TAplicacion.RutaBase, 'docs\libro');
end;

procedure NoEncontrado(AResponse: TWebResponse; const ATexto: string);
begin
  AResponse.StatusCode := 404;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.Content := ATexto;
end;

/// <summary>El libro solo está en español: en otro idioma, se dice.</summary>
function AvisoLibro: string;
begin
  Result := '';
  if not SameText(TIdioma.Actual, TIdioma.Base) then
    Result := '<p class="aviso">' + Tr('El libro solo está en español.') + '</p>';
end;

function EnlaceCapitulo(const ACapitulo: TCapituloLibro; const ATexto: string): string;
begin
  Result := '<a href="/manual/libro-' + ACapitulo.Nombre + '">' + TPlantillas.Escapar(ATexto) + '</a>';
end;

function IndiceLibro(const ACapitulos: TArray<TCapituloLibro>): string;
var
  LCapitulo: TCapituloLibro;
  LParte: string;
begin
  Result := '<h1>' + Tr('El libro') + '</h1><p>' + Tr('Para qué sirve cada herramienta de MiGuguel, y cuándo no usarla.') +
    '</p>';
  LParte := '';
  for LCapitulo in ACapitulos do
  begin
    if LCapitulo.Parte <> LParte then
    begin
      if LParte <> '' then
        Result := Result + '</ul>';
      LParte := LCapitulo.Parte;
      Result := Result + '<h2>' + TPlantillas.Escapar(LParte) + '</h2><ul>';
    end;
    Result := Result + '<li>' + EnlaceCapitulo(LCapitulo, LCapitulo.Titulo) + '</li>';
  end;
  if LParte <> '' then
    Result := Result + '</ul>';
end;

/// <summary>Anterior, índice y siguiente.</summary>
function PasarPagina(const ACapitulos: TArray<TCapituloLibro>; AIndice: Integer): string;
begin
  Result := '<nav class="pasar-pagina">';
  if AIndice > 0 then
    Result := Result + EnlaceCapitulo(ACapitulos[AIndice - 1], '← ' + ACapitulos[AIndice - 1].Titulo);
  Result := Result + '<a href="/manual/libro">' + Tr('Índice del libro') + '</a>';
  if AIndice < High(ACapitulos) then
    Result := Result + EnlaceCapitulo(ACapitulos[AIndice + 1], ACapitulos[AIndice + 1].Titulo + ' →');
  Result := Result + '</nav>';
end;

procedure PaginaLibro(AResponse: TWebResponse; const ANombre: string);
var
  LCapitulos: TArray<TCapituloLibro>;
  LCuerpo, LPasar: string;
  I: Integer;
begin
  LCapitulos := TLibro.Capitulos(CarpetaLibro);
  LCuerpo := '';
  if (ANombre = 'libro') and (Length(LCapitulos) > 0) then
    LCuerpo := IndiceLibro(LCapitulos)
  else
    // El nombre de la URL solo se compara: la ruta sale de la lista de capítulos que hay en la carpeta.
    for I := 0 to Integer(High(LCapitulos)) do
      if 'libro-' + LCapitulos[I].Nombre = ANombre then
      begin
        LPasar := PasarPagina(LCapitulos, I);
        LCuerpo := LPasar + MarkdownAHtml(TControladorManual.TextoParaPanel(
          TFile.ReadAllText(LCapitulos[I].Ruta, TEncoding.UTF8))) + LPasar;
        Break;
      end;
  if LCuerpo = '' then
  begin
    NoEncontrado(AResponse, Tr('Capítulo no encontrado. Comprueba que existe la carpeta docs\libro junto a MiGuguel.exe.'));
    Exit;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := Envolver('<article class="manual-texto libro">' + AvisoLibro + LCuerpo + '</article>');
end;

class procedure TControladorManual.Imagen(AResponse: TWebResponse; const ANombre: string);
var
  LRuta: string;
begin
  LRuta := TLibro.Imagen(CarpetaLibro, ANombre);
  if LRuta = '' then
  begin
    NoEncontrado(AResponse, Tr('Imagen no encontrada.'));
    Exit;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := IfThen(LRuta.EndsWith('.svg'), 'image/svg+xml', 'image/png');
  AResponse.SetCustomHeader('Cache-Control', 'max-age=3600');
  AResponse.ContentStream := TFileStream.Create(LRuta, fmOpenRead or fmShareDenyNone);
  AResponse.FreeContentStream := True;
end;

class procedure TControladorManual.Pagina(AResponse: TWebResponse; const ANombre: string);
var
  LTitulo, LRuta, LTraducida, LAviso, LTexto: string;
begin
  if (ANombre = 'libro') or ANombre.StartsWith('libro-') then
  begin
    PaginaLibro(AResponse, ANombre);
    Exit;
  end;
  LRuta := ManualPorNombre(ANombre, LTitulo);
  if (LRuta = '') or not TFile.Exists(LRuta) then
  begin
    NoEncontrado(AResponse, Tr('Manual no encontrado. Comprueba que existe la carpeta docs junto a MiGuguel.exe.'));
    Exit;
  end;

  LTraducida := TIdioma.ArchivoTraducido(LRuta, TIdioma.Actual);
  LAviso := '';
  if (LTraducida = LRuta) and not SameText(TIdioma.Actual, TIdioma.Base) then
    LAviso := '<p class="aviso">' + Tr('Este manual solo está en español.') + '</p>';
  LTexto := TFile.ReadAllText(LTraducida, TEncoding.UTF8);
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := Envolver('<article class="manual-texto">' + LAviso + MarkdownAHtml(TextoParaPanel(LTexto)) +
    '</article>');
end;

end.
