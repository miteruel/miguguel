// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.UsoMcp;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /uso-mcp?herramienta=&amp;resultado=: lo que dicen las herramientas MCP auditoria_mcp y uso_herramientas, para
  /// una persona. Con herramienta, primero su ficha (qué hace, parámetros, riesgo, perfiles). Después la auditoría de las
  /// últimas llamadas con filtros; el uso por semana y agente; cada herramienta usada con su total, sus últimas semanas,
  /// errores, tiempos y si dejó de usarse; y las sin usar por grupo, con el motivo que puede explicarlo. Solo lee: la
  /// auditoría no se puede apagar ni borrar desde aquí.
  /// </summary>
  TControladorUsoMcp = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.JSON,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.AuditoriaMcp,
  MiGuguel.Datos.UsoMcp,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Nucleo.PerfilesTrabajo,
  MiGuguel.Web.Mcp.Comun,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProyecto = '<!--PROYECTO-->';
  LimiteFilas = 100;
  /// <summary>Semanas de la tendencia por herramienta, contando la semana en curso.</summary>
  SemanasTendencia = 4;
  Resultados: array[0..5] of string = ('', 'ok', 'error', 'rechazada', 'tiempo_agotado', 'desconocida');

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

/// <summary>Nombre de la herramienta enlazado a esta misma página filtrada por ella (su ficha y sus llamadas).</summary>
function EnlaceHerramienta(const ANombre: string): string;
begin
  Result := '<a href="/uso-mcp?herramienta=' + TNetEncoding.URL.Encode(ANombre) + '">' + Esc(ANombre) + '</a>';
end;

/// <summary>Etiqueta de un resultado de la auditoría. El valor (ok, error...) es el código guardado y no se traduce.</summary>
function NombreResultado(const AResultado: string): string;
begin
  if AResultado = '' then
    Result := Tr('Todos los resultados')
  else if AResultado = 'tiempo_agotado' then
    Result := Tr('tiempo agotado')
  else if AResultado = 'error' then
    Result := Tr('error')
  else if AResultado = 'rechazada' then
    Result := Tr('rechazada')
  else if AResultado = 'desconocida' then
    Result := Tr('desconocida')
  else
    Result := AResultado;
end;

/// <summary>Texto de cada origen del filtro (un Tr por texto, para que el extractor los encuentre).</summary>
function NombreOrigen(AOrigen: TOrigenAuditoria): string;
begin
  case AOrigen of
    oaAgentes: Result := Tr('De los agentes');
    oaWeb: Result := Tr('De las páginas web');
    oaA2A: Result := Tr('De A2A');
  else
    Result := Tr('De todos');
  end;
end;

function Formulario(const AHerramienta, AResultado: string; AOrigen: TOrigenAuditoria): string;
const
  Origenes: array[TOrigenAuditoria] of string = ('agentes', 'web', 'a2a', 'todos');
var
  LResultado: string;
  LSeleccionado: string;
  LOrigen: TOrigenAuditoria;
begin
  Result := '<form method="get" action="/uso-mcp" class="ambito">' +
    '<input type="text" name="herramienta" value="' + Esc(AHerramienta) + '" placeholder="' + Esc(Tr('Herramienta')) +
    '" aria-label="' + Esc(Tr('Herramienta')) + '" maxlength="80"><select name="resultado" aria-label="' +
    Esc(Tr('Resultado')) + '">';
  for LResultado in Resultados do
  begin
    if LResultado = AResultado then
      LSeleccionado := ' selected'
    else
      LSeleccionado := '';
    Result := Result + '<option value="' + LResultado + '"' + LSeleccionado + '>' + Esc(NombreResultado(LResultado)) +
      '</option>';
  end;
  Result := Result + '</select><select name="origen" aria-label="' + Esc(Tr('Origen')) + '">';
  for LOrigen := Low(TOrigenAuditoria) to High(TOrigenAuditoria) do
    Result := Result + '<option value="' + Origenes[LOrigen] + '"' + IfThen(LOrigen = AOrigen, ' selected', '') + '>' +
      NombreOrigen(LOrigen) + '</option>';
  Result := Result + '</select> <button type="submit">' + Tr('Filtrar') + '</button></form>';
end;

function TablaAuditoria(const AEventos: TArray<TEventoAuditoria>): string;
var
  LEvento: TEventoAuditoria;
  LDetalle: string;
begin
  Result := '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' + Tr('Herramienta') +
    '</th><th>' + Tr('Riesgo') + '</th><th>' + Tr('Resultado') + '</th><th>ms</th><th>' + Tr('Cliente') + '</th><th>' +
    Tr('Trabajo') + '</th><th>' + Tr('Argumentos (redactados) y motivo') + '</th></tr></thead><tbody>';
  for LEvento in AEventos do
  begin
    LDetalle := LEvento.Resumen;
    if LEvento.Motivo <> '' then
    begin
      if LDetalle <> '' then
        LDetalle := LDetalle + ' · ';
      LDetalle := LDetalle + LEvento.Motivo;
    end;
    Result := Result + '<tr><td>' + Esc(LEvento.Fecha) + '</td><td>' + EnlaceHerramienta(LEvento.Herramienta) + '</td><td>' +
      Esc(LEvento.Riesgo) + '</td><td>' + Esc(NombreResultado(LEvento.Resultado)) + '</td><td>' + IntToStr(LEvento.Ms) +
      '</td><td>' + Esc(LEvento.Cliente) + '</td><td>' + Esc(LEvento.Trabajo) + '</td><td class="ruta">' + Esc(LDetalle) +
      '</td></tr>';
  end;
  Result := Result + '</tbody></table></div>';
end;

/// <summary>Cuántas llamadas hay de cada resultado entre las filas mostradas, en chips.</summary>
function Chips(const AEventos: TArray<TEventoAuditoria>): string;
var
  LEvento: TEventoAuditoria;
  LCuentas: TDictionary<string, Integer>;
  LResultado: string;
  LNumero: Integer;
begin
  Result := '';
  LCuentas := TDictionary<string, Integer>.Create;
  try
    for LEvento in AEventos do
    begin
      LCuentas.TryGetValue(LEvento.Resultado, LNumero);
      LCuentas.AddOrSetValue(LEvento.Resultado, LNumero + 1);
    end;
    for LResultado in Resultados do
      if (LResultado <> '') and LCuentas.TryGetValue(LResultado, LNumero) then
        Result := Result + '<span class="chip">' + Esc(NombreResultado(LResultado)) + ': ' + IntToStr(LNumero) +
          '</span> ';
  finally
    LCuentas.Free;
  end;
end;

/// <summary>Uso por semana y agente y total por agente, de la auditoría, con la fecha desde la que hay datos.</summary>
function SeccionPorSemana: string;
var
  LFilas: TArray<TUsoAgrupado>;
  LResumenes: TArray<TResumenUso>;
  LResumen: TResumenUso;
  LPrimera: string;
begin
  Result := '<h3>' + Tr('Uso por semana y por agente') + '</h3>';
  LPrimera := TAuditoriaMcp.PrimeraLlamada;
  if LPrimera = '' then
    Exit(Result + '<p class="vacio">' + Tr('Todavía no hay llamadas anotadas.') + '</p>');
  LFilas := TAuditoriaMcp.UsoAgrupado;
  Result := Result + '<p class="resumen">' + TrF('Cuenta las llamadas de la auditoría desde %s. El agente es el nombre ' +
    'del cliente sin la IP ni la versión, y la semana empieza el lunes. Para saber si los agentes usan las herramientas, ' +
    'compara semanas.', [Esc(LPrimera)]) + '</p>';

  LResumenes := TAuditoriaMcp.Resumir(LFilas, True);
  Result := Result + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Semana (lunes)') + '</th><th>' +
    Tr('Agente') + '</th><th>' + Tr('Llamadas') + '</th><th>' + Tr('Herramientas distintas') + '</th><th>' +
    Tr('Con error') + '</th></tr></thead><tbody>';
  for LResumen in LResumenes do
    Result := Result + '<tr><td>' + Esc(LResumen.Semana) + '</td><td>' + Esc(LResumen.Agente) + '</td><td>' +
      IntToStr(LResumen.Llamadas) + '</td><td>' + IntToStr(LResumen.Herramientas) + '</td><td>' +
      IntToStr(LResumen.Errores) + '</td></tr>';
  Result := Result + '</tbody></table></div>';

  LResumenes := TAuditoriaMcp.Resumir(LFilas, False);
  Result := Result + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Agente') + '</th><th>' +
    Tr('Llamadas') + '</th><th>' + Tr('Herramientas distintas') + '</th><th>' + Tr('Con error') + '</th><th>' +
    Tr('Primera') + '</th><th>' + Tr('Última') + '</th></tr></thead><tbody>';
  for LResumen in LResumenes do
    Result := Result + '<tr><td>' + Esc(LResumen.Agente) + '</td><td>' + IntToStr(LResumen.Llamadas) + '</td><td>' +
      IntToStr(LResumen.Herramientas) + '</td><td>' + IntToStr(LResumen.Errores) + '</td><td>' + Esc(LResumen.Primera) +
      '</td><td>' + Esc(LResumen.Ultima) + '</td></tr>';
  Result := Result + '</tbody></table></div>';
end;

function Duracion(AMs: Integer): string;
begin
  if AMs >= 1000 then
    Result := FormatFloat('0.0', AMs / 1000) + ' s'
  else
    Result := IntToStr(AMs) + ' ms';
end;

/// <summary>True si el grupo es de parejas o de coordinación: solo se usa con otro MiGuguel o con varias sesiones.</summary>
function GrupoDeCoordinacion(const AGrupo: string): Boolean;
begin
  Result := (AGrupo = 'equipo') or (AGrupo = 'coordinacion') or (AGrupo = 'gugullm');
end;

function GrupoDisponible(const AGrupo: string): Boolean;
begin
  Result := TModulos.Disponible(AGrupo, TAplicacion.Configuracion.Modulos);
end;

/// <summary>
/// Una fila por herramienta usada: total del contador, llamadas de las últimas semanas, errores, tiempos, última llamada
/// y si dejó de usarse. Rellena AUsadas con los nombres que tienen alguna llamada.
/// </summary>
function SeccionHerramientas(AUsadas: TDictionary<string, Boolean>): string;
var
  LUso: TUsoHerramienta;
  LEstadistica: TEstadisticaHerramienta;
  LTendencia: TTendenciaHerramienta;
  LTotales: TDictionary<string, Integer>;
  LUltimas: TDictionary<string, string>;
  LEstadisticas: TDictionary<string, TEstadisticaHerramienta>;
  LTendencias: TDictionary<string, TTendenciaHerramienta>;
  LNombres: TList<string>;
  LNombre, LFilas, LTexto: string;
  LLunes: TDateTime;
  LDejadas, I: Integer;
begin
  LTotales := TDictionary<string, Integer>.Create;
  LUltimas := TDictionary<string, string>.Create;
  LEstadisticas := TDictionary<string, TEstadisticaHerramienta>.Create;
  LTendencias := TDictionary<string, TTendenciaHerramienta>.Create;
  LNombres := TList<string>.Create;
  try
    for LUso in TUsoMcp.Listar do
    begin
      LTotales.AddOrSetValue(LUso.Nombre, LUso.Llamadas);
      LUltimas.AddOrSetValue(LUso.Nombre, LUso.Ultimo);
    end;
    for LEstadistica in TAuditoriaMcp.PorHerramienta do
    begin
      LEstadisticas.AddOrSetValue(LEstadistica.Herramienta, LEstadistica);
      // Sin contador (base anterior al contador) manda la auditoría; la última llamada es la más reciente de las dos.
      if not LTotales.ContainsKey(LEstadistica.Herramienta) then
        LTotales.Add(LEstadistica.Herramienta, LEstadistica.Llamadas);
      if not LUltimas.TryGetValue(LEstadistica.Herramienta, LTexto) or (LEstadistica.Ultima > LTexto) then
        LUltimas.AddOrSetValue(LEstadistica.Herramienta, LEstadistica.Ultima);
    end;
    for LTendencia in TAuditoriaMcp.Tendencias(TAuditoriaMcp.UsoAgrupado, Now, SemanasTendencia) do
      LTendencias.AddOrSetValue(LTendencia.Herramienta, LTendencia);

    for LNombre in LTotales.Keys do
      if LTotales[LNombre] > 0 then
      begin
        LNombres.Add(LNombre);
        AUsadas.AddOrSetValue(LNombre, True);
      end;
    LNombres.Sort(TComparer<string>.Construct(
      function(const A, B: string): Integer
      begin
        Result := LTotales[B] - LTotales[A];
        if Result = 0 then
          Result := CompareText(A, B);
      end));

    Result := '<h3>' + Tr('Cuántas veces se usa cada herramienta') + '</h3>';
    if LNombres.Count = 0 then
      Exit(Result + '<p class="vacio">' + Tr('Ninguna herramienta se ha usado todavía.') + '</p>');

    LDejadas := 0;
    LFilas := '';
    for LNombre in LNombres do
    begin
      LFilas := LFilas + '<tr><td>' + EnlaceHerramienta(LNombre) + '</td><td>' + Esc(TCatalogoHerramientas.Grupo(LNombre)) +
        '</td><td>' + IntToStr(LTotales[LNombre]) + '</td>';
      if LTendencias.TryGetValue(LNombre, LTendencia) then
        for I := 0 to Integer(High(LTendencia.Semanas)) do
          if LTendencia.Semanas[I] = 0 then
            LFilas := LFilas + '<td>·</td>'
          else
            LFilas := LFilas + '<td>' + IntToStr(LTendencia.Semanas[I]) + '</td>'
      else
        for I := 1 to SemanasTendencia do
          LFilas := LFilas + '<td>·</td>';
      if LEstadisticas.TryGetValue(LNombre, LEstadistica) and (LEstadistica.Llamadas > 0) then
      begin
        LTexto := '';
        if LEstadistica.Errores > 0 then
          LTexto := IntToStr(LEstadistica.Errores) + ' (' + IntToStr(Round(100 * LEstadistica.Errores / LEstadistica.Llamadas)) +
            ' %)';
        if (LEstadistica.Errores > 0) and (LEstadistica.Agotadas > 0) then
          LTexto := LTexto + ', ' + TrF('%d por tiempo', [LEstadistica.Agotadas]);
        LFilas := LFilas + '<td>' + LTexto + '</td><td>' + Duracion(LEstadistica.MsMedio) + ' / ' +
          Duracion(LEstadistica.MsMaximo) + '</td>';
      end
      else
        LFilas := LFilas + '<td></td><td></td>';
      LTexto := '';
      if LUltimas.ContainsKey(LNombre) then
        LTexto := LUltimas[LNombre];
      LFilas := LFilas + '<td>' + Esc(LTexto) + '</td><td>';
      if LTendencias.TryGetValue(LNombre, LTendencia) and LTendencia.DejoDeUsarse then
      begin
        Inc(LDejadas);
        LFilas := LFilas + '<span class="etiqueta">' + Tr('dejó de usarse') + '</span>';
      end;
      LFilas := LFilas + '</td></tr>';
    end;

    Result := Result + '<p class="resumen">' + TrF('%d herramientas con alguna llamada; %d dejaron de usarse (tuvieron ' +
      'llamadas antes y ninguna en las dos últimas semanas). El total sale del contador de llamadas, que no se borra; las ' +
      'semanas, los errores y los tiempos salen de la auditoría, que guarda %d días. El nombre lleva a su ficha y a sus ' +
      'últimas llamadas.', [LNombres.Count, LDejadas, TAplicacion.Configuracion.McpAuditoriaDias]) + '</p>';
    Result := Result + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Herramienta') + '</th><th>' +
      Tr('Grupo') + '</th><th>' + Tr('Total') + '</th>';
    LLunes := TAuditoriaMcp.LunesDe(Now);
    for I := SemanasTendencia - 1 downto 1 do
      Result := Result + '<th>' + TrF('Sem. %s', [FormatDateTime('dd/mm', LLunes - 7 * I)]) + '</th>';
    Result := Result + '<th>' + Tr('Esta semana') + '</th><th>' + Tr('Con error') + '</th><th>' + Tr('Tiempo medio / máx.') +
      '</th><th>' + Tr('Última') + '</th><th>' + Tr('Estado') + '</th></tr></thead><tbody>' + LFilas +
      '</tbody></table></div>';
  finally
    LNombres.Free;
    LTendencias.Free;
    LEstadisticas.Free;
    LUltimas.Free;
    LTotales.Free;
  end;
end;

/// <summary>
/// Las herramientas sin ninguna llamada, por grupo, con el motivo que puede explicarlo: esencial, de operación o
/// emergencia, de parejas o coordinación, o de un grupo apagado. Las que no tienen ninguno son las candidatas a revisar.
/// </summary>
function SeccionSinUsar(AUsadas: TDictionary<string, Boolean>): string;
var
  LFicha: TFichaHerramienta;
  LPorGrupo: TObjectDictionary<string, TList<string>>;
  LLista: TList<string>;
  LGrupos: TArray<string>;
  LGrupo, LNombre, LMotivos, LCuerpo: string;
  LTotal, LOperacion, LCoordinacion, LApagadas, LEsenciales, LSinMotivo: Integer;
begin
  LPorGrupo := TObjectDictionary<string, TList<string>>.Create([doOwnsValues]);
  try
    LTotal := 0;
    for LFicha in TCatalogoHerramientas.Todas do
      if not AUsadas.ContainsKey(LFicha.Nombre) then
      begin
        Inc(LTotal);
        if not LPorGrupo.TryGetValue(LFicha.Grupo, LLista) then
        begin
          LLista := TList<string>.Create;
          LPorGrupo.Add(LFicha.Grupo, LLista);
        end;
        LLista.Add(LFicha.Nombre);
      end;
    Result := '<h3>' + TrF('Sin usar desde que se mide (%d)', [LTotal]) + '</h3>';
    if LTotal = 0 then
      Exit(Result + '<p class="vacio">' + Tr('Todas las herramientas se han usado alguna vez.') + '</p>');

    LOperacion := 0;
    LCoordinacion := 0;
    LApagadas := 0;
    LEsenciales := 0;
    LSinMotivo := 0;
    LCuerpo := '';
    LGrupos := LPorGrupo.Keys.ToArray;
    TArray.Sort<string>(LGrupos);
    for LGrupo in LGrupos do
    begin
      LLista := LPorGrupo[LGrupo];
      LLista.Sort;
      LCuerpo := LCuerpo + '<h4>' + Esc(LGrupo) + ' (' + IntToStr(LLista.Count) + ')';
      if not GrupoDisponible(LGrupo) then
        LCuerpo := LCuerpo + ' <span class="etiqueta">' + Tr('grupo apagado') + '</span>';
      LCuerpo := LCuerpo + '</h4><p>';
      for LNombre in LLista do
      begin
        LMotivos := '';
        if TCatalogoHerramientas.EsEsencial(LNombre) then
        begin
          Inc(LEsenciales);
          LMotivos := LMotivos + ' · ' + Tr('esencial');
        end;
        if TCatalogoHerramientas.EsDeOperacion(LNombre) then
        begin
          Inc(LOperacion);
          LMotivos := LMotivos + ' · ' + Tr('operación');
        end
        else if GrupoDeCoordinacion(LGrupo) then
        begin
          Inc(LCoordinacion);
          LMotivos := LMotivos + ' · ' + Tr('coordinación');
        end
        else if not GrupoDisponible(LGrupo) then
        begin
          Inc(LApagadas);
          LMotivos := LMotivos + ' · ' + Tr('grupo apagado');
        end
        else if not TCatalogoHerramientas.EsEsencial(LNombre) then
          Inc(LSinMotivo);
        LCuerpo := LCuerpo + '<span class="chip">' + EnlaceHerramienta(LNombre);
        if LMotivos <> '' then
          LCuerpo := LCuerpo + ' <small>' + Esc(Copy(LMotivos, 4, MaxInt)) + '</small>';
        LCuerpo := LCuerpo + '</span> ';
      end;
      LCuerpo := LCuerpo + '</p>';
    end;
    Result := Result + '<p class="resumen">' + TrF('%d de operación o emergencia (se llaman cuando algo va mal), %d de ' +
      'parejas o coordinación (solo con otro MiGuguel o con varias sesiones), %d de un grupo apagado en Modulos y %d del ' +
      'juego esencial. Las %d sin ninguna marca son las candidatas a revisar.', [LOperacion, LCoordinacion, LApagadas,
      LEsenciales, LSinMotivo]) + '</p>' + LCuerpo;
  finally
    LPorGrupo.Free;
  end;
end;

/// <summary>Descripción y parámetros de una herramienta, de la lista que anuncia el servidor MCP. False si no está compilada.</summary>
function DescripcionDe(const ANombre: string; out ADescripcion, AParametros: string): Boolean;
var
  LListado, LHerramienta, LEsquema, LPropiedades: TJSONObject;
  LHerramientas, LRequeridos: TJSONArray;
  LValor: TJSONValue;
  LPar: TJSONPair;
  LObligatorio: string;
  I: Integer;
begin
  Result := False;
  ADescripcion := '';
  AParametros := '';
  LListado := TRegistroMcp.Listado;
  if LListado = nil then
    Exit;
  try
    if not LListado.TryGetValue<TJSONArray>('tools', LHerramientas) then
      Exit;
    for LValor in LHerramientas do
    begin
      if not (LValor is TJSONObject) then
        Continue;
      LHerramienta := TJSONObject(LValor);
      if LHerramienta.GetValue<string>('name', '') <> ANombre then
        Continue;
      Result := True;
      ADescripcion := LHerramienta.GetValue<string>('description', '');
      if LHerramienta.TryGetValue<TJSONObject>('inputSchema', LEsquema) and
        LEsquema.TryGetValue<TJSONObject>('properties', LPropiedades) then
      begin
        LObligatorio := ',';
        if LEsquema.TryGetValue<TJSONArray>('required', LRequeridos) then
          for I := 0 to LRequeridos.Count - 1 do
            LObligatorio := LObligatorio + LRequeridos.Items[I].Value + ',';
        for LPar in LPropiedades do
        begin
          AParametros := AParametros + '<li><code>' + Esc(LPar.JsonString.Value) + '</code>';
          if Pos(',' + LPar.JsonString.Value + ',', LObligatorio) > 0 then
            AParametros := AParametros + ' ' + Tr('(obligatorio)');
          if LPar.JsonValue is TJSONObject then
            AParametros := AParametros + ': ' + Esc(TJSONObject(LPar.JsonValue).GetValue<string>('description', ''));
          AParametros := AParametros + '</li>';
        end;
      end;
      Exit;
    end;
  finally
    LListado.Free;
  end;
end;

/// <summary>Ficha de una herramienta: qué hace, sus parámetros, su riesgo y permisos, y en qué perfiles de trabajo sale.</summary>
function SeccionFicha(const ANombre: string): string;
var
  LFicha: TFichaHerramienta;
  LPerfil: TPerfilTrabajo;
  LPaso: TPasoPerfil;
  LDescripcion, LParametros, LPerfiles, LGrupo: string;
begin
  if not TCatalogoHerramientas.Buscar(ANombre, LFicha) then
    Exit('');
  LGrupo := Esc(LFicha.Grupo);
  if not GrupoDisponible(LFicha.Grupo) then
    LGrupo := LGrupo + ' <span class="etiqueta">' + Tr('grupo apagado o sin compilar') + '</span>';
  Result := '<h3>' + TrF('Ficha de %s', [Esc(ANombre)]) + '</h3>';
  if DescripcionDe(ANombre, LDescripcion, LParametros) then
    Result := Result + '<p>' + Esc(LDescripcion) + '</p>'
  else
    Result := Result + '<p class="vacio">' + Tr('No está compilada en este ejecutable.') + '</p>';
  LPerfiles := '';
  for LPerfil in TPerfilesTrabajo.Todos do
    for LPaso in LPerfil.Pasos do
      if LPaso.Herramienta = ANombre then
        LPerfiles := LPerfiles + '<li>' + Esc(LPerfil.Titulo) + ' (<code>' + Esc(LPerfil.Nombre) + '</code>): ' +
          Esc(LPaso.Para) + '</li>';
  Result := Result + '<div class="tabla-ancha"><table class="tabla"><tbody>' +
    '<tr><th>' + Tr('Grupo') + '</th><td>' + LGrupo + '</td></tr>' +
    '<tr><th>' + Tr('Riesgo') + '</th><td>' + Esc(TCatalogoHerramientas.NombreRiesgo(LFicha.Riesgo)) + '</td></tr>' +
    '<tr><th>' + Tr('Confirmación') + '</th><td>' + Esc(TCatalogoHerramientas.NombreConfirmacion(LFicha.Confirmacion)) +
    '</td></tr>' +
    '<tr><th>' + Tr('Permisos') + '</th><td>' + Esc(LFicha.Permisos) + '</td></tr>' +
    '<tr><th>' + Tr('Juego esencial') + '</th><td>' + IfThen(TCatalogoHerramientas.EsEsencial(ANombre), Tr('sí'), Tr('no')) +
    '</td></tr>' +
    '<tr><th>' + Tr('De operación o emergencia') + '</th><td>' +
    IfThen(TCatalogoHerramientas.EsDeOperacion(ANombre), Tr('sí'), Tr('no')) + '</td></tr></tbody></table></div>';
  if LParametros <> '' then
    Result := Result + '<p>' + Tr('Parámetros:') + '</p><ul>' + LParametros + '</ul>';
  if LPerfiles <> '' then
    Result := Result + '<p>' + Tr('Sale en los perfiles de trabajo:') + '</p><ul>' + LPerfiles + '</ul>'
  else
    Result := Result + '<p class="resumen">' + Tr('No sale en ningún perfil de trabajo.') + '</p>';
  Result := Result + '<h3>' + TrF('Últimas llamadas de %s', [Esc(ANombre)]) + '</h3>';
end;

/// <summary>
/// Lo que se ha pedido desde las páginas web y por A2A. No cuenta en lo de arriba: abrir una página no hace pasar por usada
/// una herramienta que ningún agente pide.
/// </summary>
function SeccionOtrosOrigenes: string;
var
  LOrigen: TOrigenUso;
  LUsos: TArray<TUsoHerramienta>;
  LUso: TUsoHerramienta;
  LFilas: string;
begin
  Result := '<h2>' + Tr('Desde la web y A2A') + '</h2><p class="resumen">' + Tr('Herramientas que han llamado las páginas ' +
    'de MiGuguel o un agente por A2A. No cuentan como uso del MCP arriba. Lo anterior a esta separación quedó contado ' +
    'como uso del MCP.') + '</p>';
  LFilas := '';
  for LOrigen in [ouWeb, ouA2A] do
  begin
    LUsos := TUsoMcp.ListarOrigen(LOrigen);
    for LUso in LUsos do
      LFilas := LFilas + '<tr><td>' + TPlantillas.Escapar(TUsoMcp.NombreOrigen(LOrigen)) + '</td><td><code>' +
        TPlantillas.Escapar(LUso.Nombre) + '</code></td><td class="num">' + IntToStr(LUso.Llamadas) + '</td><td>' +
        TPlantillas.Escapar(LUso.Ultimo) + '</td></tr>';
  end;
  if LFilas = '' then
    Result := Result + '<p class="vacio">' + Tr('Todavía no hay llamadas desde la web ni por A2A.') + '</p>'
  else
    Result := Result + '<table><thead><tr><th>' + Tr('Origen') + '</th><th>' + Tr('Herramienta') + '</th><th class="num">' +
      Tr('Llamadas') + '</th><th>' + Tr('Última') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
end;

class procedure TControladorUsoMcp.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LHerramienta: string;
  LResultado: string;
  LOrigen: TOrigenAuditoria;
  LEventos: TArray<TEventoAuditoria>;
  LCuerpo: string;
  I: Integer;
  LValido: Boolean;
  LUsadas: TDictionary<string, Boolean>;
begin
  LHerramienta := Copy(Trim(ParametroConsulta(ARequest, 'herramienta')), 1, 80);
  LResultado := LowerCase(Trim(ParametroConsulta(ARequest, 'resultado')));
  LValido := False;
  for I := Low(Resultados) to High(Resultados) do
    if Resultados[I] = LResultado then
      LValido := True;
  if not LValido then
    LResultado := '';

  // Por defecto, las de los agentes: las secciones de las páginas dejan muchas filas cada vez que se abren.
  TAuditoriaMcp.OrigenDeTexto(ParametroConsulta(ARequest, 'origen'), oaAgentes, LOrigen);
  LEventos := TAuditoriaMcp.Listar(LHerramienta, LResultado, LimiteFilas, LOrigen);

  LCuerpo := '<h2>' + Tr('Uso y auditoría del MCP') + '</h2>' +
    '<p class="resumen">' + TrF('Qué han llamado los clientes MCP (Claude Code, Codex...) a este servidor. Cada llamada ' +
    'deja un registro con la herramienta, su riesgo, cómo acabó y un resumen de los argumentos sin secretos; no se guarda ' +
    'la respuesta. La auditoría está siempre activa, no se puede apagar y se conserva %d días (%s). En total hay %d ' +
    'llamadas anotadas. El uso por semana y por herramienta cuenta solo las de los agentes.',
    [TAplicacion.Configuracion.McpAuditoriaDias, '<code>McpAuditoriaDias</code>', TAuditoriaMcp.Total]) + '</p>' +
    Formulario(LHerramienta, LResultado, LOrigen);
  if LHerramienta <> '' then
    LCuerpo := LCuerpo + SeccionFicha(LHerramienta);

  if Length(LEventos) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay llamadas anotadas con esos filtros.') + '</p>'
  else
    LCuerpo := LCuerpo + '<p>' + TrF('Las %d más recientes:', [Length(LEventos)]) + ' ' + Chips(LEventos) + '</p>' +
      TablaAuditoria(LEventos);

  LUsadas := TDictionary<string, Boolean>.Create;
  try
    LCuerpo := LCuerpo + SeccionPorSemana + SeccionHerramientas(LUsadas) + SeccionSinUsar(LUsadas) + SeccionOtrosOrigenes;
  finally
    LUsadas.Free;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace(MarcadorProyecto, LCuerpo);
end;

end.
