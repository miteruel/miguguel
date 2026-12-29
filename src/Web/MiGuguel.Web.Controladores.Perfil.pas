// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Perfil;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /perfil: tiempos y número de llamadas de las rutinas medidas (indexación, análisis de código, IA) y
  /// el historial de tareas largas con su duración. POST /perfil/reiniciar pone a cero ambos.
  /// </summary>
  TControladorPerfil = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Reiniciar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /perfil/exportar?trabajo=N: rutinas, tareas y bloqueo en JSON (N opcional, filtra las tareas).</summary>
    class procedure Exportar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /perfil/informe: resumen del rendimiento en Markdown, listo para pegar en un issue.</summary>
    class procedure Informe(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /ollama/probar: comprueba que Ollama responde para embeddings y para chat, y cuánto tarda.</summary>
    class procedure ProbarOllama(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

/// <summary>
/// Gráfico SVG de líneas con la duración (ms) de cada ejecución, de la más antigua a la más reciente. Con menos de
/// dos valores devuelve solo el texto «Aún no hay suficientes ejecuciones». ANombre se escapa; los números van con
/// formato invariante (punto decimal).
/// </summary>
function GraficoEvolucionSvg(const ANombre: string; const AValores: TArray<Double>): string;

implementation

uses
  MiGuguel.Semantica.Prompts,
  System.Diagnostics,
  System.IOUtils,
  System.JSON,
  System.SysUtils,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Semantica.OllamaChat,
  MiGuguel.Datos.Bloqueos,
  MiGuguel.Datos.CentinelaSql,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.TareasPerfil,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Web.Parametros,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.PerfilAnomalias,
  MiGuguel.Web.Plantillas;

const
  LimiteRutinas = 200;
  LimiteTareas = 200;
  LimiteEvolucion = 30;
  NombreEvolucionPorDefecto = 'indexar.archivos';

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function Milisegundos(AValor: Double): string;
begin
  Result := FormatFloat('0.0', AValor);
end;

/// <summary>Las medidas con datos raros de esta sesión, comparadas con la anterior.</summary>
function AnomaliasActuales: TArray<TAnomaliaPerfil>;
begin
  Result := TPerfilAnomalias.Detectar(TPerfil.Estadisticas,
    TPerfil.SesionGuardada(TPath.Combine(TAplicacion.RutaBase, 'datos\perfil-anterior.json')));
end;

function EsRara(const AAnomalias: TArray<TAnomaliaPerfil>; const AClave: string): Boolean;
var
  LAnomalia: TAnomaliaPerfil;
begin
  for LAnomalia in AAnomalias do
    if LAnomalia.Clave = AClave then
      Exit(True);
  Result := False;
end;

function TablaRutinas: string;
var
  LEstadisticas: TArray<TEstadisticaPerfil>;
  LEstadistica: TEstadisticaPerfil;
  LFilas, LClase: string;
  LRaras: TArray<TAnomaliaPerfil>;
  I: Integer;
begin
  LEstadisticas := TPerfil.Estadisticas;
  if Length(LEstadisticas) = 0 then
    Exit('<p class="resumen">' + Tr('Todavía no se ha medido nada desde el último arranque.') + '</p>');
  LRaras := AnomaliasActuales;
  LFilas := '';
  for I := 0 to Integer(Length(LEstadisticas)) - 1 do
  begin
    if I >= LimiteRutinas then
      Break;
    LEstadistica := LEstadisticas[I];
    if EsRara(LRaras, LEstadistica.Clave) then
      LClase := ' class="rara" title="' + Esc(Tr('Datos raros: mira la sección de arriba')) + '"'
    else
      LClase := '';
    LFilas := LFilas + '<tr' + LClase + '><td><code>' + Esc(LEstadistica.Clave) + '</code></td><td>' +
      IntToStr(LEstadistica.Llamadas) + '</td><td>' + Milisegundos(LEstadistica.TotalMs) + '</td><td>' +
      Milisegundos(LEstadistica.MediaMs) + '</td><td>' + Milisegundos(LEstadistica.MaximoMs) + '</td><td>' +
      Milisegundos(LEstadistica.UltimaMs) + '</td></tr>';
  end;
  Result := '<table class="perfil"><thead><tr><th>' + Tr('Rutina') + '</th><th>' + Tr('Llamadas') + '</th><th>' +
    Tr('Total (ms)') + '</th><th>' + Tr('Media (ms)') + '</th><th>' + Tr('Máximo (ms)') + '</th><th>' + Tr('Última (ms)') +
    '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
end;

function TablaTareas(ATrabajoId: Integer): string;
var
  LTareas: TArray<TTareaRegistrada>;
  LTarea: TTareaRegistrada;
  LFilas, LTrabajo: string;
begin
  LTareas := TTareasPerfil.Listar(LimiteTareas, ATrabajoId);
  if Length(LTareas) = 0 then
    Exit('<p class="resumen">' + Tr('Ninguna tarea registrada todavía.') + '</p>');
  LFilas := '';
  for LTarea in LTareas do
  begin
    if LTarea.Trabajo <> '' then
      LTrabajo := Esc(LTarea.Trabajo)
    else
      LTrabajo := '<span class="resumen">—</span>';
    LFilas := LFilas + '<tr><td><code>' + Esc(LTarea.Nombre) + '</code></td><td>' + LTrabajo + '</td><td>' +
      Esc(LTarea.Inicio) + '</td><td>' + Milisegundos(LTarea.DuracionMs) + '</td></tr>';
  end;
  Result := '<table class="perfil"><thead><tr><th>' + Tr('Tarea') + '</th><th>' + Tr('Trabajo') + '</th><th>' +
    Tr('Inicio') + '</th><th>' + Tr('Duración (ms)') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
end;

function MediaMs(ATotal: Double; AVeces: Int64): Double;
begin
  if AVeces > 0 then
    Result := ATotal / AVeces
  else
    Result := 0;
end;

/// <summary>Cifras del cerrojo de la base: esperas y retenciones, lo que pasa ahora y los casos lentos.</summary>
function SeccionBloqueos: string;
var
  LResumen: TResumenBloqueos;
  LEventos: TArray<TEventoBloqueo>;
  LEvento: TEventoBloqueo;
  LFilas, LAhora: string;
  LTrabajos: Integer;
begin
  LResumen := TBloqueos.Resumen;
  LEventos := TBloqueos.Eventos(50);

  if LResumen.EnEsperaAhora = 0 then
    LAhora := Tr('Ningún hilo espera el cerrojo.')
  else
    LAhora := TrF('%d hilo(s) esperando; el que más lleva espera %s ms (%s).', [LResumen.EnEsperaAhora,
      Milisegundos(LResumen.EsperaMasLargaAhoraMs), Esc(LResumen.EtiquetaEsperaAhora)]);
  if LResumen.PoseedorEtiqueta = '' then
    LAhora := LAhora + ' ' + Tr('Nadie lo retiene.')
  else
    LAhora := LAhora + ' ' + TrF('Lo retiene %s desde hace %s ms.', ['<code>' + Esc(LResumen.PoseedorEtiqueta) + '</code>',
      Milisegundos(LResumen.PoseedorRetenidoMs)]);

  if TAplicacion.Gestor <> nil then
    LTrabajos := TAplicacion.Gestor.Carga
  else
    LTrabajos := 0;

  LFilas := '';
  for LEvento in LEventos do
    LFilas := LFilas + '<tr><td>' + FormatDateTime('hh:nn:ss', LEvento.Momento) + '</td><td><code>' +
      Esc(LEvento.Etiqueta) + '</code></td><td>' + Milisegundos(LEvento.EsperaMs) + '</td><td>' +
      Milisegundos(LEvento.RetencionMs) + '</td></tr>';

  Result :=
    '<p class="resumen">' + Tr('La conexión compartida de la base usa un único cerrojo. Una espera larga significa que ' +
    'otro hilo lo tiene demasiado tiempo; una retención larga suele ser una petición o un archivo grande.') + '</p>' +
    '<p><strong>' + Tr('Ahora:') + '</strong> ' + LAhora + '</p>' +
    '<p><strong>' + Tr('Trabajos activos o en cola:') + '</strong> ' + IntToStr(LTrabajos) + '</p>' +
    '<p>' + TrF('<strong>Adquisiciones:</strong> %d. <strong>Espera</strong> media %s ms, máxima %s ms. ' +
    '<strong>Retención</strong> media %s ms, máxima %s ms.', [LResumen.Adquisiciones,
    Milisegundos(MediaMs(LResumen.EsperaTotalMs, LResumen.Adquisiciones)), Milisegundos(LResumen.EsperaMaximaMs),
    Milisegundos(MediaMs(LResumen.RetencionTotalMs, LResumen.Adquisiciones)), Milisegundos(LResumen.RetencionMaximaMs)]) +
    '</p><p>' + TrF('<strong>Esperas de %d ms o más:</strong> %d. <strong>Retenciones de %d ms o más:</strong> %d.',
    [TBloqueos.UmbralMs, LResumen.EsperasLentas, TBloqueos.UmbralMs, LResumen.RetencionesLargas]) + '</p>' +
    '<h3>' + Tr('Casos lentos recientes') + '</h3>' +
    '<table class="perfil"><thead><tr><th>' + Tr('Hora') + '</th><th>' + Tr('Origen') + '</th><th>' + Tr('Espera (ms)') +
    '</th><th>' + Tr('Retención (ms)') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
  if LFilas = '' then
    Result := Result + '<p class="resumen">' + Tr('Ningún caso lento todavía.') + '</p>';
end;

/// <summary>Las últimas sentencias de SQLite que pasaron del umbral del centinela, la más reciente primero.</summary>
function SeccionSqlLento: string;
var
  LConsulta: TConsultaLenta;
  LFilas: string;
begin
  LFilas := '';
  for LConsulta in TCentinelaSql.Ultimas do
    LFilas := LFilas + '<tr><td>' + FormatDateTime('hh:nn:ss', LConsulta.Hora) + '</td><td>' +
      Milisegundos(LConsulta.Ms) + '</td><td>' + IntToStr(LConsulta.Hilo) + '</td><td><code>' + Esc(LConsulta.Sql) +
      '</code></td></tr>';
  Result := '<p class="resumen">' + TrF('Cada sentencia que tarda %d ms o más, en cualquier conexión. El texto es el de ' +
    'la sentencia, con los «?» y sin los valores. Para ver por qué tarda, %s con esa sentencia. En esta sesión: %d.',
    [TCentinelaSql.UmbralMs, '<code>EXPLAIN QUERY PLAN</code>', TCentinelaSql.Total]) + '</p>';
  if LFilas = '' then
    Result := Result + '<p class="resumen">' + Tr('Ninguna todavía.') + '</p>'
  else
    Result := Result + '<table class="perfil"><thead><tr><th>' + Tr('Hora') + '</th><th>ms</th><th>' + Tr('Hilo') +
      '</th><th>' + Tr('Sentencia') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
end;

/// <summary>Los diez archivos que más han tardado en analizarse en esta sesión.</summary>
function TablaArchivosLentos: string;
var
  LArchivos: TArray<TArchivoLento>;
  LArchivo: TArchivoLento;
  LFilas: string;
begin
  LArchivos := TPerfil.ArchivosLentos;
  if Length(LArchivos) = 0 then
    Exit('<p class="resumen">' + Tr('Todavía no se ha analizado ningún archivo en esta sesión.') + '</p>');
  LFilas := '';
  for LArchivo in LArchivos do
    LFilas := LFilas + '<tr><td><code>' + Esc(LArchivo.Ruta) + '</code></td><td>' +
      Milisegundos(LArchivo.Milisegundos) + '</td></tr>';
  Result := '<table class="perfil"><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Tiempo (ms)') +
    '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
end;

/// <summary>Las rutinas más costosas de la sesión anterior (la que quedó guardada al reiniciar).</summary>
function SeccionSesionAnterior: string;
var
  LSesion: TArray<TEstadisticaPerfil>;
  LEstadistica: TEstadisticaPerfil;
  LFilas: string;
  I: Integer;
begin
  LSesion := TPerfil.SesionGuardada(TPath.Combine(TAplicacion.RutaBase, 'datos\perfil-anterior.json'));
  if Length(LSesion) = 0 then
    Exit('<p class="resumen">' + Tr('No hay sesión anterior guardada.') + '</p>');
  LFilas := '';
  for I := 0 to Integer(Length(LSesion)) - 1 do
  begin
    if I >= 15 then
      Break;
    LEstadistica := LSesion[I];
    LFilas := LFilas + '<tr><td><code>' + Esc(LEstadistica.Clave) + '</code></td><td>' +
      IntToStr(LEstadistica.Llamadas) + '</td><td>' + Milisegundos(LEstadistica.TotalMs) + '</td><td>' +
      Milisegundos(LEstadistica.MaximoMs) + '</td></tr>';
  end;
  Result := '<p class="resumen">' +
    Tr('Sesión anterior, guardada al reiniciar o cada 5 minutos. Compara con las rutinas de arriba.') + '</p>' +
    '<table class="perfil"><thead><tr><th>' + Tr('Rutina') + '</th><th>' + Tr('Llamadas') + '</th><th>' + Tr('Total (ms)') +
    '</th><th>' + Tr('Máximo (ms)') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
end;

function SeccionAnomalias: string;
var
  LAnomalias: TArray<TAnomaliaPerfil>;
  LAnomalia: TAnomaliaPerfil;
  LItems: string;
begin
  LAnomalias := AnomaliasActuales;
  if Length(LAnomalias) = 0 then
    Exit('<p class="resumen">' + Tr('Nada raro: ninguna medida se sale de lo normal (llamadas de más de un minuto, rutas ' +
      'web de más de un segundo de media, picos y empeoramientos respecto a la sesión anterior).') + '</p>');
  LItems := '';
  for LAnomalia in LAnomalias do
    LItems := LItems + '<li><code>' + Esc(LAnomalia.Clave) + '</code>: ' + Esc(LAnomalia.Motivo) + '</li>';
  Result := '<p class="resumen">' + Tr('Medidas que se salen de lo normal. Se marcan también en la tabla de rutinas.') +
    '</p><ul>' + LItems + '</ul>';
end;

/// <summary>Texto si la condición se cumple, otro si no (el lenguaje no tiene operador ternario).</summary>
function Ternario(ACondicion: Boolean; const ASi, ANo: string): string;
begin
  if ACondicion then
    Result := ASi
  else
    Result := ANo;
end;

/// <summary>Sufijo de consulta con el trabajo elegido, para los enlaces de la página.</summary>
function IfThenTrabajo(ATrabajoId: Integer): string;
begin
  if ATrabajoId > 0 then
    Result := '?trabajo=' + IntToStr(ATrabajoId)
  else
    Result := '';
end;

function GraficoEvolucionSvg(const ANombre: string; const AValores: TArray<Double>): string;
const
  AnchoSvg = 640;
  AltoSvg = 240;
  MargenIzquierdo = 56;
  MargenDerecho = 16;
  MargenSuperior = 16;
  MargenInferior = 36;
var
  LFormato: TFormatSettings;
  LMaximo, LX, LY, LAreaAncho, LAreaAlto: Double;
  LPuntos, LCirculos, LNombre: string;
  I, LTotal: Integer;
begin
  LTotal := Integer(Length(AValores));
  if LTotal < 2 then
    Exit('<p class="resumen">' + Tr('Aún no hay suficientes ejecuciones.') + '</p>');

  LFormato := TFormatSettings.Invariant;
  LMaximo := AValores[0];
  for I := 1 to LTotal - 1 do
    if AValores[I] > LMaximo then
      LMaximo := AValores[I];
  if LMaximo <= 0 then
    LMaximo := 1;

  LAreaAncho := AnchoSvg - MargenIzquierdo - MargenDerecho;
  LAreaAlto := AltoSvg - MargenSuperior - MargenInferior;
  LPuntos := '';
  LCirculos := '';
  for I := 0 to LTotal - 1 do
  begin
    LX := MargenIzquierdo + LAreaAncho * I / (LTotal - 1);
    LY := MargenSuperior + LAreaAlto * (1 - AValores[I] / LMaximo);
    LPuntos := LPuntos + FormatFloat('0.0', LX, LFormato) + ',' + FormatFloat('0.0', LY, LFormato) + ' ';
    LCirculos := LCirculos + '<circle cx="' + FormatFloat('0.0', LX, LFormato) + '" cy="' +
      FormatFloat('0.0', LY, LFormato) + '" r="3.5" style="fill:var(--acento)"><title>' +
      FormatFloat('0.0', AValores[I], LFormato) + ' ms</title></circle>';
  end;

  LNombre := Esc(ANombre);
  Result := '<svg class="grafico-evolucion" viewBox="0 0 640 240" role="img" aria-label="' +
    TrF('Evolución de la duración de %s', [LNombre]) + '" style="width:100%;max-width:640px;height:auto">' +
    '<line x1="56" y1="16" x2="624" y2="16" style="stroke:var(--borde)"/>' +
    '<line x1="56" y1="204" x2="624" y2="204" style="stroke:var(--secundario)"/>' +
    '<text x="50" y="20" text-anchor="end" style="fill:var(--secundario);font-size:12px">' +
    FormatFloat('0', LMaximo, LFormato) + ' ms</text>' +
    '<text x="50" y="208" text-anchor="end" style="fill:var(--secundario);font-size:12px">0</text>' +
    '<text x="56" y="228" style="fill:var(--secundario);font-size:12px">' + Tr('Más antigua') + '</text>' +
    '<text x="624" y="228" text-anchor="end" style="fill:var(--secundario);font-size:12px">' + Tr('Más reciente') +
    '</text>' +
    '<polyline points="' + Trim(LPuntos) + '" fill="none" stroke-width="2" style="stroke:var(--acento)"/>' +
    LCirculos + '</svg>';
end;

/// <summary>Indica si ANombre está en la lista de nombres registrados.</summary>
function NombreRegistrado(const ANombres: TArray<string>; const ANombre: string): Boolean;
var
  LNombre: string;
begin
  Result := False;
  for LNombre in ANombres do
    if LNombre = ANombre then
      Exit(True);
end;

/// <summary>
/// Evolución de la duración de una tarea: selector con las tareas de la tabla y gráfico de sus últimas ejecuciones.
/// Una tarea pedida que no esté en la tabla vuelve a la tarea por defecto.
/// </summary>
function SeccionEvolucion(const ATareaElegida: string): string;
var
  LNombres: TArray<string>;
  LNombre, LNombreTabla: string;
begin
  LNombres := TTareasPerfil.NombresRegistrados;
  if Length(LNombres) = 0 then
    Exit(GraficoEvolucionSvg(NombreEvolucionPorDefecto, nil));

  if NombreRegistrado(LNombres, ATareaElegida) then
    LNombre := ATareaElegida
  else
    LNombre := NombreEvolucionPorDefecto;

  Result := '<form method="get" action="/perfil" class="ambito"><label>' + Tr('Tarea:') + ' <select name="tarea">';
  for LNombreTabla in LNombres do
    Result := Result + '<option value="' + Esc(LNombreTabla) + '"' + Ternario(LNombreTabla = LNombre, ' selected', '') +
      '>' + Esc(LNombreTabla) + '</option>';
  Result := Result + '</select></label> <button type="submit">' + Tr('Ver') + '</button></form>' +
    '<p class="resumen">' + TrF('Duración de las últimas %d ejecuciones de %s.', [LimiteEvolucion,
    '<code>' + Esc(LNombre) + '</code>']) + '</p>' +
    GraficoEvolucionSvg(LNombre, TTareasPerfil.DuracionesRecientes(LNombre, LimiteEvolucion));
end;

/// <summary>Selector de trabajo para filtrar las tareas. El trabajo elegido aparece seleccionado.</summary>
function SelectorTrabajo(ATrabajoId: Integer): string;
var
  LTrabajo: TTrabajo;
  LSeleccion: string;
begin
  Result := '<form method="get" action="/perfil" class="ambito"><label>' + Tr('Tareas del trabajo:') +
    ' <select name="trabajo"><option value="">' + Tr('Todos') + '</option>';
  for LTrabajo in TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, False) do
  begin
    if LTrabajo.Id = ATrabajoId then
      LSeleccion := ' selected'
    else
      LSeleccion := '';
    Result := Result + '<option value="' + IntToStr(LTrabajo.Id) + '"' + LSeleccion + '>' + Esc(LTrabajo.Nombre) + '</option>';
  end;
  Result := Result + '</select></label> <button type="submit">' + Tr('Ver') + '</button></form>';
end;

class procedure TControladorPerfil.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCuerpo: string;
  LTrabajo: Integer;
begin
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LCuerpo :=
    '<p class="resumen">' + Tr('Tiempos medidos desde el último arranque o desde el último reinicio. «Llamadas» cuenta ' +
    'las veces que se ejecutó la rutina y «Total» suma todas. Las tareas largas (indexación por fases, zombis, ' +
    'análisis cruzados) quedan en el historial con su trabajo y su duración.') + '</p>' +
    '<h2>' + Tr('Datos raros') + '</h2>' + SeccionAnomalias +
    '<h2>' + Tr('Rutinas') + '</h2>' + TablaRutinas +
    '<h2>' + Tr('Archivos más lentos al analizar') + '</h2>' + TablaArchivosLentos +
    '<h2>' + Tr('Sesión anterior') + '</h2>' + SeccionSesionAnterior +
    '<h2>' + Tr('Tareas recientes') + '</h2>' + SelectorTrabajo(LTrabajo) + TablaTareas(LTrabajo) +
    '<h2>' + Tr('Evolución') + '</h2>' + SeccionEvolucion(ParametroConsulta(ARequest, 'tarea')) +
    '<p><a href="/perfil/exportar' + IfThenTrabajo(LTrabajo) + '">' + Tr('Exportar en JSON') + '</a> · ' +
    '<a href="/perfil/informe">' + Tr('Informe en Markdown') + '</a> · <a href="/ollama/probar">' + Tr('Probar Ollama') +
    '</a></p>' +
    '<h2>' + Tr('Bloqueo de la base') + '</h2>' + SeccionBloqueos +
    '<h2>' + Tr('SQL lento') + '</h2>' + SeccionSqlLento +
    '<form method="post" action="/perfil/reiniciar"><button type="submit">' + Tr('Reiniciar contadores e historial') +
    '</button></form>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(Tr('Perfil de ejecución')))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

class procedure TControladorPerfil.Exportar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
  LRaiz, LObjeto, LBloqueo: TJSONObject;
  LRutinas, LTareasJson: TJSONArray;
  LEstadistica: TEstadisticaPerfil;
  LTarea: TTareaRegistrada;
  LResumen: TResumenBloqueos;
begin
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LRaiz := TJSONObject.Create;
  try
    LRutinas := TJSONArray.Create;
    for LEstadistica in TPerfil.Estadisticas do
    begin
      LObjeto := TJSONObject.Create;
      LObjeto.AddPair('clave', LEstadistica.Clave);
      LObjeto.AddPair('llamadas', TJSONNumber.Create(Double(LEstadistica.Llamadas)));
      LObjeto.AddPair('total_ms', TJSONNumber.Create(LEstadistica.TotalMs));
      LObjeto.AddPair('media_ms', TJSONNumber.Create(LEstadistica.MediaMs));
      LObjeto.AddPair('maximo_ms', TJSONNumber.Create(LEstadistica.MaximoMs));
      LObjeto.AddPair('ultima_ms', TJSONNumber.Create(LEstadistica.UltimaMs));
      LRutinas.AddElement(LObjeto);
    end;
    LRaiz.AddPair('rutinas', LRutinas);

    LTareasJson := TJSONArray.Create;
    for LTarea in TTareasPerfil.Listar(LimiteTareas, LTrabajo) do
    begin
      LObjeto := TJSONObject.Create;
      LObjeto.AddPair('inicio', LTarea.Inicio);
      LObjeto.AddPair('nombre', LTarea.Nombre);
      LObjeto.AddPair('trabajo', LTarea.Trabajo);
      LObjeto.AddPair('duracion_ms', TJSONNumber.Create(LTarea.DuracionMs));
      LTareasJson.AddElement(LObjeto);
    end;
    LRaiz.AddPair('tareas', LTareasJson);

    LResumen := TBloqueos.Resumen;
    LBloqueo := TJSONObject.Create;
    LBloqueo.AddPair('adquisiciones', TJSONNumber.Create(Double(LResumen.Adquisiciones)));
    LBloqueo.AddPair('espera_maxima_ms', TJSONNumber.Create(LResumen.EsperaMaximaMs));
    LBloqueo.AddPair('retencion_maxima_ms', TJSONNumber.Create(LResumen.RetencionMaximaMs));
    LBloqueo.AddPair('esperas_lentas', TJSONNumber.Create(Double(LResumen.EsperasLentas)));
    LBloqueo.AddPair('retenciones_largas', TJSONNumber.Create(Double(LResumen.RetencionesLargas)));
    LRaiz.AddPair('bloqueo', LBloqueo);
    LRaiz.AddPair('trazado_activo', TJSONBool.Create(TBloqueos.Activo));

    AResponse.StatusCode := 200;
    AResponse.ContentType := 'application/json; charset=utf-8';
    AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="perfil.json"');
    AResponse.Content := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class procedure TControladorPerfil.Informe(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTexto: TStringBuilder;
  LEstadisticas, LAnterior: TArray<TEstadisticaPerfil>;
  LEstadistica: TEstadisticaPerfil;
  LTareas: TArray<TTareaRegistrada>;
  LTarea: TTareaRegistrada;
  LResumen: TResumenBloqueos;
  LAnomalia: TAnomaliaPerfil;
  I: Integer;
begin
  LTexto := TStringBuilder.Create;
  try
    LResumen := TBloqueos.Resumen;
    // El informe va en el idioma de la interfaz: es para pegarlo en un issue y lo lee una persona.
    LTexto.AppendLine('# ' + Tr('Rendimiento de MiGuguel'));
    LTexto.AppendLine;
    LTexto.AppendLine(Ternario(TBloqueos.Activo, TrF('Generado: %s. Trazado activo.',
      [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now)]), TrF('Generado: %s. Trazado desactivado.',
      [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now)])));
    LTexto.AppendLine;
    LTexto.AppendLine('## ' + Tr('Datos raros'));
    LTexto.AppendLine;
    if Length(AnomaliasActuales) = 0 then
      LTexto.AppendLine(Tr('Nada raro.'))
    else
      for LAnomalia in AnomaliasActuales do
        LTexto.AppendLine('- `' + LAnomalia.Clave + '`: ' + LAnomalia.Motivo);
    LTexto.AppendLine;
    LTexto.AppendLine('## ' + Tr('Cerrojo de la base'));
    LTexto.AppendLine;
    LTexto.AppendLine('- ' + TrF('Adquisiciones: %d', [LResumen.Adquisiciones]));
    LTexto.AppendLine('- ' + TrF('Retención máxima: %.1f ms', [LResumen.RetencionMaximaMs]));
    LTexto.AppendLine('- ' + TrF('Esperas de %d ms o más: %d', [TBloqueos.UmbralMs, LResumen.EsperasLentas]));
    LTexto.AppendLine('- ' + TrF('Retenciones de %d ms o más: %d', [TBloqueos.UmbralMs, LResumen.RetencionesLargas]));
    LTexto.AppendLine;

    LEstadisticas := TPerfil.Estadisticas;
    LTexto.AppendLine('## ' + Tr('Rutinas más costosas (tiempo total)'));
    LTexto.AppendLine;
    LTexto.AppendLine('| ' + Tr('Rutina') + ' | ' + Tr('Llamadas') + ' | ' + Tr('Total (ms)') + ' | ' + Tr('Media (ms)') +
      ' | ' + Tr('Máximo (ms)') + ' |');
    LTexto.AppendLine('|---|---:|---:|---:|---:|');
    for I := 0 to Integer(Length(LEstadisticas)) - 1 do
    begin
      if I >= 15 then
        Break;
      LEstadistica := LEstadisticas[I];
      LTexto.AppendLine(Format('| `%s` | %d | %.1f | %.1f | %.1f |', [LEstadistica.Clave, LEstadistica.Llamadas,
        LEstadistica.TotalMs, LEstadistica.MediaMs, LEstadistica.MaximoMs]));
    end;
    LTexto.AppendLine;

    LAnterior := TPerfil.SesionGuardada(TPath.Combine(TAplicacion.RutaBase, 'datos\perfil-anterior.json'));
    if Length(LAnterior) > 0 then
    begin
      LTexto.AppendLine('## ' + Tr('Sesión anterior (rutinas más costosas)'));
      LTexto.AppendLine;
      LTexto.AppendLine('| ' + Tr('Rutina') + ' | ' + Tr('Llamadas') + ' | ' + Tr('Total (ms)') + ' | ' + Tr('Máximo (ms)') +
        ' |');
      LTexto.AppendLine('|---|---:|---:|---:|');
      for I := 0 to Integer(Length(LAnterior)) - 1 do
      begin
        if I >= 10 then
          Break;
        LEstadistica := LAnterior[I];
        LTexto.AppendLine(Format('| `%s` | %d | %.1f | %.1f |', [LEstadistica.Clave, LEstadistica.Llamadas,
          LEstadistica.TotalMs, LEstadistica.MaximoMs]));
      end;
      LTexto.AppendLine;
    end;

    LTareas := TTareasPerfil.Listar(20);
    LTexto.AppendLine('## ' + Tr('Tareas recientes'));
    LTexto.AppendLine;
    for LTarea in LTareas do
    begin
      if LTarea.Trabajo <> '' then
        LTexto.AppendLine(Format('- %s `%s` [%s]: %.1f ms', [LTarea.Inicio, LTarea.Nombre, LTarea.Trabajo,
          LTarea.DuracionMs]))
      else
        LTexto.AppendLine(Format('- %s `%s`: %.1f ms', [LTarea.Inicio, LTarea.Nombre, LTarea.DuracionMs]));
    end;

    AResponse.StatusCode := 200;
    AResponse.ContentType := 'text/markdown; charset=utf-8';
    AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="rendimiento.md"');
    AResponse.Content := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

/// <summary>Línea del resultado de una prueba de Ollama: tiempo si fue bien, o el mensaje del error.</summary>
function ResultadoPrueba(const AEtiqueta: string; AInicio: TStopwatch; const AMensaje: string; AError: Boolean): string;
begin
  if AError then
    Result := '<p class="aviso"><strong>' + Esc(AEtiqueta) + ':</strong> ' + Esc(AMensaje) + '</p>'
  else
    Result := '<p class="resumen"><strong>' + Esc(AEtiqueta) + ':</strong> ' + TrF('%s en %s ms', [AMensaje,
      FormatFloat('0', AInicio.Elapsed.TotalMilliseconds)]) + '</p>';
end;

class procedure TControladorPerfil.ProbarOllama(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LConfig: TConfiguracion;
  LEmbeddings: TProveedorOllama;
  LChat: TProveedorOllamaChat;
  LVectores: TArray<TArray<Single>>;
  LCronometro: TStopwatch;
  LCuerpo: string;
begin
  LConfig := TAplicacion.Configuracion;
  LCuerpo := '<p class="resumen">' + Tr('Pide una respuesta corta a cada modelo configurado. Si falla, el mensaje dice ' +
    'por qué (servidor apagado, modelo no descargado, tiempo agotado).') + '</p>' +
    '<p>' + TrF('Servidor: %s', ['<code>' + Esc(LConfig.OllamaUrl) + '</code>']) + '</p>';

  LEmbeddings := TProveedorOllama.Create(LConfig.OllamaUrl, LConfig.OllamaModelo, True);
  try
    LCronometro := TStopwatch.StartNew;
    try
      LVectores := LEmbeddings.GenerarEmbeddings(['prueba']);
      LCuerpo := LCuerpo + ResultadoPrueba('Embeddings (' + LConfig.OllamaModelo + ')', LCronometro,
        TrF('correcto, dimensión %d', [Length(LVectores[0])]), False);
    except
      on E: Exception do
        LCuerpo := LCuerpo + ResultadoPrueba('Embeddings (' + LConfig.OllamaModelo + ')', LCronometro, E.Message, True);
    end;
  finally
    LEmbeddings.Free;
  end;

  LChat := TProveedorOllamaChat.Create(LConfig.OllamaUrl, LConfig.OllamaModeloChat, True,
    LConfig.OllamaTiempoChatSegundos * 1000, LConfig.OllamaContextoChat);
  try
    LCronometro := TStopwatch.StartNew;
    try
      LChat.Responder(TCatalogoPrompts.Texto(TCatalogoPrompts.PruebaChat), 'Di OK.');
      LCuerpo := LCuerpo + ResultadoPrueba('Chat (' + LConfig.OllamaModeloChat + ')', LCronometro, Tr('correcto'), False);
    except
      on E: Exception do
        LCuerpo := LCuerpo + ResultadoPrueba('Chat (' + LConfig.OllamaModeloChat + ')', LCronometro, E.Message, True);
    end;
  finally
    LChat.Free;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(Tr('Prueba de Ollama')))
    .Replace('<!--CONTENIDO-->', LCuerpo + '<p><a href="/perfil">' + Tr('Volver a /perfil') + '</a></p>');
end;

class procedure TControladorPerfil.Reiniciar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  TPerfil.Reiniciar;
  TTareasPerfil.Vaciar;
  TBloqueos.Reiniciar;
  AResponse.StatusCode := 303;
  AResponse.SetCustomHeader('Location', '/perfil');
end;

end.
