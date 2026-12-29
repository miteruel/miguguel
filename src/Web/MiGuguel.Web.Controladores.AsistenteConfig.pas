// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.AsistenteConfig;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// /asistente: configura por pasos la IA local, el MCP y el registro de los agentes, y explica cada opción. Complementa a
  /// /estado, que tiene todas las claves. Lo elegido viaja en la dirección de un paso a otro y no se escribe nada hasta que la
  /// persona confirma en el último. Solo puede cambiar las claves de TAsistenteConfig.Claves.
  /// </summary>
  TControladorAsistenteConfig = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Guardar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.AsistenteConfig,
  MiGuguel.Nucleo.ClavesIni,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Semantica.EvaluadorModelos,
{$IFNDEF SIN_CALIDAD}
  MiGuguel.Busqueda.HooksAgentes,
{$ENDIF}
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Aplicacion.AjustesIni,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

procedure Responder(AResponse: TWebResponse; ACodigo: Integer; const ACuerpo: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(Tr('Asistente de configuración')))
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

function Oculto(const ANombre, AValor: string): string;
begin
  Result := '<input type="hidden" name="' + Esc(ANombre) + '" value="' + Esc(AValor) + '">';
end;

/// <summary>True si la dirección trae ese dato, aunque esté vacío. Lo que no viene no se ha decidido, y no se toca.</summary>
function Viene(ARequest: TWebRequest; const ANombre: string): Boolean;
begin
  Result := ContainsText('&' + string(ARequest.Query), '&' + ANombre + '=');
end;

function TrabajosDeCodigo: TArray<TTrabajo>;
var
  LTrabajo: TTrabajo;
  LTodos: TArray<TTrabajo>;
begin
  TFabricaConexiones.BloquearLectura;
  try
    LTodos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  Result := nil;
  for LTrabajo in LTodos do
    if LTrabajo.Tipo <> TipoTrabajoParcelas then
      Result := Result + [LTrabajo];
end;

function EnLista(const ANombre, ALista: string): Boolean;
var
  LUno: string;
begin
  Result := False;
  for LUno in ALista.Split([',']) do
    if SameText(Trim(LUno), ANombre) then
      Exit(True);
end;

/// <summary>Las casillas de trabajos marcadas, como se escriben en EncargosTrabajos. Se conservan los nombres que no salen en la lista.</summary>
function EncargosElegidos(ARequest: TWebRequest): string;
var
  LTrabajo: TTrabajo;
  LNombre, LResto: string;
  LTrabajos: TArray<TTrabajo>;
  LEsta: Boolean;
begin
  LTrabajos := TrabajosDeCodigo;
  Result := '';
  for LNombre in TAjustesIni.Valor('EncargosTrabajos').Split([',']) do
  begin
    LResto := Trim(LNombre);
    LEsta := LResto = '';
    for LTrabajo in LTrabajos do
      LEsta := LEsta or SameText(LTrabajo.Nombre, LResto);
    // Los que siguen marcados van en el sitio en el que estaban: así, sin cambios, el valor queda igual.
    for LTrabajo in LTrabajos do
      if SameText(LTrabajo.Nombre, LResto) and (ParametroConsulta(ARequest, Format('enc_%d', [LTrabajo.Id])) = '1') then
        LEsta := False;
    if not LEsta then
      Result := Result + IfThen(Result = '', '', ',') + LResto;
  end;
  for LTrabajo in LTrabajos do
    if (ParametroConsulta(ARequest, Format('enc_%d', [LTrabajo.Id])) = '1') and not EnLista(LTrabajo.Nombre, Result) then
      Result := Result + IfThen(Result = '', '', ',') + LTrabajo.Nombre;
  // Mismos nombres con otros espacios no es un cambio.
  if SameText(Result, TAjustesIni.Valor('EncargosTrabajos').Replace(', ', ',')) then
    Result := TAjustesIni.Valor('EncargosTrabajos');
end;

/// <summary>Lo decidido para una clave, si se ha pasado por su paso.</summary>
function Elegido(ARequest: TWebRequest; const AClave: string; out AValor: string): Boolean;
begin
  if SameText(AClave, 'EncargosTrabajos') and (ParametroConsulta(ARequest, 'encargos') = '1') then
  begin
    AValor := EncargosElegidos(ARequest);
    Exit(True);
  end;
  Result := Viene(ARequest, AClave);
  AValor := Trim(ParametroConsulta(ARequest, AClave));
end;

function Situacion(ARequest: TWebRequest): TSituacionIa;
var
  LError: string;
begin
  Result := Default(TSituacionIa);
  Result.ChatConOllama := not SameText(TAjustesIni.Valor('ProveedorChat'), 'makerai');
  // Con la IA apagada no se llama a Ollama por cuenta propia: solo si la persona ha pulsado el botón. La dirección es la del
  // .ini, nunca una que venga en la petición.
  Result.Preguntado := ParametroConsulta(ARequest, 'ollama') = '1';
  if Result.Preguntado then
    Result.Responde := TEvaluadorModelos.ModelosInstalados(TAjustesIni.Valor('OllamaUrl'), Result.Modelos, LError);
end;

function Pasos(APaso: Integer): string;
var
  LNombres: TArray<string>;
  I: Integer;
begin
  LNombres := [Tr('Inicio'), Tr('IA local'), Tr('Conexión (MCP)'), Tr('Registro (hooks)'), Tr('Con cuidado'), Tr('Revisar y guardar')];
  Result := '<ol class="pasos">';
  for I := 0 to Integer(High(LNombres)) do
    Result := Result + '<li' + IfThen(I + 1 = APaso, ' aria-current="step"', '') + '>' + LNombres[I] + '</li>';
  Result := Result + '</ol>';
end;

function ValorLegible(const AClave, AValor: string): string;
var
  LClave: TClaveIni;
begin
  if TClavesIni.Buscar(AClave, LClave) and (LClave.Tipo = tcBooleano) then
    Result := IfThen(AValor = '1', Tr('encendido'), Tr('apagado'))
  else if AValor = '' then
    Result := Tr('(vacío)')
  else
    Result := '<code>' + Esc(AValor) + '</code>';
end;

function Ficha(ARequest: TWebRequest; const AOpcion: TOpcionAsistente): string;
var
  LClave: TClaveIni;
  LValor, LUno, LCampo: string;
  LValores: TArray<string>;
begin
  if not TClavesIni.Buscar(AOpcion.Clave, LClave) then
    Exit('');
  if not Elegido(ARequest, AOpcion.Clave, LValor) then
    LValor := AOpcion.Recomendado;
  Result := '<fieldset class="opcion-asistente"><legend>';
  if AOpcion.Impedimento <> '' then
    Result := Result + AOpcion.Titulo + '</legend>'
  else if LClave.Tipo = tcBooleano then
    // Una casilla sin marcar no se envía: el 0 de delante dice que se ha visto y se ha dejado apagada.
    Result := Result + Oculto(AOpcion.Clave, '0') + '<label><input type="checkbox" name="' + AOpcion.Clave + '" value="1"' +
      IfThen(LValor = '1', ' checked', '') + '> ' + AOpcion.Titulo + '</label></legend>'
  else
  begin
    if Length(AOpcion.Valores) > 0 then
    begin
      LValores := AOpcion.Valores;
      if not MatchText(LValor, LValores) then
        LValores := [LValor] + LValores;
      LCampo := '<select name="' + AOpcion.Clave + '">';
      for LUno in LValores do
        LCampo := LCampo + '<option value="' + Esc(LUno) + '"' + IfThen(SameText(LUno, LValor), ' selected', '') + '>' + Esc(LUno) +
          '</option>';
      LCampo := LCampo + '</select>';
    end
    else
      LCampo := Format('<input type="number" name="%s" value="%s" min="%d" max="%d">', [AOpcion.Clave, Esc(LValor), LClave.Minimo,
        LClave.Maximo]);
    Result := Result + '<label>' + AOpcion.Titulo + ' ' + LCampo + '</label></legend>';
  end;
  Result := Result + '<p>' + AOpcion.Que + '</p>';
  if AOpcion.PorQue <> '' then
    Result := Result + '<p><strong>' + Tr('Por qué:') + '</strong> ' + AOpcion.PorQue + '</p>';
  if AOpcion.Pega <> '' then
    Result := Result + '<p><strong>' + Tr('Ten en cuenta:') + '</strong> ' + AOpcion.Pega + '</p>';
  if AOpcion.Impedimento <> '' then
    Result := Result + '<p class="aviso">' + AOpcion.Impedimento + ' ' + Tr('Se queda como está.') + '</p>';
  Result := Result + '<p class="meta">' + Tr('Ahora:') + ' ' + ValorLegible(AOpcion.Clave, TAjustesIni.Valor(AOpcion.Clave)) +
    ' · <code>' + AOpcion.Clave + '</code></p></fieldset>';
end;

function Inicio: string;
var
  LEncargos: string;
begin
  LEncargos := TAjustesIni.Valor('EncargosTrabajos');
  Result := '<p>' + Tr('MiGuguel viene con la IA y el registro de los agentes apagados, para no usar ningún modelo ni guardar ' +
    'conversaciones sin tu permiso. Este asistente te explica cada opción y te propone encender las que suelen ayudar: salen ya ' +
    'marcadas, y tú quitas las que no quieras.') + '</p><p><strong>' + Tr('No se escribe nada hasta el último paso,') + '</strong> ' +
    Tr('donde verás cada cambio antes de guardarlo.') + '</p>' +
    '<h2>' + Tr('Las tres piezas') + '</h2><ul><li><strong>' + Tr('IA local:') + '</strong> ' +
    Tr('modelos que se ejecutan en tu Ollama. Te sirven a ti: buscar por significado, resumir, preguntar.') + '</li><li><strong>' +
    Tr('Conexión (MCP):') + '</strong> ' + Tr('una puerta para que Claude Code o Codex pregunten a MiGuguel.') + '</li><li><strong>' +
    Tr('Registro (hooks):') + '</strong> ' + Tr('avisos que te cuentan lo que hacen los agentes, sin depender de lo que digan ellos.') +
    '</li></ul><p>' + Tr('Son independientes: puedes poner solo una.') + '</p>' +
    '<h2>' + Tr('Cómo está ahora') + '</h2><ul><li>' + Tr('IA local:') + ' ' +
    ValorLegible('SemanticaActiva', TAjustesIni.Valor('SemanticaActiva')) + '</li><li>' + Tr('Herramientas que ve un agente:') + ' ' +
    ValorLegible('McpHerramientas', TAjustesIni.Valor('McpHerramientas')) + '</li><li>' + Tr('Trabajos que guardan encargos:') + ' ' +
    IfThen(LEncargos = '', Tr('ninguno'), Esc(LEncargos)) + '</li></ul>';
end;

function AyudaOllama(const ASituacion: TSituacionIa): string;
var
  LModelo, LUrl: string;
  LVectores, LNube: Boolean;
begin
  LUrl := TAjustesIni.Valor('OllamaUrl');
  if not ASituacion.Preguntado then
    Exit('<p class="aviso">' + Tr('Todavía no se ha mirado si tienes Ollama.') + ' <button type="submit" class="secundario" ' +
      'name="ollama" value="1">' + Tr('Buscar Ollama') + '</button></p>');
  if not ASituacion.Responde then
    Exit('<div class="aviso"><p>' + TrF('Ollama no responde en %s.', ['<code>' + Esc(LUrl) + '</code>']) + '</p><ol><li>' +
      Tr('Instálalo desde <a href="https://ollama.com" target="_blank" rel="noopener">ollama.com</a> y ábrelo.') + '</li><li>' +
      Tr('En una terminal:') + ' <code>ollama pull nomic-embed-text</code> ' + Tr('y') + ' <code>ollama pull llama3.2</code></li><li>' +
      '<button type="submit" class="secundario" name="ollama" value="1">' + Tr('Volver a comprobar') + '</button></li></ol><p>' +
      Tr('Si está en otra dirección, cámbiala en <a href="/estado">Estado</a> (OllamaUrl) y vuelve. También puedes seguir sin él.') +
      '</p></div>');
  LVectores := False;
  LNube := False;
  for LModelo in ASituacion.Modelos do
  begin
    LVectores := LVectores or TAsistenteConfig.EsDeVectores(LModelo);
    LNube := LNube or TAsistenteConfig.EsDeNube(LModelo);
  end;
  Result := '<p class="ok">' + TrF('Ollama responde en %s, con %d modelos.', ['<code>' + Esc(LUrl) + '</code>',
    Length(ASituacion.Modelos)]) + '</p>';
  if not LVectores then
    Result := Result + '<p class="aviso">' + Tr('Falta un modelo de vectores. En una terminal:') +
      ' <code>ollama pull nomic-embed-text</code> <button type="submit" class="secundario" name="ollama" value="1">' +
      Tr('Volver a comprobar') + '</button></p>';
  if LNube then
    Result := Result + '<p class="meta">' + Tr('Tienes modelos que Ollama ejecuta en la nube. No se proponen aquí, porque les ' +
      'llegaría tu código.') + '</p>';
  if not ContainsText(LUrl, 'localhost') and not ContainsText(LUrl, '127.0.0.1') then
    Result := Result + '<p class="aviso">' + Tr('Ese Ollama está en otro equipo: el texto de tu código viajará hasta él.') + '</p>';
end;

function AyudaMcp: string;
var
  LUrl, LPuente: string;
begin
  LUrl := 'http://127.0.0.1:' + TAjustesIni.Valor('Puerto') + '/mcp';
  LPuente := TPath.Combine(TAplicacion.RutaBase, 'puente\MiguguelPuente.exe');
  Result := '<h2>' + Tr('Conectar el agente') + '</h2><p>' + Tr('Esto se hace una vez, en tu equipo. MiGuguel no toca la ' +
    'configuración de tus agentes.') + '</p><h3>Claude Code</h3><p>' + Tr('En la carpeta de tu proyecto:') +
    '</p><pre>claude mcp add --transport http miguguel ' + Esc(LUrl) + '</pre><h3>Codex</h3><p>' +
    Tr('Añade esto a <code>%USERPROFILE%\.codex\config.toml</code> y reinicia Codex:') + '</p><pre>' +
    Esc('[mcp_servers.miguguel]' + sLineBreak + 'command = ''' + LPuente + '''' + sLineBreak + 'args = ["' + LUrl + '", "3660"]' +
    sLineBreak + 'startup_timeout_sec = 20' + sLineBreak + 'tool_timeout_sec = 3660') + '</pre>';
  if not TFile.Exists(LPuente) then
    Result := Result + '<p class="aviso">' + TrF('No está %s: sin ese programa, Codex no podrá conectarse así.',
      ['<code>' + Esc(LPuente) + '</code>']) + '</p>';
  Result := Result + '<p>' + Tr('Para comprobarlo, pide al agente que busque algo en tu código con MiGuguel.') + '</p>';
end;

function PasoAgentes(ARequest: TWebRequest): string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
  LActual, LFilas, LElegidos, LCampo, LHooks, LAccion: string;
  LYa, LMarcado: Boolean;
{$IFNDEF SIN_CALIDAD}
  LPuestos: TEstadoHooks;
{$ENDIF}
begin
  if not TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
    Exit('<p class="aviso">' + Tr('El registro de los agentes necesita el grupo «calidad», que no está activo en este MiGuguel ' +
      '(clave Modulos).') + '</p>');
  Result := '<p>' + Tr('Con esto sabrás qué pediste, qué contestó el agente y qué cambió. Hacen falta dos cosas en cada proyecto: ' +
    'guardar los encargos y poner los hooks.') + '</p><ul><li><strong>' + Tr('Por qué:') + '</strong> ' +
    Tr('el agente solo te cuenta su versión. Con el registro puedes compararla con lo que se vio, en <a href="/atencion">Atención</a>.') +
    '</li><li><strong>' + Tr('Ten en cuenta:') + '</strong> ' + Tr('se guardan tus peticiones y las respuestas enteras, en tu base ' +
    'de datos. Se quitan los secretos que se reconocen, pero no es una garantía. No marques un proyecto si no quieres conservar ' +
    'lo que hablas en él.') + '</li></ul>';
  LTrabajos := TrabajosDeCodigo;
  if Length(LTrabajos) = 0 then
    Exit(Result + '<p class="aviso">' + Tr('Todavía no has indexado ninguna carpeta. Hazlo en <a href="/trabajos">Trabajos</a> y ' +
      'vuelve a este paso.') + '</p>');
  LActual := TAjustesIni.Valor('EncargosTrabajos');
  LYa := Elegido(ARequest, 'EncargosTrabajos', LElegidos);
  LFilas := '';
  for LTrabajo in LTrabajos do
  begin
    // Si la persona ya eligió trabajos, se respeta su lista; si no hay ninguno, se proponen los visibles.
    if LYa then
      LMarcado := EnLista(LTrabajo.Nombre, LElegidos)
    else if LActual <> '' then
      LMarcado := EnLista(LTrabajo.Nombre, LActual)
    else
      LMarcado := LTrabajo.Visible;
    if Pos(',', LTrabajo.Nombre) > 0 then
      LCampo := Tr('Su nombre lleva una coma: cámbialo para poder elegirlo.')
    else
      LCampo := Oculto(Format('enc_%d', [LTrabajo.Id]), '0') + Format('<label><input type="checkbox" name="enc_%d" value="1"%s> %s</label>',
        [LTrabajo.Id, IfThen(LMarcado, ' checked', ''), Tr('Guardar encargos')]);
    LHooks := '';
    LAccion := '';
{$IFNDEF SIN_CALIDAD}
    LPuestos := THooksAgentes.Estado(LTrabajo.RutaRaiz);
    LHooks := 'Claude Code: ' + IfThen(LPuestos.Claude <> '', Tr('sí'), Tr('no')) + '<br>Codex: ' +
      IfThen(LPuestos.Codex <> '', Tr('sí'), Tr('no'));
    LAccion := Format('<a href="/registrar-agentes?trabajo=%d" target="_blank">%s</a>', [LTrabajo.Id, Tr('Poner o quitar')]);
{$ENDIF}
    LFilas := LFilas + '<tr><td>' + Esc(LTrabajo.Nombre) + '<br><code>' + Esc(LTrabajo.RutaRaiz) + '</code></td><td>' + LCampo +
      '</td><td>' + LHooks + '</td><td>' + LAccion + '</td></tr>';
  end;
  Result := Result + Oculto('encargos', '1') + '<div class="tabla-envoltura"><table class="tabla"><thead><tr><th>' + Tr('Trabajo') +
    '</th><th>' + Tr('Encargos') + '</th><th>' + Tr('Hooks en su carpeta') + '</th><th></th></tr></thead><tbody>' + LFilas +
    '</tbody></table></div><p class="meta">' + Tr('Los hooks se ponen aparte porque son órdenes que se ejecutan en tu equipo: ' +
    '«Poner o quitar» se abre en otra pestaña y te enseña cuáles son. En Codex, además, tienes que aceptarlos. Solo se mira la ' +
    'carpeta principal de cada trabajo.') + '</p><h2>' + Tr('El freno, si usas Codex') + '</h2><p>' + Tr('Impide que el agente lance ' +
    '<code>git push</code>, <code>git reset --hard</code> o <code>git clean</code> por su cuenta: son órdenes difíciles de deshacer. ' +
    'Se pone con esta orden, cambiando la carpeta por la de tu proyecto:') + '</p><pre>powershell -NoProfile -ExecutionPolicy Bypass ' +
    '-File "' + Esc(TPath.Combine(TAplicacion.RutaBase, 'tools\instalar-hooks-codex.ps1')) + '" -Carpeta "' + Tr('C:\tu\proyecto') +
    '" -Url http://127.0.0.1:' + Esc(TAjustesIni.Valor('Puerto')) + ' -Freno</pre>';
end;

function NoSeProponen: string;
begin
  Result := '<h2>' + Tr('Lo que este asistente no enciende') + '</h2><p>' + Tr('Está en <a href="/estado">Estado</a>. Actívalo solo si ' +
    'sabes que lo necesitas:') + '</p><ul><li><code>ProveedorChat</code>: ' + Tr('con un proveedor de la nube, el texto de tus ' +
    'archivos sale de tu equipo y puede costar dinero.') + '</li><li><code>GuguPuerto</code>: ' + Tr('abre MiGuguel a otros equipos ' +
    'de la red local.') + '</li><li><code>PermitirEjecucion</code>, <code>TareasAutomaticas</code>: ' + Tr('dejan que otros equipos ' +
    'emparejados lancen tareas en el tuyo.') + '</li><li><code>PastreeActivo</code>, <code>AtlasActivo</code>: ' +
    Tr('necesitan programas que no vienen con MiGuguel.') + '</li></ul>';
end;

/// <summary>La búsqueda semántica tal como quedaría con lo elegido.</summary>
function SemanticaFinal(ARequest: TWebRequest): string;
begin
  if not Elegido(ARequest, 'SemanticaActiva', Result) then
    Result := TAjustesIni.Valor('SemanticaActiva');
end;

function Revision(ARequest: TWebRequest; out AHay: Boolean): string;
var
  LNombre, LValor, LActual, LFilas, LMotivo, LAvisos: string;
  LClave: TClaveIni;
begin
  LFilas := '';
  LAvisos := '';
  for LNombre in TAsistenteConfig.Claves do
  begin
    if not TClavesIni.Buscar(LNombre, LClave) or not Elegido(ARequest, LNombre, LValor) then
      Continue;
    LActual := TAjustesIni.Valor(LNombre);
    if LValor = LActual then
      Continue;
    if not TClavesIni.Valido(LClave, LValor, LMotivo) then
      LAvisos := LAvisos + '<p class="aviso"><code>' + LNombre + '</code>: ' + Esc(LMotivo) + '. ' + Tr('Se queda como está.') + '</p>'
    else if not TAsistenteConfig.TieneSentido(LNombre, LValor, SemanticaFinal(ARequest)) then
      LAvisos := LAvisos + '<p class="aviso">' + TrF('%s no se enciende: necesita la búsqueda por significado, que queda apagada.',
        ['<code>' + LNombre + '</code>']) + '</p>'
    else
      LFilas := LFilas + '<tr><td><label><input type="checkbox" name="aplicar_' + LNombre + '" value="1" checked> <code>' + LNombre +
        '</code></label>' + Oculto(LNombre, LValor) + '</td><td>' + ValorLegible(LNombre, LActual) + '</td><td><strong>' +
        ValorLegible(LNombre, LValor) + '</strong></td><td>' + Esc(LClave.Ayuda) + '</td></tr>';
  end;
  AHay := LFilas <> '';
  if AHay then
    Result := '<p>' + Tr('Esto es lo que cambiaría. Quita la marca de lo que no quieras. Antes de escribir se guarda una copia en ' +
      '<code>MiGuguel.ini.bak</code>.') + '</p>' + LAvisos + '<div class="tabla-envoltura"><table class="tabla"><thead><tr><th>' +
      Tr('Clave') + '</th><th>' + Tr('Ahora') + '</th><th>' + Tr('Quedaría') + '</th><th>' + Tr('Qué es') + '</th></tr></thead><tbody>' +
      LFilas + '</tbody></table></div>'
  else
    Result := LAvisos + '<p>' + Tr('No hay nada que cambiar: lo que has elegido es lo que ya tienes, o no has pasado por los pasos ' +
      'anteriores.') + '</p>';
end;

class procedure TControladorAsistenteConfig.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LPaso: Integer;
  LCuerpo, LContenido, LOcultos, LNombre, LValor, LBotones: string;
  LSituacion: TSituacionIa;
  LOpcion: TOpcionAsistente;
  LOpciones: TArray<TOpcionAsistente>;
  LPropias: TArray<string>;
  LHay: Boolean;
begin
  LPaso := StrToIntDef(ParametroConsulta(ARequest, 'paso'), 1);
  if (LPaso < TAsistenteConfig.PasoInicio) or (LPaso > TAsistenteConfig.PasoRevision) then
    LPaso := TAsistenteConfig.PasoInicio;
  LCuerpo := '';
  if TAplicacion.Configuracion.SoloLectura then
    LCuerpo := '<p class="aviso">' + Tr('El servidor está en solo lectura: puedes ver el asistente, pero no guardar.') + '</p>';
  if TAjustesIni.SinAplicar then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('Hay cambios guardados en MiGuguel.ini que se aplican al reiniciar MiGuguel.') + '</p>';
  LCuerpo := LCuerpo + Pasos(LPaso);

  LSituacion := Default(TSituacionIa);
  if LPaso = TAsistenteConfig.PasoIa then
    LSituacion := Situacion(ARequest);
  LOpciones := TAsistenteConfig.Opciones(LPaso, LSituacion,
    function(const AClave: string): string
    begin
      Result := TAjustesIni.Valor(AClave);
    end);
  LContenido := '';
  LPropias := nil;
  for LOpcion in LOpciones do
  begin
    LContenido := LContenido + Ficha(ARequest, LOpcion);
    LPropias := LPropias + [LOpcion.Clave];
  end;

  if LPaso = TAsistenteConfig.PasoRevision then
  begin
    LContenido := Revision(ARequest, LHay);
    if LHay and not TAplicacion.Configuracion.SoloLectura then
      LContenido := '<form method="post" action="/asistente/guardar">' + LContenido + '<p class="botones-asistente"><button ' +
        'type="submit">' + Tr('Guardar en MiGuguel.ini') + '</button></p></form>';
  end
  else
    case LPaso of
      TAsistenteConfig.PasoInicio: LContenido := Inicio;
      TAsistenteConfig.PasoIa: LContenido := '<p>' + Tr('Todo lo de este paso lo hace tu Ollama. Lo que puedas usar sale marcado.') +
        '</p>' + AyudaOllama(LSituacion) + LContenido;
      TAsistenteConfig.PasoMcp: LContenido := '<p>' + Tr('El servidor MCP ya está en marcha con MiGuguel. Aquí decides cómo se ' +
        'presenta a los agentes.') + '</p>' + LContenido + AyudaMcp;
      TAsistenteConfig.PasoAgentes:
        begin
          LContenido := PasoAgentes(ARequest);
          LPropias := ['EncargosTrabajos'];
        end;
      TAsistenteConfig.PasoCuidado: LContenido := '<p>' + Tr('Estas no salen marcadas a propósito: tienen un riesgo o solo sirven en ' +
        'casos concretos.') + '</p>' + LContenido + NoSeProponen;
    end;

  // Lo decidido en los demás pasos viaja en la dirección. Lo que este paso no ha podido ofrecer tampoco se pierde.
  LOcultos := '';
  for LNombre in TAsistenteConfig.Claves do
    if Elegido(ARequest, LNombre, LValor) and (not MatchText(LNombre, LPropias) or
      not ContainsText(LContenido, 'name="' + LNombre + '"') and (LPaso <> TAsistenteConfig.PasoAgentes)) then
      LOcultos := LOcultos + Oculto(LNombre, LValor);

  // «Siguiente» va el primero para que sea el que pulsa Intro; la hoja de estilo lo pone a la derecha.
  if LPaso = TAsistenteConfig.PasoInicio then
    LBotones := Oculto('paso', '2') + '<button type="submit" name="ollama" value="1">' + Tr('Buscar Ollama y empezar') + '</button>' +
      '<button type="submit" class="secundario" name="ollama" value="0">' + Tr('Empezar sin IA local') + '</button>'
  else
  begin
    LBotones := '';
    if LPaso < TAsistenteConfig.PasoRevision then
      LBotones := Format('<button type="submit" name="paso" value="%d">%s</button>', [LPaso + 1, Tr('Siguiente')]);
    LBotones := LBotones + Format('<button type="submit" class="secundario" name="paso" value="%d">%s</button>', [LPaso - 1,
      Tr('Anterior')]);
    if ParametroConsulta(ARequest, 'ollama') = '1' then
      LOcultos := LOcultos + Oculto('ollama', '1');
  end;
  if LPaso = TAsistenteConfig.PasoIa then
    // Los botones de Ollama no llevan paso: se quedan en este. El de Siguiente va detrás en la dirección, y gana.
    LOcultos := LOcultos + Oculto('paso', '2');
  if LPaso = TAsistenteConfig.PasoRevision then
    LCuerpo := LCuerpo + LContenido + '<form method="get" action="/asistente">' + LOcultos + '<p class="botones-asistente">' + LBotones +
      '</p></form>'
  else
    LCuerpo := LCuerpo + '<form method="get" action="/asistente">' + LOcultos + LContenido + '<p class="botones-asistente">' +
      LBotones + '</p></form>';
  Responder(AResponse, 200, '<div class="asistente">' + LCuerpo + '<p class="meta">' + Tr('Todas las claves, una a una, están en ' +
    '<a href="/estado">Estado</a>.') + '</p></div>');
end;

class procedure TControladorAsistenteConfig.Guardar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre, LSemantica, LCuerpo: string;
  LClave: TClaveIni;
  LClaves: TArray<TClaveIni>;
  LValores, LCambiadas: TArray<string>;

  function Marcada(const AClave: string): Boolean;
  begin
    Result := ParametroCuerpo(ARequest, 'aplicar_' + AClave) = '1';
  end;

begin
  LClaves := nil;
  LValores := nil;
  LSemantica := TAjustesIni.Valor('SemanticaActiva');
  if Marcada('SemanticaActiva') then
    LSemantica := ParametroCuerpo(ARequest, 'SemanticaActiva');
  for LNombre in TAsistenteConfig.Claves do
    if Marcada(LNombre) and TClavesIni.Buscar(LNombre, LClave) and
      TAsistenteConfig.TieneSentido(LNombre, ParametroCuerpo(ARequest, LNombre), LSemantica) then
    begin
      LClaves := LClaves + [LClave];
      LValores := LValores + [ParametroCuerpo(ARequest, LNombre)];
    end;
  try
    LCambiadas := TAjustesIni.Guardar(LClaves, LValores);
  except
    on E: EArgumentException do
    begin
      Responder(AResponse, 400, '<p class="aviso">' + TrF('No se ha guardado nada. Corrige: %s', [Esc(E.Message)]) + '</p><p><a ' +
        'href="/asistente">' + Tr('← Volver') + '</a></p>');
      Exit;
    end;
    on E: EInOutError do
    begin
      Responder(AResponse, 500, '<p class="aviso">' + TrF('No se pudo guardar MiGuguel.ini: %s', [Esc(E.Message)]) + '</p>');
      Exit;
    end;
    on E: EStreamError do
    begin
      Responder(AResponse, 500, '<p class="aviso">' + TrF('No se pudo guardar MiGuguel.ini: %s', [Esc(E.Message)]) + '</p>');
      Exit;
    end;
  end;
  if Length(LCambiadas) = 0 then
  begin
    Responder(AResponse, 200, '<p>' + Tr('No hay cambios: MiGuguel.ini queda como estaba.') + '</p><p><a href="/asistente">' +
      Tr('← Volver') + '</a></p>');
    Exit;
  end;
  LCuerpo := '<p class="ok">' + TrF('Guardado en MiGuguel.ini: %s.', ['<code>' + string.Join('</code>, <code>', LCambiadas) +
    '</code>']) + '</p><h2>' + Tr('Qué falta') + '</h2><ol><li><strong>' + Tr('Cierra MiGuguel y vuelve a abrirlo.') + '</strong> ' +
    Tr('Hasta entonces sigue como estaba.') + '</li>';
  if MatchText('SemanticaActiva', LCambiadas) or MatchText('OllamaModelo', LCambiadas) or MatchText('ResumenesActivos', LCambiadas) or
    MatchText('EntidadesActivas', LCambiadas) or MatchText('HallazgosAlIndexar', LCambiadas) then
    LCuerpo := LCuerpo + '<li>' + Tr('En <a href="/trabajos">Trabajos</a>, reindexa los proyectos que quieras. Cada trabajo tiene además ' +
      'sus propias casillas de vectores y resúmenes. Empieza por uno pequeño para ver cuánto tarda.') + '</li>';
  if MatchText('EncargosTrabajos', LCambiadas) then
    LCuerpo := LCuerpo + '<li>' + Tr('Si no lo has hecho, pon los hooks: en <a href="/trabajos">Trabajos</a>, «Registrar agentes». Sin ' +
      'ellos no llega nada.') + '</li>';
  if TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
    LCuerpo := LCuerpo + '<li>' + Tr('Pide algo pequeño a tu agente y mira si sale en <a href="/encargos">Encargos</a> y en <a ' +
      'href="/atencion">Atención</a>.') + '</li>';
  LCuerpo := LCuerpo + '</ol><p>' + Tr('Para deshacerlo, cierra MiGuguel y copia <code>MiGuguel.ini.bak</code> ' +
    'sobre <code>MiGuguel.ini</code>.') + '</p>';
  Responder(AResponse, 200, '<div class="asistente">' + LCuerpo + '</div>');
end;

end.
