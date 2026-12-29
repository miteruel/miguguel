// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.TuGuguel;

// Panel de TuGuguel: crea proyectos mínimos con las unidades de MiGuguel que necesitan, los compila y muestra el
// resultado. Se llega desde la página Herramientas.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Panel de TuGuguel. Las acciones se confirman con Post/Redirect/Get.</summary>
  TControladorTuGuguel = class sealed
  public
    /// <summary>GET /tuguguel: formulario de creación y lista de proyectos.</summary>
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /tuguguel/crear: planifica y crea el proyecto con los grupos marcados.</summary>
    class procedure Crear(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /tuguguel/compilar: lanza la compilación del proyecto (en segundo plano).</summary>
    class procedure Compilar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /tuguguel/estado?nombre=X: estado y últimas líneas del log de un proyecto.</summary>
    class procedure Estado(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /tuguguel/abrir: abre en el Explorador la carpeta de un proyecto de TuGuguel.</summary>
    class procedure Abrir(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.IOUtils,
  System.NetEncoding,
  System.SysUtils,
  Winapi.ShellAPI,
  Winapi.Windows,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.TuGuguel,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Mcp.Comun,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function Pagina_(const ATitulo, ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', ATitulo)
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

function Aviso(const ATexto: string): string;
begin
  Result := '/tuguguel?aviso=' + TNetEncoding.URL.Encode(ATexto);
end;

procedure Redirigir(AResponse: TWebResponse; const ARuta: string);
begin
  AResponse.StatusCode := 303;
  AResponse.SetCustomHeader('Location', ARuta);
end;

// El trabajo «miguguel» puede indexar la raíz del proyecto o solo src\: TTuGuguel.RaizDeProyecto busca el .dpr en las dos.
function RaizMiGuguel(out ARaiz: string): Boolean;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoPorNombre('miguguel', LTrabajo) and TTuGuguel.RaizDeProyecto(LTrabajo.RutaRaiz, ARaiz);
end;

class procedure TControladorTuGuguel.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRaiz, LCuerpo, LAviso, LNombre: string;
  LGrupo: TGrupoTuGuguel;
  LProyectos: TArray<string>;
begin
  LCuerpo := '<div style="display:flex;align-items:center;gap:12px;margin-bottom:12px">' + '<svg width="72" height="72" viewBox="0 0 64 64" aria-hidden="true"><circle cx="32" cy="34" r="26" fill="#ffd166" stroke="#073b4c" stroke-width="2"/><path d="M14 16 L10 4 L22 12 Z M50 16 L54 4 L42 12 Z" fill="#ef476f"/><circle cx="23" cy="30" r="4.5" fill="#073b4c"/><circle cx="41" cy="30" r="4.5" fill="#073b4c"/><circle cx="24.5" cy="28.5" r="1.4" fill="#fff"/><circle cx="42.5" cy="28.5" r="1.4" fill="#fff"/><ellipse cx="32" cy="40" rx="3" ry="2" fill="#ef476f"/><path d="M24 46 Q32 53 40 46" stroke="#073b4c" stroke-width="2.5" fill="none" stroke-linecap="round"/></svg>' +
    '<p style="margin:0;padding:8px 12px;border-radius:12px;background:#fff7e0;border:1px solid #ffd166">' +
    Tr('¡Hola! Dime el tipo y los grupos, y yo te creo el proyecto.') + '</p></div>' +
    '<h2>TuGuguel</h2>' +
    '<p>' + Tr('Crea un proyecto nuevo con las unidades de MiGuguel que necesita. La base siempre entra; los grupos son ' +
    'opcionales.') + '</p>';
  LAviso := ParametroConsulta(ARequest, 'aviso');
  if LAviso <> '' then
    LCuerpo := LCuerpo + '<p class="aviso">' + Esc(LAviso) + '</p>';

  if not RaizMiGuguel(LRaiz) then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('No hay un trabajo «miguguel» indexado cuya carpeta (o la de encima) ' +
      'tenga MiGuguel.dpr: sin él no hay de dónde copiar las unidades.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<form method="post" action="/tuguguel/crear" class="buzon-form">' +
      '<label>' + Tr('Nombre del proyecto') + ' <input name="nombre" required pattern="[A-Za-z][A-Za-z0-9_]{0,39}"></label>';
    LCuerpo := LCuerpo + '<fieldset><legend>' + Tr('Tipo') + '</legend>' +
      '<label class="casilla"><input type="radio" name="tipo" value="consola" checked autocomplete="off"> ' +
      Tr('Consola (con los grupos que elijas)') + '</label>' +
      '<label class="casilla"><input type="radio" name="tipo" value="web" autocomplete="off"> ' +
      Tr('Web mínima (servidor en el puerto 6969, sin grupos)') + '</label>' +
      '<label class="casilla"><input type="radio" name="tipo" value="custom" autocomplete="off"> ' +
      Tr('Web custom (indexador, búsqueda, dependencias, API JSON y MCP propios, sin grupos)') + '</label>' +
      '</fieldset>' +
      '<fieldset><legend>' + Tr('Grupos (solo con el tipo Consola)') +
      '</legend><div style="display:flex;flex-wrap:wrap;gap:4px 18px">';
    for LGrupo in TTuGuguel.Grupos(LRaiz) do
      LCuerpo := LCuerpo + '<label class="casilla"><input type="checkbox" name="grupo" value="' + Esc(LGrupo.Nombre) + '"> ' +
        Esc(LGrupo.Nombre) + ' (' + TrF('%d unidades', [Integer(Length(LGrupo.Unidades))]) + ')</label>';
    LCuerpo := LCuerpo + '</div></fieldset>' +
      '<fieldset><legend>' + Tr('Unidades') + '</legend>' +
      '<label class="casilla"><input type="radio" name="modo" value="copia" checked> ' +
      Tr('Copiar las unidades al proyecto') + '</label>' +
      '<label class="casilla"><input type="radio" name="modo" value="enlace"> ' +
      Tr('Enlazar con las unidades originales (sin copiar)') + '</label>' +
      '</fieldset><button type="submit">' + Tr('Crear proyecto') + '</button></form>';
  end;

  LCuerpo := LCuerpo + '<h2>' + Tr('Proyectos creados') + '</h2>';
  LProyectos := TTuGuguel.Proyectos;
  if Length(LProyectos) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todavía no hay proyectos.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<ul class="lista">';
    for LNombre in LProyectos do
      LCuerpo := LCuerpo + '<li><code>' + Esc(LNombre) + '</code> · <a href="/tuguguel/estado?nombre=' +
        Esc(TNetEncoding.URL.Encode(LNombre)) + '">' + Tr('estado y log') + '</a> ' +
        '<form method="post" action="/tuguguel/abrir" style="display:inline"><input type="hidden" name="nombre" value="' +
        Esc(LNombre) + '"><button type="submit">' + Tr('Abrir carpeta') + '</button></form>' +
        '<form method="post" action="/tuguguel/compilar" style="display:inline">' +
        '<input type="hidden" name="nombre" value="' + Esc(LNombre) + '"><button type="submit">' + Tr('Compilar') +
        '</button></form></li>';
    LCuerpo := LCuerpo + '</ul>';
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := Pagina_('TuGuguel', LCuerpo);
end;

class procedure TControladorTuGuguel.Crear(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRaiz, LNombre, LMotivo: string;
  LGrupos: TArray<string>;
  LWeb: Boolean;
  LTipo: string;
  LExtra: TArray<string>;
  LPlan: TPlanTuGuguel;
begin
  LNombre := ParametroCuerpo(ARequest, 'nombre');
  LGrupos := ParametrosCuerpo(ARequest, 'grupo');
  LTipo := ParametroCuerpo(ARequest, 'tipo');
  LWeb := (LTipo = 'web') or (LTipo = 'custom');
  LExtra := nil;
  if LTipo = 'custom' then
    LExtra := TTuGuguel.ExtrasCustom;
  if not RaizMiGuguel(LRaiz) then
    Redirigir(AResponse, Aviso(Tr('No hay un trabajo «miguguel» indexado cuya carpeta (o la de encima) tenga ' +
      'MiGuguel.dpr.')))
  else if not TTuGuguel.Planificar(LRaiz, LNombre, LGrupos, LPlan, LMotivo, LWeb, LExtra) then
    Redirigir(AResponse, Aviso(LMotivo))
  else
  begin
    LPlan.Enlazar := ParametroCuerpo(ARequest, 'modo') = 'enlace';
    if not TTuGuguel.Crear(LPlan, LMotivo) then
      Redirigir(AResponse, Aviso(LMotivo))
    else
      Redirigir(AResponse, Aviso(TrF('Proyecto «%s» creado con %d unidades. Pulsa Compilar para generar el ejecutable.',
        [LNombre, Integer(Length(LPlan.Unidades))])));
  end;
end;
class procedure TControladorTuGuguel.Abrir(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre, LProyecto: string;
  LExiste: Boolean;
begin
  // Solo se abren proyectos de la lista de TuGuguel: el nombre del cliente se compara, nunca se usa como ruta.
  LNombre := ParametroCuerpo(ARequest, 'nombre');
  LExiste := False;
  LProyecto := '';
  for LProyecto in TTuGuguel.Proyectos do
    if SameText(LProyecto, LNombre) then
    begin
      LExiste := True;
      Break;
    end;
  if not LExiste then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Proyecto no encontrado');
    Exit;
  end;
  ShellExecute(0, 'open', 'explorer.exe', PChar('"' + TPath.Combine(TTuGuguel.Carpeta, LProyecto) + '"'), nil, SW_SHOWNORMAL);
  AResponse.StatusCode := 204;
end;
class procedure TControladorTuGuguel.Compilar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre, LMotivo: string;
begin
  LNombre := ParametroCuerpo(ARequest, 'nombre');
  if TTuGuguel.Compilar(LNombre, LMotivo) then
    Redirigir(AResponse, '/tuguguel/estado?nombre=' + TNetEncoding.URL.Encode(LNombre))
  else
    Redirigir(AResponse, Aviso(LMotivo));
end;

class procedure TControladorTuGuguel.Estado(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre, LCuerpo: string;
begin
  LNombre := ParametroConsulta(ARequest, 'nombre');
  LCuerpo := '<h2>' + TrF('Estado de «%s»', [Esc(LNombre)]) + '</h2>' +
    '<pre class="log">' + Esc(TTuGuguel.Resultado(LNombre)) + '</pre>' +
    '<p><a href="/tuguguel/estado?nombre=' + Esc(TNetEncoding.URL.Encode(LNombre)) + '">' + Tr('Actualizar') + '</a> · ' +
    '<a href="/tuguguel">' + Tr('Volver a TuGuguel') + '</a></p>';
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := Pagina_(Tr('TuGuguel: estado'), LCuerpo);
end;

end.
