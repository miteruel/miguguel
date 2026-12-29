// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Evaluar;

// Página /evaluar: evaluar modelos de Ollama con un archivo del índice. Se llega desde el visor del archivo (el id va en la
// URL; la ruta sale de la base, nunca del cliente). Deja elegir modelos y prompts, lanza la evaluación en segundo plano
// (pide confirmar: carga cada modelo y tarda), enseña cómo va y compara los resultados: tiempos, errores, respuestas vacías,
// citas inventadas y las líneas que señalan varios modelos a la vez.

interface

uses
  Web.HTTPApp;

type
  TControladorEvaluar = class sealed
  public
    /// <summary>GET /evaluar?archivo=ID&amp;id=N&amp;aviso=. Sin id, la última evaluación del archivo.</summary>
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /evaluar/lanzar: archivo, modelo (varios) y prompt (varios). Redirige a la página con un aviso fijo.</summary>
    class procedure Lanzar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /evaluar/parar: archivo. Aborta la llamada en curso; se conserva lo medido.</summary>
    class procedure Parar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /evaluar/borrar: archivo e id. Borra esa evaluación.</summary>
    class procedure Borrar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /evaluar/continuar: archivo e id. Hace solo lo que le falta o falló a esa evaluación, en ella misma.</summary>
    class procedure Continuar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Evaluaciones,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Semantica.EvaluadorModelos,
  MiGuguel.Semantica.Prompts,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  PromptPorDefecto = 'hallazgos.unidad';
  MaxRespuestaMostrada = 6000;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function Seg(AValor: Double): string;
begin
  Result := FormatFloat('0.0', AValor, TFormatSettings.Invariant) + ' s';
end;

function UrlPagina(AArchivo: Integer; const AExtra: string): string;
begin
  Result := '/evaluar?archivo=' + IntToStr(AArchivo) + AExtra;
end;

/// <summary>Texto fijo para cada código de aviso de la query: nunca se muestra texto libre del cliente.</summary>
function TextoAviso(const ACodigo: string): string;
begin
  if ACodigo = 'lanzada' then
    Result := Tr('Evaluación lanzada en segundo plano. La página no se refresca sola: usa «Actualizar» para ver el avance.')
  else if ACodigo = 'no' then
    Result := Tr('No se pudo lanzar: elige al menos un modelo y un prompt, comprueba que Ollama responde y que no hay ya ' +
      'otra evaluación en marcha.')
  else if ACodigo = 'parada' then
    Result := Tr('Parada pedida: se aborta la llamada en curso y se conserva lo ya medido.')
  else if ACodigo = 'borrada' then
    Result := Tr('Evaluación borrada.')
  else if ACodigo = 'continuada' then
    Result := Tr('Evaluación continuada en segundo plano: solo se repite lo que faltaba o había fallado.')
  else if ACodigo = 'nocontinua' then
    Result := Tr('No se pudo continuar: comprueba que Ollama responde, que no hay otra evaluación en marcha, que el archivo ' +
      'sigue igual que cuando se lanzó y que queda algo pendiente.')
  else
    Result := '';
end;

/// <summary>
/// El estado de una evaluación es un código que se guarda en la base y se compara («en marcha», «terminada»...): solo se
/// traduce al mostrarlo. Uno desconocido sale como está.
/// </summary>
function EtiquetaEstado(const AEstado: string): string;
begin
  if AEstado = 'en marcha' then
    Result := Tr('en marcha')
  else if AEstado = 'terminada' then
    Result := Tr('terminada')
  else if AEstado = 'detenida' then
    Result := Tr('detenida')
  else if AEstado = 'cancelada' then
    Result := Tr('cancelada')
  else if AEstado = 'interrumpida' then
    Result := Tr('interrumpida')
  else
    Result := AEstado;
end;

function ModeloDisponibleParaEvaluar: Boolean;
begin
  Result := Assigned(TAplicacion.Configuracion) and TAplicacion.Configuracion.SemanticaActiva;
end;

function Formulario(AArchivo: Integer): string;
var
  LModelos: TArray<string>;
  LError, LModelo, LPrompt: string;
  LCasillas: string;
begin
  if not ModeloDisponibleParaEvaluar then
    Exit('<p class="meta">' + Tr('Evaluar modelos exige <code>SemanticaActiva=1</code> en MiGuguel.ini.') + '</p>');
  if not TEvaluadorModelos.ModelosInstalados(TAplicacion.Configuracion.OllamaUrl, LModelos, LError) then
    Exit('<p class="vacio">' + Esc(LError) + '</p>');
  LCasillas := '';
  for LModelo in LModelos do
    // Los modelos de embeddings no contestan a un chat: no se ofrecen.
    if not ContainsText(LModelo, 'embed') then
      LCasillas := LCasillas + '<label class="casilla"><input type="checkbox" name="modelo" value="' + Esc(LModelo) + '"> ' +
        Esc(LModelo) + '</label> ';
  // El texto de confirm() va entre comillas simples: su traducción no puede llevar comillas.
  Result := '<form method="post" action="/evaluar/lanzar" class="ambito" onsubmit="return confirm(''' +
    Tr('Cada modelo se cargará en Ollama, contestará «hola» y recibirá las preguntas; un archivo grande va por tramos. ' +
    'Tarda y ocupa la GPU. ¿Continuar?') + ''');"><input type="hidden" name="archivo" value="' + IntToStr(AArchivo) + '">' +
    '<p><strong>' + Tr('Modelos') + '</strong> ' + TrF('(de 1 a %d):', [TEvaluadorModelos.MaxModelos]) + '<br>' + LCasillas +
    '</p><p><strong>' + Tr('Prompts') + '</strong> ' +
    TrF('(de 1 a %d; los «hallazgos.*» piden errores con su cita):', [TEvaluadorModelos.MaxPrompts]) + '<br>';
  for LPrompt in TCatalogoPrompts.Ids do
    Result := Result + '<label class="casilla"><input type="checkbox" name="prompt" value="' + Esc(LPrompt) + '"' +
      IfThen(LPrompt = PromptPorDefecto, ' checked', '') + '> ' + Esc(LPrompt) + '</label> ';
  Result := Result + '</p><button type="submit"' + IfThen(TEvaluadorModelos.EnMarcha, ' disabled', '') +
    '>' + Tr('Evaluar modelos') + '</button> <span class="meta">' + TrF('En segundo plano, con %d de contexto y hasta %d s ' +
    'por llamada.', [TAplicacion.Configuracion.OllamaContextoChat, TAplicacion.Configuracion.EvaluacionTiempoSegundos]) +
    '</span></form>';
end;

/// <summary>True si la evaluación que se está ejecutando ahora es una de las de este archivo.</summary>
function EnVivoDeEsteArchivo(const AEvaluaciones: TArray<TEvaluacion>): Boolean;
var
  LEvaluacion: TEvaluacion;
  LId: Integer;
begin
  Result := False;
  if not TEvaluadorModelos.EnMarcha then
    Exit;
  LId := TEvaluadorModelos.Info.EvaluacionId;
  for LEvaluacion in AEvaluaciones do
    if LEvaluacion.Id = LId then
      Exit(True);
end;

function EstadoEnMarcha(AArchivo: Integer; const AEvaluaciones: TArray<TEvaluacion>): string;
var
  LInfo: TInfoEvaluacion;
  LEvaluacion: TEvaluacion;
  LEsDeEsteArchivo: Boolean;
begin
  Result := '';
  LInfo := TEvaluadorModelos.Info;
  if LInfo.Estado = 'inactivo' then
    Exit;
  LEsDeEsteArchivo := False;
  for LEvaluacion in AEvaluaciones do
    if LEvaluacion.Id = LInfo.EvaluacionId then
      LEsDeEsteArchivo := True;
  if not LEsDeEsteArchivo then
    Exit;
  Result := '<p class="resumen">' + TrF('<strong>Evaluación #%d:</strong> %s, %d de %d llamadas', [LInfo.EvaluacionId,
    Esc(EtiquetaEstado(LInfo.Estado)), LInfo.Hechas, LInfo.Previstas]);
  // La fase es «hola» o el id de un prompt: dato, sin traducir.
  if LInfo.Modelo <> '' then
    Result := Result + '. ' + TrF('Ahora: %s (%s)', [Esc(LInfo.Modelo), Esc(LInfo.Fase)]);
  Result := Result + '. <a href="' + UrlPagina(AArchivo, '&id=' + IntToStr(LInfo.EvaluacionId)) + '">' + Tr('Actualizar') +
    '</a>' + IfThen(LInfo.Estado = 'en marcha', ' <span class="meta">' + Tr('(se actualiza sola cada 5 s)') + '</span>', '') +
    '</p>';
  if LInfo.Estado = 'en marcha' then
    Result := Result + '<form method="post" action="/evaluar/parar" class="ambito"><input type="hidden" name="archivo" value="' +
      IntToStr(AArchivo) + '"><button type="submit">' + Tr('Parar') + '</button></form>';
end;

function Historial(AArchivo: Integer; const AEvaluaciones: TArray<TEvaluacion>; ASeleccionada: Integer): string;
var
  LEvaluacion: TEvaluacion;
begin
  if Length(AEvaluaciones) = 0 then
    Exit('<p class="vacio">' + Tr('Este archivo todavía no se ha evaluado con modelos.') + '</p>');
  Result := '<h2>' + Tr('Evaluaciones de este archivo') + '</h2><ul>';
  for LEvaluacion in AEvaluaciones do
    Result := Result + '<li>' + IfThen(LEvaluacion.Id = ASeleccionada, '<strong>', '') + '<a href="' +
      UrlPagina(AArchivo, '&id=' + IntToStr(LEvaluacion.Id)) + '">#' + IntToStr(LEvaluacion.Id) + ' · ' + Esc(LEvaluacion.Inicio) +
      '</a>' + IfThen(LEvaluacion.Id = ASeleccionada, '</strong>', '') + ' · ' +
      Esc(EtiquetaEstado(TEvaluadorModelos.EstadoVisible(LEvaluacion))) + ' · ' +
      Esc(LEvaluacion.Modelos) + ' · ' + Esc(LEvaluacion.Prompts) + '</li>';
  Result := Result + '</ul>';
end;

function Resultado(AArchivo: Integer; const AEvaluacion: TEvaluacion): string;
var
  LResultados: TArray<TResultadoEvaluacion>;
  LResultado: TResultadoEvaluacion;
  LGrupos: TArray<TGrupoConsenso>;
  LGrupo: TGrupoConsenso;
  LPrompt, LRapidez, LEstado: string;
  LPrompts: TList<string>;
  LTabla: string;
  LPendientes: Integer;
begin
  LResultados := TEvaluaciones.Resultados(AEvaluacion.Id);
  Result := '<h2>' + TrF('Evaluación #%d', [AEvaluacion.Id]) + '</h2><p class="meta">' +
    Esc(EtiquetaEstado(TEvaluadorModelos.EstadoVisible(AEvaluacion))) + ' · ' + TrF('inicio %s', [Esc(AEvaluacion.Inicio)]) +
    IfThen(AEvaluacion.Fin <> '', ' · ' + TrF('fin %s', [Esc(AEvaluacion.Fin)]), '') + ' · ' +
    TrF('contexto %d', [AEvaluacion.Contexto]) + ' · ' + TrF('modelos: %s', [Esc(AEvaluacion.Modelos)]) + ' · ' +
    TrF('prompts: %s', [Esc(AEvaluacion.Prompts)]) + '</p>' +
    IfThen(AEvaluacion.Error <> '', '<p class="vacio">' + TrF('Error: %s', [Esc(AEvaluacion.Error)]) + '</p>', '');
  if Length(LResultados) = 0 then
    Exit(Result + '<p class="vacio">' + Tr('Todavía no hay resultados.') + '</p>');
  LPendientes := TEvaluadorModelos.Pendientes(AEvaluacion.Id);
  if (LPendientes > 0) and not (TEvaluadorModelos.EnMarcha and (TEvaluadorModelos.Info.EvaluacionId = AEvaluacion.Id)) then
    Result := Result + '<p class="aviso">' + IfThen(AArchivo > 0, TrF('Faltan %d paso(s) por hacer o que fallaron: pulsa ' +
      '«Continuar evaluación» abajo para repetir solo eso.', [LPendientes]), TrF('Faltan %d paso(s) por hacer o que fallaron.',
      [LPendientes])) + '</p>';

  Result := Result + '<h3>' + Tr('Tiempos y resultados por modelo') + '</h3><table class="tabla"><thead><tr><th>' +
    Tr('Modelo') + '</th><th>' + Tr('Prompt') + '</th><th>' + Tr('Tiempo') + '</th><th>' + Tr('Carga') + '</th><th>' +
    Tr('Tokens leídos') + '</th><th>' + Tr('Tokens generados') + '</th><th>tok/s</th><th>' + Tr('Fin') + '</th><th>' +
    Tr('Hallazgos (válidos / inventados)') + '</th><th>' + Tr('Estado') + '</th></tr></thead><tbody>';
  for LResultado in LResultados do
  begin
    LRapidez := '';
    if LResultado.SalidaS > 0 then
      LRapidez := FormatFloat('0.0', LResultado.SalidaTok / LResultado.SalidaS, TFormatSettings.Invariant);
    if LResultado.Error <> '' then
      LEstado := TrF('FALLÓ: %s', [LResultado.Error])
    else if LResultado.Vacias > 0 then
      LEstado := TrF('%d respuesta(s) vacía(s)', [LResultado.Vacias])
    else
      LEstado := 'ok';
    Result := Result + '<tr><td>' + Esc(LResultado.Modelo) + '</td><td>' +
      IfThen(LResultado.Tipo = 'hola', Tr('hola (carga)'), Esc(LResultado.Prompt) + IfThen(LResultado.Tramos > 1, ' · ' +
      TrF('%d tramos', [LResultado.Tramos]), '')) + '</td><td>' + Seg(LResultado.EsperaS) + '</td><td>' + Seg(LResultado.CargaS) +
      '</td><td>' + IntToStr(LResultado.EntradaTok) + '</td><td>' + IntToStr(LResultado.SalidaTok) +
      IfThen(LResultado.Pensamiento > 0, ' (' + TrF('razonó %d car.', [LResultado.Pensamiento]) + ')', '') + '</td><td>' + LRapidez +
      '</td><td>' + Esc(LResultado.RazonFin) + '</td><td>' +
      IfThen(TEvaluadorModelos.EsDeHallazgos(LResultado.Prompt), IntToStr(LResultado.Validos) + ' / ' +
      IntToStr(LResultado.Inventados), '') + '</td><td>' + Esc(LEstado) + '</td></tr>';
  end;
  Result := Result + '</tbody></table>';

  // El consenso: las líneas con cita válida que señalan varios modelos. Con un solo modelo no dice nada.
  LGrupos := TEvaluadorModelos.Consenso(TEvaluaciones.Hallazgos(AEvaluacion.Id));
  LPrompts := TList<string>.Create;
  try
    for LGrupo in LGrupos do
      if not LPrompts.Contains(LGrupo.Prompt) then
        LPrompts.Add(LGrupo.Prompt);
    for LPrompt in LPrompts do
    begin
      LTabla := '';
      for LGrupo in LGrupos do
        if LGrupo.Prompt = LPrompt then
          LTabla := LTabla + '<tr><td>' + IfThen(AArchivo > 0, '<a href="/archivo/ver?id=' + IntToStr(AArchivo) + '&linea=' +
            IntToStr(LGrupo.Linea) + '">' + IntToStr(LGrupo.Linea) + '</a>', IntToStr(LGrupo.Linea)) + '</td><td>' + IfThen(Length(LGrupo.Modelos) > 1, '<strong>' + IntToStr(Length(LGrupo.Modelos)) +
            '</strong>', IntToStr(Length(LGrupo.Modelos))) + ' · ' + Esc(string.Join(', ', LGrupo.Modelos)) + '</td><td>' +
            Esc(LGrupo.Texto) + '</td><td><code>' + Esc(Copy(LGrupo.Cita, 1, 120)) + '</code></td></tr>';
      Result := Result + '<h3>' + TrF('Consenso de %s', [Esc(LPrompt)]) + '</h3><p class="meta">' +
        Tr('Líneas con cita que existe en el archivo. Las que señalan varios modelos a la vez son las más fiables; son ' +
        'pistas, no veredictos.') + '</p><table class="tabla"><thead><tr><th>' + Tr('Línea') + '</th><th>' + Tr('Modelos') +
        '</th><th>' + Tr('Qué dicen') + '</th><th>' + Tr('Cita') + '</th></tr></thead><tbody>' + LTabla + '</tbody></table>';
    end;
  finally
    LPrompts.Free;
  end;
end;

/// <summary>
/// Las respuestas completas de cada modelo, plegadas, y el botón de borrar. Va fuera del bloque que se recarga solo: un
/// desplegable abierto se cerraría cada 5 s.
/// </summary>
function Respuestas(AArchivo: Integer; const AEvaluacion: TEvaluacion): string;
var
  LResultados: TArray<TResultadoEvaluacion>;
  LResultado: TResultadoEvaluacion;
begin
  LResultados := TEvaluaciones.Resultados(AEvaluacion.Id);
  Result := '<h3>' + Tr('Respuestas') + '</h3>';
  for LResultado in LResultados do
    if (LResultado.Tipo = 'pregunta') and (LResultado.Respuesta <> '') then
      Result := Result + '<details><summary>' + Esc(LResultado.Modelo) + ' · ' + Esc(LResultado.Prompt) + '</summary><pre>' +
        Esc(Copy(LResultado.Respuesta, 1, MaxRespuestaMostrada)) + IfThen(Length(LResultado.Respuesta) > MaxRespuestaMostrada,
        #10 + Tr('(recortada)'), '') + '</pre></details>';
  if (AArchivo > 0) and not TEvaluadorModelos.EnMarcha and (TEvaluadorModelos.Pendientes(AEvaluacion.Id) > 0) then
    Result := Result + '<form method="post" action="/evaluar/continuar" class="ambito" onsubmit="return confirm(''' +
      Tr('Se repetirá solo lo que falta o falló, con los mismos modelos y prompts, y se anotará en esta misma evaluación. ' +
      'Cada modelo se recargará en Ollama. ¿Continuar?') + ''');"><input type="hidden" name="archivo" value="' +
      IntToStr(AArchivo) + '"><input type="hidden" name="id" value="' + IntToStr(AEvaluacion.Id) + '"><button type="submit">' +
      TrF('Continuar evaluación (%d pendientes)', [TEvaluadorModelos.Pendientes(AEvaluacion.Id)]) + '</button></form>';
  if AArchivo > 0 then
    Result := Result + '<form method="post" action="/evaluar/borrar" class="ambito" onsubmit="return confirm(''' +
      Tr('¿Borrar esta evaluación?') + ''');"><input type="hidden" name="archivo" value="' + IntToStr(AArchivo) +
      '"><input type="hidden" name="id" value="' + IntToStr(AEvaluacion.Id) + '"><button type="submit">' +
      Tr('Borrar esta evaluación') + '</button></form>';
end;

/// <summary>
/// El bloque que se refresca solo mientras corre una evaluación de este archivo: estado, historial y tablas. Cada 5 s pide su
/// propio fragmento (htmx); al terminar deja de pedirlo y la página se recarga una vez para activar el botón y las respuestas.
/// </summary>
function BloqueVivo(AArchivo: Integer; const AEvaluaciones: TArray<TEvaluacion>; AHay: Boolean;
  const ASeleccionada: TEvaluacion): string;
var
  LId: Integer;
  LAtributos: string;
begin
  LId := 0;
  if AHay then
    LId := ASeleccionada.Id;
  LAtributos := '';
  if EnVivoDeEsteArchivo(AEvaluaciones) then
    LAtributos := ' hx-get="' + Esc(UrlPagina(AArchivo, '&id=' + IntToStr(LId) + '&sondeo=1')) +
      '" hx-trigger="every 5s" hx-swap="outerHTML"';
  Result := '<div id="evaluacion-viva"' + LAtributos + '>' + EstadoEnMarcha(AArchivo, AEvaluaciones) +
    Historial(AArchivo, AEvaluaciones, LId);
  if AHay then
    Result := Result + Resultado(AArchivo, ASeleccionada);
  Result := Result + '</div>';
end;

procedure Responder(AResponse: TWebResponse; ACodigo: Integer; const ATitulo, ACuerpo: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := TipoHtml;
  // La página de evaluaciones lleva tablas de diez columnas: usa el ancho disponible en vez de las mil unidades de las demás.
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<main class="dependencias">',
    '<main class="dependencias ancho">').Replace('<!--TITULO-->', Esc(ATitulo)).Replace('<!--CONTENIDO-->', ACuerpo);
end;

procedure Redirigir(AResponse: TWebResponse; AArchivo: Integer; const AExtra: string);
begin
  // Post/Redirect/Get: tras la acción el navegador carga la página con un aviso de texto fijo.
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', UrlPagina(AArchivo, AExtra));
  AResponse.Content := '';
end;

class procedure TControladorEvaluar.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo, LTrabajo, LId: Integer;
  LRuta, LAviso, LCuerpo, LBloque: string;
  LEvaluaciones: TArray<TEvaluacion>;
  LSeleccionada: TEvaluacion;
  LHay: Boolean;
begin
  LArchivo := StrToIntDef(ParametroConsulta(ARequest, 'archivo'), 0);
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  // Desde el panel de tareas se llega solo con el id de la evaluación: de ella sale el archivo, si sigue en el índice.
  if (LArchivo <= 0) and (LId > 0) and TEvaluaciones.Obtener(LId, LSeleccionada) then
  begin
    LArchivo := TEvaluaciones.ArchivoIdDe(LSeleccionada.TrabajoId, LSeleccionada.Ruta);
    if LArchivo <= 0 then
    begin
      Responder(AResponse, 200, Tr('Evaluar modelos'), '<p class="meta">' + TrF('El archivo de esta evaluación (%s) ya no ' +
        'está en el índice: se enseña lo que se guardó.', [Esc(LSeleccionada.Ruta)]) + '</p>' + Resultado(0, LSeleccionada) +
        Respuestas(0, LSeleccionada));
      Exit;
    end;
  end;
  if (LArchivo <= 0) or not TEvaluaciones.ArchivoPorId(LArchivo, LTrabajo, LRuta) then
  begin
    Responder(AResponse, 404, Tr('Evaluar modelos'), '<p class="vacio">' + Tr('Elige un archivo desde el visor («Evaluar con ' +
      'modelos») o busca uno en <a href="/buscar">la búsqueda</a>.') + '</p>');
    Exit;
  end;
  LEvaluaciones := TEvaluaciones.Listar(LTrabajo, LRuta, 20);
  LHay := False;
  // Solo se muestra una evaluación de ESTE archivo: un id de otro se ignora y sale la última.
  if LId > 0 then
    LHay := TEvaluaciones.Obtener(LId, LSeleccionada) and (LSeleccionada.TrabajoId = LTrabajo) and (LSeleccionada.Ruta = LRuta);
  if (not LHay) and (Length(LEvaluaciones) > 0) then
  begin
    LSeleccionada := LEvaluaciones[0];
    LHay := True;
  end;
  LBloque := BloqueVivo(LArchivo, LEvaluaciones, LHay, LSeleccionada);

  // Una petición de htmx (el refresco de cada 5 s) recibe solo el bloque. Si la evaluación ya terminó, además se pide recargar
  // la página entera una vez: así vuelve el botón de evaluar y salen las respuestas completas.
  if ARequest.GetFieldByName('HX-Request') <> '' then
  begin
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := LBloque;
    if (ParametroConsulta(ARequest, 'sondeo') = '1') and not EnVivoDeEsteArchivo(LEvaluaciones) then
      AResponse.SetCustomHeader('HX-Refresh', 'true');
    Exit;
  end;

  LAviso := TextoAviso(ParametroConsulta(ARequest, 'aviso'));
  LCuerpo := '<p class="meta">' + TrF('Archivo: <strong>%s</strong> · %s. Pone el mismo archivo y los mismos prompts ' +
    'delante de varios modelos de Ollama y compara tiempos, errores y lo que señala cada uno.',
    [Esc(ExtractFileName(LRuta)), '<a href="/archivo/ver?id=' + IntToStr(LArchivo) + '">' + Tr('ver el archivo') + '</a>']) +
    '</p>' + IfThen(LAviso <> '', '<p class="resumen">' + Esc(LAviso) + '</p>', '') +
    Formulario(LArchivo) + LBloque;
  if LHay then
    LCuerpo := LCuerpo + Respuestas(LArchivo, LSeleccionada);
  Responder(AResponse, 200, Tr('Evaluar modelos'), LCuerpo);
end;

class procedure TControladorEvaluar.Lanzar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo, LTrabajo, LId: Integer;
  LRuta, LMotivo: string;
  LModelos, LPrompts: TArray<string>;
begin
  LArchivo := StrToIntDef(ParametroCuerpo(ARequest, 'archivo'), 0);
  if (LArchivo <= 0) or not TEvaluaciones.ArchivoPorId(LArchivo, LTrabajo, LRuta) then
  begin
    Redirigir(AResponse, LArchivo, '&aviso=no');
    Exit;
  end;
  LModelos := ParametrosCuerpo(ARequest, 'modelo');
  LPrompts := ParametrosCuerpo(ARequest, 'prompt');
  if ModeloDisponibleParaEvaluar and TEvaluadorModelos.Iniciar(LTrabajo, LRuta, LModelos, LPrompts,
    TEvaluadorModelos.FabricaOllama(TAplicacion.Configuracion.OllamaUrl, TAplicacion.Configuracion.EvaluacionTiempoSegundos * 1000,
    TAplicacion.Configuracion.OllamaContextoChat), TAplicacion.Configuracion.HallazgosIAMaxCaracteres,
    TAplicacion.Configuracion.OllamaContextoChat, False, LId, LMotivo) then
    Redirigir(AResponse, LArchivo, '&id=' + IntToStr(LId) + '&aviso=lanzada')
  else
    Redirigir(AResponse, LArchivo, '&aviso=no');
end;

class procedure TControladorEvaluar.Parar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  TEvaluadorModelos.Parar;
  Redirigir(AResponse, StrToIntDef(ParametroCuerpo(ARequest, 'archivo'), 0), '&aviso=parada');
end;

class procedure TControladorEvaluar.Continuar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo, LTrabajo: Integer;
  LRuta, LMotivo: string;
  LEvaluacion: TEvaluacion;
begin
  LArchivo := StrToIntDef(ParametroCuerpo(ARequest, 'archivo'), 0);
  // Solo se continúa una evaluación de ese archivo, con el contexto con el que se lanzó (para que siga siendo comparable).
  if ModeloDisponibleParaEvaluar and TEvaluaciones.ArchivoPorId(LArchivo, LTrabajo, LRuta) and
    TEvaluaciones.Obtener(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0), LEvaluacion) and (LEvaluacion.TrabajoId = LTrabajo) and
    (LEvaluacion.Ruta = LRuta) and TEvaluadorModelos.Continuar(LEvaluacion.Id, TEvaluadorModelos.FabricaOllama(
    TAplicacion.Configuracion.OllamaUrl, TAplicacion.Configuracion.EvaluacionTiempoSegundos * 1000, LEvaluacion.Contexto),
    TAplicacion.Configuracion.HallazgosIAMaxCaracteres, False, LMotivo) then
    Redirigir(AResponse, LArchivo, '&id=' + IntToStr(LEvaluacion.Id) + '&aviso=continuada')
  else
    Redirigir(AResponse, LArchivo, '&aviso=nocontinua');
end;

class procedure TControladorEvaluar.Borrar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo, LTrabajo: Integer;
  LRuta: string;
  LEvaluacion: TEvaluacion;
begin
  LArchivo := StrToIntDef(ParametroCuerpo(ARequest, 'archivo'), 0);
  // Solo se borra una evaluación de ese archivo, y nunca la que se está ejecutando.
  if TEvaluaciones.ArchivoPorId(LArchivo, LTrabajo, LRuta) and
    TEvaluaciones.Obtener(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0), LEvaluacion) and (LEvaluacion.TrabajoId = LTrabajo) and
    (LEvaluacion.Ruta = LRuta) and not (TEvaluadorModelos.EnMarcha and (TEvaluadorModelos.Info.EvaluacionId = LEvaluacion.Id)) then
    TEvaluaciones.Borrar(LEvaluacion.Id);
  Redirigir(AResponse, LArchivo, '&aviso=borrada');
end;

end.
