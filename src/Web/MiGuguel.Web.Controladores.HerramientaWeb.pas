// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.HerramientaWeb;

// Página genérica de cualquier herramienta MCP: /herramienta lista todas, y /herramienta?nombre=X enseña su ficha y un
// formulario hecho de su inputSchema. Así una herramienta sin página propia se puede usar desde el navegador sin escribir
// código para ella.
// Qué se puede ejecutar aquí lo decide su ficha (MiGuguel.Nucleo.Herramientas):
// - las que solo leen, directamente (GET con ejecutar=1);
// - las que escriben, con riesgo medio o alto, por POST con confirmación del navegador; si la herramienta tiene «confirmar»,
//   sale como casilla y sin marcarla solo hace la vista previa;
// - las de riesgo crítico o más, las que ejecutan procesos y «usar», solo desde un agente (o su página propia, si la tienen).
// La llamada va por el mismo camino que la de un agente (TServidorMcp.Procesar, tools/call) con el cliente ClienteWeb: pasa
// por la auditoría, la solo lectura, los módulos, el tope de tamaño y el límite de tiempo, y su uso se cuenta como web.

interface

uses
  System.JSON,
  System.SysUtils,
  Web.HTTPApp,
  MiGuguel.Nucleo.Herramientas;

type
  /// <summary>Cómo se puede usar una herramienta desde esta página.</summary>
  TModoWeb = (mwLeer, mwConfirmar, mwSoloAgente);

  TControladorHerramientaWeb = class sealed
  public
    /// <summary>GET /herramienta: la lista, o la ficha y el formulario de una (y su resultado con ejecutar=1).</summary>
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /herramienta/ejecutar: una herramienta que escribe, tras la confirmación del navegador.</summary>
    class procedure Ejecutar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>El modo de una ficha. Público para las pruebas.</summary>
    class function ModoDe(const AFicha: TFichaHerramienta): TModoWeb; static;
    /// <summary>
    /// Los argumentos de una llamada a partir del inputSchema y de lo que trae el formulario (campos «a_<nombre>»). Los
    /// vacíos no se mandan; integer y number van como número si lo son; boolean, como true o false. El llamador libera.
    /// </summary>
    class function Argumentos(AEsquema: TJSONObject; const ALeer: TFunc<string, string>): TJSONObject; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.NetEncoding,
  System.StrUtils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Web.Controladores.Paneles,
  MiGuguel.Web.Mcp,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  PrefijoCampo = 'a_';
  Estilo =
    '<style>' +
    '.hw-ficha{display:flex;flex-wrap:wrap;gap:6px 14px;font-size:13px;color:var(--secundario);margin:4px 0 10px}' +
    '.hw-form{display:grid;grid-template-columns:minmax(140px,max-content) 1fr;gap:6px 12px;align-items:start;margin:10px 0}' +
    '.hw-form .ayuda{grid-column:2;font-size:12px;color:var(--secundario);margin:-4px 0 4px}' +
    '.hw-form input[type=text],.hw-form select{min-width:320px}' +
    '.hw-texto{white-space:pre-wrap;background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);' +
    'padding:10px 12px;font-size:13px;overflow-x:auto}' +
    '.hw-error{border-color:var(--peligro,#c0392b)}' +
    '.hw-modo{font-size:11px;padding:1px 7px;border-radius:999px;border:1px solid var(--borde);margin-left:6px}' +
    '.hw-lista li{margin:3px 0}' +
    '</style>';

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

procedure Responder(const ATitulo, ACuerpo: string; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(ATitulo))
    .Replace('<!--CONTENIDO-->', Estilo + ACuerpo);
end;

procedure ResponderFragmento(const AHtml: string; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := AHtml;
end;

function GrupoDisponible(const AGrupo: string): Boolean;
begin
  Result := (TAplicacion.Configuracion <> nil) and TModulos.Disponible(AGrupo, TAplicacion.Configuracion.Modulos);
end;

function TextoModo(AModo: TModoWeb): string;
begin
  case AModo of
    mwLeer: Result := Tr('solo lee');
    mwConfirmar: Result := Tr('escribe: pide confirmación');
  else
    Result := Tr('solo desde un agente');
  end;
end;

class function TControladorHerramientaWeb.ModoDe(const AFicha: TFichaHerramienta): TModoWeb;
begin
  if TCatalogoHerramientas.SoloLee(AFicha) then
    Exit(mwLeer);
  // usar ejecuta otra herramienta con su nombre: aquí cada una tiene su propia página.
  if (AFicha.Nombre = 'usar') or (AFicha.Riesgo >= rrCritical) or ContainsText(AFicha.Permisos, 'proceso:ejecutar') then
    Exit(mwSoloAgente);
  Result := mwConfirmar;
end;

class function TControladorHerramientaWeb.Argumentos(AEsquema: TJSONObject; const ALeer: TFunc<string, string>): TJSONObject;
var
  LPropiedades: TJSONObject;
  LPar: TJSONPair;
  LTipo, LValor: string;
  LEntero: Int64;
  LReal: Double;
begin
  Result := TJSONObject.Create;
  if AEsquema = nil then
    Exit;
  LPropiedades := AEsquema.GetValue('properties') as TJSONObject;
  if LPropiedades = nil then
    Exit;
  for LPar in LPropiedades do
  begin
    LValor := Trim(ALeer(PrefijoCampo + LPar.JsonString.Value));
    if LValor = '' then
      Continue;
    LTipo := '';
    if (LPar.JsonValue is TJSONObject) and (TJSONObject(LPar.JsonValue).GetValue('type') <> nil) then
      LTipo := TJSONObject(LPar.JsonValue).GetValue('type').Value;
    if (LTipo = 'integer') and TryStrToInt64(LValor, LEntero) then
      Result.AddPair(LPar.JsonString.Value, TJSONNumber.Create(LEntero))
    else if (LTipo = 'number') and TryStrToFloat(LValor, LReal, TFormatSettings.Invariant) then
      Result.AddPair(LPar.JsonString.Value, TJSONNumber.Create(LReal))
    else if LTipo = 'boolean' then
      Result.AddPair(LPar.JsonString.Value, TJSONBool.Create(SameText(LValor, 'true') or (LValor = '1')))
    else
      Result.AddPair(LPar.JsonString.Value, LValor);
  end;
end;

/// <summary>La descripción de cada herramienta de tools/list, por nombre (las de los grupos activos).</summary>
function Descripciones(out AEsquemas: TDictionary<string, TJSONObject>; out ALista: TJSONObject): TDictionary<string, string>;
var
  LHerramientas: TJSONArray;
  LValor: TJSONValue;
  LHerramienta: TJSONObject;
begin
  Result := TDictionary<string, string>.Create;
  AEsquemas := TDictionary<string, TJSONObject>.Create;
  ALista := ListaHerramientas;
  LHerramientas := ALista.GetValue('tools') as TJSONArray;
  if LHerramientas = nil then
    Exit;
  for LValor in LHerramientas do
  begin
    LHerramienta := LValor as TJSONObject;
    Result.AddOrSetValue(LHerramienta.GetValue('name').Value, LHerramienta.GetValue('description').Value);
    if LHerramienta.GetValue('inputSchema') is TJSONObject then
      AEsquemas.AddOrSetValue(LHerramienta.GetValue('name').Value, TJSONObject(LHerramienta.GetValue('inputSchema')));
  end;
end;

function PrimeraFrase(const ATexto: string): string;
var
  P: Integer;
begin
  P := Pos('. ', ATexto);
  if P > 0 then
    Result := Copy(ATexto, 1, P)
  else
    Result := ATexto;
end;

function Lista: string;
var
  LDescripciones: TDictionary<string, string>;
  LEsquemas: TDictionary<string, TJSONObject>;
  LListado: TJSONObject;
  LFichas: TArray<TFichaHerramienta>;
  LFicha: TFichaHerramienta;
  LGrupo, LDescripcion: string;
  LGrupos: TList<string>;
begin
  LDescripciones := Descripciones(LEsquemas, LListado);
  LGrupos := TList<string>.Create;
  try
    LFichas := TCatalogoHerramientas.Todas;
    TArray.Sort<TFichaHerramienta>(LFichas, TComparer<TFichaHerramienta>.Construct(
      function(const A, B: TFichaHerramienta): Integer
      begin
        Result := CompareText(A.Nombre, B.Nombre);
      end));
    for LFicha in LFichas do
      if not LGrupos.Contains(LFicha.Grupo) then
        LGrupos.Add(LFicha.Grupo);
    LGrupos.Sort;
    Result := '<p class="resumen">' + TrF('Todas las herramientas MCP de MiGuguel, cada una con un formulario hecho de ' +
      'sus parámetros. Las que solo leen se ejecutan directamente; las que escriben piden confirmación; las de riesgo ' +
      'crítico, las que ejecutan procesos y «usar» solo se usan desde un agente. Lo que se ejecuta aquí queda en la ' +
      'auditoría del MCP con el cliente «%s».', [Esc(ClienteWeb)]) + '</p>';
    for LGrupo in LGrupos do
    begin
      if not GrupoDisponible(LGrupo) then
        Continue;
      Result := Result + '<h2>' + Esc(LGrupo) + '</h2><ul class="hw-lista">';
      for LFicha in LFichas do
        if LFicha.Grupo = LGrupo then
        begin
          if not LDescripciones.TryGetValue(LFicha.Nombre, LDescripcion) then
            LDescripcion := '';
          Result := Result + '<li><a href="/herramienta?nombre=' + Esc(LFicha.Nombre) + '"><code>' + Esc(LFicha.Nombre) +
            '</code></a><span class="hw-modo">' + Esc(TextoModo(TControladorHerramientaWeb.ModoDe(LFicha))) + '</span> ' +
            Esc(PrimeraFrase(LDescripcion)) + '</li>';
        end;
      Result := Result + '</ul>';
    end;
  finally
    LGrupos.Free;
    LDescripciones.Free;
    LEsquemas.Free;
    LListado.Free;
  end;
end;

/// <summary>Las opciones de trabajos para un parámetro root, la elegida marcada.</summary>
function OpcionesTrabajo(const AElegido: string): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '<option value=""></option>';
  for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
    Result := Result + '<option' + IfThen(SameText(LTrabajo.Nombre, AElegido), ' selected', '') + '>' +
      Esc(LTrabajo.Nombre) + '</option>';
end;

/// <summary>Los campos del formulario, uno por propiedad del esquema, con lo que el usuario ya escribió.</summary>
function Campos(AEsquema: TJSONObject; const ALeer: TFunc<string, string>): string;
var
  LPropiedades: TJSONObject;
  LObligatorios: TJSONArray;
  LPar: TJSONPair;
  LNombre, LTipo, LAyuda, LValor, LCampo: string;
  LObligatorio: Boolean;
  LValorObligatorio: TJSONValue;
begin
  Result := '';
  if AEsquema = nil then
    Exit;
  LPropiedades := AEsquema.GetValue('properties') as TJSONObject;
  LObligatorios := AEsquema.GetValue('required') as TJSONArray;
  if (LPropiedades = nil) or (LPropiedades.Count = 0) then
    Exit('<p class="ayuda">' + Tr('Esta herramienta no tiene parámetros.') + '</p>');
  for LPar in LPropiedades do
  begin
    LNombre := LPar.JsonString.Value;
    LTipo := '';
    LAyuda := '';
    if LPar.JsonValue is TJSONObject then
    begin
      if TJSONObject(LPar.JsonValue).GetValue('type') <> nil then
        LTipo := TJSONObject(LPar.JsonValue).GetValue('type').Value;
      if TJSONObject(LPar.JsonValue).GetValue('description') <> nil then
        LAyuda := TJSONObject(LPar.JsonValue).GetValue('description').Value;
    end;
    LObligatorio := False;
    if LObligatorios <> nil then
      for LValorObligatorio in LObligatorios do
        if LValorObligatorio.Value = LNombre then
          LObligatorio := True;
    LValor := ALeer(PrefijoCampo + LNombre);
    if LNombre = 'confirmar' then
      LCampo := '<label><input type="checkbox" name="' + PrefijoCampo + 'confirmar" value="1"> ' +
        Tr('Confirmar (sin marcar: vista previa)') + '</label>'
    else if LNombre = 'root' then
      LCampo := '<select name="' + PrefijoCampo + 'root">' + OpcionesTrabajo(LValor) + '</select>'
    else if LTipo = 'boolean' then
      LCampo := '<label><input type="checkbox" name="' + PrefijoCampo + Esc(LNombre) + '" value="true"' +
        IfThen(SameText(LValor, 'true'), ' checked', '') + '> ' + Tr('sí') + '</label>'
    else if (LTipo = 'integer') or (LTipo = 'number') then
      LCampo := '<input type="number" name="' + PrefijoCampo + Esc(LNombre) + '" value="' + Esc(LValor) + '"' +
        IfThen(LTipo = 'number', ' step="any"', '') + '>'
    else
      LCampo := '<input type="text" name="' + PrefijoCampo + Esc(LNombre) + '" value="' + Esc(LValor) + '">';
    Result := Result + '<label>' + Esc(LNombre) + IfThen(LObligatorio, ' *', '') + '</label>' + LCampo +
      '<div class="ayuda">' + Esc(LAyuda) + '</div>';
  end;
end;

/// <summary>Llama a la herramienta como un agente (tools/call), con el cliente de la web. El texto y si es un error.</summary>
function Llamar(const ANombre: string; AArgumentos: TJSONObject; out AEsError: Boolean): string;
var
  LPeticion, LParametros, LRespuesta, LResultado: TJSONObject;
  LContenido: TJSONArray;
  LEstado: Integer;
  LValor: TJSONValue;
begin
  AEsError := True;
  LPeticion := TJSONObject.Create;
  try
    LPeticion.AddPair('jsonrpc', '2.0');
    LPeticion.AddPair('id', TJSONNumber.Create(1));
    LPeticion.AddPair('method', 'tools/call');
    LParametros := TJSONObject.Create;
    LPeticion.AddPair('params', LParametros);
    LParametros.AddPair('name', ANombre);
    LParametros.AddPair('arguments', AArgumentos.Clone as TJSONObject);
    LValor := TJSONObject.ParseJSONValue(TServidorMcp.Procesar(LPeticion.ToJSON, '', ClienteWeb, '', LEstado));
  finally
    LPeticion.Free;
  end;
  try
    if not (LValor is TJSONObject) then
      Exit(Tr('Respuesta no válida del servidor MCP.'));
    LRespuesta := TJSONObject(LValor);
    if LRespuesta.GetValue('error') is TJSONObject then
      Exit(TJSONObject(LRespuesta.GetValue('error')).GetValue('message').Value);
    LResultado := LRespuesta.GetValue('result') as TJSONObject;
    if LResultado = nil then
      Exit(Tr('Respuesta sin resultado.'));
    Result := '';
    LContenido := LResultado.GetValue('content') as TJSONArray;
    if (LContenido <> nil) and (LContenido.Count > 0) and (LContenido.Items[0] is TJSONObject) and
      (TJSONObject(LContenido.Items[0]).GetValue('text') <> nil) then
      Result := TJSONObject(LContenido.Items[0]).GetValue('text').Value;
    AEsError := (LResultado.GetValue('isError') is TJSONBool) and TJSONBool(LResultado.GetValue('isError')).AsBoolean;
  finally
    LValor.Free;
  end;
end;

function BloqueResultado(const ATexto, AHerramienta: string; AError: Boolean): string;
begin
  // Pasó del límite de tiempo: se espera al resultado en vez de dejar el error.
  if TControladorPaneles.EsperaSiPendiente(ATexto, AHerramienta, AError, 'hw', Result) then
    Exit;
  Result := '<pre class="hw-texto' + IfThen(AError, ' hw-error', '') + '">' +
    TControladorPaneles.TextoConEnlaces(IfThen(Trim(ATexto) = '', Tr('(sin resultado)'), ATexto)) + '</pre>';
end;

class procedure TControladorHerramientaWeb.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre, LDescripcion, LCuerpo, LTexto: string;
  LFicha: TFichaHerramienta;
  LModo: TModoWeb;
  LDescripciones: TDictionary<string, string>;
  LEsquemas: TDictionary<string, TJSONObject>;
  LListado, LEsquema, LArgumentos: TJSONObject;
  LLeer: TFunc<string, string>;
  LError: Boolean;
begin
  LNombre := Trim(ParametroConsulta(ARequest, 'nombre'));
  if LNombre = '' then
  begin
    Responder(Tr('Todas las herramientas'), Lista, AResponse);
    Exit;
  end;
  if not TCatalogoHerramientas.Buscar(LNombre, LFicha) then
  begin
    Responder(Tr('Herramienta'), '<p class="vacio">' + TrF('No hay ninguna herramienta llamada «%s».', [Esc(LNombre)]) +
      ' <a href="/herramienta">' + Tr('Ver todas') + '</a></p>', AResponse);
    Exit;
  end;
  LLeer :=
    function(ACampo: string): string
    begin
      Result := ParametroConsulta(ARequest, ACampo);
    end;
  LModo := ModoDe(LFicha);
  LDescripciones := Descripciones(LEsquemas, LListado);
  try
    if not LDescripciones.TryGetValue(LNombre, LDescripcion) or not GrupoDisponible(LFicha.Grupo) then
    begin
      Responder(LNombre, '<p class="vacio">' + TrF('La herramienta es del grupo «%s», que no está disponible en este ' +
        'MiGuguel (clave Modulos o perfil básico).', [Esc(LFicha.Grupo)]) + ' <a href="/herramienta">' + Tr('Ver todas') +
        '</a></p>', AResponse);
      Exit;
    end;
    LEsquemas.TryGetValue(LNombre, LEsquema);
    LCuerpo := '<p><a href="/herramienta">← ' + Tr('Todas las herramientas') + '</a></p><p>' + Esc(LDescripcion) + '</p>' +
      '<div class="hw-ficha"><span>' + Esc(TrF('Grupo: %s', [LFicha.Grupo])) + '</span><span>' +
      Esc(TrF('Riesgo: %s', [TCatalogoHerramientas.NombreRiesgo(LFicha.Riesgo)])) + '</span><span>' +
      Esc(TrF('Confirmación: %s', [TCatalogoHerramientas.NombreConfirmacion(LFicha.Confirmacion)])) + '</span><span>' +
      Esc(TrF('Permisos: %s', [LFicha.Permisos])) + '</span><span>' + Esc(TrF('Aquí: %s', [TextoModo(LModo)])) +
      '</span></div>';
    case LModo of
      mwLeer:
        LCuerpo := LCuerpo + '<form method="get" action="/herramienta"><input type="hidden" name="nombre" value="' +
          Esc(LNombre) + '"><input type="hidden" name="ejecutar" value="1"><div class="hw-form">' + Campos(LEsquema, LLeer) +
          '</div><button type="submit">' + Tr('Ejecutar') + '</button></form>';
      mwConfirmar:
        LCuerpo := LCuerpo + '<form hx-post="/herramienta/ejecutar" hx-target="#hw-resultado" hx-swap="innerHTML" ' +
          'hx-confirm="' + Esc(TrF('«%s» cambia datos. ¿Ejecutarla?', [LNombre])) + '"><input type="hidden" name="nombre" ' +
          'value="' + Esc(LNombre) + '"><div class="hw-form">' + Campos(LEsquema, LLeer) + '</div><button type="submit">' +
          Tr('Ejecutar') + '</button></form>';
    else
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Esta herramienta no se ejecuta desde aquí: ejecuta procesos, tiene ' +
        'riesgo crítico o ejecuta otras herramientas. Úsala desde un agente por MCP (con su propia confirmación) o desde ' +
        'su página, si la tiene.') + '</p><div class="hw-form">' + Campos(LEsquema, LLeer) + '</div>';
    end;
    LCuerpo := LCuerpo + '<div id="hw-resultado">';
    if (LModo = mwLeer) and (ParametroConsulta(ARequest, 'ejecutar') = '1') then
    begin
      LArgumentos := Argumentos(LEsquema, LLeer);
      try
        LTexto := Llamar(LNombre, LArgumentos, LError);
      finally
        LArgumentos.Free;
      end;
      LCuerpo := LCuerpo + '<h2>' + Tr('Resultado') + '</h2>' + BloqueResultado(LTexto, LNombre, LError);
    end;
    LCuerpo := LCuerpo + '</div>';
  finally
    LDescripciones.Free;
    LEsquemas.Free;
    LListado.Free;
  end;
  Responder(LNombre, LCuerpo, AResponse);
end;

class procedure TControladorHerramientaWeb.Ejecutar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre, LTexto, LDescripcion: string;
  LFicha: TFichaHerramienta;
  LDescripciones: TDictionary<string, string>;
  LEsquemas: TDictionary<string, TJSONObject>;
  LListado, LEsquema, LArgumentos: TJSONObject;
  LError: Boolean;
begin
  LNombre := Trim(ParametroCuerpo(ARequest, 'nombre'));
  // Solo las que escriben con riesgo medio o alto; las demás no llegan aquí desde la página, y por POST se rechazan.
  if not TCatalogoHerramientas.Buscar(LNombre, LFicha) or (ModoDe(LFicha) <> mwConfirmar) then
  begin
    ResponderFragmento('<p class="vacio">' + Tr('Esa herramienta no se ejecuta desde aquí.') + '</p>', AResponse);
    Exit;
  end;
  LDescripciones := Descripciones(LEsquemas, LListado);
  try
    if not LDescripciones.TryGetValue(LNombre, LDescripcion) or not LEsquemas.TryGetValue(LNombre, LEsquema) then
    begin
      ResponderFragmento('<p class="vacio">' + Tr('La herramienta no está disponible en este MiGuguel.') + '</p>', AResponse);
      Exit;
    end;
    LArgumentos := Argumentos(LEsquema,
      function(ACampo: string): string
      begin
        Result := ParametroCuerpo(ARequest, ACampo);
      end);
    try
      LTexto := Llamar(LNombre, LArgumentos, LError);
    finally
      LArgumentos.Free;
    end;
  finally
    LDescripciones.Free;
    LEsquemas.Free;
    LListado.Free;
  end;
  ResponderFragmento('<h2>' + Tr('Resultado') + '</h2>' + BloqueResultado(LTexto, LNombre, LError), AResponse);
end;

end.
