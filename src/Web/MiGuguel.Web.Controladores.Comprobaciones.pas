// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Comprobaciones;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /comprobaciones: las comprobaciones completas lanzadas por MCP (comprobar_proyecto), con su estado, sus
  /// fallos y el final de la salida. POST /comprobaciones/cancelar mata una en marcha. No lanza ninguna: eso lo hacen
  /// los agentes por MCP, en los trabajos que la persona haya autorizado en ComprobacionTrabajos. Solo si la persona
  /// activa ScriptsDesdeWeb=1, POST /comprobaciones/lanzar deja lanzar desde aquí un script de la lista cerrada de
  /// TScriptsProyecto (nunca una ruta ni texto libre) en esos mismos trabajos, con vista previa y confirmación.
  /// </summary>
  TControladorComprobaciones = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Cancelar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Lanzar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    // El HTML sin la plantilla, para comprobarlo en las pruebas sin arrancar la aplicación.
    class function ContenidoPagina(ARequest: TWebRequest): string; static;
    class function ContenidoCancelar(ARequest: TWebRequest): string; static;
    class function ContenidoLanzar(ARequest: TWebRequest): string; static;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Aplicacion.Bases,
  MiGuguel.Nucleo.Comprobaciones,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.ScriptsProyecto,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

/// <summary>Trabajos que existen y la persona ha autorizado en ComprobacionTrabajos.</summary>
function TrabajosAutorizados: TArray<TTrabajo>;
var
  LTodos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LCuantos: Integer;
begin
  Result := nil;
  if TAplicacion.Configuracion = nil then
    Exit;
  TFabricaConexiones.Bloquear;
  try
    LTodos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  finally
    TFabricaConexiones.Desbloquear;
  end;
  SetLength(Result, Length(LTodos));
  LCuantos := 0;
  for LTrabajo in LTodos do
    if TAplicacion.Configuracion.TrabajoAutorizadoParaComprobar(LTrabajo.Nombre) then
    begin
      Result[LCuantos] := LTrabajo;
      Inc(LCuantos);
    end;
  SetLength(Result, LCuantos);
end;

function BuscarAutorizado(const ANombre: string; out ATrabajo: TTrabajo): Boolean;
var
  LTrabajo: TTrabajo;
begin
  Result := False;
  for LTrabajo in TrabajosAutorizados do
    if SameText(LTrabajo.Nombre, ANombre) then
    begin
      ATrabajo := LTrabajo;
      Exit(True);
    end;
end;

/// <summary>El apartado «Lanzar un script»: apagado por defecto; con ScriptsDesdeWeb=1, un formulario de dos pasos.</summary>
function SeccionLanzar: string;
var
  LTrabajo: TTrabajo;
  LScript: TScriptProyecto;
  LTrabajos, LScripts: string;
begin
  if (TAplicacion.Configuracion = nil) or not TAplicacion.Configuracion.ScriptsDesdeWeb then
    Exit('<p class="meta">' + Tr('Lanzar scripts desde esta página está apagado. Lo enciende quien usa MiGuguel con ' +
      '<code>ScriptsDesdeWeb=1</code> en <code>MiGuguel.ini</code> (vale solo para los trabajos de ' +
      '<code>ComprobacionTrabajos</code>); por MCP se pueden lanzar igualmente.') + '</p>');
  LTrabajos := '';
  for LTrabajo in TrabajosAutorizados do
    LTrabajos := LTrabajos + '<option value="' + Esc(LTrabajo.Nombre) + '">' + Esc(LTrabajo.Nombre) + '</option>';
  if LTrabajos = '' then
    Exit('<p class="aviso">' + Tr('Lanzar scripts está activado, pero ningún trabajo existente está en ' +
      '<code>ComprobacionTrabajos</code>.') + '</p>');
  LScripts := '';
  for LScript in TScriptsProyecto.Todos do
    LScripts := LScripts + '<option value="' + Esc(LScript.Nombre) + '">' + Esc(LScript.Nombre) + ' — ' +
      Esc(LScript.Descripcion) + '</option>';
  Result := '<h3>' + Tr('Lanzar un script') + '</h3><p class="meta">' + Tr('Solo los de la lista cerrada de ' +
    'MiGuguel, en la raíz de un trabajo autorizado. Primero se ve qué haría; no se ejecuta hasta confirmar.') + '</p>' +
    '<form method="post" action="/comprobaciones/lanzar" class="ambito">' +
    '<select name="trabajo" aria-label="' + Tr('Trabajo') + '">' + LTrabajos + '</select> ' +
    '<select name="script" aria-label="' + Tr('Script') + '">' + LScripts + '</select> ' +
    '<input type="text" name="opcion" placeholder="' + Tr('Opción (vacía: la de por defecto)') + '" aria-label="' +
    Tr('Opción') + '" maxlength="20"> ' +
    '<button type="submit">' + Tr('Ver qué haría') + '</button></form>';
end;

function ClaseEstado(AEstado: TEstadoComprobacion): string;
begin
  case AEstado of
    ecOk: Result := 'ok';
    ecEnMarcha: Result := 'info';
    else Result := 'aviso';
  end;
end;

function CarpetaLogs: string;
begin
  Result := TPath.Combine(TPath.Combine(TAplicacion.RutaBase, 'datos'), 'comprobaciones');
end;

/// <summary>Qué se lanzó: el script de la lista cerrada o la comprobación completa.</summary>
function Que(const AInfo: TInfoComprobacion): string;
begin
  if AInfo.Script <> '' then
    Result := TrF('script %s', ['<code>' + Esc(AInfo.Script) + '</code>'])
  else
    Result := Tr('comprobación completa');
end;

/// <summary>«4b/7» si el script escribe pasos; «—» si no (los scripts sueltos no tienen).</summary>
function TextoPaso(const AInfo: TInfoComprobacion): string;
begin
  if AInfo.PasoClave <> '' then
    Result := AInfo.PasoClave + '/' + IntToStr(AInfo.PasosTotales)
  else
    Result := '—';
end;

function BotonCancelar(const AId, ATexto: string): string;
begin
  Result := '<form method="post" action="/comprobaciones/cancelar" style="display:inline"><input type="hidden" ' +
    'name="id" value="' + Esc(AId) + '"><button type="submit">' + Esc(ATexto) + '</button></form>';
end;

function Pruebas(const AInfo: TInfoComprobacion): string;
begin
  if AInfo.PruebasEncontradas < 0 then
    Result := '—'
  else
    Result := IntToStr(AInfo.PruebasPasadas) + ' / ' + IntToStr(AInfo.PruebasEncontradas);
end;

function Detalle(const AInfo: TInfoComprobacion): string;
var
  LFallo: string;
  LLista: string;
begin
  Result := '<h2>' + TrF('Comprobación %s', [Esc(AInfo.Id)]) + '</h2><p><a href="/comprobaciones">' +
    Tr('← Volver a la lista') + '</a></p>' +
    '<p class="' + ClaseEstado(AInfo.Estado) + '"><strong>' + Esc(TComprobaciones.NombreEstado(AInfo.Estado)) +
    '</strong> · ' + Que(AInfo) + ' · ' + TrF('trabajo %s', ['<code>' + Esc(AInfo.Trabajo) + '</code>']) + ' · ' +
    Esc(TComprobaciones.TextoDuracion(AInfo.DuracionSeg)) + ' · ' + TrF('pedida por %s', [Esc(AInfo.Agente)]) + '</p>';
  if TComprobaciones.AvisoInactividad(AInfo) <> '' then
    Result := Result + '<p class="aviso">' + Esc(TComprobaciones.AvisoInactividad(AInfo)) + '</p>';
  if AInfo.Estado = ecEnMarcha then
    Result := Result + '<p>' + BotonCancelar(AInfo.Id, Tr('Cancelar')) + ' <a href="/comprobaciones?id=' + Esc(AInfo.Id) +
      '">' + Tr('Actualizar') + '</a></p>';
  LLista := '';
  for LFallo in TComprobaciones.Seguimiento(AInfo) do
    LLista := LLista + '<li>' + Esc(LFallo) + '</li>';
  if LLista <> '' then
    Result := Result + '<ul class="meta">' + LLista + '</ul>';
  if AInfo.PruebasEncontradas >= 0 then
    Result := Result + '<p class="meta">' + TrF('Pruebas pasadas: %s', [Esc(Pruebas(AInfo))]) + '</p>';
  if AInfo.Estado <> ecEnMarcha then
    Result := Result + '<p class="meta">' + TrF('Código de salida: %d', [AInfo.CodigoSalida]) + '</p>';
  if Length(AInfo.Fallos) > 0 then
  begin
    LLista := '';
    for LFallo in AInfo.Fallos do
      LLista := LLista + '<li>' + Esc(LFallo) + '</li>';
    Result := Result + '<h3>' + Tr('Fallos') + '</h3><ul>' + LLista + '</ul>';
  end;
  if AInfo.Detalle <> '' then
    Result := Result + '<p class="aviso">' + Esc(AInfo.Detalle) + '</p>';
  if AInfo.Cola <> '' then
    Result := Result + '<h3>' + Tr('Final de la salida') + '</h3><pre>' + Esc(AInfo.Cola) + '</pre>';
  Result := Result + '<p class="meta">' + TrF('Log completo: %s', ['<code>' + Esc(AInfo.RutaLog) + '</code>']) + '</p>';
end;

class function TControladorComprobaciones.ContenidoPagina(ARequest: TWebRequest): string;
var
  LId, LFilas, LDuracion, LAccion: string;
  LInfo, LFila: TInfoComprobacion;
  LHistorial: TArray<TInfoComprobacion>;
  LActiva: string;
begin
  LId := Trim(ParametroConsulta(ARequest, 'id'));
  if LId <> '' then
  begin
    if TComprobaciones.Estado(LId, LInfo) then
      Exit(TPlantillas.SelectorRefresco + Detalle(LInfo));
    if TComprobaciones.DelDisco(CarpetaLogs, LId, LInfo) then
      Exit(Detalle(LInfo));
    Exit('<p><a href="/comprobaciones">' + Tr('← Volver a la lista') + '</a></p><p class="vacio">' +
      TrF('No hay una comprobación con ese id, ni en memoria ni en %s.', ['<code>' + Esc(CarpetaLogs) + '</code>']) +
      '</p>');
  end;
  if (TAplicacion.Configuracion <> nil) and (TAplicacion.Configuracion.ComprobacionTrabajos <> '') then
    LActiva := '<p class="meta">' + TrF('Autorizada para: %s · tiempo máximo %d min · enfriamiento %d s.',
      ['<code>' + Esc(TAplicacion.Configuracion.ComprobacionTrabajos) + '</code>',
      TAplicacion.Configuracion.ComprobacionMinutosMax, TAplicacion.Configuracion.ComprobacionEnfriamientoSeg]) + '</p>'
  else
    LActiva := '<p class="aviso">' + Tr('La comprobación desde MCP está apagada. Para activarla, pon el nombre de un ' +
      'trabajo en <code>ComprobacionTrabajos</code> de <code>MiGuguel.ini</code> y reinicia.') + '</p>';
  LActiva := LActiva + SeccionLanzar;
  // Las de esta sesión y, detrás, las que quedan en disco de sesiones anteriores.
  LHistorial := TComprobaciones.Historial;
  LHistorial := LHistorial + TComprobaciones.Anteriores(CarpetaLogs, 15);
  LFilas := '';
  for LInfo in LHistorial do
  begin
    LFila := LInfo;
    LDuracion := TComprobaciones.TextoDuracion(LFila.DuracionSeg);
    LAccion := '';
    // La que está en marcha se mira entera: paso, cuánto falta y si lleva rato sin actividad.
    if (LFila.Estado = ecEnMarcha) and TComprobaciones.Estado(LInfo.Id, LFila) then
    begin
      if LFila.FaltanSeg > 0 then
        LDuracion := LDuracion + ' ' + TrF('(faltan unos %s)', [TComprobaciones.TextoDuracion(LFila.FaltanSeg)]);
      if TComprobaciones.AvisoInactividad(LFila) <> '' then
        LDuracion := LDuracion + ' · ' + TrF('sin actividad desde hace %s',
          [TComprobaciones.TextoDuracion(LFila.SinActividadSeg)]);
      LAccion := BotonCancelar(LFila.Id, Tr('Cancelar'));
    end;
    LFilas := LFilas + '<tr><td><a href="/comprobaciones?id=' + Esc(LFila.Id) + '">' + Esc(LFila.Id) + '</a></td><td>' +
      Esc(LFila.Trabajo) + '</td><td>' + Que(LFila) + '</td><td class="' + ClaseEstado(LFila.Estado) + '">' +
      Esc(TComprobaciones.NombreEstado(LFila.Estado)) + '</td><td>' + Esc(TextoPaso(LFila)) + '</td><td>' +
      Esc(LDuracion) + '</td><td>' + Esc(Pruebas(LFila)) + '</td><td>' + Esc(LFila.Agente) + '</td><td>' + LAccion +
      '</td></tr>';
  end;
  Result := '<h2>' + Tr('Comprobaciones') + '</h2><p class="meta">' + Tr('Comprobaciones completas ' +
    '(<code>comprobar_proyecto</code>, que ejecuta <code>tools\comprobar-todo.ps1 -SoloVerificar</code> y no modifica ' +
    'ningún archivo del proyecto) y scripts de la lista cerrada (<code>ejecutar_script</code>). Abre una para ver en ' +
    'qué paso va, qué está haciendo, qué procesos tiene vivos y cuánto le falta.') + '</p>' + LActiva +
    TPlantillas.SelectorRefresco;
  if Length(LHistorial) = 0 then
    Result := Result + '<p class="vacio">' + Tr('Todavía no se ha lanzado ninguna.') + '</p>'
  else
    Result := Result + '<table class="tabla"><thead><tr><th>Id</th><th>' + Tr('Trabajo') + '</th><th>' + Tr('Qué') +
      '</th><th>' + Tr('Estado') + '</th><th>' + Tr('Paso') + '</th><th>' + Tr('Duración') + '</th><th>' +
      Tr('Pruebas') + '</th><th>' + Tr('Pedida por') + '</th><th></th></tr></thead><tbody>' + LFilas +
      '</tbody></table>';
end;

class function TControladorComprobaciones.ContenidoCancelar(ARequest: TWebRequest): string;
var
  LId: string;
begin
  LId := Trim(ParametroCuerpo(ARequest, 'id'));
  if (LId <> '') and TComprobaciones.Cancelar(LId) then
    Result := '<p><a href="/comprobaciones?id=' + Esc(LId) + '">' + Tr('← Volver') + '</a></p><p class="ok">' +
      Tr('Cancelación pedida: se matan sus procesos en unos segundos.') + '</p>'
  else
    Result := '<p><a href="/comprobaciones">' + Tr('← Volver a la lista') + '</a></p><p class="vacio">' +
      Tr('No hay una comprobación en marcha con ese id.') + '</p>';
end;

class function TControladorComprobaciones.ContenidoLanzar(ARequest: TWebRequest): string;
var
  LTrabajo: TTrabajo;
  LScript: TScriptProyecto;
  LNombre, LArgumento, LMotivo, LId, LLinea, LVolver: string;
begin
  LVolver := '<p><a href="/comprobaciones">' + Tr('← Volver a la lista') + '</a></p>';
  if (TAplicacion.Configuracion = nil) or not TAplicacion.Configuracion.ScriptsDesdeWeb then
    Exit(LVolver + '<p class="aviso">' + Tr('Lanzar scripts desde la web está apagado (<code>ScriptsDesdeWeb=0</code>).') +
      '</p>');
  if not BuscarAutorizado(Trim(ParametroCuerpo(ARequest, 'trabajo')), LTrabajo) then
    Exit(LVolver + '<p class="aviso">' + Tr('Ese trabajo no existe o no está en <code>ComprobacionTrabajos</code>.') +
      '</p>');
  LNombre := Trim(ParametroCuerpo(ARequest, 'script'));
  if not TScriptsProyecto.Buscar(LNombre, LScript) then
    Exit(LVolver + '<p class="aviso">' + Tr('Ese script no está en la lista cerrada.') + '</p>');
  if not TScriptsProyecto.Argumento(LScript, Trim(ParametroCuerpo(ARequest, 'opcion')), LArgumento, LMotivo) then
    Exit(LVolver + '<p class="aviso">' + Esc(LMotivo) + '</p>');
  LLinea := LScript.Interprete + ' ' + LScript.Ruta;
  if LArgumento <> '' then
    LLinea := LLinea + ' ' + LArgumento;

  if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    Exit(LVolver + '<h2>' + TrF('Lanzar «%s»', [Esc(LScript.Nombre)]) + '</h2><p>' + Esc(LScript.Descripcion) + '</p>' +
      '<p>' + TrF('Se ejecutaría %s en la raíz de «%s». Escribe: %s.', ['<code>' + Esc(LLinea) + '</code>',
      Esc(LTrabajo.Nombre), Esc(LScript.Escribe)]) + '</p><p>' +
      Esc(TComprobaciones.DescribirInterprete(LScript.Interprete)) + '</p><p>' +
      TrF('Se mata a los %d minutos. Una cosa a la vez, y entre dos lanzamientos del mismo trabajo pasan al menos %d s.',
      [LScript.MinutosMax, TAplicacion.Configuracion.ComprobacionEnfriamientoSeg]) +
      '</p><form method="post" action="/comprobaciones/lanzar">' +
      '<input type="hidden" name="trabajo" value="' + Esc(LTrabajo.Nombre) + '">' +
      '<input type="hidden" name="script" value="' + Esc(LScript.Nombre) + '">' +
      '<input type="hidden" name="opcion" value="' + Esc(Trim(ParametroCuerpo(ARequest, 'opcion'))) + '">' +
      '<input type="hidden" name="confirmar" value="1"><button type="submit">' + Tr('Sí, lanzarlo') + '</button> ' +
      '<a href="/comprobaciones">' + Tr('No') + '</a></form>');

  if TAplicacion.Configuracion.SoloLectura then
    Exit(LVolver + '<p class="aviso">' + Tr('Servidor en modo solo lectura (clave <code>SoloLectura</code>): no se ' +
      'lanza el script.') + '</p>');
  if TBases.OcupadoParaLanzar(LMotivo) then
    Exit(LVolver + '<p class="aviso">' + Esc(LMotivo) + '</p>');
  if not TComprobaciones.IniciarScript(LTrabajo.Nombre, LTrabajo.RutaRaiz,
    CarpetaLogs, 'web', LScript.Nombre, LScript.Ruta,
    LScript.Interprete, LArgumento, False, LScript.MinutosMax, TAplicacion.Configuracion.ComprobacionEnfriamientoSeg, LId,
    LMotivo) then
    Exit(LVolver + '<p class="aviso">' + TrF('No se lanza: %s', [Esc(LMotivo)]) + '</p>');
  Result := '<p><a href="/comprobaciones?id=' + Esc(LId) + '">' + Tr('Ver su avance →') + '</a></p><p class="ok">' +
    TrF('Script «%s» lanzado: id %s. Termina en «pasa» o «no pasa», con el final de su salida.',
    [Esc(LScript.Nombre), Esc(LId)]) + '</p>';
end;

class procedure TControladorComprobaciones.Lanzar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(Tr('Comprobaciones')))
    .Replace('<!--CONTENIDO-->', ContenidoLanzar(ARequest));
end;

class procedure TControladorComprobaciones.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(Tr('Comprobaciones')))
    .Replace('<!--CONTENIDO-->', ContenidoPagina(ARequest));
end;

class procedure TControladorComprobaciones.Cancelar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(Tr('Comprobaciones')))
    .Replace('<!--CONTENIDO-->', ContenidoCancelar(ARequest));
end;

end.
