// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Hallazgos;

// Página /hallazgos: el índice de hallazgos por unidad. Resume cuántos tiene cada unidad, lista los que hay que mirar con
// su cita literal y deja marcarlos (confirmado, falso positivo, arreglado). Presenta todo como pistas, no como veredictos.
// El análisis con modelo se lanza aquí con un botón que pide confirmar (gasta modelo) o con la herramienta MCP analizar_hallazgos.

interface

uses
  Web.HTTPApp;

type
  TControladorHallazgos = class sealed
  public
    /// <summary>GET /hallazgos?trabajo=ID&amp;unidad=&amp;severidad=&amp;estado=&amp;familia=&amp;vigentes=1&amp;aviso=</summary>
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /hallazgos/marcar: trabajo, id, estado y nota. Redirige a la página con un aviso fijo.</summary>
    class procedure Marcar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /hallazgos/analizar: pone al día los hallazgos estáticos del trabajo (sin modelo).</summary>
    class procedure Analizar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /hallazgos/modelo: lanza en segundo plano el análisis con modelo (pide confirmar en el navegador).</summary>
    class procedure AnalizarConModelo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /hallazgos/parar: pide parar el análisis con modelo en curso; conserva lo guardado.</summary>
    class procedure PararModelo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /hallazgos/reanalizar: olvida lo analizado con modelo en el trabajo y lo lanza otra vez desde el principio.</summary>
    class procedure Reanalizar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// POST /hallazgos/clasificar: lanza en segundo plano la clasificación por tipo (modelo de decisión) de los hallazgos vigentes
    /// que no la tienen. Pide confirmar en el navegador.
    /// </summary>
    class procedure Clasificar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// POST /hallazgos/tipo: descarta un tipo de hallazgo (sus pendientes pasan a falso positivo, y los que se detecten después
    /// también) o lo restaura. Campos: trabajo, tipo y accion (descartar | restaurar).
    /// </summary>
    class procedure MarcarTipo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// POST /hallazgos/sarif: importa un informe SARIF de la carpeta de entrega (TImportadorSarif.Carpeta) como hallazgos
    /// del trabajo. Campos: trabajo, archivo (solo el nombre) y nivel (error, warning o note).
    /// </summary>
    class procedure ImportarSarif(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.IOUtils,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.FalsosPositivos,
  MiGuguel.Busqueda.HallazgosEstaticos,
  MiGuguel.Busqueda.Sarif,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.TipologiaHallazgos,
  MiGuguel.Semantica.ClasificadorHallazgos,
  MiGuguel.Semantica.HallazgosIA,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MaxUnidadesResumen = 40;
  /// <summary>Hallazgos por página en /hallazgos.</summary>
  MaxPorPagina = 200;
  /// <summary>Hallazgos que clasifica como mucho una pasada lanzada desde la página.</summary>
  MaxClasificarPorPasada = 200;
  Estados: array[0..3] of string = ('pendiente', 'confirmado', 'falso_positivo', 'arreglado');

/// <summary>Texto fijo para cada código de aviso de la query: nunca se muestra texto libre del cliente.</summary>
function TextoAviso(const ACodigo: string): string;
begin
  if ACodigo = 'marcado' then
    Result := Tr('Hallazgo marcado. Mientras el código no cambie, un reanálisis no lo devuelve a pendiente.')
  else if ACodigo = 'estado' then
    Result := Tr('No se pudo marcar: el estado o el hallazgo no son válidos.')
  else if ACodigo = 'estatico_lanzado' then
    Result := Tr('Detectores estáticos lanzados en segundo plano. La página muestra el avance y se actualiza sola según el ' +
      'selector de arriba.')
  else if ACodigo = 'estatico_ocupado' then
    Result := Tr('Ya hay un análisis de detectores estáticos en marcha. Espera a que termine o pulsa «Parar».')
  else if ACodigo = 'estatico_no' then
    Result := Tr('No hay ningún trabajo que analizar.')
  else if ACodigo = 'modelo' then
    Result := Tr('Análisis con modelo lanzado en segundo plano. Esta página no se refresca sola: usa «Actualizar» para ver el ' +
      'avance.')
  else if ACodigo = 'modelo_no' then
    Result := Tr('No se pudo lanzar el análisis con modelo: comprueba que la búsqueda semántica y un modelo de chat estén ' +
      'configurados y que no haya ya otro análisis en marcha.')
  else if ACodigo = 'reanalizando' then
    Result := TrF('Se olvidó lo analizado con modelo y se lanzó de nuevo en segundo plano. Revisa hasta %d unidades por ' +
      'pasada: repite «Analizar con modelo» para seguir con el resto. Los hallazgos ya anotados y su triaje se conservan.',
      [TAplicacion.Configuracion.HallazgosIAMaxUnidades])
  else if ACodigo = 'parado' then
    Result := Tr('Parada pedida: los análisis en marcha (estáticos, con modelo y la clasificación) terminan la unidad en curso ' +
      'y conservan lo guardado.')
  else if ACodigo = 'clasificando' then
    Result := Tr('Clasificación por tipo lanzada en segundo plano. Esta página no se refresca sola: usa «Actualizar» para ver ' +
      'el avance.')
  else if ACodigo = 'clasificar_no' then
    Result := Tr('No se pudo lanzar la clasificación por tipo: hace falta SemanticaActiva=1 y DecisionActiva=1, que haya ' +
      'hallazgos sin clasificar y que no haya ya otra clasificación en marcha.')
  else if ACodigo = 'tipo_descartado' then
    Result := Tr('Tipo descartado: sus hallazgos pendientes son falsos positivos, y los que se detecten después también. ' +
      'Para deshacerlo, usa «Restaurar».')
  else if ACodigo = 'tipo_restaurado' then
    Result := Tr('Tipo restaurado: vuelven a pendiente los hallazgos que el descarte marcó. Los que marcaste a mano no cambian.')
  else if ACodigo = 'tipo_no' then
    Result := Tr('No se pudo cambiar el tipo: el nombre no es válido.')
  else if ACodigo = 'sarif_ok' then
    Result := Tr('Informe SARIF importado: sus hallazgos van en la familia de su herramienta (elígela en «Origen» para verlos ' +
      'aparte). Los que ya estaban conservan su triaje y los que la herramienta ya no da pasan a no vigentes.')
  else if ACodigo = 'sarif_no' then
    Result := Tr('No se pudo importar: el archivo no está en la carpeta de entrega, pasa del tamaño máximo o no es un ' +
      'informe SARIF.')
  else
    Result := '';
end;

/// <summary>
/// Texto para mostrar un estado, una gravedad o una confianza de un hallazgo. El valor se guarda en la base tal cual (en
/// español) y no se traduce: solo su etiqueta. Un valor que no es de esas listas sale como está.
/// </summary>
function EtiquetaValor(const AValor: string): string;
begin
  if AValor = 'pendiente' then
    Result := Tr('pendiente')
  else if AValor = 'confirmado' then
    Result := Tr('confirmado')
  else if AValor = 'falso_positivo' then
    Result := Tr('falso_positivo')
  else if AValor = 'arreglado' then
    Result := Tr('arreglado')
  else if AValor = 'info' then
    Result := Tr('info')
  else if AValor = 'aviso' then
    Result := Tr('aviso')
  else if AValor = 'grave' then
    Result := Tr('grave')
  else if AValor = 'baja' then
    Result := Tr('baja')
  else if AValor = 'media' then
    Result := Tr('media')
  else if AValor = 'alta' then
    Result := Tr('alta')
  else
    Result := AValor;
end;

function Opciones(const AValores: array of string; const ASeleccionado: string; const ATodas: string): string;
var
  LValor: string;
begin
  Result := '<option value="">' + TPlantillas.Escapar(ATodas) + '</option>';
  for LValor in AValores do
    Result := Result + '<option value="' + LValor + '"' + IfThen(SameText(LValor, ASeleccionado), ' selected', '') + '>' +
      TPlantillas.Escapar(EtiquetaValor(LValor)) + '</option>';
end;

function UrlPagina(ATrabajo: Integer; const AExtra: string): string;
begin
  Result := '/hallazgos?trabajo=' + IntToStr(ATrabajo) + AExtra;
end;

function Selector: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Tr('Elige un trabajo para ver los hallazgos de sus unidades:') + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/hallazgos?trabajo=' + IntToStr(LTrabajo.Id) + '">' +
      TPlantillas.Escapar(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

/// <summary>
/// Qué se ha analizado ya y cómo va: sin esto, «no hay hallazgos» no distingue entre «nunca se ha ejecutado» y «se ejecutó y
/// no salió nada». Los detectores estáticos se ejecutan dentro de la petición (no hay progreso que ver); el análisis con
/// modelo corre en segundo plano y su avance sale del proceso en marcha.
/// </summary>
function EstadoDeAnalisis(ATrabajo: Integer): string;
var
  LEstatico, LModelo: TResumenAnalisis;
  LInfo: TInfoProcesoHallazgosIA;
  LClasificacion: TInfoClasificacion;
  LSesionEstatica: TEstadoAnalisisEstatico;
begin
  LEstatico := THallazgos.ResumenAnalisis(ATrabajo, THallazgos.FamiliaEstatico);
  LModelo := THallazgos.ResumenAnalisis(ATrabajo, THallazgos.FamiliaIa);
  Result := '<ul class="meta">';
  if LEstatico.Unidades = 0 then
    Result := Result + '<li>' + Tr('<strong>Detectores estáticos:</strong> todavía no se han ejecutado en este trabajo.') +
      '</li>'
  else
    Result := Result + '<li>' + TrF('<strong>Detectores estáticos:</strong> último análisis %s, %d unidades revisadas',
      [TPlantillas.Escapar(LEstatico.Ultima), LEstatico.Unidades]) +
      IfThen(LEstatico.Omitidas > 0, ' ' + TrF('(%d omitidas)', [LEstatico.Omitidas]), '') + '.</li>';
  if LModelo.Unidades = 0 then
    Result := Result + '<li>' + Tr('<strong>Con modelo:</strong> no se ha hecho ningún análisis.') + '</li>'
  else
    Result := Result + '<li>' + TrF('<strong>Con modelo:</strong> %d unidades revisadas', [LModelo.Unidades]) +
      IfThen(LModelo.Omitidas > 0, ' ' + TrF('(%d omitidas por demasiado grandes o ilegibles)', [LModelo.Omitidas]), '') +
      TrF(', la última el %s', [TPlantillas.Escapar(LModelo.Ultima)]) + IfThen(LModelo.Modelo <> '',
      ' ' + TrF('con %s', [TPlantillas.Escapar(LModelo.Modelo)]), '') + '.</li>';
  LInfo := THallazgosIA.Info;
  if (LInfo.TrabajoId = ATrabajo) and (LInfo.Estado <> '') then
  begin
    Result := Result + '<li>' + TrF('<strong>Análisis con modelo en esta sesión:</strong> %s, %d de %d unidades, %d ' +
      'hallazgos guardados y %d descartados por citar código que no está en el archivo.', [TPlantillas.Escapar(LInfo.Estado),
      LInfo.Hechas, LInfo.Previstas, LInfo.Guardados, LInfo.Descartados]);
    if LInfo.Error <> '' then
      Result := Result + ' ' + TrF('Se detuvo por un error: %s', [TPlantillas.Escapar(LInfo.Error)]);
    if THallazgosIA.EnMarcha then
      Result := Result + ' <a href="' + UrlPagina(ATrabajo, '') + '">' + Tr('Actualizar') + '</a>';
    Result := Result + '</li>';
  end;
  LSesionEstatica := THallazgosEstaticosEnSegundoPlano.Estado;
  if (LSesionEstatica.Estado <> '') and (LSesionEstatica.TrabajoId = ATrabajo) then
    Result := Result + '<li>' + TrF('<strong>Detectores estáticos en esta sesión:</strong> %s, %d de %d unidades',
      [TPlantillas.Escapar(StringReplace(LSesionEstatica.Estado, '_', ' ', [rfReplaceAll])), LSesionEstatica.Hechas,
      LSesionEstatica.Total]) +
      IfThen(LSesionEstatica.Error <> '', '. ' + TrF('Error: %s', [TPlantillas.Escapar(LSesionEstatica.Error)]), '') + '.</li>';
  LClasificacion := TClasificadorHallazgos.Info;
  if (LClasificacion.TrabajoId = ATrabajo) and (LClasificacion.Estado <> 'inactivo') then
  begin
    Result := Result + '<li>' + TrF('<strong>Clasificación por tipo en esta sesión:</strong> %s con %s, %d de %d hallazgos, ' +
      '%d dudosos.', [TPlantillas.Escapar(LClasificacion.Estado), TPlantillas.Escapar(LClasificacion.Modelo),
      LClasificacion.Hechos, LClasificacion.Previstos, LClasificacion.Dudosos]);
    if LClasificacion.Error <> '' then
      Result := Result + ' ' + TrF('Se detuvo por un error: %s', [TPlantillas.Escapar(LClasificacion.Error)]);
    if TClasificadorHallazgos.EnMarcha then
      Result := Result + ' <a href="' + UrlPagina(ATrabajo, '') + '">' + Tr('Actualizar') + '</a>';
    Result := Result + '</li>';
  end;
  Result := Result + '</ul>';
end;

/// <summary>DecisionConfianzaMinima (en %), o su valor por defecto si no hay configuración cargada.</summary>
function ConfianzaMinimaDecision: Integer;
begin
  if Assigned(TAplicacion.Configuracion) then
    Result := TAplicacion.Configuracion.DecisionConfianzaMinima
  else
    Result := 55;
end;

/// <summary>True si se puede clasificar por tipo: búsqueda semántica y modelos de decisión activos.</summary>
function DecisionDisponible: Boolean;
begin
  Result := Assigned(TAplicacion.Configuracion) and TAplicacion.Configuracion.SemanticaActiva and
    TAplicacion.Configuracion.DecisionActiva and (TAplicacion.ProveedorDecision <> nil);
end;

/// <summary>Botón de la clasificación por tipo, con confirmación: llama al modelo de decisión una vez por hallazgo.</summary>
function FormularioClasificar(ATrabajo: Integer): string;
var
  LPendientes: Integer;
  LModelo: string;
begin
  if not DecisionDisponible then
    Exit('<p class="meta">' + Tr('La clasificación por tipo no está disponible: exige <code>SemanticaActiva=1</code> y ' +
      '<code>DecisionActiva=1</code> en MiGuguel.ini, y un modelo de decisión en Ollama (<code>DecisionModelo</code>).') +
      '</p>');
  LPendientes := THallazgos.CuantosPorClasificar(ATrabajo);
  if LPendientes = 0 then
    Exit('<p class="meta">' + Tr('Todos los hallazgos vigentes tienen tipo.') + '</p>');
  LModelo := TPlantillas.Escapar(TAplicacion.ProveedorDecision.NombreModelo);
  // El texto va dentro de un literal de JavaScript entre comillas simples: la traducción no puede llevar comillas.
  Result := '<form method="post" action="/hallazgos/clasificar" class="ambito" onsubmit="return confirm(''' +
    TrF('Se clasificarán hasta %d de los %d hallazgos sin tipo con el modelo de decisión %s, uno a uno y en segundo plano. ' +
    '¿Continuar?', [MaxClasificarPorPasada, LPendientes, LModelo]) + ''');"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '"><button type="submit"' + IfThen(TClasificadorHallazgos.EnMarcha, ' disabled', '') +
    '>' + Tr('Clasificar por tipo') + '</button> <span class="meta">' + TrF('%d hallazgos vigentes sin tipo. Usa %s leyendo ' +
    'solo la descripción y la cita de cada uno; no cambia su estado.', [LPendientes, LModelo]) + '</span></form>';
end;

/// <summary>Recuento de los hallazgos vigentes por tipo (los clasificados).</summary>
function ResumenTipos(ATrabajo: Integer): string;
var
  LFilas: TArray<TCuentaCategoria>;
  LFila: TCuentaCategoria;
begin
  LFilas := THallazgos.ResumenCategorias(ATrabajo, ConfianzaMinimaDecision / 100);
  if Length(LFilas) = 0 then
    Exit('');
  Result := '<h2>' + Tr('Por tipo') + '</h2><table><thead><tr><th>' + Tr('Tipo') + '</th><th>' + Tr('Vigentes') + '</th><th>' +
    Tr('Dudosos') + '</th></tr></thead><tbody>';
  for LFila in LFilas do
    Result := Result + '<tr><td><a href="' + TPlantillas.Escapar(UrlPagina(ATrabajo, '&categoria=' +
      TNetEncoding.URL.Encode(LFila.Categoria))) + '" title="' +
      TPlantillas.Escapar(TIdioma.Traducir(TTipologiaHallazgos.Descripcion(LFila.Categoria))) +
      '">' + TPlantillas.Escapar(LFila.Categoria) + '</a></td><td>' + IntToStr(LFila.Cuenta) + '</td><td>' +
      IntToStr(LFila.Dudosos) + '</td></tr>';
  Result := Result + '</tbody></table><p class="meta">' + TrF('Dudosos: la confianza del modelo no llega al %d %% ' +
    '(<code>DecisionConfianzaMinima</code>).', [ConfianzaMinimaDecision]) + '</p>';
end;

/// <summary>Los tipos de la tipología más «sin_clasificar», para el filtro.</summary>
function ValoresCategoria: TArray<string>;
var
  LTipos: TArray<TTipoHallazgo>;
  I: Integer;
begin
  LTipos := TTipologiaHallazgos.Todos;
  SetLength(Result, Length(LTipos) + 1);
  for I := 0 to Integer(High(LTipos)) do
    Result[I] := LTipos[I].Id;
  Result[High(Result)] := THallazgos.SinClasificar;
end;

/// <summary>True si se puede lanzar el análisis con modelo: exige la búsqueda semántica activa y un modelo de chat.</summary>
function ModeloDisponible: Boolean;
begin
  Result := Assigned(TAplicacion.Configuracion) and TAplicacion.Configuracion.SemanticaActiva and
    (TAplicacion.ProveedorChat <> nil);
end;

/// <summary>Botón del análisis con modelo (con confirmación, porque gasta modelo) y, si hay uno en marcha, el de parar.</summary>
function FormularioModelo(ATrabajo: Integer): string;
var
  LCampo: string;
begin
  LCampo := '<input type="hidden" name="trabajo" value="' + IntToStr(ATrabajo) + '">';
  if not ModeloDisponible then
    Exit('<p class="meta">' + Tr('El análisis con modelo no está disponible: exige <code>SemanticaActiva=1</code> en ' +
      'MiGuguel.ini y un modelo de chat configurado.') + '</p>');
  Result := '<form method="post" action="/hallazgos/modelo" class="ambito" onsubmit="return confirm(''' +
    TrF('Se mandarán al modelo %s hasta %d unidades cuyo contenido haya cambiado, una a una y en segundo plano. Tarda y ' +
    'gasta modelo. ¿Continuar?', [TPlantillas.Escapar(TAplicacion.ProveedorChat.NombreModelo),
    TAplicacion.Configuracion.HallazgosIAMaxUnidades]) + ''');">' + LCampo +
    '<button type="submit"' + IfThen(THallazgosIA.EnMarcha, ' disabled', '') + '>' + Tr('Analizar con modelo') + '</button> ' +
    '<span class="meta">' + TrF('Usa %s. Corre en segundo plano y solo revisa las unidades que han cambiado desde la última ' +
    'vez.', [TPlantillas.Escapar(TAplicacion.ProveedorChat.NombreModelo)]) + '</span></form>';
  if THallazgosIA.EnMarcha then
    Result := Result + '<form method="post" action="/hallazgos/parar" class="ambito">' + LCampo +
      '<button type="submit">' + Tr('Parar el análisis con modelo') + '</button></form>'
  else if THallazgos.ResumenAnalisis(ATrabajo, THallazgos.FamiliaIa).Unidades > 0 then
    // Lo ya analizado no se repite mientras el archivo no cambie: este botón lo olvida para revisarlo todo otra vez (por ejemplo
    // tras cambiar de modelo o de prompt, o si un análisis anterior salió vacío).
    Result := Result + '<form method="post" action="/hallazgos/reanalizar" class="ambito" onsubmit="return confirm(''' +
      TrF('Se olvidará lo analizado con modelo en este trabajo y se revisarán otra vez las unidades, hasta %d por pasada. ' +
      'Tarda y gasta modelo. Los hallazgos anotados y su triaje se conservan. ¿Continuar?',
      [TAplicacion.Configuracion.HallazgosIAMaxUnidades]) + ''');">' + LCampo + '<button type="submit">' +
      Tr('Volver a analizar todo') + '</button> ' +
      '<span class="meta">' + Tr('Olvida lo analizado con modelo (útil si cambiaste de modelo o de prompt, o si salió vacío) ' +
      'y lo lanza de nuevo.') + '</span></form>';
end;

/// <summary>True si el tipo está en la lista (comparación exacta; los tipos vienen en minúsculas).</summary>
function EstaEnLista(const ATipo: string; const ALista: TArray<string>): Boolean;
var
  LItem: string;
begin
  Result := False;
  for LItem in ALista do
    if LItem = ATipo then
      Exit(True);
end;

/// <summary>
/// Tipos de hallazgo del trabajo, con el botón para descartar un tipo entero (lo que el detector ve siempre mal, como aridad
/// con funciones de la RTL) o restaurarlo. Vacío si el trabajo no tiene hallazgos.
/// </summary>
/// <summary>
/// Cuántos hallazgos vigentes de cada detector se han confirmado y cuántos descartado como falso positivo, y si conviene ajustar el
/// detector. Lo mismo que la herramienta MCP falsos_positivos_de. Sirve para decidir qué tipo descartar.
/// </summary>
function SeccionTriaje(ATrabajo: Integer): string;
var
  LResumenes: TArray<TResumenDetector>;
  LResumen: TResumenDetector;
  LAjustar: Boolean;
begin
  LResumenes := TFalsosPositivos.Resumir(ATrabajo, '');
  if Length(LResumenes) = 0 then
    Exit('');
  Result := '<h2>' + Tr('Triaje por detector') + '</h2><p class="meta">' + Tr('Con cinco decisiones o menos no se juzga. ' +
    '«Conviene ajustar» cuando la mitad o más de lo decidido son falsos positivos.') + '</p>' +
    '<table><thead><tr><th>' + Tr('Detector') + '</th><th>' + Tr('Confirmados') + '</th><th>' + Tr('Falsos positivos') +
    '</th><th>' + Tr('Pendientes') + '</th><th>' + Tr('Arreglados') + '</th><th>' + Tr('Veredicto') +
    '</th></tr></thead><tbody>';
  for LResumen in LResumenes do
  begin
    LAjustar := Pos('conviene ajustar', LResumen.Veredicto) = 1;
    Result := Result + '<tr><td><code>' + TPlantillas.Escapar(LResumen.Tipo) + '</code></td><td>' + IntToStr(LResumen.Confirmados) +
      '</td><td>' + IntToStr(LResumen.FalsosPositivos) + '</td><td>' + IntToStr(LResumen.Pendientes) + '</td><td>' +
      IntToStr(LResumen.Arreglados) + '</td><td>' + IfThen(LAjustar, '<strong>', '') +
      TPlantillas.Escapar(LResumen.Veredicto) + IfThen(LAjustar, '</strong>', '') + '</td></tr>';
  end;
  Result := Result + '</tbody></table>';
end;

function SeccionTipos(ATrabajo: Integer): string;
var
  LTipos, LDescartados: TArray<string>;
  LTipo: string;
  LDescartado: Boolean;
begin
  LTipos := THallazgos.TiposDelTrabajo(ATrabajo);
  if Length(LTipos) = 0 then
    Exit('');
  LDescartados := THallazgos.TiposDescartados;
  Result := '<h2>' + Tr('Tipos de hallazgo') + '</h2><p class="meta">' + Tr('Si un tipo sale siempre mal en este proyecto ' +
    '(por ejemplo «aridad» con funciones de la RTL), descártalo: sus hallazgos pendientes pasan a falso positivo y los que ' +
    'se detecten después también, hasta que lo restaures. Los que marcaste a mano no cambian.') + '</p><ul class="meta">';
  for LTipo in LTipos do
  begin
    LDescartado := EstaEnLista(LTipo, LDescartados);
    Result := Result + '<li><code>' + TPlantillas.Escapar(LTipo) + '</code>' +
      IfThen(LDescartado, ' <strong>' + Tr('descartado') + '</strong>', '') +
      '<form method="post" action="/hallazgos/tipo" class="ambito"' +
      IfThen(LDescartado, '', ' onsubmit="return confirm(''' + Tr('Los hallazgos pendientes de este tipo pasarán a falso ' +
        'positivo, y los que se detecten después también. ¿Continuar?') + ''');"') + '>' +
      '<input type="hidden" name="trabajo" value="' + IntToStr(ATrabajo) + '">' +
      '<input type="hidden" name="tipo" value="' + TPlantillas.Escapar(LTipo) + '">' +
      '<input type="hidden" name="accion" value="' + IfThen(LDescartado, 'restaurar', 'descartar') + '">' +
      '<button type="submit">' + IfThen(LDescartado, Tr('Restaurar'), Tr('Descartar tipo')) + '</button></form></li>';
  end;
  Result := Result + '</ul>';
end;

function Resumen(ATrabajo: Integer): string;
var
  LFilas: TArray<TResumenUnidadHallazgos>;
  LFila: TResumenUnidadHallazgos;
  LAnalizadas, I: Integer;
begin
  LFilas := THallazgos.ResumenPorUnidad(ATrabajo);
  if Length(LFilas) = 0 then
  begin
    LAnalizadas := THallazgos.ResumenAnalisis(ATrabajo, THallazgos.FamiliaEstatico).Unidades +
      THallazgos.ResumenAnalisis(ATrabajo, THallazgos.FamiliaIa).Unidades;
    if LAnalizadas > 0 then
      Exit('<p class="vacio">' + TrF('Se han revisado %d unidades y no se ha anotado ningún hallazgo.', [LAnalizadas]) +
        '</p>');
    Exit('<p class="vacio">' + Tr('Este trabajo no se ha analizado todavía. Usa «Actualizar detectores estáticos».') + '</p>');
  end;
  Result := '<h2>' + Tr('Por unidad') + '</h2><table><thead><tr><th>' + Tr('Unidad') + '</th><th>' + Tr('Graves') +
    '</th><th>' + Tr('Pendientes') + '</th><th>' + Tr('Confirmados') + '</th><th>' + Tr('Falsos positivos') + '</th><th>' +
    Tr('Arreglados') + '</th></tr></thead><tbody>';
  I := 0;
  for LFila in LFilas do
  begin
    Inc(I);
    if I > MaxUnidadesResumen then
      Break;
    Result := Result + '<tr><td><a href="' + TPlantillas.Escapar(UrlPagina(ATrabajo, '&unidad=' +
      TNetEncoding.URL.Encode(LFila.Unidad))) + '">' + TPlantillas.Escapar(LFila.Unidad) + '</a></td><td>' +
      IntToStr(LFila.Graves) + '</td><td>' + IntToStr(LFila.Pendientes) + '</td><td>' + IntToStr(LFila.Confirmados) +
      '</td><td>' + IntToStr(LFila.FalsosPositivos) + '</td><td>' + IntToStr(LFila.Arreglados) + '</td></tr>';
  end;
  Result := Result + '</tbody></table>';
  if Length(LFilas) > MaxUnidadesResumen then
    Result := Result + '<p class="meta">' + TrF('Se muestran las %d unidades con más por mirar de %d.',
      [MaxUnidadesResumen, Length(LFilas)]) + '</p>';
end;

/// <summary>Las dos familias propias y las de los SARIF importados en el trabajo.</summary>
function FamiliasParaFiltro(ATrabajo: Integer): TArray<string>;
var
  LFamilia: string;
begin
  Result := [THallazgos.FamiliaEstatico, THallazgos.FamiliaIa];
  for LFamilia in THallazgos.FamiliasDelTrabajo(ATrabajo) do
    if (LFamilia <> THallazgos.FamiliaEstatico) and (LFamilia <> THallazgos.FamiliaIa) then
      Result := Result + [LFamilia];
end;

/// <summary>
/// Importar un informe SARIF de la carpeta de entrega: el cliente elige el archivo de una lista y nunca da una ruta. Sin
/// archivos, dice dónde dejarlos y cómo sacarlos de StaticCodeAnalyser y de Atlas.
/// </summary>
function FormularioSarif(ATrabajo: Integer): string;
var
  LCarpeta, LNombre, LOpciones: string;
  LArchivos: TArray<string>;
begin
  LCarpeta := TImportadorSarif.Carpeta;
  LArchivos := TImportadorSarif.ArchivosDe(LCarpeta);
  if Length(LArchivos) = 0 then
    Exit('<p class="meta">' + TrF('Para traer los avisos de otro analizador, deja su informe SARIF en <code>%s</code> ' +
      '(StaticCodeAnalyser: <code>--report-sarif</code>; Atlas: <code>--check &lt;proyecto&gt; --format sarif --output ' +
      '&lt;archivo&gt;</code>) y recarga esta página.', [TPlantillas.Escapar(LCarpeta)]) + '</p>');
  LOpciones := '';
  for LNombre in LArchivos do
    LOpciones := LOpciones + '<option value="' + TPlantillas.Escapar(LNombre) + '">' + TPlantillas.Escapar(LNombre) +
      '</option>';
  Result := '<form method="post" action="/hallazgos/sarif" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '"><label>' + Tr('Informe SARIF') + ' <select name="archivo">' + LOpciones + '</select></label> ' +
    '<label>' + Tr('Desde') + ' <select name="nivel"><option value="error">error</option><option value="warning" selected>' +
    'warning</option><option value="note">' + Tr('note (con las notas)') + '</option></select></label> ' +
    '<button type="submit">' + Tr('Importar') + '</button> <span class="meta">' + Tr('Solo lee el archivo. Sus avisos van en ' +
    'una familia propia de la herramienta, aparte de los de MiGuguel.') + '</span></form>';
end;

function Filtros(ATrabajo: Integer; const AFiltro: TFiltroHallazgos): string;
begin
  Result := '<form method="get" action="/hallazgos" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '">' +
    '<label>' + Tr('Unidad') + ' <input type="text" name="unidad" value="' + TPlantillas.Escapar(AFiltro.Unidad) +
    '"></label> ' +
    '<label>' + Tr('Gravedad') + ' <select name="severidad">' + Opciones(['info', 'aviso', 'grave'], AFiltro.Severidad,
    Tr('Todas')) + '</select></label> ' +
    '<label>' + Tr('Estado') + ' <select name="estado">' + Opciones(Estados, AFiltro.Estado, Tr('Por mirar')) +
    '</select></label> ' +
    '<label>' + Tr('Origen') + ' <select name="familia">' + Opciones(FamiliasParaFiltro(ATrabajo), AFiltro.Familia,
    Tr('Todos')) + '</select></label> ' +
    '<label>' + Tr('Tipo') + ' <select name="categoria">' + Opciones(ValoresCategoria, AFiltro.Categoria, Tr('Todos')) +
    '</select></label> ' +
    '<label class="casilla"><input type="checkbox" name="vigentes" value="1"' + IfThen(AFiltro.SoloVigentes, ' checked', '') +
    '> ' + Tr('Solo los que se siguen detectando') + '</label> <button type="submit">' + Tr('Filtrar') + '</button></form>';
end;

/// <summary>« · tipo sql_concatenado (82 %)» con «dudoso» si la confianza no llega a la mínima; vacío si no está clasificado.</summary>
function TextoTipo(const AHallazgo: THallazgoRegistro): string;
var
  LPorcentaje: Integer;
begin
  if AHallazgo.Categoria = '' then
    Exit('');
  LPorcentaje := Integer(Round(AHallazgo.CategoriaConfianza * 100));
  Result := ' · ' + Tr('tipo') + ' <span title="' + TPlantillas.Escapar(TIdioma.Traducir(TTipologiaHallazgos.Descripcion(AHallazgo.Categoria)) +
    ' (' + AHallazgo.CategoriaModelo + ')') + '">' + TPlantillas.Escapar(AHallazgo.Categoria) + '</span> (' +
    IntToStr(LPorcentaje) + ' %' + IfThen(LPorcentaje < ConfianzaMinimaDecision, ', ' + Tr('dudoso'), '') + ')';
end;

function UrlConFiltros(ATrabajo: Integer; const AFiltro: TFiltroHallazgos): string;
begin
  Result := UrlPagina(ATrabajo, '&unidad=' + TNetEncoding.URL.Encode(AFiltro.Unidad) + '&severidad=' + AFiltro.Severidad +
    '&estado=' + AFiltro.Estado + '&familia=' + AFiltro.Familia + IfThen(AFiltro.SoloVigentes, '&vigentes=1', '') +
    '&categoria=' + TNetEncoding.URL.Encode(AFiltro.Categoria));
end;
function Tarjeta(ATrabajo: Integer; const AHallazgo: THallazgoRegistro): string;
begin
  Result := '<li class="pendiente"><div class="pendiente-cabecera"><span class="pendiente-archivo">' +
    TPlantillas.Escapar(AHallazgo.Unidad) + ' · ' + TrF('línea %d', [AHallazgo.Linea]) + '</span><span class="pendiente-linea">' +
    TPlantillas.Escapar(EtiquetaValor(AHallazgo.Severidad) + ' · ' + TrF('confianza %s', [EtiquetaValor(AHallazgo.Confianza)]) +
    ' · ' + EtiquetaValor(AHallazgo.Estado) + IfThen(AHallazgo.Vigente, '', ' · ' + Tr('ya no se detecta'))) + '</span></div>' +
    '<p class="pendiente-texto"><strong>' + TPlantillas.Escapar(AHallazgo.Tipo) + '</strong> (' +
    TPlantillas.Escapar(AHallazgo.Fuente) + ')' + TextoTipo(AHallazgo) + ': ' +
    TPlantillas.Escapar(THallazgosEstaticos.TextoParaMostrar(AHallazgo.Familia, AHallazgo.Texto)) + '</p>' +
    '<pre>' + TPlantillas.Escapar(AHallazgo.Cita) + '</pre>' +
    IfThen(AHallazgo.Nota <> '', '<p class="pendiente-meta">' + TrF('Nota: %s', [TPlantillas.Escapar(AHallazgo.Nota)]) + '</p>',
    '') +
    '<form method="post" action="/hallazgos/marcar" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '"><input type="hidden" name="id" value="' + IntToStr(AHallazgo.Id) +
    '">' +
    '<label>' + Tr('Marcar como') + ' <select name="estado">' + Opciones(Estados, AHallazgo.Estado, Tr('Elige')) +
    '</select></label> ' +
    '<label>' + Tr('Nota') + ' <input type="text" name="nota" maxlength="500" value="' + TPlantillas.Escapar(AHallazgo.Nota) +
    '"></label> <button type="submit">' + Tr('Guardar') + '</button></form></li>';
end;

class procedure TControladorHallazgos.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
  LHallazgo: THallazgoRegistro;
  LCuerpo, LAviso: string;
  LPagina: Integer;
  LHayMas: Boolean;
begin
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  if LTrabajo <= 0 then
    LCuerpo := Selector
  else
  begin
    LFiltro := Default(TFiltroHallazgos);
    LFiltro.TrabajoId := LTrabajo;
    LFiltro.Unidad := Trim(ParametroConsulta(ARequest, 'unidad'));
    LFiltro.Severidad := LowerCase(Trim(ParametroConsulta(ARequest, 'severidad')));
    LFiltro.Estado := LowerCase(Trim(ParametroConsulta(ARequest, 'estado')));
    LFiltro.Familia := LowerCase(Trim(ParametroConsulta(ARequest, 'familia')));
    LFiltro.SoloVigentes := ParametroConsulta(ARequest, 'vigentes') = '1';
    LFiltro.Categoria := LowerCase(Trim(ParametroConsulta(ARequest, 'categoria')));
    LPagina := StrToIntDef(ParametroConsulta(ARequest, 'pagina'), 1);
    if LPagina < 1 then
      LPagina := 1;
    LFiltro.Limite := MaxPorPagina + 1;
    LFiltro.Desde := (LPagina - 1) * MaxPorPagina;
    if (LFiltro.Categoria <> '') and (LFiltro.Categoria <> THallazgos.SinClasificar) and
      not TTipologiaHallazgos.Existe(LFiltro.Categoria) then
      LFiltro.Categoria := '';
    // Un valor que no existe no filtra por nada: así una URL a mano con basura no da una lista vacía engañosa.
    if (LFiltro.Estado <> '') and not THallazgos.EstadoValido(LFiltro.Estado) then
      LFiltro.Estado := '';
    if (LFiltro.Severidad <> '') and (LFiltro.Severidad <> 'info') and (LFiltro.Severidad <> 'aviso') and
      (LFiltro.Severidad <> 'grave') then
      LFiltro.Severidad := '';
    if (LFiltro.Familia <> '') and not THallazgos.FamiliaValida(LFiltro.Familia) then
      LFiltro.Familia := '';

    LAviso := TextoAviso(ParametroConsulta(ARequest, 'aviso'));
    LCuerpo := '<p class="meta">' + Tr('Pistas para revisar, no veredictos: cada una lleva la línea de código en que se vio. ' +
      'Léela en su sitio antes de fiarte y márcala.') + ' <a href="/hallazgos">' + Tr('Ver todos los trabajos') + '</a></p>' +
      TPlantillas.SelectorRefresco + IfThen(LAviso <> '', '<p class="resumen">' + TPlantillas.Escapar(LAviso) + '</p>', '') +
      '<form method="post" action="/hallazgos/analizar" class="ambito"><input type="hidden" name="trabajo" value="' +
      IntToStr(LTrabajo) + '"><button type="submit"' + IfThen(THallazgosEstaticosEnSegundoPlano.EnMarcha, ' disabled', '') +
      '>' + Tr('Actualizar detectores estáticos') + '</button> ' +
      '<span class="meta">' + Tr('Sin modelo: reglas fijas, no llama a ninguna IA ni a la red. Corre en segundo plano y la ' +
      'página muestra el avance.') + ' </span></form>' + IfThen(THallazgosEstaticosEnSegundoPlano.EnMarcha,
      '<form method="post" action="/hallazgos/parar" class="ambito"><input type="hidden" name="trabajo" value="' +
      IntToStr(LTrabajo) + '"><button type="submit">' + Tr('Parar los detectores estáticos') + '</button></form>', '') +
      FormularioModelo(LTrabajo) +
      FormularioClasificar(LTrabajo) + FormularioSarif(LTrabajo) + EstadoDeAnalisis(LTrabajo) +
      Resumen(LTrabajo) + ResumenTipos(LTrabajo) + SeccionTriaje(LTrabajo) + SeccionTipos(LTrabajo) + '<h2>' + Tr('Hallazgos') +
      '</h2>' + Filtros(LTrabajo, LFiltro);
    LLista := THallazgos.Listar(LFiltro);
    LHayMas := Length(LLista) > MaxPorPagina;
    if LHayMas then
      SetLength(LLista, MaxPorPagina);
    if Length(LLista) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ningún hallazgo con estos filtros.') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<p class="meta">' + TrF('%d hallazgos, los más graves primero.', [Length(LLista)]) +
        '</p><ol class="pendientes-lista">';
      for LHallazgo in LLista do
        LCuerpo := LCuerpo + Tarjeta(LTrabajo, LHallazgo);
      LCuerpo := LCuerpo + '</ol>' + TPlantillas.Paginador(UrlConFiltros(LTrabajo, LFiltro), LPagina, LHayMas);
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Hallazgos por unidad'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

procedure Redirigir(AResponse: TWebResponse; ATrabajo: Integer; const AAviso: string);
begin
  // Post/Redirect/Get: tras la acción el navegador carga la página con un aviso de texto fijo.
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', UrlPagina(ATrabajo, '&aviso=' + AAviso));
  AResponse.Content := '';
end;

class procedure TControladorHallazgos.Marcar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo, LId: Integer;
  LError: string;
begin
  LTrabajo := StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0);
  LId := StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0);
  if THallazgos.Marcar(LId, LowerCase(Trim(ParametroCuerpo(ARequest, 'estado'))), ParametroCuerpo(ARequest, 'nota'), LError) then
    Redirigir(AResponse, LTrabajo, 'marcado')
  else
    Redirigir(AResponse, LTrabajo, 'estado');
end;

class procedure TControladorHallazgos.MarcarTipo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo, LAfectados: Integer;
  LTipo, LAccion: string;
  LOk: Boolean;
begin
  LTrabajo := StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0);
  LTipo := LowerCase(Trim(ParametroCuerpo(ARequest, 'tipo')));
  LAccion := LowerCase(Trim(ParametroCuerpo(ARequest, 'accion')));
  LAfectados := 0;
  if LAccion = 'restaurar' then
    LOk := THallazgos.RestaurarTipo(LTipo, LAfectados)
  else if LAccion = 'descartar' then
    LOk := THallazgos.DescartarTipo(LTipo, LAfectados)
  else
    LOk := False;
  if not LOk then
    Redirigir(AResponse, LTrabajo, 'tipo_no')
  else if LAccion = 'restaurar' then
    Redirigir(AResponse, LTrabajo, 'tipo_restaurado')
  else
    Redirigir(AResponse, LTrabajo, 'tipo_descartado');
end;

class procedure TControladorHallazgos.Analizar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
begin
  LTrabajo := StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0);
  if LTrabajo <= 0 then
    Redirigir(AResponse, LTrabajo, 'estatico_no')
  else if THallazgosEstaticosEnSegundoPlano.Iniciar(LTrabajo) then
    Redirigir(AResponse, LTrabajo, 'estatico_lanzado')
  else
    Redirigir(AResponse, LTrabajo, 'estatico_ocupado');
end;

/// <summary>
/// Lanza el análisis con modelo del trabajo. Con ADesdeCero olvida antes lo que ya se anotó como analizado con modelo, para que
/// se revisen todas las unidades otra vez (solo si se puede lanzar: sin modelo o con uno en marcha no se toca nada).
/// </summary>
function LanzarModelo(ATrabajo: Integer; ADesdeCero: Boolean): Boolean;
var
  LNombre, LMotivo: string;
begin
  Result := False;
  LNombre := '';
  if ATrabajo > 0 then
    try
      LNombre := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, ATrabajo).Nombre;
    except
      on ETrabajoInvalido do
        LNombre := '';
    end;
  if (LNombre = '') or not ModeloDisponible or THallazgosIA.EnMarcha then
    Exit;
  if ADesdeCero then
    THallazgos.OlvidarAnalisis(ATrabajo, THallazgos.FamiliaIa);
  Result := THallazgosIA.Iniciar(ATrabajo, LNombre, TAplicacion.ProveedorChat, TAplicacion.Configuracion.HallazgosIAMaxUnidades,
    TAplicacion.Configuracion.HallazgosIAMaxCaracteres, LMotivo);
end;

class procedure TControladorHallazgos.AnalizarConModelo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
begin
  LTrabajo := StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0);
  if LanzarModelo(LTrabajo, False) then
    Redirigir(AResponse, LTrabajo, 'modelo')
  else
    Redirigir(AResponse, LTrabajo, 'modelo_no');
end;

class procedure TControladorHallazgos.Reanalizar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
begin
  LTrabajo := StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0);
  if LanzarModelo(LTrabajo, True) then
    Redirigir(AResponse, LTrabajo, 'reanalizando')
  else
    Redirigir(AResponse, LTrabajo, 'modelo_no');
end;

class procedure TControladorHallazgos.PararModelo(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  THallazgosEstaticosEnSegundoPlano.Parar;
  THallazgosIA.Parar;
  TClasificadorHallazgos.Parar;
  Redirigir(AResponse, StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0), 'parado');
end;

class procedure TControladorHallazgos.ImportarSarif(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
  LRaiz, LRuta, LError, LNivel: string;
  LResumen: TResumenSarif;
begin
  LTrabajo := StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0);
  LRaiz := '';
  if LTrabajo > 0 then
    try
      LRaiz := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LTrabajo).RutaRaiz;
    except
      on ETrabajoInvalido do
        LRaiz := '';
    end;
  LNivel := LowerCase(Trim(ParametroCuerpo(ARequest, 'nivel')));
  if TImportadorSarif.RangoNivel(LNivel) < 0 then
    LNivel := TImportadorSarif.NivelPorDefecto;
  if (LRaiz = '') or not TImportadorSarif.RutaDeNombre(TImportadorSarif.Carpeta, ParametroCuerpo(ARequest, 'archivo'),
    LRuta, LError) then
  begin
    Redirigir(AResponse, LTrabajo, 'sarif_no');
    Exit;
  end;
  try
    LResumen := TImportadorSarif.Importar(LTrabajo, LRaiz, TFile.ReadAllText(LRuta, TEncoding.UTF8), LNivel, True);
  except
    on E: EArgumentException do
    begin
      Redirigir(AResponse, LTrabajo, 'sarif_no');
      Exit;
    end;
  end;
  // Con una sola herramienta, la página se abre ya filtrada por su familia (que sale de FamiliaDe: sin caracteres raros).
  if THallazgos.FamiliaValida(LResumen.Familias) then
    Redirigir(AResponse, LTrabajo, 'sarif_ok&familia=' + TNetEncoding.URL.Encode(LResumen.Familias))
  else
    Redirigir(AResponse, LTrabajo, 'sarif_ok');
end;

class procedure TControladorHallazgos.Clasificar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
  LNombre, LMotivo: string;
begin
  LTrabajo := StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0);
  LNombre := '';
  if LTrabajo > 0 then
    try
      LNombre := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LTrabajo).Nombre;
    except
      on ETrabajoInvalido do
        LNombre := '';
    end;
  if (LNombre <> '') and DecisionDisponible and TClasificadorHallazgos.Iniciar(LTrabajo, LNombre,
    TAplicacion.ProveedorDecision, MaxClasificarPorPasada, ConfianzaMinimaDecision / 100, LMotivo) then
    Redirigir(AResponse, LTrabajo, 'clasificando')
  else
    Redirigir(AResponse, LTrabajo, 'clasificar_no');
end;

end.
