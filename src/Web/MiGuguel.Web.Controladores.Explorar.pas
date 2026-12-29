// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Explorar;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Navegador de carpetas indexadas: GET /explorar (página con una sección por raíz) y
  /// GET /explorar/hijos?id=N (fragmento htmx con las subcarpetas y archivos de N). El árbol se carga
  /// de forma perezosa: cada carpeta pide a su padre solo al abrirse. Todo texto de la base sale escapado.
  /// </summary>
  TControladorExplorar = class sealed
  public
    class procedure Pagina(AResponse: TWebResponse); static;
    class procedure Hijos(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /explorar/tipo (carpeta, tipo): asigna a mano el tipo de una carpeta; tipo vacío lo quita.</summary>
    class procedure FijarTipo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Fragmento HTML de las subcarpetas y archivos de una carpeta. Lo usa Hijos y lo prueban los tests.</summary>
    class function FragmentoHijos(AIdCarpeta: Integer): string; static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Arbol,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.TiposManuales,
  MiGuguel.Nucleo.Formato,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.TipoProyecto,
  MiGuguel.Semantica.Ultraresumen,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  // Archivos que se listan por carpeta; si hay más, se avisa.
  LimiteArchivos = 200;
  MarcadorExplorar = '<!--EXPLORAR-->';

function Escapar(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function TextoArchivos(ATotal: Integer): string;
begin
  if ATotal = 1 then
    Result := Tr('1 archivo')
  else
    Result := TrF('%d archivos', [ATotal]);
end;

/// <summary>Enlace a la búsqueda limitada a la carpeta. La ruta va URL-codificada y escapada para HTML.</summary>
function EnlaceBuscarAqui(const ARuta: string): string;
begin
  Result := '<a class="buscar-aqui" href="/buscar?carpeta=' + Escapar(TNetEncoding.URL.Encode(ARuta)) +
    '">' + Tr('Buscar aquí') + '</a>';
end;

/// <summary>Desplegable para asignar a mano el tipo de la carpeta. Va plegado, bajo el nodo, para no estorbar.</summary>
function SelectorTipo(const ACarpeta: TCarpetaArbol): string;
var
  LActual, LTipo, LOpciones: string;
begin
  LActual := TTiposManuales.Obtener(ACarpeta.Ruta);
  LOpciones := '<option value="">' + Tr('(automático)') + '</option>';
  for LTipo in TTiposManuales.Lista do
    LOpciones := LOpciones + '<option value="' + Escapar(LTipo) + '"' + IfThen(LTipo = LActual, ' selected', '') +
      '>' + Escapar(LTipo) + '</option>';
  Result := '<details class="tipo-manual"><summary>' + Tr('Tipo') + '</summary><form method="post" action="/explorar/tipo">' +
    '<input type="hidden" name="carpeta" value="' + IntToStr(ACarpeta.Id) + '">' +
    '<select name="tipo" aria-label="' + Tr('Tipo de la carpeta') + '">' + LOpciones + '</select> ' +
    '<button type="submit">' + Tr('Guardar') + '</button></form></details>';
end;

/// <summary>
/// Distintivo de la carpeta: el tipo asignado a mano si lo tiene; si no, el detectado en disco («Aplicación
/// Delphi») o «Carpeta de proyectos». Vacío en cualquier otro caso.
/// </summary>
function Insignia(const ARuta: string): string;
var
  LManual: string;
  LDeteccion: TDeteccionProyecto;
begin
  LManual := TTiposManuales.Obtener(ARuta);
  if LManual <> '' then
    Exit('<span class="tipo-proyecto manual" title="' + Tr('Tipo asignado a mano') + '">' + Escapar(LManual) + '</span>');
  LDeteccion := TDetectorProyectos.Detectar(ARuta);
  if LDeteccion.EsProyecto then
    Result := '<span class="tipo-proyecto" title="' + Escapar(string.Join(', ', LDeteccion.Tipos)) + '">' +
      Escapar(LDeteccion.Tipo) + '</span>'
  else if LDeteccion.EsContenedor then
    Result := '<span class="tipo-proyecto contenedor" title="' + TrF('Contiene al menos %d proyectos',
      [LDeteccion.SubProyectos]) + '">' + Escapar(LDeteccion.Tipo) + '</span>'
  else
    Result := '';
end;

/// <summary>
/// Nodo de una carpeta. El <details> pide su contenido a /explorar/hijos una sola vez, al abrirse
/// (hx-trigger="toggle once"), y htmx lo mete en su bloque #hijos-N.
/// </summary>
/// <summary>Ultraresumen de la carpeta bajo el nombre, si existe (se genera al indexar con los resúmenes activados).</summary>
function ResumenNodo(AIdCarpeta: Integer): string;
var
  LTexto: string;
begin
  LTexto := TGeneradorUltraresumen.Texto(AIdCarpeta);
  if LTexto = '' then
    Result := ''
  else
    Result := '<p class="ultraresumen-nodo">' + Escapar(LTexto) + '</p>';
end;

function NodoCarpeta(const ACarpeta: TCarpetaArbol): string;
var
  LId: string;
begin
  LId := IntToStr(ACarpeta.Id);
  Result := '<li><details class="nodo" id="nodo-' + LId + '" hx-get="/explorar/hijos?id=' + LId +
    '" hx-trigger="toggle once" hx-target="#hijos-' + LId + '">' +
    '<summary><span class="nombre">' + Escapar(ACarpeta.Nombre) + '</span>' + Insignia(ACarpeta.Ruta) +
    '<span class="total">' + TrF('%s en total', [Escapar(TextoArchivos(ACarpeta.Total))]) + '</span>' +
    EnlaceBuscarAqui(ACarpeta.Ruta) + ' <a class="ficha-enlace" href="/ficha?carpeta=' + LId + '">' + Tr('Ficha') + '</a>' +
    ' <a class="quitar-rama" href="/ramas/quitar?carpeta=' + LId +
    '">' + Tr('Quitar del índice') + '</a></summary>' + ResumenNodo(ACarpeta.Id) +
    '<div class="hijos" id="hijos-' + LId + '"><p class="cargando">' + Tr('Cargando...') + '</p></div>' +
    '</details>' + SelectorTipo(ACarpeta) + '</li>';
end;

class function TControladorExplorar.FragmentoHijos(AIdCarpeta: Integer): string;
var
  LCarpeta: TCarpetaArbol;
  LHijas: TArray<TCarpetaArbol>;
  LArchivos: TArray<TArchivoArbol>;
  LHayMas: Boolean;
  LHija: TCarpetaArbol;
  LArchivo: TArchivoArbol;
begin
  if not TArbolExplorar.Carpeta(AIdCarpeta, LCarpeta) then
    Exit('<p class="aviso">' + Tr('Esa carpeta no está en el índice. Recarga la página para ver el árbol actual.') + '</p>');

  LHijas := TArbolExplorar.Hijas(AIdCarpeta);
  LArchivos := TArbolExplorar.Archivos(AIdCarpeta, LimiteArchivos, LHayMas);

  if (Length(LHijas) = 0) and (Length(LArchivos) = 0) then
    Exit('<p class="resumen">' + Tr('Esta carpeta no tiene subcarpetas ni archivos indexados.') + '</p>');

  Result := '';
  if Length(LHijas) > 0 then
  begin
    Result := '<ul class="arbol-lista">';
    for LHija in LHijas do
      Result := Result + NodoCarpeta(LHija);
    Result := Result + '</ul>';
  end;

  if Length(LArchivos) > 0 then
  begin
    Result := Result + '<ul class="archivos">';
    for LArchivo in LArchivos do
      Result := Result + '<li><a href="/archivo/ver?id=' + IntToStr(LArchivo.Id) + '">' +
        Escapar(LArchivo.Nombre) + '</a> <span class="tamano">' + TFormato.Tamano(LArchivo.Tamano) +
        '</span></li>';
    Result := Result + '</ul>';
  end;

  if LHayMas then
    Result := Result + '<p class="aviso">' + TrF('Se muestran los primeros %d archivos de esta carpeta, por nombre. ' +
      'Usa «Buscar aquí» para encontrar el resto.', [LimiteArchivos]) + '</p>';
end;

class procedure TControladorExplorar.Pagina(AResponse: TWebResponse);
var
  LRaices: TArray<TRaizArbol>;
  LRaiz: TRaizArbol;
  LCuerpo: string;
begin
  LRaices := TArbolExplorar.Raices;

  if Length(LRaices) = 0 then
    LCuerpo := '<p class="aviso">' + Tr('Todavía no hay trabajos. Crea uno en <a href="/trabajos">Trabajos</a> ' +
      'y indexa una carpeta para verla aquí.') + '</p>'
  else
  begin
    LCuerpo := '';
    for LRaiz in LRaices do
    begin
      LCuerpo := LCuerpo + '<section class="raiz"><h2>' + Escapar(LRaiz.Nombre) + '</h2>' +
        '<p class="ruta">' + Escapar(LRaiz.RutaRaiz) + '</p>';
      if LRaiz.Carpeta.Id = 0 then
        LCuerpo := LCuerpo + '<p class="resumen">' + Tr('Esta raíz todavía no tiene carpetas indexadas. ' +
          'Indexa el trabajo desde <a href="/trabajos">Trabajos</a>.') + '</p>'
      else
        LCuerpo := LCuerpo + '<ul class="arbol-lista">' + NodoCarpeta(LRaiz.Carpeta) + '</ul>';
      LCuerpo := LCuerpo + '</section>';
    end;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('explorar.html').Replace(MarcadorExplorar, LCuerpo);
end;

class procedure TControladorExplorar.FijarTipo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCarpeta: TCarpetaArbol;
  LTipo: string;
begin
  // La carpeta se identifica por su id: la ruta sale de la base, nunca del formulario.
  if not TArbolExplorar.Carpeta(StrToIntDef(ParametroCuerpo(ARequest, 'carpeta'), 0), LCarpeta) then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Esa carpeta no está en el índice.');
    Exit;
  end;

  LTipo := Trim(ParametroCuerpo(ARequest, 'tipo'));
  if (LTipo <> '') and (not TTiposManuales.EsValido(LTipo)) then
  begin
    AResponse.StatusCode := 400;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Tipo no válido.');
    Exit;
  end;

  TTiposManuales.Fijar(LCarpeta.Ruta, LTipo);
  // Tras guardar se vuelve al navegador de carpetas (303: el POST no se repite al recargar).
  AResponse.StatusCode := 303;
  AResponse.SetCustomHeader('Location', '/explorar');
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.Content := '';
end;

class procedure TControladorExplorar.Hijos(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
begin
  // El id llega como texto y se valida como entero; un valor no válido da el mismo aviso que uno inexistente.
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := FragmentoHijos(LId);
end;

end.
