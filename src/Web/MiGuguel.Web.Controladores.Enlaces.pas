// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Enlaces;

// Página /enlaces: enlaces útiles por temas, guardados en su propia base (datos\enlaces.db). Permite añadir, editar y
// borrar enlaces, e indexar una página (la descarga, saca su título y su texto, y la resume con el modelo si está activo).
// Sin ?tema muestra el índice; con ?tema=herramientas|delphi|ia, los enlaces de ese tema.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Página /enlaces?tema=...&amp;editar=ID&amp;aviso=...</summary>
  TControladorEnlaces = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /enlaces/guardar: crea o cambia un enlace (campo id = 0 o vacío para uno nuevo).</summary>
    class procedure Guardar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /enlaces/borrar: quita un enlace (campo id).</summary>
    class procedure Borrar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /enlaces/indexar: descarga y resume una página, y la guarda como enlace.</summary>
    class procedure Indexar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.IndexadorEnlaces,
  MiGuguel.Datos.Enlaces,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Enlaces,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

/// <summary>Abre la base de enlaces la primera vez (datos\enlaces.db junto al ejecutable).</summary>
procedure AsegurarBase;
begin
  if not TEnlacesDb.EstaAbierta then
    TEnlacesDb.Abrir(TPath.Combine(TAplicacion.RutaBase, 'datos\enlaces.db'));
end;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function UrlTema(const ATema: string; const AAviso: string): string;
begin
  Result := '/enlaces?tema=' + ATema;
  if AAviso <> '' then
    Result := Result + '&aviso=' + TNetEncoding.URL.Encode(AAviso);
end;

procedure Redirigir(AResponse: TWebResponse; const AUrl: string);
begin
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', AUrl);
  AResponse.Content := '';
end;

function Opciones(const ASeleccionado: string): string;
var
  LTema: string;
begin
  Result := '';
  for LTema in TEnlaces.Temas do
    Result := Result + '<option value="' + LTema + '"' + IfThen(SameText(LTema, ASeleccionado), ' selected', '') + '>' +
      Esc(TEnlaces.TituloTema(LTema)) + '</option>';
end;

/// <summary>Índice de temas con su número de enlaces.</summary>
function Indice: string;
var
  LTema: string;
begin
  Result := '<p class="meta">' + Tr('Enlaces útiles por temas. Puedes añadir, editar y quitar enlaces, e indexar una ' +
    'página para que se descargue y se resuma.') + '</p><ul>';
  for LTema in TEnlaces.Temas do
    Result := Result + '<li><a href="/enlaces?tema=' + LTema + '">' + Esc(TEnlaces.TituloTema(LTema)) + '</a></li>';
  Result := Result + '</ul>';
end;

function Formulario(const ATema, AEditarId: string; const AEnlace: TEnlaceDb; AEditando: Boolean): string;
var
  LTitulo: string;
begin
  if AEditando then
    LTitulo := Tr('Editar enlace')
  else
    LTitulo := Tr('Añadir un enlace');
  Result := '<details' + IfThen(AEditando, ' open', '') + '><summary><strong>' + LTitulo + '</strong></summary>' +
    '<form method="post" action="/enlaces/guardar" class="ambito" style="display:grid;gap:6px;max-width:44rem">' +
    '<input type="hidden" name="id" value="' + Esc(AEditarId) + '">' +
    '<label>' + Tr('Tema') + ' <select name="tema">' + Opciones(ATema) + '</select></label>' +
    '<label>' + Tr('Sección') + ' <input type="text" name="seccion" value="' + Esc(AEnlace.Seccion) +
    '" placeholder="' + Esc(Tr('Añadidos')) + '"></label>' +
    '<label>' + Tr('Dirección') + ' <input type="url" name="url" required value="' + Esc(AEnlace.Url) + '"></label>' +
    '<label>' + Tr('Título') + ' <input type="text" name="titulo" value="' + Esc(AEnlace.Titulo) + '"></label>' +
    '<label>' + Tr('Descripción') + ' <input type="text" name="descripcion" value="' + Esc(AEnlace.Descripcion) +
    '"></label>' +
    '<label>' + Tr('Instrucciones para usarlo') + ' <textarea name="instrucciones" rows="3">' +
    Esc(AEnlace.Instrucciones) + '</textarea></label>' +
    '<label>' + Tr('Resumen') + ' <textarea name="resumen" rows="2">' + Esc(AEnlace.Resumen) + '</textarea></label>' +
    '<div><button type="submit">' + Tr('Guardar') + '</button></div></form></details>';
end;

function FormularioIndexar(const ATema: string): string;
begin
  Result := '<details><summary><strong>' + Tr('Indexar una página') + '</strong></summary>' +
    '<p class="meta">' + Tr('Descarga la página, saca su título y su texto, y la guarda con un resumen (con el modelo, ' +
    'si está activo). Solo http y https; no sigue redirecciones.') + '</p>' +
    '<form method="post" action="/enlaces/indexar" class="ambito" style="display:grid;gap:6px;max-width:44rem">' +
    '<label>' + Tr('Dirección') + ' <input type="url" name="url" required placeholder="https://"></label>' +
    '<label>' + Tr('Tema') + ' <select name="tema">' + Opciones(ATema) + '</select></label>' +
    '<label>' + Tr('Sección') + ' <input type="text" name="seccion" placeholder="' + Esc(Tr('Añadidos')) +
    '"></label>' +
    '<div><button type="submit">' + Tr('Indexar y guardar') + '</button></div></form></details>';
end;

/// <summary>
/// Los textos de la semilla se guardan en español (TrClave en MiGuguel.Nucleo.Enlaces) y se traducen aquí: títulos de
/// sección y de enlace y descripciones. Lo que escribió alguien no tiene clave en el catálogo y sale tal cual; el
/// formulario de edición enseña lo guardado. La base ordena por el título en español: en otro idioma se reordena
/// por el traducido.
/// </summary>
procedure TraducirSecciones(var ASecciones: TArray<TSeccionDb>);
var
  I, J: Integer;
  LReordenar: Boolean;
begin
  LReordenar := TIdioma.Actual <> TIdioma.Base;
  for I := 0 to Integer(High(ASecciones)) do
  begin
    ASecciones[I].Titulo := TIdioma.Traducir(ASecciones[I].Titulo);
    for J := 0 to Integer(High(ASecciones[I].Enlaces)) do
    begin
      ASecciones[I].Enlaces[J].Titulo := TIdioma.Traducir(ASecciones[I].Enlaces[J].Titulo);
      ASecciones[I].Enlaces[J].Descripcion := TIdioma.Traducir(ASecciones[I].Enlaces[J].Descripcion);
    end;
    if LReordenar then
      TArray.Sort<TEnlaceDb>(ASecciones[I].Enlaces, TComparer<TEnlaceDb>.Construct(
        function(const A, B: TEnlaceDb): Integer
        begin
          Result := CompareText(A.Titulo, B.Titulo);
        end));
  end;
  if LReordenar then
    TArray.Sort<TSeccionDb>(ASecciones, TComparer<TSeccionDb>.Construct(
      function(const A, B: TSeccionDb): Integer
      begin
        Result := A.Orden - B.Orden;
        if Result = 0 then
          Result := CompareText(A.Titulo, B.Titulo);
      end));
end;

function Seccion(const ASeccion: TSeccionDb; const ATema: string): string;
var
  LEnlace: TEnlaceDb;
begin
  Result := '<h2>' + Esc(ASeccion.Titulo) + '</h2><ul class="enlaces">';
  for LEnlace in ASeccion.Enlaces do
  begin
    Result := Result + '<li><a href="' + Esc(LEnlace.Url) + '" target="_blank" rel="noopener noreferrer">' +
      Esc(LEnlace.Titulo) + '</a>';
    if LEnlace.Descripcion <> '' then
      Result := Result + ' <span class="meta">' + Esc(LEnlace.Descripcion) + '</span>';
    if LEnlace.Origen <> 'semilla' then
      Result := Result + ' <span class="meta">[' + Esc(LEnlace.Origen) + ']</span>';
    if LEnlace.Resumen <> '' then
      Result := Result + '<div class="meta">' + Esc(LEnlace.Resumen) + '</div>';
    if LEnlace.Instrucciones <> '' then
      Result := Result + '<details><summary>' + Tr('Instrucciones') + '</summary><p>' + Esc(LEnlace.Instrucciones) +
        '</p></details>';
    Result := Result + ' <a href="/enlaces?tema=' + ATema + '&editar=' + IntToStr(LEnlace.Id) + '">' + Tr('Editar') +
      '</a>' + '<form method="post" action="/enlaces/borrar" style="display:inline" ' +
      'onsubmit="return confirm(''' + Tr('¿Quitar este enlace?') + ''');"><input type="hidden" name="id" value="' +
      IntToStr(LEnlace.Id) + '"><button type="submit" class="borrar">' + Tr('Quitar') + '</button></form></li>';
  end;
  Result := Result + '</ul>';
end;

function Tema(const ATema, AEditarId, AAviso: string): string;
var
  LSecciones: TArray<TSeccionDb>;
  LSeccion: TSeccionDb;
  LEditar: TEnlaceDb;
  LEditando: Boolean;
begin
  Result := '<p class="meta"><a href="/enlaces">' + Tr('Todos los temas') + '</a></p>';
  if AAviso <> '' then
    Result := Result + '<p class="resumen">' + Esc(AAviso) + '</p>';
  LEditar := Default(TEnlaceDb);
  LEditando := (AEditarId <> '') and TEnlacesDb.Buscar(StrToIntDef(AEditarId, 0), LEditar);
  Result := Result + Formulario(ATema, IfThen(LEditando, AEditarId, ''), LEditar, LEditando) + FormularioIndexar(ATema);
  LSecciones := TEnlacesDb.Secciones(ATema);
  TraducirSecciones(LSecciones);
  for LSeccion in LSecciones do
    Result := Result + Seccion(LSeccion, ATema);
  if Length(LSecciones) = 0 then
    Result := Result + '<p class="vacio">' + Tr('Este tema no tiene enlaces todavía.') + '</p>';
end;

class procedure TControladorEnlaces.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTema, LEditar, LAviso, LCuerpo, LTitulo: string;
begin
  AsegurarBase;
  LTema := Trim(ParametroConsulta(ARequest, 'tema'));
  LEditar := Trim(ParametroConsulta(ARequest, 'editar'));
  LAviso := Trim(ParametroConsulta(ARequest, 'aviso'));
  if TEnlaces.EsTema(LTema) then
  begin
    LTitulo := TEnlaces.TituloTema(LTema);
    LCuerpo := Tema(LTema, LEditar, LAviso);
  end
  else
  begin
    LTitulo := Tr('Enlaces');
    LCuerpo := Indice + FormularioIndexar('herramientas');
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(LTitulo))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

class procedure TControladorEnlaces.Guardar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LTema, LSeccion, LUrl, LTitulo, LDescripcion, LInstrucciones, LResumen, LError: string;
  LIdNuevo: Integer;
begin
  AsegurarBase;
  LId := Trim(ParametroCuerpo(ARequest, 'id'));
  LTema := Trim(ParametroCuerpo(ARequest, 'tema'));
  LSeccion := Trim(ParametroCuerpo(ARequest, 'seccion'));
  LUrl := Trim(ParametroCuerpo(ARequest, 'url'));
  LTitulo := Trim(ParametroCuerpo(ARequest, 'titulo'));
  LDescripcion := Trim(ParametroCuerpo(ARequest, 'descripcion'));
  LInstrucciones := Trim(ParametroCuerpo(ARequest, 'instrucciones'));
  LResumen := Trim(ParametroCuerpo(ARequest, 'resumen'));
  if not TEnlaces.EsTema(LTema) then
    LTema := 'herramientas';
  if not TEnlaces.UrlPermitida(LUrl) then
  begin
    Redirigir(AResponse, UrlTema(LTema, Tr('La dirección no se permite: usa http o https, sin credenciales, y no ' +
      'apuntes a esta máquina ni a la red interna.')));
    Exit;
  end;
  LIdNuevo := TEnlacesDb.Guardar(StrToIntDef(LId, 0), LTema, LSeccion, LUrl, LTitulo, LDescripcion, LInstrucciones, LResumen,
    'manual', LError);
  if LIdNuevo = 0 then
    Redirigir(AResponse, UrlTema(LTema, LError))
  else
    Redirigir(AResponse, UrlTema(LTema, Tr('Enlace guardado.')));
end;

class procedure TControladorEnlaces.Borrar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTema: string;
  LId: Integer;
  LEnlace: TEnlaceDb;
  LBorrado: Boolean;
begin
  AsegurarBase;
  LId := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'id')), 0);
  LTema := 'herramientas';
  LBorrado := False;
  if (LId > 0) and TEnlacesDb.Buscar(LId, LEnlace) then
  begin
    LTema := LEnlace.Tema;
    LBorrado := TEnlacesDb.Borrar(LId);
  end;
  if LBorrado then
    Redirigir(AResponse, UrlTema(LTema, Tr('Enlace quitado.')))
  else
    Redirigir(AResponse, UrlTema(LTema, Tr('No existe ese enlace.')));
end;

class procedure TControladorEnlaces.Indexar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LUrl, LTema, LSeccion, LError: string;
  LResultado: TResultadoIndexado;
  LIdNuevo: Integer;
begin
  AsegurarBase;
  LUrl := Trim(ParametroCuerpo(ARequest, 'url'));
  LTema := Trim(ParametroCuerpo(ARequest, 'tema'));
  LSeccion := Trim(ParametroCuerpo(ARequest, 'seccion'));
  if not TEnlaces.EsTema(LTema) then
    LTema := 'herramientas';
  if not TIndexadorEnlaces.Indexar(LUrl, LResultado, LError) then
  begin
    Redirigir(AResponse, UrlTema(LTema, LError));
    Exit;
  end;
  LIdNuevo := TEnlacesDb.Guardar(0, LTema, LSeccion, LResultado.Url, LResultado.Titulo, LResultado.Descripcion,
    LResultado.Instrucciones, LResultado.Resumen, 'indexado', LError);
  if LIdNuevo = 0 then
    Redirigir(AResponse, UrlTema(LTema, LError))
  else
    Redirigir(AResponse, UrlTema(LTema, IfThen(LResultado.ConModelo, Tr('Página indexada y resumida por el modelo.'),
      Tr('Página indexada (sin modelo: se guardó el texto de la página).'))));
end;

end.
