// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Progreso;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Detalle de un trabajo: sus fases en orden (indexado, resúmenes, entidades, embeddings), con estado, progreso,
  /// elemento actual, motivo si se omite y tiempo. Mientras el trabajo está activo, el fragmento se vuelve a pedir
  /// cada segundo; al terminar, la página deja de actualizarse sola.
  /// </summary>
  TControladorProgreso = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Fragmento(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Añade una extensión al trabajo, reindexa y devuelve el panel de tipos actualizado.</summary>
    class procedure AnadirTipo(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.DateUtils,
  System.Math,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.TiposArchivo,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Fases,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.Vaciado,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Rafagas,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProgreso = '<!--PROGRESO-->';

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function NombreFase(const AFase: string): string;
begin
  if AFase = TFasesTrabajo.Indexado then
    Result := Tr('Indexación')
  else if AFase = TFasesTrabajo.Resumenes then
    Result := Tr('Resúmenes')
  else if AFase = TFasesTrabajo.Entidades then
    Result := Tr('Entidades')
  else
    Result := Tr('Embeddings');
end;

function TextoEstado(const AEstado: string): string;
begin
  if AEstado = TFasesTrabajo.EstadoEnCurso then
    Result := Tr('En curso')
  else if AEstado = TFasesTrabajo.EstadoTerminada then
    Result := Tr('Terminada')
  else if AEstado = TFasesTrabajo.EstadoOmitida then
    Result := Tr('Omitida')
  else
    Result := Tr('Pendiente');
end;

/// <summary>Tiempo transcurrido de una fase: hasta su fin, o hasta ahora si sigue en curso.</summary>
function TextoTiempo(AInicio, AFin: TDateTime): string;
var
  LSegundos: Int64;
  LFinal: TDateTime;
begin
  if AInicio <= 0 then
    Exit('');
  if AFin > 0 then
    LFinal := AFin
  else
    LFinal := Now;
  LSegundos := SecondsBetween(LFinal, AInicio);
  if LSegundos >= 3600 then
    Result := Format('%d h %02d min', [LSegundos div 3600, (LSegundos mod 3600) div 60])
  else if LSegundos >= 60 then
    Result := Format('%d min %02d s', [LSegundos div 60, LSegundos mod 60])
  else
    Result := Format('%d s', [LSegundos]);
end;

function FilaFase(const AFase: TFaseTrabajo; AYaHechos: Int64): string;
var
  LProgreso: string;
begin
  if (AFase.Total = 0) and (AFase.Estado = TFasesTrabajo.EstadoTerminada) and (AYaHechos >= 0) then
  begin
    // Terminó sin nada nuevo que hacer: se dice cuánto había ya hecho de antes.
    if AYaHechos = 0 then
      LProgreso := Tr('nada que hacer')
    else
      LProgreso := TrF('sin pendientes · %d ya hechos', [AYaHechos]);
  end
  else if AFase.Total > 0 then
    LProgreso := '<progress value="' + IntToStr(AFase.Procesados) + '" max="' + IntToStr(AFase.Total) + '"></progress> ' +
      IntToStr(AFase.Procesados) + ' / ' + IntToStr(AFase.Total) + ' (' +
      IntToStr(Min(100, AFase.Procesados * 100 div AFase.Total)) + ' %)'
  else if (AFase.Estado = TFasesTrabajo.EstadoEnCurso) and (AFase.Procesados > 0) then
    // Total aún desconocido (p. ej. recorriendo): se muestra lo visto hasta ahora.
    LProgreso := TrF('%d vistos', [AFase.Procesados])
  else
    LProgreso := '';
  Result := '<tr><td>' + NombreFase(AFase.Fase) + '</td><td>' + TextoEstado(AFase.Estado);
  if (AFase.Estado = TFasesTrabajo.EstadoOmitida) and (AFase.Motivo <> '') then
    Result := Result + '<br><span class="ruta">' + Esc(AFase.Motivo) + '</span>';
  Result := Result + '</td><td>' + LProgreso + '</td><td class="ruta">' + Esc(AFase.Elemento) + '</td><td>' +
    TextoTiempo(AFase.Inicio, AFase.Fin) + '</td></tr>';
end;

function TextoTamano(ABytes: Int64): string;
begin
  if ABytes >= 1024 * 1024 then
    Result := FormatFloat('0.0', ABytes / (1024 * 1024)) + ' MB'
  else if ABytes >= 1024 then
    Result := FormatFloat('0.0', ABytes / 1024) + ' KB'
  else
    Result := IntToStr(ABytes) + ' B';
end;

/// <summary>Extensión sin punto, en minúsculas, de 1 a 16 letras o números.</summary>
function ExtensionValida(const AExtension: string): Boolean;
var
  I: Integer;
begin
  if not (Length(AExtension) in [1..16]) then
    Exit(False);
  for I := 1 to Length(AExtension) do
    if not CharInSet(AExtension[I], ['a'..'z', '0'..'9']) then
      Exit(False);
  Result := True;
end;

function EnTrabajo(const ATrabajo: TTrabajo; const AExtension: string): Boolean;
var
  LExtension: string;
begin
  Result := False;
  for LExtension in ATrabajo.Extensiones do
    if SameText(LExtension, AExtension) then
      Exit(True);
end;

function ClaseNivel(ANivel: TNivelTipo): string;
begin
  case ANivel of
    ntAnalisisCompleto: Result := 'tipo-analisis';
    ntFormato: Result := 'tipo-formato';
    ntSoloTexto: Result := 'tipo-texto';
  else
    Result := 'tipo-binario';
  end;
end;

/// <summary>Panel de tipos de archivo de la carpeta del trabajo, coloreados por interpretabilidad.</summary>
function PanelTipos(const ATrabajo: TTrabajo; const AAviso: string): string;
var
  LTipos: TArray<TTipoArchivo>;
  LTipo: TTipoArchivo;
  LAccion, LConfirmar, LFilas: string;
begin
  LTipos := TTiposArchivo.Recuento(ATrabajo.RutaRaiz, ATrabajo.Exclusiones);
  LFilas := '';
  for LTipo in LTipos do
  begin
    if EnTrabajo(ATrabajo, LTipo.Extension) then
      LAccion := Tr('Sí')
    else
    begin
      LConfirmar := '';
      if LTipo.Nivel = ntNoInterpretable then
        LConfirmar := ' hx-confirm="' + Tr('Este tipo parece binario: añadirlo solo indexará su nombre. ¿Añadirlo igualmente?') +
          '"';
      LAccion := '<form class="en-linea" hx-post="/trabajos/progreso/tipos" hx-target="#tipos" hx-swap="outerHTML"' +
        LConfirmar + '><input type="hidden" name="id" value="' + IntToStr(ATrabajo.Id) +
        '"><input type="hidden" name="extension" value="' + Esc(LTipo.Extension) +
        '"><button type="submit">' + Tr('Añadir y reindexar') + '</button></form>';
    end;
    LFilas := LFilas + '<tr class="' + ClaseNivel(LTipo.Nivel) + '"><td>.' + Esc(LTipo.Extension) + '</td><td>' +
      IntToStr(LTipo.Archivos) + '</td><td>' + TextoTamano(LTipo.Bytes) + '</td><td>' +
      TTiposArchivo.TextoNivel(LTipo.Nivel) + '</td><td>' + LAccion + '</td></tr>';
  end;

  Result := '<section id="tipos" class="tipos"><h3>' + Tr('Tipos de archivo en la carpeta') + '</h3>' +
    '<p class="resumen">' + Tr('<span class="leyenda tipo-analisis">Verde</span> análisis completo. ' +
    '<span class="leyenda tipo-formato">Azul</span> formato: se lee su contenido con un adaptador. ' +
    '<span class="leyenda tipo-texto">Ámbar</span> texto sin analizador: se indexan sus líneas. ' +
    '<span class="leyenda tipo-binario">Gris</span> binario: no aporta texto buscable.') + '</p>';
  if AAviso <> '' then
    Result := Result + '<p class="aviso">' + Esc(AAviso) + '</p>';
  if LFilas = '' then
    Result := Result + '<p class="resumen">' + Tr('No hay archivos con extensión en la carpeta, o todos están excluidos.') +
      '</p>'
  else
    Result := Result + '<table class="tabla tipos-tabla"><thead><tr><th>' + Tr('Extensión') + '</th><th>' + Tr('Archivos') +
      '</th><th>' + Tr('Tamaño') + '</th><th>' + Tr('Se interpretaría como') + '</th><th>' + Tr('En el trabajo') +
      '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
  Result := Result + '</section>';
end;

/// <summary>Enlaces a los análisis de este trabajo: mapa de capas, cambios juntos e informe descargable.</summary>
function EnlacesTrabajo(AId: Integer): string;
var
  LId: string;
begin
  LId := IntToStr(AId);
  Result := '<p class="acciones-pagina"><a href="/mapa?id=' + LId + '">' + Tr('Mapa de capas') + '</a> · ' +
    '<a href="/cochange?id=' + LId + '">' + Tr('Cambios juntos') + '</a> · ' +
    '<a href="/informe?id=' + LId + '">' + Tr('Informe de revisión (Markdown)') + '</a></p>';
end;

/// <summary>Estado del trabajo en castellano, como se muestra en la lista de trabajos.</summary>
function TextoEstadoTrabajo(const AEstado: string): string;
begin
  if AEstado = EstadoEnCola then Result := Tr('En cola')
  else if AEstado = EstadoEjecutando then Result := Tr('Ejecutando')
  else if AEstado = EstadoPausado then Result := Tr('Pausado')
  else if AEstado = EstadoCancelado then Result := Tr('Cancelado')
  else if AEstado = EstadoTerminado then Result := Tr('Terminado')
  else if AEstado = EstadoInterrumpido then Result := Tr('Interrumpido')
  else if AEstado = EstadoError then Result := Tr('Error')
  else Result := Tr('Inactivo');
end;

function TextoTipo(const ATipo: string): string;
begin
  if ATipo = TipoTrabajoParcelas then
    Result := Tr('parcelas')
  else
    Result := Tr('código');
end;

/// <summary>Fragmento con las fases del trabajo. Solo pide actualizaciones mientras el trabajo está activo.</summary>
/// <summary>Porcentaje como texto para CSS: siempre con punto, aunque la región use coma.</summary>
function PorcentajeCss(AValor: Double): string;
begin
  Result := StringReplace(FormatFloat('0.0', AValor), ',', '.', [rfReplaceAll]) + '%';
end;

/// <summary>
/// Línea de tiempo de las fases de un trabajo: cada fase es una barra sobre el intervalo total de la indexación.
/// Una fase en curso llega hasta ahora. Sin fases con inicio, no se dibuja nada.
/// </summary>
function LineaDeTiempo(const AFases: TArray<TFaseTrabajo>): string;
var
  LFase: TFaseTrabajo;
  LInicioTotal, LFinTotal, LAhora, LFinFase, LSpan: TDateTime;
  LIzquierda, LAncho: Double;
begin
  Result := '';
  LAhora := Now;
  LInicioTotal := 0;
  LFinTotal := 0;
  for LFase in AFases do
  begin
    if LFase.Inicio <= 0 then
      Continue;
    if (LInicioTotal = 0) or (LFase.Inicio < LInicioTotal) then
      LInicioTotal := LFase.Inicio;
    if LFase.Fin > 0 then
      LFinFase := LFase.Fin
    else
      LFinFase := LAhora;
    if LFinFase > LFinTotal then
      LFinTotal := LFinFase;
  end;
  if (LInicioTotal = 0) or (LFinTotal <= LInicioTotal) then
    Exit;
  LSpan := LFinTotal - LInicioTotal;

  Result := '<div class="linea-tiempo"><p class="resumen">' +
    Tr('Cada barra es una fase sobre el tiempo total de la indexación.') + '</p>';
  for LFase in AFases do
  begin
    if LFase.Inicio <= 0 then
      Continue;
    if LFase.Fin > 0 then
      LFinFase := LFase.Fin
    else
      LFinFase := LAhora;
    LIzquierda := (LFase.Inicio - LInicioTotal) / LSpan * 100;
    LAncho := (LFinFase - LFase.Inicio) / LSpan * 100;
    if LAncho < 0.5 then
      LAncho := 0.5;
    Result := Result + '<div style="display:flex;align-items:center;gap:.5rem;margin:.2rem 0">' +
      '<span style="width:11rem">' + NombreFase(LFase.Fase) + '</span>' +
      '<div style="position:relative;flex:1;height:.9rem;background:#e5e7eb;border-radius:3px">' +
      '<span style="position:absolute;top:0;height:100%;left:' + PorcentajeCss(LIzquierda) + ';width:' +
      PorcentajeCss(LAncho) + ';background:#3b82f6;border-radius:3px" title="' + TextoTiempo(LFase.Inicio, LFase.Fin) +
      '"></span></div></div>';
  end;
  Result := Result + '</div>';
end;

function FragmentoDeTrabajo(AId: Integer): string;
var
  LTrabajo: TTrabajo;
  LFases: TArray<TFaseTrabajo>;
  LFase: TFaseTrabajo;
  LActivo: Boolean;
  LAtributos, LError, LDescanso: string;
  LDescansos: TArray<TDescansoActivo>;
  LActual: TDescansoActivo;
begin
  LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, AId);
  LFases := TFasesTrabajo.Listar(TFabricaConexiones.Conexion, AId);
  LActivo := (LTrabajo.Estado = EstadoEjecutando) or (LTrabajo.Estado = EstadoPausado);
  LAtributos := 'id="fases"';
  if LActivo then
    LAtributos := LAtributos + ' hx-get="/trabajos/progreso/fragmento?id=' + IntToStr(AId) +
      '" hx-trigger="every 1s" hx-swap="outerHTML"';
  LError := ' · <a href="/trabajos/informe?id=' + IntToStr(AId) + '">' + Tr('Informe HTML') + '</a>';
  if LTrabajo.UltimoError <> '' then
    LError := LError + ' · ' + TrF('último error: %s', [Esc(LTrabajo.UltimoError)]);

  // Si alguna fase está en una pausa de ráfaga (ver «Ráfagas» en Estado), se dice, para que no parezca colgado.
  LDescanso := '';
  if LActivo then
  begin
    LDescansos := TRafagas.DescansosActivos;
    for LActual in LDescansos do
      LDescanso := LDescanso + '<p class="resumen">' + TrF('<strong>Descansando</strong> (ráfaga %s): quedan %d s y sigue.',
        [Esc(LActual.Etiqueta), (LActual.RestanteMs + 999) div 1000]) + '</p>';
  end;

  Result := '<div ' + LAtributos + '><p class="resumen">' + TrF('Tipo: %s · Estado del trabajo: <strong>%s</strong>',
    [TextoTipo(LTrabajo.Tipo), Esc(TextoEstadoTrabajo(LTrabajo.Estado))]) + LError + '</p>' + LDescanso +
    LineaDeTiempo(LFases) +
    '<table class="tabla fases"><thead><tr><th>' + Tr('Fase') + '</th><th>' + Tr('Estado') + '</th><th>' + Tr('Progreso') +
    '</th><th>' + Tr('Elemento actual') + '</th><th>' + Tr('Tiempo') + '</th></tr></thead><tbody>';
  for LFase in LFases do
    Result := Result + FilaFase(LFase, TFasesTrabajo.YaHechos(TFabricaConexiones.Conexion, AId, LFase.Fase, not LActivo));
  Result := Result + '</tbody></table></div>';
end;

class procedure TControladorProgreso.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LTrabajo: TTrabajo;
  LCuerpo, LFechas: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  try
    LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  except
    on E: ETrabajoInvalido do
    begin
      AResponse.StatusCode := 404;
      AResponse.ContentType := TipoHtml;
      AResponse.Content := TPlantillas.Renderizar('progreso.html').Replace(MarcadorProgreso,
        '<p class="aviso">' + Tr('Ese trabajo no existe. Vuelve a <a href="/trabajos">Trabajos</a>.') + '</p>');
      Exit;
    end;
  end;

  LFechas := '';
  if LTrabajo.FechaInicio <> '' then
  begin
    LFechas := '<p class="resumen">' + TrF('Empezó: %s', [Esc(LTrabajo.FechaInicio)]);
    if LTrabajo.FechaFin <> '' then
      LFechas := LFechas + ' · ' + TrF('terminó: %s', [Esc(LTrabajo.FechaFin)]);
    LFechas := LFechas + '</p>';
  end;
  LCuerpo := '<h2>' + Esc(LTrabajo.Nombre) + '</h2><p class="ruta">' + Esc(LTrabajo.RutaRaiz) + '</p>' + LFechas +
    EnlacesTrabajo(LId) + FragmentoDeTrabajo(LId) + PanelTipos(LTrabajo, '');

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('progreso.html').Replace(MarcadorProgreso, LCuerpo);
end;

class procedure TControladorProgreso.AnadirTipo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LExtension, LAviso: string;
  LTrabajo: TTrabajo;
begin
  LId := StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0);
  LExtension := LowerCase(Trim(ParametroCuerpo(ARequest, 'extension'))).TrimLeft(['.']);
  LAviso := '';
  try
    LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
    if not ExtensionValida(LExtension) then
      raise ETrabajoInvalido.Create(Tr('La extensión solo puede tener letras y números.'));
    if EnTrabajo(LTrabajo, LExtension) then
      raise ETrabajoInvalido.Create(Tr('Ese tipo ya está en el trabajo.'));
    if TAplicacion.Gestor.EstaActivo(LId) then
      raise ETrabajoInvalido.Create(Tr('Un trabajo activo no se puede cambiar. Pausa o cancela antes.'));
    if TVaciados.Activo(LId) then
      raise ETrabajoInvalido.Create(Tr('Este trabajo se está vaciando. Para antes de añadir tipos.'));
    LTrabajo.Extensiones := LTrabajo.Extensiones + [LExtension];
    TRepositorioTrabajos.Actualizar(TFabricaConexiones.Conexion, LTrabajo);
    TAplicacion.Gestor.Encolar(LId);
    LAviso := TrF('Tipo .%s añadido. El trabajo se reindexa.', [LExtension]);
  except
    on E: Exception do
      LAviso := E.Message;
  end;

  try
    LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  except
    on E: ETrabajoInvalido do
    begin
      AResponse.StatusCode := 404;
      AResponse.ContentType := TipoHtml;
      AResponse.Content := '<p class="aviso">' + Tr('Ese trabajo ya no existe.') + '</p>';
      Exit;
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PanelTipos(LTrabajo, LAviso);
end;

class procedure TControladorProgreso.Fragmento(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  try
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := FragmentoDeTrabajo(LId);
  except
    on E: ETrabajoInvalido do
    begin
      AResponse.StatusCode := 404;
      AResponse.ContentType := TipoHtml;
      AResponse.Content := '<p class="aviso">' + Tr('Ese trabajo ya no existe.') + '</p>';
    end;
  end;
end;

end.
