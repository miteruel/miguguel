// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.RegistrarAgentes;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// /registrar-agentes: qué hooks tiene un trabajo (o una carpeta de dentro), si se guardan sus encargos y cuándo se registró algo
  /// por última vez; y ponerlos o quitarlos. Un hook es una orden que se ejecuta con los permisos de la persona: solo se escribe
  /// con ScriptsDesdeWeb=1, después de enseñar el cambio y con su confirmación. Ninguna herramienta MCP hace esto.
  /// </summary>
  TControladorRegistrarAgentes = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Hacer(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.HooksAgentes,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

procedure Responder(AResponse: TWebResponse; const ACuerpo: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(Tr('Registrar agentes')))
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

function TrabajoPorId(const AId: string; out ATrabajo: TTrabajo): Boolean;
begin
  Result := False;
  try
    ATrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, StrToIntDef(AId, 0));
    Result := ATrabajo.Tipo <> TipoTrabajoParcelas;
  except
    on E: ETrabajoInvalido do
      ;  // no existe: se enseña la lista
  end;
end;

/// <summary>La carpeta tal como va en la dirección: relativa a la raíz, y vacía si es la raíz.</summary>
function Relativa(const ATrabajo: TTrabajo; const ACarpeta: string): string;
begin
  Result := Copy(ACarpeta, Length(ExcludeTrailingPathDelimiter(ATrabajo.RutaRaiz)) + 2, MaxInt);
end;

function Enlace(const ATrabajo: TTrabajo; const ACarpeta: string): string;
begin
  Result := Format('/registrar-agentes?trabajo=%d&amp;carpeta=%s', [ATrabajo.Id,
    TNetEncoding.URL.Encode(Relativa(ATrabajo, ACarpeta))]);
end;

function UrlPropia: string;
begin
  Result := 'http://127.0.0.1:' + IntToStr(TAplicacion.Configuracion.Puerto);
end;

function GuardaEncargos(const ATrabajo: TTrabajo): Boolean;
var
  LNombre: string;
begin
  Result := False;
  for LNombre in TAplicacion.Configuracion.EncargosTrabajos.Split([',']) do
    Result := Result or SameText(Trim(LNombre), ATrabajo.Nombre);
end;

function ListaTrabajos: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  TFabricaConexiones.BloquearLectura;
  try
    LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  Result := '<p>' + Tr('Elige el trabajo:') + '</p><ul>';
  for LTrabajo in LTrabajos do
    if LTrabajo.Tipo <> TipoTrabajoParcelas then
      Result := Result + Format('<li><a href="%s">%s</a> <code>%s</code></li>', [Enlace(LTrabajo, LTrabajo.RutaRaiz),
        Esc(LTrabajo.Nombre), Esc(LTrabajo.RutaRaiz)]);
  Result := Result + '</ul>';
end;

/// <summary>Lo último que llegó de ese trabajo, para saber si los hooks funcionan de verdad.</summary>
function UltimoRegistro(const ATrabajo: TTrabajo): string;
var
  LFiltro: TFiltroBitacora;
  LAcciones: TArray<TAccionAgente>;
  LFiltroEncargos: TFiltroEncargos;
  LEncargos: TArray<TEncargo>;
begin
  LFiltro := Default(TFiltroBitacora);
  LFiltro.Trabajo := ATrabajo.Nombre;
  LFiltro.Origen := TBitacora.Observado;
  LFiltro.Limite := 1;
  LAcciones := TBitacora.Listar(LFiltro);
  if Length(LAcciones) = 0 then
    Result := '<li>' + Tr('Bitácora: todavía no ha llegado nada de este trabajo.') + '</li>'
  else
    Result := '<li>' + TrF('Bitácora: lo último, %s, de %s.', [Esc(LAcciones[0].Fecha), Esc(LAcciones[0].Cliente)]) +
      ' <a href="/bitacora?trabajo=' + TNetEncoding.URL.Encode(ATrabajo.Nombre) + '">' + Tr('Ver') + '</a></li>';
  if not GuardaEncargos(ATrabajo) then
    Exit(Result + '<li><strong>' + Tr('Encargos: no se guardan.') + '</strong> ' +
      TrF('Para guardar lo que pides y lo que contestan, pon en Estado %s y reinicia. Se guardará lo que pidas en cualquier ' +
      'carpeta de este trabajo que tenga los hooks.', ['<code>EncargosTrabajos=' +
      Esc(TAplicacion.Configuracion.EncargosTrabajos + IfThen(TAplicacion.Configuracion.EncargosTrabajos = '', '', ',') +
      ATrabajo.Nombre) + '</code>']) + '</li>');
  LFiltroEncargos := Default(TFiltroEncargos);
  LFiltroEncargos.Trabajo := ATrabajo.Nombre;
  LFiltroEncargos.Limite := 1;
  LEncargos := TEncargos.Listar(LFiltroEncargos);
  if Length(LEncargos) = 0 then
    Result := Result + '<li>' + Tr('Encargos: se guardan, pero todavía no hay ninguno.') + '</li>'
  else
    Result := Result + '<li>' + TrF('Encargos: el último, %s.', [Esc(LEncargos[0].Inicio)]) +
      Format(' <a href="/encargo?id=%d">%s</a></li>', [LEncargos[0].Id, Tr('Ver')]);
end;

function Boton(const ATrabajo: TTrabajo; const ACarpeta, AAgente, AAccion, ATexto: string; AConfirmar: Boolean): string;
begin
  Result := '<form method="post" action="/registrar-agentes/hacer" style="display:inline">' +
    Format('<input type="hidden" name="trabajo" value="%d">', [ATrabajo.Id]) +
    '<input type="hidden" name="carpeta" value="' + Esc(Relativa(ATrabajo, ACarpeta)) + '">' +
    '<input type="hidden" name="agente" value="' + AAgente + '"><input type="hidden" name="accion" value="' + AAccion + '">' +
    IfThen(AConfirmar, '<input type="hidden" name="confirmar" value="1">', '') +
    '<button type="submit"' + IfThen(AConfirmar and (AAccion = 'quitar'), ' class="peligro"', '') + '>' + ATexto +
    '</button></form> ';
end;

function FilaAgente(const ATrabajo: TTrabajo; const ACarpeta, AAgente, ANombre, APuestos: string; AConBotones: Boolean): string;
begin
  Result := '<tr><td>' + ANombre + '</td><td>';
  if APuestos = '' then
    Result := Result + Tr('No los tiene')
  else
    Result := Result + TrF('Puestos en %s', ['<code>' + Esc(APuestos) + '</code>']);
  Result := Result + '</td><td>';
  if AConBotones then
  begin
    // Volver a ponerlos sirve si ha cambiado el puerto o la carpeta de MiGuguel.
    Result := Result + Boton(ATrabajo, ACarpeta, AAgente, 'poner', IfThen(APuestos = '', Tr('Poner'), Tr('Volver a poner')), False);
    if APuestos <> '' then
      Result := Result + Boton(ATrabajo, ACarpeta, AAgente, 'quitar', Tr('Quitar'), False);
  end
  else
    Result := Result + '<code>powershell -NoProfile -ExecutionPolicy Bypass -File &quot;' + Esc(TAplicacion.RutaBase) +
      'tools\instalar-hooks-' + AAgente + '.ps1&quot; -Carpeta &quot;' + Esc(ACarpeta) + '&quot; -Url ' + UrlPropia + '</code>';
  Result := Result + '</td></tr>';
end;

/// <summary>Por qué no se puede escribir desde la web en este trabajo, o vacío.</summary>
function MotivoSinEscribir(const ATrabajo: TTrabajo): string;
begin
  Result := '';
  if TAplicacion.Configuracion.SoloLectura or ATrabajo.SoloLectura then
    Result := Tr('El servidor o el trabajo están en solo lectura: desde aquí no se cambia nada.')
  else if not TAplicacion.Configuracion.ScriptsDesdeWeb then
    Result := Tr('La web no lanza scripts mientras ScriptsDesdeWeb valga 0. Puedes ponerlo a 1 en Estado para tener aquí los ' +
      'botones, o copiar la orden y lanzarla tú.');
end;

class procedure TControladorRegistrarAgentes.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LCarpeta, LOtra, LCuerpo, LMotivo, LMarcas: string;
  LCarpetas: TArray<string>;
  LEstado: TEstadoHooks;
begin
  LCuerpo := '<p class="resumen">' + Tr('Los hooks son avisos que Claude Code y Codex mandan solos a MiGuguel: con ellos queda ' +
    'anotado lo que pides, lo que contestan y lo que hacen. Van por carpeta: valen para las sesiones que abras en ella.') +
    ' <a href="/manual/hooks">' + Tr('Manual de hooks') + '</a></p>';
  if not TrabajoPorId(ParametroConsulta(ARequest, 'trabajo'), LTrabajo) then
  begin
    Responder(AResponse, LCuerpo + ListaTrabajos);
    Exit;
  end;
  LCarpeta := THooksAgentes.CarpetaValida(LTrabajo.RutaRaiz, ParametroConsulta(ARequest, 'carpeta'));
  if LCarpeta = '' then
  begin
    Responder(AResponse, LCuerpo + '<p class="aviso">' + Tr('Esa carpeta no existe o no está dentro del trabajo.') + '</p>' +
      ListaTrabajos);
    Exit;
  end;
  LMotivo := MotivoSinEscribir(LTrabajo);
  LEstado := THooksAgentes.Estado(LCarpeta);
  LCuerpo := LCuerpo + '<h2>' + Esc(LTrabajo.Nombre) + '</h2><p><code>' + Esc(LCarpeta) + '</code></p>' +
    '<div class="tabla-envoltura"><table class="tabla"><thead><tr><th>' + Tr('Agente') + '</th><th>' + Tr('Hooks en esta carpeta') +
    '</th><th></th></tr></thead><tbody>' +
    FilaAgente(LTrabajo, LCarpeta, THooksAgentes.Claude, 'Claude Code', LEstado.Claude, LMotivo = '') +
    FilaAgente(LTrabajo, LCarpeta, THooksAgentes.Codex, 'Codex', LEstado.Codex, LMotivo = '') + '</tbody></table></div>';
  if LMotivo <> '' then
    LCuerpo := LCuerpo + '<p class="aviso">' + LMotivo + '</p>';
  LCuerpo := LCuerpo + '<h2>' + Tr('Qué ha llegado de este trabajo') + '</h2><ul>' + UltimoRegistro(LTrabajo) + '</ul>';

  LCarpetas := THooksAgentes.Carpetas(LTrabajo.RutaRaiz);
  LCuerpo := LCuerpo + '<h2>' + Tr('Otra carpeta de este trabajo') + '</h2><p>' + Tr('Pon los hooks en la carpeta en la que ' +
    'abres el agente. Estas tienen su propio git o ya tienen configuración de un agente:') + '</p><ul>';
  for LOtra in LCarpetas do
  begin
    LEstado := THooksAgentes.Estado(LOtra);
    LMarcas := IfThen(LEstado.Claude <> '', ' · Claude Code', '') + IfThen(LEstado.Codex <> '', ' · Codex', '');
    LCuerpo := LCuerpo + '<li><a href="' + Enlace(LTrabajo, LOtra) + '">' + Esc(LOtra) + '</a>' + LMarcas + '</li>';
  end;
  LCuerpo := LCuerpo + '</ul><form method="get" action="/registrar-agentes">' +
    Format('<input type="hidden" name="trabajo" value="%d">', [LTrabajo.Id]) + '<label>' + Tr('Otra:') +
    ' <input type="text" name="carpeta" value="' + Esc(Relativa(LTrabajo, LCarpeta)) + '"></label> <button type="submit">' +
    Tr('Ver') + '</button></form>';
  Responder(AResponse, LCuerpo);
end;

class procedure TControladorRegistrarAgentes.Hacer(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LCarpeta, LAgente, LAccion, LNombre, LSalida, LVolver, LMotivo, LCuerpo: string;
  LQuitar, LConfirmado, LBien: Boolean;
begin
  LAgente := ParametroCuerpo(ARequest, 'agente');
  LAccion := ParametroCuerpo(ARequest, 'accion');
  if not TrabajoPorId(ParametroCuerpo(ARequest, 'trabajo'), LTrabajo) or
    not MatchStr(LAgente, [THooksAgentes.Claude, THooksAgentes.Codex]) or not MatchStr(LAccion, ['poner', 'quitar']) then
  begin
    Responder(AResponse, '<p class="aviso">' + Tr('Petición incompleta.') + '</p>' + ListaTrabajos);
    Exit;
  end;
  LCarpeta := THooksAgentes.CarpetaValida(LTrabajo.RutaRaiz, ParametroCuerpo(ARequest, 'carpeta'));
  if LCarpeta = '' then
  begin
    Responder(AResponse, '<p class="aviso">' + Tr('Esa carpeta no existe o no está dentro del trabajo.') + '</p>' + ListaTrabajos);
    Exit;
  end;
  LVolver := '<p><a href="' + Enlace(LTrabajo, LCarpeta) + '">' + Tr('← Volver') + '</a></p>';
  LMotivo := MotivoSinEscribir(LTrabajo);
  if LMotivo <> '' then
  begin
    Responder(AResponse, LVolver + '<p class="aviso">' + LMotivo + '</p>');
    Exit;
  end;
  LQuitar := LAccion = 'quitar';
  LConfirmado := ParametroCuerpo(ARequest, 'confirmar') = '1';
  LNombre := IfThen(LAgente = THooksAgentes.Codex, 'Codex', 'Claude Code');
  LBien := THooksAgentes.Instalar(TAplicacion.RutaBase, LAgente, LCarpeta, UrlPropia, LQuitar, not LConfirmado, LSalida);
  if LQuitar then
    LCuerpo := '<h2>' + TrF('Quitar los hooks de %s', [LNombre]) + '</h2>'
  else
    LCuerpo := '<h2>' + TrF('Poner los hooks de %s', [LNombre]) + '</h2>';
  LCuerpo := LVolver + LCuerpo + '<p><code>' + Esc(LCarpeta) + '</code></p>';
  if not LBien then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('No se ha cambiado nada:') + '</p><pre>' + Esc(LSalida) + '</pre>'
  else if LConfirmado then
    LCuerpo := LCuerpo + '<p class="ok">' + Tr('Hecho.') + '</p><pre>' + Esc(LSalida) + '</pre>'
  else
    LCuerpo := LCuerpo + '<p>' + Tr('Todavía no se ha escrito nada. Esto es lo que se haría:') + '</p><pre>' + Esc(LSalida) +
      '</pre>' + IfThen(LQuitar, '', '<p>' + Tr('Cada línea es una orden que se ejecutará con tus permisos cuando uses el ' +
      'agente en esa carpeta.') + '</p>') + Boton(LTrabajo, LCarpeta, LAgente, LAccion,
      IfThen(LQuitar, Tr('Sí, quitarlos'), Tr('Sí, ponerlos')), True) + '<a href="' + Enlace(LTrabajo, LCarpeta) + '">' +
      Tr('No') + '</a>';
  Responder(AResponse, LCuerpo);
end;

end.
