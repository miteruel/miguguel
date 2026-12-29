// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Minimo.Enrutador;

// Enrutador mínimo de los proyectos web de TuGuguel. Atiende su propia página de inicio y estado, y delega en el
// registro de rutas (MiGuguel.Web.Rutas) lo que registre cualquier grupo que el proyecto incluya.

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

type
  /// <summary>Despacha cada petición a su página o a un grupo registrado; lo demás responde 404.</summary>
  TEnrutadorMinimo = class sealed
  strict private
    class procedure Despachar(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Responder404(AResponse: TWebResponse); static;
    class procedure ServirEstatico(const ARuta: string; AResponse: TWebResponse); static;
    class function TipoMime(const ARuta: string): string; static;
  public
    class procedure Procesar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  MiGuguel.Nucleo.DireccionLocal,
  MiGuguel.Web.Custom.Pagina,
  MiGuguel.Web.Parametros,
  System.Classes,
  System.IOUtils,
  System.SysUtils;

function DefinicionesMinimo: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/', rwMinimoInicio),
    Definir('GET', '/estado', rwMinimoEstado)
  ] + TRegistroRutas.Definiciones;
end;

type
  TPaginaConocida = record
    Patron, Titulo, Texto: string;
  end;

const
  // Descripción de las páginas que traen los proyectos custom; las de un grupo salen con una descripción genérica.
  PaginasConocidas: array[0..2] of TPaginaConocida = (
    (Patron: '/buscar'; Titulo: 'Buscar'; Texto: 'Busca texto en el código indexado y abre cada archivo en la línea que casa.'),
    (Patron: '/dependencias'; Titulo: 'Dependencias'; Texto: 'Qué unidades usa una unidad y cuáles la usan, para seguir el hilo.'),
    (Patron: '/utilidades'; Titulo: 'Utilidades'; Texto: 'Indexa una carpeta y mira el progreso de cada indexación.'));

/// <summary>True para las páginas que no van como tarjeta: el inicio, el estado (va al final), las que piden un id y la API.</summary>
function SinTarjeta(const APatron: string): Boolean;
begin
  Result := (APatron = '/') or (APatron = '/estado') or (APatron = '/archivo') or (APatron = '/mcp') or
    APatron.StartsWith('/api/');
end;

function TarjetaDe(const APatron: string): string;
var
  LConocida: TPaginaConocida;
begin
  for LConocida in PaginasConocidas do
    if LConocida.Patron = APatron then
      Exit(Tarjeta(LConocida.Titulo, LConocida.Texto, APatron));
  Result := Tarjeta(APatron, 'Página incluida en este proyecto.', APatron);
end;

/// <summary>True si el proyecto tiene esa ruta con ese método.</summary>
function Tiene(const AMetodo, APatron: string): Boolean;
var
  LDefinicion: TDefinicionRuta;
begin
  Result := False;
  for LDefinicion in TRegistroRutas.Definiciones do
    if SameText(LDefinicion.Metodo, AMetodo) and (LDefinicion.Patron = APatron) then
      Exit(True);
end;

procedure Pagina(AResponse: TWebResponse);
var
  LDefinicion: TDefinicionRuta;
  LCuerpo: string;
begin
  // Una tarjeta por cada página sin parámetros que el proyecto tenga de verdad (la web mínima no tiene /buscar).
  LCuerpo := '<section class="panel-minimo"><p>Proyecto web generado con TuGuguel. Desde aquí se llega a sus páginas.</p></section>' +
    '<div class="rejilla-minima">';
  for LDefinicion in TRegistroRutas.Definiciones do
    if SameText(LDefinicion.Metodo, 'GET') and (Pos('{', LDefinicion.Patron) = 0) and not SinTarjeta(LDefinicion.Patron) then
      LCuerpo := LCuerpo + TarjetaDe(LDefinicion.Patron);
  if Tiene('GET', '/api/buscar') then
    LCuerpo := LCuerpo + Tarjeta('API JSON', 'Búsqueda, usos y dependencias en JSON para scripts: /api/buscar?q=, ' +
      '/api/usos?nombre= y /api/dependencias?unidad=.', '/api/buscar?q=unit');
  if Tiene('POST', '/mcp') then
    LCuerpo := LCuerpo + Tarjeta('Servidor MCP', 'POST /mcp en esta misma dirección, para Claude Code o Codex: ' +
      'search_code, find_usages, unit_dependencies y leer_archivo. Solo lee.', '');
  LCuerpo := LCuerpo + Tarjeta('Estado', 'Comprueba que el servidor está activo y cuándo respondió.', '/estado') + '</div>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaMinima('Inicio', LCuerpo, '/');
end;

procedure Estado(AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaMinima('Estado',
    '<section class="panel-minimo"><p><span class="insignia-minima insignia-ok">Activo</span> El servidor responde.</p>' +
    '<p class="ayuda">Hora de esta respuesta: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + '</p></section>',
    '/estado');
end;

class procedure TEnrutadorMinimo.Responder404(AResponse: TWebResponse);
begin
  AResponse.StatusCode := 404;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.Content := 'No encontrado.';
end;

class procedure TEnrutadorMinimo.Despachar(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse);
begin
  case ARuta of
    rwMinimoInicio: Pagina(AResponse);
    rwMinimoEstado: Estado(AResponse);
  else
    if not TRegistroRutas.Despachar(ARuta, ARequest, AResponse) then
      Responder404(AResponse);
  end;
end;

class function TEnrutadorMinimo.TipoMime(const ARuta: string): string;
var
  LExtension: string;
begin
  LExtension := LowerCase(ExtractFileExt(ARuta));
  if LExtension = '.css' then
    Result := 'text/css; charset=utf-8'
  else if LExtension = '.js' then
    Result := 'application/javascript; charset=utf-8'
  else if LExtension = '.svg' then
    Result := 'image/svg+xml'
  else if LExtension = '.png' then
    Result := 'image/png'
  else
    Result := 'application/octet-stream';
end;

class procedure TEnrutadorMinimo.ServirEstatico(const ARuta: string; AResponse: TWebResponse);
const
  Prefijo = '/estaticos/';
var
  LRelativa, LBase, LArchivo: string;
begin
  LRelativa := ARuta.Substring(Length(Prefijo)).Replace('/', '\');
  LBase := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), 'estaticos'));
  LArchivo := TPath.GetFullPath(TPath.Combine(LBase, LRelativa));
  // Nada fuera de estaticos\: se rechazan '..' y las rutas absolutas.
  if (LRelativa = '') or not LArchivo.StartsWith(LBase + '\', True) or not TFile.Exists(LArchivo) then
  begin
    Responder404(AResponse);
    Exit;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoMime(LArchivo);
  AResponse.ContentStream := TBytesStream.Create(TFile.ReadAllBytes(LArchivo));
  AResponse.FreeContentStream := True;
end;

class procedure TEnrutadorMinimo.Procesar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LDefinicion: TDefinicionRuta;
  LParametros: TArray<string>;
begin
  if ARequest.PathInfo.StartsWith('/estaticos/') then
  begin
    ServirEstatico(ARequest.PathInfo, AResponse);
    Exit;
  end;
  if not SameText(ARequest.Method, 'GET') and not SameText(ARequest.Method, 'HEAD') and
    not TDireccionLocal.OrigenPermitido(ARequest.GetFieldByName('Host'), ARequest.GetFieldByName('Origin')) then
  begin
    AResponse.StatusCode := 403;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := 'Origen no permitido.';
    Exit;
  end;
  for LDefinicion in DefinicionesMinimo do
    if SameText(LDefinicion.Metodo, ARequest.Method) and TPatronRuta.Coincide(LDefinicion.Patron, ARequest.PathInfo, LParametros) then
    begin
      Despachar(LDefinicion.Ruta, ARequest, AResponse);
      Exit;
    end;
  Responder404(AResponse);
end;

end.
