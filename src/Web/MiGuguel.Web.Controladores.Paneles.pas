// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Paneles;

// Páginas /estilo, /comparar y /explicar: presentan herramientas MCP en la web sin copiar su lógica. Cada una llama a la
// misma función que el servidor MCP (LlamarHerramientaAuditada, que también la deja en la auditoría con el cliente
// «web (secciones)») y muestra su texto. Solo lee; /explicar pide la
// explicación al modelo de chat, si está configurado.

interface

uses
  System.JSON,
  Web.HTTPApp;

type
  TControladorPaneles = class sealed
  public
    class procedure Estilo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Comparar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Explicar(ARequest: TWebRequest; AResponse: TWebResponse); static;

    /// <summary>Cuerpo de /estilo: una pestaña por herramienta de estilo y el resultado de la elegida.</summary>
    class function ContenidoEstilo(const ANombreTrabajo, AHerramienta: string; ATrabajoId: Integer): string; static;
    /// <summary>Cuerpo de /comparar: dos selectores y, si hay dos trabajos elegidos, la comparación.</summary>
    class function ContenidoComparar(AIdA, AIdB: Integer): string; static;
    /// <summary>Cuerpo de /explicar: la explicación de una rutina, o el motivo por el que no se puede.</summary>
    class function ContenidoExplicar(ATrabajoId: Integer; const ANombre: string): string; static;

    /// <summary>Texto de una herramienta MCP. AEsError dice si la herramienta ha respondido con error.</summary>
    class function TextoDe(const ANombre: string; AArgumentos: TJSONObject; out AEsError: Boolean): string; static;
    /// <summary>
    /// Como TextoDe, pero las peticiones con la misma herramienta, los mismos argumentos y el mismo idioma que coinciden
    /// en el tiempo comparten una sola ejecución (TLlamadasCompartidas). Para lo que solo lee: las secciones de la web.
    /// </summary>
    class function TextoDeUnaVez(const ANombre: string; AArgumentos: TJSONObject; out AEsError: Boolean): string; static;
    /// <summary>Nombre de la rutina sin clase: TClase.Metodo → Metodo.</summary>
    class function NombreSinClase(const ANombre: string): string; static;
    /// <summary>
    /// El texto de una herramienta escapado para HTML, con cada ruta absoluta de un archivo indexado («E:\x\Uno.pas:12»)
    /// convertida en un enlace al visor (/archivo/ver), en su línea si la lleva. La ruta del texto solo sirve para buscar
    /// el id en el índice: el enlace lleva el id, nunca la ruta. Una ruta que no está en el índice queda como texto. Se
    /// buscan como mucho MaxRutasEnlazadas rutas distintas, todas en una consulta de lectura (no espera al indexador).
    /// </summary>
    class function TextoConEnlaces(const ATexto: string): string; static;
    /// <summary>Id de la respuesta de tiempo agotado de una herramienta («resultado_pendiente id=N»), o 0.</summary>
    class function IdPendiente(const ATexto: string): Integer; static;
    /// <summary>
    /// Si el texto es el error de una herramienta que pasó del límite de tiempo (McpTiempoMaximoSeg), AHtml es un bloque
    /// que se vuelve a pedir solo a /resultado-pendiente cada SegundosEspera y que se sustituye por el resultado en cuanto
    /// está. AEstilo es el prefijo de las clases CSS de la página («asistente», «paneles» o «hw»: -texto y -error).
    /// False (y AHtml vacío) si no es eso.
    /// </summary>
    class function EsperaSiPendiente(const ATexto, AHerramienta: string; AError: Boolean; const AEstilo: string;
      out AHtml: string): Boolean; static;
    /// <summary>
    /// GET /resultado-pendiente?id=N&amp;herramienta=X&amp;estilo=E: el mismo bloque de espera mientras siga en marcha;
    /// el resultado (con resultado_pendiente, que lo entrega una vez) cuando acabe, y entonces deja de preguntar.
    /// </summary>
    class procedure Pendiente(ARequest: TWebRequest; AResponse: TWebResponse); static;
  public const
    SegundosEspera = 5;
    MaxRutasEnlazadas = 200;
  end;

implementation

uses
  System.Generics.Collections,
  System.NetEncoding,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Archivos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.UsoMcp,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.LlamadasCompartidas,
  MiGuguel.Nucleo.ResultadosPendientes,
  MiGuguel.Web.Mcp,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  // Las herramientas de estilo, en el orden de las pestañas. Todas leen el índice y reciben root.
  HerramientasEstilo: array[0..10] of string = (
    'nombres_mejorables', 'excepciones_vacias', 'bloques_comentados', 'mezcla_indentacion', 'cadenas_heredadas',
    'anidamiento', 'aridad_llamadas', 'constantes_repetidas', 'usos_sin_usar', 'unidades_repetidas',
    'unidades_fuera_de_lugar');
  EstiloPaneles =
    '<style>' +
    '.pestanas{display:flex;flex-wrap:wrap;gap:6px;margin:10px 0}' +
    '.pestana{padding:4px 10px;border:1px solid var(--borde);border-radius:999px;text-decoration:none;font-size:13px}' +
    '.pestana.activa{background:var(--acento);color:var(--acento-texto);border-color:var(--acento)}' +
    '.paneles-texto{white-space:pre-wrap;background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);' +
    'padding:12px 14px;font-size:13px;overflow-x:auto}' +
    '.paneles-aviso{color:var(--secundario);font-size:13px;margin:4px 0 8px}' +
    '</style>';

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function EsDeEstilo(const ANombre: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := Low(HerramientasEstilo) to High(HerramientasEstilo) do
    if SameText(HerramientasEstilo[I], ANombre) then
      Exit(True);
end;

/// <summary>Página completa con el layout del panel, el título y el cuerpo.</summary>
procedure Responder(const ATitulo, ACuerpo: string; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(ATitulo))
    .Replace('<!--CONTENIDO-->', EstiloPaneles + ACuerpo);
end;

/// <summary>Nombre de un trabajo por su id. Vacío si no existe.</summary>
function NombreDeTrabajo(AId: Integer): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '';
  if AId <= 0 then
    Exit;
  LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, AId);
  Result := LTrabajo.Nombre;
end;

/// <summary>Lista de trabajos con un enlace a la página ARuta de cada uno, para elegir.</summary>
function Selector(const ARuta, ATexto: string): string;
var
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="paneles-aviso">' + TrF('Elige un trabajo para %s:', [Esc(ATexto)]) + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="' + ARuta + '?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) +
      '</a></li>';
  Result := Result + '</ul>';
end;

class function TControladorPaneles.NombreSinClase(const ANombre: string): string;
var
  P: Integer;
begin
  Result := ANombre;
  P := LastDelimiter('.', ANombre);
  if P > 0 then
    Result := Copy(ANombre, P + 1, MaxInt);
end;

class function TControladorPaneles.TextoConEnlaces(const ATexto: string): string;
  /// <summary>La ruta de una coincidencia, sin el «:línea» si lo lleva; ALinea es esa línea, o 0.</summary>
  function RutaDe(const ACoincidencia: TMatch; out ALinea: Integer): string;
  begin
    Result := ACoincidencia.Value;
    ALinea := 0;
    if ACoincidencia.Groups.Count > 2 then
    begin
      ALinea := StrToIntDef(ACoincidencia.Groups[2].Value, 0);
      Result := Copy(Result, 1, Length(Result) - Length(ACoincidencia.Groups[1].Value));
    end;
  end;

var
  LCoincidencias: TMatchCollection;
  LCoincidencia: TMatch;
  LIds: TDictionary<string, Integer>;
  LRutas: TList<string>;
  LArchivo: TArchivoRuta;
  LSalida: TStringBuilder;
  LClave: string;
  LId, LLinea, LDesde: Integer;
begin
  // Unidad, ruta con puntos en las carpetas o en el nombre (MiGuguel.Web.Mcp.pas): la extensión es la que va seguida de
  // un fin (dos puntos, espacio, paréntesis, coma...). Los espacios valen dentro de la ruta.
  LCoincidencias := TRegEx.Matches(ATexto,
    '[A-Za-z]:\\[^\r\n\t:*?"<>|]+?\.[A-Za-z0-9]{1,8}(?=[:\s),;\]]|$)(:(\d+))?');
  LIds := TDictionary<string, Integer>.Create;
  LRutas := TList<string>.Create;
  LSalida := TStringBuilder.Create;
  try
    // Primero, las rutas distintas; después, todos sus ids de una vez.
    for LCoincidencia in LCoincidencias do
    begin
      LClave := LowerCase(RutaDe(LCoincidencia, LLinea));
      if (LRutas.Count < MaxRutasEnlazadas) and not LIds.ContainsKey(LClave) then
      begin
        LIds.Add(LClave, 0);
        LRutas.Add(LClave);
      end;
    end;
    for LArchivo in TRepositorioArchivos.PorRutas(LRutas.ToArray) do
      LIds.AddOrSetValue(LowerCase(LArchivo.Ruta), LArchivo.Id);
    LDesde := 1;
    for LCoincidencia in LCoincidencias do
    begin
      if not LIds.TryGetValue(LowerCase(RutaDe(LCoincidencia, LLinea)), LId) then
        LId := 0;
      LSalida.Append(Esc(Copy(ATexto, LDesde, LCoincidencia.Index - LDesde)));
      if LId > 0 then
      begin
        LSalida.Append('<a href="/archivo/ver?id=').Append(LId);
        if LLinea > 0 then
          LSalida.Append('&amp;linea=').Append(LLinea);
        LSalida.Append('">').Append(Esc(LCoincidencia.Value)).Append('</a>');
      end
      else
        LSalida.Append(Esc(LCoincidencia.Value));
      LDesde := LCoincidencia.Index + LCoincidencia.Length;
    end;
    LSalida.Append(Esc(Copy(ATexto, LDesde, MaxInt)));
    Result := LSalida.ToString;
  finally
    LSalida.Free;
    LRutas.Free;
    LIds.Free;
  end;
end;

class function TControladorPaneles.IdPendiente(const ATexto: string): Integer;
var
  LCoincidencia: TMatch;
begin
  Result := 0;
  LCoincidencia := TRegEx.Match(ATexto, 'resultado_pendiente id=(\d+)');
  if LCoincidencia.Success then
    Result := StrToIntDef(LCoincidencia.Groups[1].Value, 0);
end;

/// <summary>El prefijo de clases de una página, de una lista cerrada: viene del cliente y acaba en el HTML.</summary>
function EstiloValido(const AEstilo: string): string;
begin
  if MatchStr(AEstilo, ['asistente', 'paneles', 'hw']) then
    Result := AEstilo
  else
    Result := 'asistente';
end;

function BloqueEsperando(AId: Integer; const ATexto, AHerramienta, AEstilo: string): string;
begin
  Result := '<div hx-get="/resultado-pendiente?id=' + IntToStr(AId) + '&amp;herramienta=' +
    TNetEncoding.URL.Encode(AHerramienta) + '&amp;estilo=' + AEstilo + '" hx-trigger="every ' +
    IntToStr(TControladorPaneles.SegundosEspera) + 's" hx-swap="outerHTML"><pre class="' + AEstilo + '-texto">' +
    Esc(ATexto) + '</pre><p class="paneles-aviso">' + Tr('Sigue en segundo plano: el resultado aparecerá aquí solo en ' +
    'cuanto acabe.') + '</p></div>';
end;

class function TControladorPaneles.EsperaSiPendiente(const ATexto, AHerramienta: string; AError: Boolean;
  const AEstilo: string; out AHtml: string): Boolean;
var
  LId: Integer;
begin
  AHtml := '';
  LId := IdPendiente(ATexto);
  Result := AError and (LId > 0);
  if Result then
    AHtml := BloqueEsperando(LId, ATexto, AHerramienta, EstiloValido(AEstilo));
end;

class procedure TControladorPaneles.Pendiente(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LHerramienta, LEstilo, LTexto: string;
  LArgumentos: TJSONObject;
  LError: Boolean;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  // Solo para el texto: la herramienta que se espera ya está guardada con su id.
  LHerramienta := Trim(ParametroConsulta(ARequest, 'herramienta'));
  LEstilo := EstiloValido(ParametroConsulta(ARequest, 'estilo'));
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  if LId <= 0 then
  begin
    AResponse.Content := '<p class="paneles-aviso">' + Tr('Falta el id del resultado pendiente.') + '</p>';
    Exit;
  end;
  LArgumentos := TJSONObject.Create;
  try
    LArgumentos.AddPair('id', TJSONNumber.Create(LId));
    LTexto := TextoDe('resultado_pendiente', LArgumentos, LError);
  finally
    LArgumentos.Free;
  end;
  // resultado_pendiente entrega un resultado terminado y lo olvida: si después de preguntar sigue apuntado, no se ha
  // entregado y sigue en marcha (o acaba de terminar, y la próxima pregunta lo recoge). No se mira el texto, que cambia
  // con el idioma.
  if not LError and TResultadosPendientes.Apuntado(LId) then
    AResponse.Content := BloqueEsperando(LId, LTexto, LHerramienta, LEstilo)
  else
    AResponse.Content := '<pre class="' + LEstilo + '-texto' + IfThen(LError, ' ' + LEstilo + '-error', '') + '">' +
      TextoConEnlaces(IfThen(Trim(LTexto) = '', Tr('(sin resultado)'), LTexto)) + '</pre>';
end;

class function TControladorPaneles.TextoDe(const ANombre: string; AArgumentos: TJSONObject; out AEsError: Boolean): string;
var
  LConocida: Boolean;
  LRespuesta: TJSONObject;
  LContenido: TJSONArray;
  LBloque: TJSONObject;
  LValor: TJSONValue;
begin
  Result := '';
  AEsError := False;
  // Desde la web: no cuenta como uso de un agente (uso_mcp), sino aparte; y queda en la auditoría como las de un agente.
  LRespuesta := LlamarHerramientaAuditada(ANombre, AArgumentos, ClienteSecciones, ouWeb, LConocida);
  try
    if not LConocida then
    begin
      AEsError := True;
      Exit(TrF('La herramienta «%s» no existe.', [ANombre]));
    end;
    if LRespuesta = nil then
      Exit(TrF('Sin respuesta de la herramienta «%s».', [ANombre]));
    LContenido := LRespuesta.GetValue('content') as TJSONArray;
    if (LContenido <> nil) and (LContenido.Count > 0) then
    begin
      LBloque := LContenido.Items[0] as TJSONObject;
      LValor := LBloque.GetValue('text');
      if LValor <> nil then
        Result := LValor.Value;
    end;
    LValor := LRespuesta.GetValue('isError');
    AEsError := (LValor is TJSONBool) and TJSONBool(LValor).AsBoolean;
  finally
    LRespuesta.Free;
  end;
end;

class function TControladorPaneles.TextoDeUnaVez(const ANombre: string; AArgumentos: TJSONObject;
  out AEsError: Boolean): string;
var
  LResultado: TResultadoCompartido;
  LCompartida: Boolean;
begin
  // Si la primera pasa del límite de tiempo, las que esperaban reciben el mismo id pendiente, y resultado_pendiente
  // lo entrega una sola vez: la otra pestaña dirá que ya no está. Es raro y mejor que lanzar dos veces una herramienta
  // de un minuto.
  LResultado := TLlamadasCompartidas.Ejecutar(ANombre + '|' + TIdioma.Actual + '|' + AArgumentos.ToJSON,
    function: TResultadoCompartido
    begin
      Result.Texto := TextoDe(ANombre, AArgumentos, Result.EsError);
    end, LCompartida);
  AEsError := LResultado.EsError;
  Result := LResultado.Texto;
end;

class function TControladorPaneles.ContenidoEstilo(const ANombreTrabajo, AHerramienta: string; ATrabajoId: Integer): string;
var
  LActual, LTexto, LEspera: string;
  LArgumentos: TJSONObject;
  LEsError: Boolean;
  I: Integer;
begin
  LActual := AHerramienta;
  if not EsDeEstilo(LActual) then
    LActual := HerramientasEstilo[0];
  Result := '<p class="paneles-aviso">' + TrF('Trabajo %s. Son pistas para revisar: mira cada una y decide.',
    [Esc(ANombreTrabajo)]) + ' <a href="/estilo">' + Tr('Ver todos los trabajos') + '</a></p><nav class="pestanas">';
  for I := Low(HerramientasEstilo) to High(HerramientasEstilo) do
    Result := Result + '<a class="pestana' + IfThen(SameText(HerramientasEstilo[I], LActual), ' activa', '') +
      '" href="/estilo?trabajo=' + IntToStr(ATrabajoId) + '&herramienta=' + HerramientasEstilo[I] + '">' +
      Esc(HerramientasEstilo[I]) + '</a>';
  Result := Result + '</nav>';

  LArgumentos := TJSONObject.Create;
  try
    LArgumentos.AddPair('root', ANombreTrabajo);
    LTexto := TextoDe(LActual, LArgumentos, LEsError);
  finally
    LArgumentos.Free;
  end;
  if EsperaSiPendiente(LTexto, LActual, LEsError, 'paneles', LEspera) then
    Exit(Result + LEspera);
  Result := Result + '<div class="paneles-texto">' + TextoConEnlaces(LTexto) + '</div>';
end;

class function TControladorPaneles.ContenidoComparar(AIdA, AIdB: Integer): string;
var
  LTrabajos: TArray<TTrabajo>;
  LArgumentos: TJSONObject;
  LTexto: string;
  LEsError: Boolean;

  function Opciones(AIdElegido: Integer): string;
  var
    LT: TTrabajo;
  begin
    Result := '';
    for LT in LTrabajos do
      Result := Result + '<option value="' + IntToStr(LT.Id) + '"' +
        IfThen(LT.Id = AIdElegido, ' selected', '') + '>' + Esc(LT.Nombre) + '</option>';
  end;

begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados para comparar.') + '</p>');
  Result := '<form method="get" action="/comparar" class="ambito"><label>' + Tr('Primer trabajo') + ' <select name="a">' +
    Opciones(AIdA) + '</select></label> <label>' + Tr('Segundo trabajo') + ' <select name="b">' + Opciones(AIdB) +
    '</select></label> <button type="submit">' + Tr('Comparar') + '</button></form>' +
    '<p class="paneles-aviso">' + Tr('Compara archivos por ruta relativa y tamaño. La fecha de modificación indica cuál de ' +
    'los dos tiene más archivos distintos más recientes.') + '</p>';
  if (AIdA <= 0) or (AIdB <= 0) then
    Exit(Result);

  LArgumentos := TJSONObject.Create;
  try
    LArgumentos.AddPair('root_a', NombreDeTrabajo(AIdA));
    LArgumentos.AddPair('root_b', NombreDeTrabajo(AIdB));
    LTexto := TextoDe('comparar_trabajos', LArgumentos, LEsError);
  finally
    LArgumentos.Free;
  end;
  Result := Result + '<div class="paneles-texto">' + TextoConEnlaces(LTexto) + '</div>';
end;

class function TControladorPaneles.ContenidoExplicar(ATrabajoId: Integer; const ANombre: string): string;
var
  LArgumentos: TJSONObject;
  LTexto, LNombreTrabajo, LRutina, LEspera: string;
  LEsError: Boolean;
begin
  LNombreTrabajo := NombreDeTrabajo(ATrabajoId);
  LRutina := NombreSinClase(Trim(ANombre));
  if (LNombreTrabajo = '') or (LRutina = '') then
    Exit('<p class="vacio">' + Tr('Elige una rutina para explicarla.') + '</p>');
  Result := '<p class="paneles-aviso">' + TrF('Rutina «%s» del trabajo %s. La explicación la escribe el modelo de chat: ' +
    'compárala con el código.', [Esc(LRutina), Esc(LNombreTrabajo)]) + '</p>';
  LArgumentos := TJSONObject.Create;
  try
    LArgumentos.AddPair('root', LNombreTrabajo);
    LArgumentos.AddPair('name', LRutina);
    LTexto := TextoDe('explicar_rutina', LArgumentos, LEsError);
  finally
    LArgumentos.Free;
  end;
  if EsperaSiPendiente(LTexto, 'explicar_rutina', LEsError, 'paneles', LEspera) then
    Result := Result + LEspera
  else if LEsError then
    Result := Result + '<p class="vacio">' + Esc(LTexto) + '</p>'
  else
    Result := Result + '<div class="paneles-texto">' + TextoConEnlaces(LTexto) + '</div>';
end;

class procedure TControladorPaneles.Estilo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LNombre, LCuerpo: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LNombre := NombreDeTrabajo(LId);
  if LNombre = '' then
    LCuerpo := Selector('/estilo', Tr('revisar su estilo'))
  else
    LCuerpo := ContenidoEstilo(LNombre, ParametroConsulta(ARequest, 'herramienta'), LId);
  Responder(Tr('Estilo'), LCuerpo, AResponse);
end;

class procedure TControladorPaneles.Comparar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  Responder(Tr('Comparar trabajos'), ContenidoComparar(StrToIntDef(ParametroConsulta(ARequest, 'a'), 0),
    StrToIntDef(ParametroConsulta(ARequest, 'b'), 0)), AResponse);
end;

class procedure TControladorPaneles.Explicar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  Responder(Tr('Explicar rutina'), ContenidoExplicar(StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0),
    ParametroConsulta(ARequest, 'name')), AResponse);
end;

end.
