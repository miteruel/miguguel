// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Procesos;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Panel «Procesos IA»: las consultas por lotes con su estado, el modelo de chat en uso y los últimos avisos del
  /// buzón de Claude Code (los que deja el hook de reindexado). Solo lee: no marca ningún mensaje como leído.
  /// </summary>
  TControladorProcesos = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Lanza una consulta por lotes sobre archivos elegidos del índice (POST /procesos/consulta).</summary>
    class procedure Lanzar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /consulta/abrir: abre en el Explorador la carpeta de una consulta (por su nombre, nunca por ruta).</summary>
    class procedure AbrirCarpeta(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.Generics.Collections,
  System.RegularExpressions,
  Winapi.ShellAPI,
  Winapi.Windows,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Archivos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.Prompts,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Semantica.Consultas,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  BuzonPorDefecto = 'claude-miguguel';
  MaxConsultas = 30;
  MaxAvisos = 30;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

class procedure TControladorProcesos.AbrirCarpeta(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre, LCarpeta: string;
  LConsulta: TConsultaResumen;
begin
  // El cliente solo envía el nombre de la consulta: la carpeta sale de la lista del servidor, nunca de la petición.
  LNombre := ParametroCuerpo(ARequest, 'nombre');
  LCarpeta := '';
  for LConsulta in TConsultasLote.Listar(MaxConsultas) do
    if SameText(LConsulta.Nombre, LNombre) then
      LCarpeta := LConsulta.Carpeta;
  if LCarpeta = '' then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Consulta no encontrada');
    Exit;
  end;
  ShellExecute(0, 'open', 'explorer.exe', PChar('"' + LCarpeta + '"'), nil, SW_SHOWNORMAL);
  AResponse.StatusCode := 204;
end;

/// <summary>
/// El estado de una consulta es el texto de su estado.txt, que escribe TConsultasLote en español y también lee la
/// herramienta consulta_lote: aquí solo se traducen al mostrarlas las formas conocidas («en curso 3/10», «terminado
/// 10/10», «sin estado»). Los motivos libres que deja la consulta en grafo salen como están.
/// </summary>
function EtiquetaEstado(const AEstado: string): string;
var
  LCoincidencia: TMatch;
begin
  if AEstado = 'sin estado' then
    Exit(Tr('sin estado'));
  if AEstado = 'en curso' then
    Exit(Tr('en curso'));
  LCoincidencia := TRegEx.Match(AEstado, '^(en curso|terminado) (\d+)/(\d+)$');
  if not LCoincidencia.Success then
    Exit(AEstado);
  if LCoincidencia.Groups[1].Value = 'terminado' then
    Result := TrF('terminado %d/%d', [StrToInt(LCoincidencia.Groups[2].Value), StrToInt(LCoincidencia.Groups[3].Value)])
  else
    Result := TrF('en curso %d/%d', [StrToInt(LCoincidencia.Groups[2].Value), StrToInt(LCoincidencia.Groups[3].Value)]);
end;

function TablaConsultas: string;
var
  LLista: TArray<TConsultaResumen>;
  LConsulta: TConsultaResumen;
begin
  LLista := TConsultasLote.Listar(MaxConsultas);
  if Length(LLista) = 0 then
    Exit('<p class="vacio">' + Tr('Todavía no hay consultas por lotes. Se lanzan con la herramienta ' +
      '<code>consulta_lote</code>.') + '</p>');
  Result := '<div class="tabla-envoltura"><table class="tabla"><thead><tr><th>' + Tr('Consulta') + '</th><th>' +
    Tr('Estado') + '</th><th>' + Tr('Respuestas') + '</th><th>' + Tr('Carpeta') + '</th><th></th></tr></thead><tbody>';
  for LConsulta in LLista do
    Result := Result + '<tr><td>' + Esc(LConsulta.Nombre) + '</td><td>' + Esc(EtiquetaEstado(LConsulta.Estado)) + '</td><td>' +
      IntToStr(LConsulta.Respuestas) + '</td><td><code>' + Esc(LConsulta.Carpeta) + '</code></td><td>' +
      '<form method="post" action="/consulta/abrir" style="display:inline"><input type="hidden" name="nombre" value="' +
      Esc(LConsulta.Nombre) + '"><button type="submit">' + Tr('Abrir carpeta') + '</button></form></td></tr>';
  Result := Result + '</tbody></table></div>';
end;

function AvisosBuzon(const ABuzon: string): string;
var
  LMensajes: TArray<TMensajeBuzon>;
  LMensaje: TMensajeBuzon;
begin
  LMensajes := TBuzon.Ultimos(ABuzon, MaxAvisos);
  if Length(LMensajes) = 0 then
    Exit('<p class="vacio">' + TrF('El buzón «%s» está vacío.', [Esc(ABuzon)]) + '</p>');
  // Del más nuevo al más antiguo, para que lo último quede arriba.
  Result := '<div class="tabla-envoltura"><table class="tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' + Tr('De') +
    '</th><th>' + Tr('Mensaje') + '</th></tr></thead><tbody>';
  for LMensaje in LMensajes do
    Result := Result + '<tr><td>' + Esc(LMensaje.Creado) + '</td><td>' + Esc(LMensaje.Origen) +
      '</td><td style="white-space:pre-wrap">' + Esc(LMensaje.Cuerpo) + '</td></tr>';
  Result := Result + '</tbody></table></div>';
end;

type
  /// <summary>Un archivo .pas indexado que se puede elegir para una consulta por lotes.</summary>
  TArchivoLote = TArchivoRuta;

const
  MaximoArchivosLote = 30;
  MaximoCaracteresPrompt = 4000;

function CodigoAviso(const ACodigo: string): string;
begin
  if ACodigo = 'lanzada' then
    Result := Tr('Consulta lanzada en segundo plano. Su progreso sale en la lista de consultas.')
  else if ACodigo = 'trabajo' then
    Result := Tr('Elige un trabajo de código.')
  else if ACodigo = 'archivos' then
    Result := TrF('Marca entre 1 y %d archivos.', [MaximoArchivosLote])
  else if ACodigo = 'prompt' then
    Result := Tr('El prompt no existe en el catálogo o es demasiado largo.')
  else if ACodigo = 'sinchat' then
    Result := Tr('La consulta necesita el modelo de chat: pon SemanticaActiva=1 y OllamaModeloChat en MiGuguel.ini.')
  else if ACodigo = 'error' then
    Result := Tr('No se pudo lanzar la consulta. Revisa el registro.')
  else
    Result := '';
end;

function TrabajosDeCodigo: TArray<TTrabajo>;
var
  LTrabajo: TTrabajo;
  LLista: TList<TTrabajo>;
begin
  LLista := TList<TTrabajo>.Create;
  try
    for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
      if (LTrabajo.Tipo = TipoTrabajoCodigo) and LTrabajo.Visible then
        LLista.Add(LTrabajo);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function ArchivosDelTrabajo(ATrabajo: Integer; const AFiltro: string): TArray<TArchivoLote>;
begin
  Result := TRepositorioArchivos.PasDelTrabajo(ATrabajo, AFiltro, MaximoArchivosLote * 6);
end;

function PrimeraLinea(const ATexto: string): string;
var
  LLinea: string;
begin
  LLinea := Trim(ATexto);
  if Pos(sLineBreak, LLinea) > 0 then
    LLinea := Copy(LLinea, 1, Pos(sLineBreak, LLinea) - 1);
  if Length(LLinea) > 140 then
    LLinea := Copy(LLinea, 1, 140) + '…';
  Result := LLinea;
end;

function FormularioFiltro(const AFiltro, APrompt: string; ATrabajo: Integer): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '<form method="get" action="/procesos" class="filtros-lote"><label>' + Tr('Trabajo de código') + ' ' +
    '<select name="trabajo" required><option value="">' + Tr('Elige uno…') + '</option>';
  for LTrabajo in TrabajosDeCodigo do
  begin
    Result := Result + '<option value="' + IntToStr(LTrabajo.Id) + '"';
    if LTrabajo.Id = ATrabajo then
      Result := Result + ' selected';
    Result := Result + '>' + Esc(LTrabajo.Nombre) + '</option>';
  end;
  Result := Result + '</select></label> <label>' + Tr('Nombre del archivo contiene') + ' <input type="text" name="filtro" value="' +
    Esc(AFiltro) + '"></label>';
  if APrompt <> '' then
    Result := Result + '<input type="hidden" name="prompt" value="' + Esc(APrompt) + '">';
  Result := Result + ' <button type="submit">' + Tr('Ver archivos') + '</button></form>';
end;

function FormularioLote(ATrabajo: Integer; const AFiltro, APrompt: string): string;
var
  LArchivos: TArray<TArchivoLote>;
  LArchivo: TArchivoLote;
  LId: string;
begin
  if ATrabajo <= 0 then
    Exit('<p class="vacio">' + Tr('Elige un trabajo de código para ver sus archivos .pas.') + '</p>');
  LArchivos := ArchivosDelTrabajo(ATrabajo, AFiltro);
  if Length(LArchivos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay archivos .pas indexados que cumplan el filtro.') + '</p>');
  Result := '<form method="post" action="/procesos/consulta" class="consulta-lote">' +
    '<input type="hidden" name="trabajo" value="' + IntToStr(ATrabajo) + '">' +
    '<input type="hidden" name="filtro" value="' + Esc(AFiltro) + '">' +
    '<fieldset><legend>' + TrF('Archivos (hasta %d)', [MaximoArchivosLote]) + '</legend>';
  for LArchivo in LArchivos do
    Result := Result + '<label class="casilla"><input type="checkbox" name="archivo" value="' +
      IntToStr(LArchivo.Id) + '"> ' + Esc(LArchivo.Ruta) + '</label>';
  Result := Result + '</fieldset><label>' + Tr('Prompt del catálogo') + ' <select name="prompt">';
  for LId in TCatalogoPrompts.Ids do
  begin
    Result := Result + '<option value="' + Esc(LId) + '"';
    if LId = APrompt then
      Result := Result + ' selected';
    Result := Result + '>' + Esc(LId) + '</option>';
  end;
  Result := Result + '</select></label>' +
    '<label>' + Tr('O un prompt escrito a mano (tiene prioridad)') + ' <textarea name="texto" rows="3" maxlength="' +
    IntToStr(MaximoCaracteresPrompt) + '"></textarea></label>' +
    '<label>' + Tr('Nombre de la carpeta (opcional)') + ' <input type="text" name="nombre" maxlength="60"></label>' +
    '<button type="submit">' + Tr('Lanzar consulta por lotes') + '</button>' +
    ' <span class="meta">' + Tr('Corre en segundo plano; cada respuesta se guarda como .md.') + '</span></form>';
end;

function EjemplosPrompts: string;
var
  LId: string;
begin
  Result := '<ul class="ejemplos-prompts">';
  for LId in TCatalogoPrompts.Ids do
    Result := Result + '<li><strong>' + Esc(LId) + '</strong>: ' + Esc(PrimeraLinea(TCatalogoPrompts.Texto(LId))) +
      ' <a href="/procesos?prompt=' + Esc(LId) + '">' + Tr('Usar') + '</a> · <a href="/prompts/editar?id=' + Esc(LId) + '">' +
      Tr('Editar') + '</a></li>';
  Result := Result + '</ul>';
end;

function RutaVolver(ATrabajo: Integer; const AFiltro, APrompt, ACodigo: string): string;
begin
  Result := '/procesos?trabajo=' + IntToStr(ATrabajo);
  if AFiltro <> '' then
    Result := Result + '&filtro=' + TNetEncoding.URL.Encode(AFiltro);
  if APrompt <> '' then
    Result := Result + '&prompt=' + TNetEncoding.URL.Encode(APrompt);
  if ACodigo <> '' then
    Result := Result + '&aviso=' + ACodigo;
end;

/// <summary>Icono de burbuja de chat, en línea y con el color del texto (como los de Informes).</summary>
const
  IconoConsulta = '<svg width="1.1em" height="1.1em" viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
    'stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" ' +
    'style="vertical-align:-0.15em;margin-right:6px"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></svg>';

procedure Redirigir(AResponse: TWebResponse; const ARuta: string);
begin
  // Post/Redirect/Get: tras lanzar, la página se carga sin repetir el envío.
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', ARuta);
  AResponse.Content := '';
end;

class procedure TControladorProcesos.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LBuzon, LCuerpo, LAviso, LFiltro, LPrompt: string;
  LTrabajo: Integer;
begin
  LBuzon := LowerCase(Trim(ParametroConsulta(ARequest, 'buzon')));
  LAviso := CodigoAviso(ParametroConsulta(ARequest, 'aviso'));
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LFiltro := Trim(ParametroConsulta(ARequest, 'filtro'));
  LPrompt := Trim(ParametroConsulta(ARequest, 'prompt'));
  if (LBuzon = '') or not TBuzon.NombreValido(LBuzon) then
    LBuzon := BuzonPorDefecto;

  LCuerpo := '<h2>' + Tr('Consultas por lotes') + '</h2>' + TablaConsultas +
    '<p class="meta">' + TrF('Carpeta: %s. El progreso está en <code>estado.txt</code> de cada consulta; recarga la ' +
    'página para verlo al día.', ['<code>' + Esc(TConsultasLote.Carpeta) + '</code>']) + '</p>' +
    '<h2>' + Tr('Modelo de chat en uso') + '</h2>' +
    '<p>' + TrF('Ahora: %s. Se cambia en %s.', ['<strong>' + Esc(TAplicacion.ModeloChat) + '</strong>',
    '<a href="/estado">' + Tr('Estado') + '</a>']) + '</p>' +
    '<h2>' + TrF('Avisos del buzón «%s»', [Esc(LBuzon)]) + '</h2>' + AvisosBuzon(LBuzon) +
    '<h2>' + IconoConsulta + Tr('Nueva consulta por lotes') + '</h2>' +
    IfThen(LAviso <> '', '<p class="aviso">' + Esc(LAviso) + '</p>', '') +
    FormularioFiltro(LFiltro, LPrompt, LTrabajo) + FormularioLote(LTrabajo, LFiltro, LPrompt) +
    '<h2>' + Tr('Ejemplos de prompts') + '</h2><p class="meta">' + Tr('Pulsa «Usar» para cargarlo en el formulario.') +
    '</p>' + EjemplosPrompts + '<p><a href="/prompts/nuevo">' + Tr('Nuevo prompt') + '</a></p>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Procesos IA'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

class procedure TControladorProcesos.Lanzar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LHallado, LEsta: Boolean;
  LTrabajoId, LNumero, I: Integer;
  LIds: TArray<Integer>;
  LFiltro, LPromptId: string;
  LId, LTexto, LPrompt, LNombre: string;
  LArchivos: TArray<TArchivoLote>;
  LRutas: TArray<string>;
  LChat: IProveedorChat;
begin
  LTrabajoId := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'trabajo')), 0);
  LFiltro := Trim(ParametroCuerpo(ARequest, 'filtro'));
  LPromptId := Trim(ParametroCuerpo(ARequest, 'prompt'));
  LHallado := False;
  for LTrabajo in TrabajosDeCodigo do
    if LTrabajo.Id = LTrabajoId then
    begin
      LHallado := True;
      Break;
    end;
  if not LHallado then
  begin
    Redirigir(AResponse, RutaVolver(LTrabajoId, LFiltro, LPromptId, 'trabajo'));
    Exit;
  end;

  // Los ids vienen del formulario, pero solo se usan como enteros: la ruta sale siempre de la base.
  LIds := nil;
  LNumero := 0;
  for LId in ParametrosCuerpo(ARequest, 'archivo') do
    if StrToIntDef(Trim(LId), 0) > 0 then
    begin
      LIds := LIds + [StrToInt(Trim(LId))];
      Inc(LNumero);
    end;
  if (LNumero = 0) or (LNumero > MaximoArchivosLote) then
  begin
    Redirigir(AResponse, RutaVolver(LTrabajoId, LFiltro, LPromptId, 'archivos'));
    Exit;
  end;
  LArchivos := TRepositorioArchivos.PorIds(LTrabajoId, LIds);
  if Length(LArchivos) = 0 then
  begin
    Redirigir(AResponse, RutaVolver(LTrabajoId, LFiltro, LPromptId, 'archivos'));
    Exit;
  end;
  SetLength(LRutas, Length(LArchivos));
  for I := 0 to Integer(High(LArchivos)) do
    LRutas[I] := LArchivos[I].Ruta;

  // Un prompt escrito a mano tiene prioridad; si no, el del catálogo.
  LTexto := Trim(ParametroCuerpo(ARequest, 'texto'));
  if LTexto <> '' then
  begin
    if Length(LTexto) > MaximoCaracteresPrompt then
    begin
      Redirigir(AResponse, RutaVolver(LTrabajoId, LFiltro, LPromptId, 'prompt'));
      Exit;
    end;
    LPrompt := LTexto;
    LId := 'texto';
  end
  else
  begin
    LId := Trim(ParametroCuerpo(ARequest, 'prompt'));
    LEsta := False;
    for I := 0 to Integer(High(TCatalogoPrompts.Ids)) do
      if TCatalogoPrompts.Ids[I] = LId then
        LEsta := True;
    if not LEsta then
    begin
      Redirigir(AResponse, RutaVolver(LTrabajoId, LFiltro, LPromptId, 'prompt'));
      Exit;
    end;
    LPrompt := TCatalogoPrompts.Texto(LId);
  end;

  LChat := TAplicacion.ProveedorChat;
  if not Assigned(LChat) then
  begin
    Redirigir(AResponse, RutaVolver(LTrabajoId, LFiltro, LPromptId, 'sinchat'));
    Exit;
  end;

  LNombre := Trim(ParametroCuerpo(ARequest, 'nombre'));
  if LNombre = '' then
    LNombre := LTrabajo.Nombre + '-' + LId;
  try
    TConsultasLote.Lanzar(LChat, LNombre, LPrompt, LRutas);
  except
    on E: Exception do
    begin
      TRegistro.Error('Consulta por lotes desde la web: ' + E.Message);
      Redirigir(AResponse, RutaVolver(LTrabajoId, LFiltro, LPromptId, 'error'));
      Exit;
    end;
  end;
  Redirigir(AResponse, RutaVolver(LTrabajoId, LFiltro, LPromptId, 'lanzada'));
end;

end.
