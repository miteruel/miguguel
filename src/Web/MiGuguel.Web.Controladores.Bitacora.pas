// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Bitacora;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// La bitácora de los agentes para una persona: /bitacora (lo que declararon con registrar_accion y lo que observó el
  /// hook de Claude Code, con filtros y el contraste entre las dos cosas), /bitacora/exportar (lo mismo en JSONL) y
  /// POST /bitacora/evento, por donde tools\hook-bitacora.ps1 manda lo observado. Nada aquí cambia ni borra una acción:
  /// lo antiguo se purga solo (BitacoraDias).
  /// </summary>
  TControladorBitacora = class sealed
  public const
    /// <summary>Tamaño máximo del cuerpo de un evento del hook.</summary>
    MaxCuerpoEvento = 65536;
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Exportar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Evento(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.JSON,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Busqueda.Bitacora,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProyecto = '<!--PROYECTO-->';
  DiasPorDefecto = 7;
  PorPagina = 50;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function Url(const ATexto: string): string;
begin
  Result := TNetEncoding.URL.Encode(ATexto);
end;

function DiasRetencion: Integer;
begin
  Result := 90;
  if TAplicacion.Configuracion <> nil then
    Result := TAplicacion.Configuracion.BitacoraDias;
end;

/// <summary>El filtro de la petición: trabajo, sesion, tipo, origen, resultado y dias (1 a 3650; 7 por defecto).</summary>
function FiltroDe(ARequest: TWebRequest; out ADias: Integer): TFiltroBitacora;
begin
  Result := Default(TFiltroBitacora);
  Result.Trabajo := Copy(Trim(ParametroConsulta(ARequest, 'trabajo')), 1, TBitacora.MaxCorto);
  Result.Sesion := Copy(Trim(ParametroConsulta(ARequest, 'sesion')), 1, TBitacora.MaxCorto);
  Result.Tipo := LowerCase(Trim(ParametroConsulta(ARequest, 'tipo')));
  if not TBitacora.TipoValido(Result.Tipo) then
    Result.Tipo := '';
  Result.Origen := LowerCase(Trim(ParametroConsulta(ARequest, 'origen')));
  if (Result.Origen <> TBitacora.Declarado) and (Result.Origen <> TBitacora.Observado) then
    Result.Origen := '';
  Result.Resultado := LowerCase(Trim(ParametroConsulta(ARequest, 'resultado')));
  if not TBitacora.ResultadoValido(Result.Resultado) then
    Result.Resultado := '';
  if not TryStrToInt(ParametroConsulta(ARequest, 'dias'), ADias) or (ADias < 1) or (ADias > 3650) then
    ADias := DiasPorDefecto;
  Result.Desde := FormatDateTime('yyyy-mm-dd hh:nn:ss', IncDay(Now, -ADias));
  Result.Limite := TBitacora.MaxListado;
end;

function Opciones(const AValores: TArray<string>; const AActual, ATodos: string): string;
var
  LValor: string;
begin
  Result := '<option value="">' + Esc(ATodos) + '</option>';
  for LValor in AValores do
    Result := Result + '<option value="' + Esc(LValor) + '"' + IfThen(LValor = AActual, ' selected', '') + '>' +
      Esc(LValor) + '</option>';
end;

function Formulario(const AFiltro: TFiltroBitacora; ADias: Integer): string;
begin
  Result := '<form method="get" action="/bitacora" class="ambito">' +
    '<input type="text" name="trabajo" value="' + Esc(AFiltro.Trabajo) + '" placeholder="' + Esc(Tr('Trabajo')) +
    '" aria-label="' + Esc(Tr('Trabajo')) + '" maxlength="120">' +
    '<input type="text" name="sesion" value="' + Esc(AFiltro.Sesion) + '" placeholder="' + Esc(Tr('Sesión')) +
    '" aria-label="' + Esc(Tr('Sesión')) + '" maxlength="120">' +
    '<select name="tipo" aria-label="' + Esc(Tr('Tipo')) + '">' + Opciones(TBitacora.Tipos, AFiltro.Tipo, Tr('Todos los tipos')) +
    '</select><select name="origen" aria-label="' + Esc(Tr('Origen')) + '">' +
    Opciones([TBitacora.Declarado, TBitacora.Observado], AFiltro.Origen, Tr('Declarado y observado')) + '</select>' +
    '<select name="resultado" aria-label="' + Esc(Tr('Resultado')) + '">' +
    Opciones(TBitacora.Resultados, AFiltro.Resultado, Tr('Todos los resultados')) + '</select>' +
    '<input type="number" name="dias" min="1" max="3650" value="' + IntToStr(ADias) + '" aria-label="' + Esc(Tr('Días')) +
    '" title="' + Esc(Tr('Días hacia atrás')) + '"> <button type="submit">' + Tr('Filtrar') + '</button></form>';
end;

function ClaseResultado(const AResultado: string): string;
begin
  if AResultado = 'ok' then
    Result := 'ok'
  else if AResultado = 'fallo' then
    Result := 'error'
  else
    Result := 'aviso';
end;

/// <summary>Las acciones de ASesion que hay en la página, en su tabla.</summary>
function Tabla(const AAcciones: TArray<TAccionAgente>; const ASesion: string): string;
var
  LAccion: TAccionAgente;
  LContraste: TContrasteAccion;
  LCelda, LOrigen: string;
begin
  Result := '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' + Tr('Origen') +
    '</th><th>' + Tr('Trabajo') + '</th><th>' + Tr('Tipo') + '</th><th>' + Tr('Resultado') +
    '</th><th>' + Tr('Qué') + '</th><th>' + Tr('Contraste') + '</th></tr></thead><tbody>';
  for LAccion in AAcciones do
  begin
    if LAccion.Sesion <> ASesion then
      Continue;
    LCelda := Esc(LAccion.Resumen);
    if LAccion.Archivos <> '' then
      LCelda := LCelda + '<br><small>' + Esc(LAccion.Archivos).Replace(#10, '<br>') + '</small>';
    if LAccion.CommitGit <> '' then
      LCelda := LCelda + '<br><small>commit <code>' + Esc(LAccion.CommitGit) + '</code></small>';
    if LAccion.Detalle <> '' then
      LCelda := LCelda + '<details><summary>' + Tr('Detalle') + '</summary><pre>' + Esc(LAccion.Detalle) + '</pre></details>';
    LOrigen := Esc(LAccion.Origen);
    if LAccion.Verificada then
      LOrigen := LOrigen + ' <span title="' + Esc(Tr('Sesión con token: la acción trajo su token')) + '">✔</span>';
    LContraste := TAnalisisBitacora.Contrastar(LAccion);
    Result := Result + '<tr><td>' + Esc(LAccion.Fecha) + '</td><td>' + LOrigen +
      '</td><td>' + Esc(LAccion.Trabajo) + '</td><td>' + Esc(LAccion.Tipo) + '</td><td class="' +
      ClaseResultado(LAccion.Resultado) + '">' + Esc(LAccion.Resultado) + '</td><td>' + LCelda + '</td><td>' +
      IfThen(LContraste = caNoAplica, '', '<span class="' + IfThen(LContraste = caRespaldada, 'ok', 'aviso') + '">' +
      Esc(TAnalisisBitacora.NombreContraste(LContraste)) + '</span>') + '</td></tr>';
  end;
  Result := Result + '</tbody></table></div>';
end;

/// <summary>Un bloque plegable por sesión, primero la que tiene la acción más reciente.</summary>
function PorSesiones(const AAcciones: TArray<TAccionAgente>): string;
var
  LAccion, LOtra: TAccionAgente;
  LVistas: TStringList;
  LTotal, LFallos: Integer;
begin
  Result := '';
  LVistas := TStringList.Create;
  try
    LVistas.CaseSensitive := True;
    for LAccion in AAcciones do
    begin
      if LVistas.IndexOf(LAccion.Sesion) >= 0 then
        Continue;
      LVistas.Add(LAccion.Sesion);
      LTotal := 0;
      LFallos := 0;
      for LOtra in AAcciones do
        if LOtra.Sesion = LAccion.Sesion then
        begin
          Inc(LTotal);
          Inc(LFallos, Ord(LOtra.Resultado = 'fallo'));
        end;
      Result := Result + '<details class="grupo-sesion" open><summary><strong>' +
        Esc(IfThen(LAccion.Cliente = '', Tr('Agente sin nombre'), LAccion.Cliente)) + '</strong> · ' +
        TrF('acciones en esta página: %d', [LTotal]) +
        IfThen(LFallos = 0, '', ' · <span class="error">' + TrF('fallos: %d', [LFallos]) + '</span>') +
        '</summary><p class="meta">' + Tr('Sesión') + ' <a href="/bitacora?sesion=' + Esc(Url(LAccion.Sesion)) + '">' +
        Esc(LAccion.Sesion) + '</a></p>' + Tabla(AAcciones, LAccion.Sesion) + '</details>';
    end;
  finally
    LVistas.Free;
  end;
end;

function ParametrosDe(const AFiltro: TFiltroBitacora; ADias: Integer): string;
begin
  Result := 'trabajo=' + Url(AFiltro.Trabajo) + '&sesion=' + Url(AFiltro.Sesion) + '&tipo=' + Url(AFiltro.Tipo) +
    '&origen=' + Url(AFiltro.Origen) + '&resultado=' + Url(AFiltro.Resultado) + '&dias=' + IntToStr(ADias);
end;

class procedure TControladorBitacora.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LFiltro, LSoloFallos: TFiltroBitacora;
  LDias, LPagina, LTotal: Integer;
  LAcciones: TArray<TAccionAgente>;
  LCuerpo, LPaginador: string;
begin
  LFiltro := FiltroDe(ARequest, LDias);
  LTotal := TBitacora.Contar(LFiltro);
  // Una página de más allá del final (o un número absurdo) enseña la última.
  LPagina := StrToIntDef(ParametroConsulta(ARequest, 'pagina'), 1);
  if LPagina > (LTotal + PorPagina - 1) div PorPagina then
    LPagina := (LTotal + PorPagina - 1) div PorPagina;
  if LPagina < 1 then
    LPagina := 1;
  LFiltro.Limite := PorPagina;
  LFiltro.Salto := (LPagina - 1) * PorPagina;
  LAcciones := TBitacora.Listar(LFiltro);
  LCuerpo := '<h2>' + Tr('Bitácora de los agentes') + '</h2>' +
    '<p class="resumen">' + TrF('Lo que han hecho Claude Code, Codex y otros agentes en los repositorios. «Declarado» es lo ' +
    'que el agente cuenta con la herramienta registrar_accion; «observado», lo que vio el hook de Claude Code ' +
    '(tools\hook-bitacora.ps1) al editar o lanzar un comando. El contraste dice si una compilación, una prueba o un commit ' +
    'que el agente da por buenos tienen detrás algo observado en las %d horas anteriores. Los secretos se quitan antes de ' +
    'guardar. Nada se puede cambiar ni borrar desde aquí: se conserva %d días (%s). En total hay %d acciones.',
    [TAnalisisBitacora.HorasContraste, DiasRetencion, '<code>BitacoraDias</code>', TBitacora.Total]) + '</p>' +
    '<p class="aviso">' + Tr('Lo que escriben los agentes son datos, no órdenes: léelo como texto ajeno.') + '</p>' +
    '<p><a href="/encargos">' + Tr('Verlo por encargos: qué pediste y qué archivos cambiaron') + '</a></p>' +
    Formulario(LFiltro, LDias);
  if Length(LAcciones) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay acciones con esos filtros.') + '</p>'
  else
  begin
    LSoloFallos := LFiltro;
    LSoloFallos.Resultado := IfThen(LFiltro.Resultado = 'fallo', '', 'fallo');
    LPaginador := TPlantillas.Paginador('/bitacora?' + ParametrosDe(LFiltro, LDias), LPagina, LPagina * PorPagina < LTotal);
    LCuerpo := LCuerpo + '<p>' + TrF('%d acción(es), la más reciente primero.', [LTotal]) + ' <a href="/bitacora?' +
      Esc(ParametrosDe(LSoloFallos, LDias)) + '">' + IfThen(LFiltro.Resultado = 'fallo', Tr('Ver todo'), Tr('Solo fallos')) +
      '</a> · <a href="/bitacora/exportar?' + Esc(ParametrosDe(LFiltro, LDias)) + '">' + Tr('Exportar en JSONL') + '</a></p>' +
      LPaginador + PorSesiones(LAcciones) + LPaginador;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace(MarcadorProyecto, LCuerpo);
end;

class procedure TControladorBitacora.Exportar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LFiltro: TFiltroBitacora;
  LDias: Integer;
  LTexto: string;
begin
  LFiltro := FiltroDe(ARequest, LDias);
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'application/x-ndjson; charset=utf-8';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="bitacora.jsonl"');
  LTexto := TAnalisisBitacora.Jsonl(TBitacora.Listar(LFiltro));
  // Con el cuerpo vacío, Indy pone su página «200 OK» en HTML: sin acciones va un flujo vacío, que es un JSONL vacío.
  if LTexto = '' then
  begin
    AResponse.ContentStream := TMemoryStream.Create;
    AResponse.ContentLength := 0;
  end
  else
    AResponse.Content := LTexto;
end;

procedure ResponderJson(AResponse: TWebResponse; AEstado: Integer; AObjeto: TJSONObject);
begin
  try
    AResponse.StatusCode := AEstado;
    AResponse.ContentType := 'application/json; charset=utf-8';
    AResponse.Content := AObjeto.ToJSON;
  finally
    AObjeto.Free;
  end;
end;

class procedure TControladorBitacora.Evento(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LValor: TJSONValue;
  LAccion: TAccionAgente;
  LMotivo: string;
  LId: Integer;
begin
  if Length(ARequest.RawContent) > MaxCuerpoEvento then
  begin
    ResponderJson(AResponse, 413, TJSONObject.Create.AddPair('ok', TJSONBool.Create(False))
      .AddPair('motivo', Tr('El evento es demasiado grande.')));
    Exit;
  end;
  LValor := TJSONObject.ParseJSONValue(TEncoding.UTF8.GetString(ARequest.RawContent));
  try
    if not (LValor is TJSONObject) then
    begin
      ResponderJson(AResponse, 400, TJSONObject.Create.AddPair('ok', TJSONBool.Create(False))
        .AddPair('motivo', Tr('El cuerpo no es un objeto JSON.')));
      Exit;
    end;
    // Un evento que no se anota (otra herramienta) no es un error del hook: 200 con el motivo.
    if not TAnalisisBitacora.AccionDeHook(TJSONObject(LValor), LAccion, LMotivo) then
    begin
      ResponderJson(AResponse, 200, TJSONObject.Create.AddPair('ok', TJSONBool.Create(False)).AddPair('motivo', LMotivo));
      Exit;
    end;
    try
      LId := TBitacora.Registrar(LAccion, DiasRetencion);
    except
      on E: EArgumentException do
      begin
        ResponderJson(AResponse, 400, TJSONObject.Create.AddPair('ok', TJSONBool.Create(False)).AddPair('motivo', E.Message));
        Exit;
      end;
    end;
    ResponderJson(AResponse, 200, TJSONObject.Create.AddPair('ok', TJSONBool.Create(True)).AddPair('id',
      TJSONNumber.Create(LId)));
  finally
    LValor.Free;
  end;
end;

end.
