// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Asistentes;

// Páginas que juntan herramientas MCP que hasta ahora solo veía el agente:
// - /antes-del-commit: qué rutinas cambiaron, qué pruebas lo cubren, las preguntas para revisarlo, si se puede confirmar y un
//   mensaje de commit propuesto (este último, solo al pulsar, porque usa el modelo de chat).
// - /planificar: para una tarea descrita con palabras, el plan, dónde va el código nuevo y ejemplos de uso.
// - /seguridad: secretos escritos en el código y archivos .pas que Delphi leería mal (sin BOM), con un botón para corregirlos.
// - /mapas: pantallas (formularios y sus eventos), tablas SQL que usa el código y el carnet del proyecto.
// - /historia: tendencias y cobertura del trabajo; de una unidad, sus pruebas y un esqueleto; de una rutina, su rastro.
// - /mantenimiento: cuánto tardará reindexar, el historial de resúmenes repetido y volver a analizar el código.
// Además sirve secciones sueltas a otras páginas (/calidad, /estado) con la misma ruta /asistentes/seccion.
// No copian la lógica: cada sección llama a la herramienta MCP por su nombre (TControladorPaneles.TextoDe) y se carga aparte
// con htmx, así una sección lenta (git, el modelo) no retrasa a las demás. El cliente solo manda el id del trabajo, textos
// (una unidad, una rutina, una frase) y el nombre de una sección o acción de una lista cerrada; nunca una ruta de archivo.
// Las tres acciones que escriben (reanalizar, borrar el historial repetido, clasificar la pureza con el modelo) van por POST
// con confirmación, y la puerta de LlamarHerramienta las frena si el servidor o el trabajo están en solo lectura.

interface

uses
  System.JSON,
  Web.HTTPApp;

type
  /// <summary>Lo que una sección puede recibir: el nombre del trabajo (ya resuelto desde su id) y los textos del cliente.</summary>
  TDatosSeccion = record
    Raiz, Base, Tarea, Nombre, Unidad, Rutina, Afirmacion: string;
  end;

  TControladorAsistentes = class sealed
  public
    class procedure AntesDelCommit(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Planificar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Seguridad(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Mapas(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Historia(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Mantenimiento(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Fragmento htmx de una sección (GET /asistentes/seccion), salvo las de /seguridad.</summary>
    class procedure SeccionRevision(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Fragmento htmx de una sección de /seguridad.</summary>
    class procedure SeccionSeguridad(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /seguridad/bom-corregir: pasa a UTF-8 con BOM los .pas que bom_revisar señala (los calcula el servidor).</summary>
    class procedure CorregirBom(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /asistentes/accion (trabajo, accion): reanalizar, limpiar_historial o pureza_lanzar.</summary>
    class procedure Accion(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// La herramienta MCP de una sección y sus argumentos (el llamador los libera). nil si la sección no existe o le falta lo
    /// que necesita (la tarea, el nombre, la unidad...). Pública para las pruebas.
    /// </summary>
    class function ArgumentosDeSeccion(const ASeccion: string; const ADatos: TDatosSeccion;
      out AHerramienta: string): TJSONObject; static;
    /// <summary>La herramienta y los argumentos de una acción que escribe (con confirmar=1). nil si no existe.</summary>
    class function ArgumentosDeAccion(const AAccion, ARaiz: string; out AHerramienta: string): TJSONObject; static;
    /// <summary>True si la sección no necesita trabajo (las que miran todos los trabajos o el registro).</summary>
    class function SeccionSinTrabajo(const ASeccion: string): Boolean; static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Bom,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Controladores.Paneles,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  SeccionesRevision: array[0..23] of string = ('puerta', 'diff', 'cobertura', 'preguntas', 'mensaje', 'plan', 'donde',
    'ejemplos', 'pantallas', 'tablas', 'carnet', 'tendencias', 'cobertura_tests', 'pruebas_unidad', 'esqueleto', 'rastro',
    'prever', 'historial', 'estructuras', 'pureza', 'copias', 'atajos', 'verificar', 'lento');
  SeccionesSeguridad: array[0..1] of string = ('secretos', 'bom');
  SeccionesSinTrabajo: array[0..4] of string = ('ejemplos', 'esqueleto', 'copias', 'atajos', 'lento');
  Acciones: array[0..2] of string = ('reanalizar', 'limpiar_historial', 'pureza_lanzar');
  Estilo =
    '<style>' +
    '.asistente-seccion{margin:14px 0}' +
    '.asistente-seccion h2{font-size:16px;margin:0 0 4px}' +
    '.asistente-texto{white-space:pre-wrap;background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);' +
    'padding:10px 12px;font-size:13px;overflow-x:auto;margin:6px 0}' +
    '.asistente-error{border-color:var(--peligro,#c0392b)}' +
    '.asistente-aviso{color:var(--secundario);font-size:13px;margin:2px 0 6px}' +
    '.asistente-form{display:flex;flex-wrap:wrap;gap:8px;align-items:flex-end;margin:8px 0 14px}' +
    '.asistente-form label{display:flex;flex-direction:column;font-size:13px;gap:2px}' +
    '.asistente-form textarea{min-width:420px;min-height:60px}' +
    '</style>';

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function Url(const ATexto: string): string;
begin
  Result := TNetEncoding.URL.Encode(ATexto);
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

/// <summary>El trabajo del parámetro «trabajo» (su id). False si no hay o no existe.</summary>
function TrabajoDe(ARequest: TWebRequest; out ATrabajo: TTrabajo; APorCuerpo: Boolean = False): Boolean;
var
  LId: Integer;
begin
  if APorCuerpo then
    LId := StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0)
  else
    LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  Result := False;
  ATrabajo := Default(TTrabajo);
  if LId <= 0 then
    Exit;
  ATrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  Result := ATrabajo.Id = LId;
end;

/// <summary>Un desplegable con los trabajos, el elegido marcado.</summary>
function OpcionesTrabajo(AElegido: Integer): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '';
  for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
    Result := Result + '<option value="' + IntToStr(LTrabajo.Id) + '"' + IfThen(LTrabajo.Id = AElegido, ' selected', '') + '>' +
      Esc(LTrabajo.Nombre) + '</option>';
end;

/// <summary>Formulario GET con el selector de trabajo, AExtra (más campos) y el botón.</summary>
function FormularioTrabajo(const ARuta: string; AElegido: Integer; const AExtra, ABoton: string): string;
begin
  Result := '<form class="asistente-form" method="get" action="' + ARuta + '"><label>' + Tr('Trabajo') + '<select name="trabajo">' +
    OpcionesTrabajo(AElegido) + '</select></label>' + AExtra + '<button type="submit">' + Esc(ABoton) + '</button></form>';
end;

/// <summary>Una sección que se carga sola (htmx) desde ARuta, con su título y una frase de qué es.</summary>
function Seccion(const ATitulo, AQueEs, ARuta: string): string;
begin
  Result := '<section class="asistente-seccion"><h2>' + Esc(ATitulo) + '</h2><p class="asistente-aviso">' + Esc(AQueEs) +
    '</p><div hx-get="' + Esc(ARuta) + '" hx-trigger="load" hx-swap="innerHTML"><p class="asistente-aviso">' + Tr('Calculando…') + '</p>' +
    '</div></section>';
end;

/// <summary>Un botón que hace POST /asistentes/accion con confirmación y deja la respuesta en su lugar.</summary>
function BotonAccion(const AAccion: string; ATrabajoId: Integer; const ATexto, AConfirmacion: string): string;
var
  LId: string;
begin
  LId := 'accion-' + AAccion;
  Result := '<div id="' + LId + '"><form hx-post="/asistentes/accion" hx-target="#' + LId + '" hx-swap="innerHTML" ' +
    'hx-confirm="' + Esc(AConfirmacion) + '"><input type="hidden" name="trabajo" value="' + IntToStr(ATrabajoId) + '">' +
    '<input type="hidden" name="accion" value="' + AAccion + '"><button type="submit">' + Esc(ATexto) + '</button></form></div>';
end;

function EsDe(const ASeccion: string; const ALista: array of string): Boolean;
begin
  Result := MatchStr(ASeccion, ALista);
end;

function Bloque(const ATexto, AHerramienta: string; AError: Boolean): string;
var
  LTexto: string;
begin
  // Pasó del límite de tiempo: en vez de dejar el error, se espera al resultado.
  if TControladorPaneles.EsperaSiPendiente(ATexto, AHerramienta, AError, 'asistente', Result) then
    Exit;
  LTexto := ATexto;
  if Trim(LTexto) = '' then
    LTexto := Tr('(sin resultado)');
  Result := '<pre class="asistente-texto' + IfThen(AError, ' asistente-error', '') + '">' +
    TControladorPaneles.TextoConEnlaces(LTexto) + '</pre>';
  if AHerramienta <> '' then
    Result := Result + '<p class="asistente-aviso">' + TrF('Herramienta MCP: <code>%s</code>', [Esc(AHerramienta)]) + '</p>';
end;

/// <summary>El texto de la herramienta de la sección, en un bloque; con borde de error si la herramienta falló.</summary>
function TextoDeSeccion(const ASeccion: string; const ADatos: TDatosSeccion): string;
var
  LHerramienta, LTexto: string;
  LArgumentos: TJSONObject;
  LError: Boolean;
begin
  LArgumentos := TControladorAsistentes.ArgumentosDeSeccion(ASeccion, ADatos, LHerramienta);
  if LArgumentos = nil then
    Exit('<p class="asistente-aviso">' + Tr('Falta lo que esta sección necesita.') + '</p>');
  try
    // Una recarga o dos pestañas no lanzan dos veces la misma herramienta: la segunda espera a la primera.
    LTexto := TControladorPaneles.TextoDeUnaVez(LHerramienta, LArgumentos, LError);
  finally
    LArgumentos.Free;
  end;
  Result := Bloque(LTexto, LHerramienta, LError);
end;

function DatosDe(ARequest: TWebRequest; const ARaiz: string): TDatosSeccion;
begin
  Result := Default(TDatosSeccion);
  Result.Raiz := ARaiz;
  Result.Base := Trim(ParametroConsulta(ARequest, 'base'));
  Result.Tarea := Trim(ParametroConsulta(ARequest, 'tarea'));
  Result.Nombre := Trim(ParametroConsulta(ARequest, 'nombre'));
  Result.Unidad := Trim(ParametroConsulta(ARequest, 'unidad'));
  Result.Rutina := Trim(ParametroConsulta(ARequest, 'rutina'));
  Result.Afirmacion := Trim(ParametroConsulta(ARequest, 'afirmacion'));
end;

class function TControladorAsistentes.SeccionSinTrabajo(const ASeccion: string): Boolean;
begin
  Result := EsDe(ASeccion, SeccionesSinTrabajo);
end;

class function TControladorAsistentes.ArgumentosDeSeccion(const ASeccion: string; const ADatos: TDatosSeccion;
  out AHerramienta: string): TJSONObject;
var
  LDatos: TDatosSeccion;
begin
  // Un texto de solo espacios cuenta como vacío.
  LDatos := ADatos;
  LDatos.Raiz := Trim(LDatos.Raiz);
  LDatos.Base := Trim(LDatos.Base);
  LDatos.Tarea := Trim(LDatos.Tarea);
  LDatos.Nombre := Trim(LDatos.Nombre);
  LDatos.Unidad := Trim(LDatos.Unidad);
  LDatos.Rutina := Trim(LDatos.Rutina);
  LDatos.Afirmacion := Trim(LDatos.Afirmacion);
  AHerramienta := '';
  Result := nil;
  if ASeccion = 'puerta' then
    AHerramienta := 'puerta_de_commit'
  else if ASeccion = 'diff' then
    AHerramienta := 'diff_semantico'
  else if ASeccion = 'cobertura' then
    AHerramienta := 'cobertura_de_cambio'
  else if ASeccion = 'preguntas' then
    AHerramienta := 'preguntas_revision'
  else if ASeccion = 'mensaje' then
    AHerramienta := 'mensaje_de_commit'
  else if (ASeccion = 'plan') and (LDatos.Tarea <> '') then
    AHerramienta := 'plan_de_cambio'
  else if (ASeccion = 'donde') and (LDatos.Tarea <> '') then
    AHerramienta := 'donde_va_esto'
  else if (ASeccion = 'ejemplos') and (LDatos.Nombre <> '') then
    AHerramienta := 'ejemplos_de_uso'
  else if ASeccion = 'secretos' then
    AHerramienta := 'secretos'
  else if ASeccion = 'bom' then
    AHerramienta := 'bom_revisar'
  else if ASeccion = 'pantallas' then
    AHerramienta := 'pantallas'
  else if ASeccion = 'tablas' then
    AHerramienta := 'tablas_sql'
  else if ASeccion = 'carnet' then
    AHerramienta := 'carnet_proyecto'
  else if ASeccion = 'tendencias' then
    AHerramienta := 'tendencias'
  else if ASeccion = 'cobertura_tests' then
    AHerramienta := 'cobertura_tests'
  else if (ASeccion = 'pruebas_unidad') and (LDatos.Unidad <> '') then
    AHerramienta := 'pruebas_de_unidad'
  else if (ASeccion = 'esqueleto') and (LDatos.Unidad <> '') then
    AHerramienta := 'esqueleto_tests'
  else if (ASeccion = 'rastro') and (LDatos.Rutina <> '') then
    AHerramienta := 'rastro_rutina'
  else if ASeccion = 'prever' then
    AHerramienta := 'prever_indexacion'
  else if ASeccion = 'historial' then
    // Sin confirmar, limpiar_historial_resumenes solo cuenta lo que borraría.
    AHerramienta := 'limpiar_historial_resumenes'
  else if ASeccion = 'estructuras' then
    AHerramienta := 'analizar_estructuras'
  else if ASeccion = 'pureza' then
    AHerramienta := 'pureza_rutinas'
  else if ASeccion = 'copias' then
    AHerramienta := 'copias_entre_proyectos'
  else if ASeccion = 'atajos' then
    AHerramienta := 'atajos_busqueda'
  else if (ASeccion = 'verificar') and (LDatos.Afirmacion <> '') then
    AHerramienta := 'verificar_afirmacion'
  else if ASeccion = 'lento' then
    AHerramienta := 'por_que_lento';
  if AHerramienta = '' then
    Exit;
  Result := TJSONObject.Create;
  // Las que no van sobre un trabajo.
  if ASeccion = 'ejemplos' then
  begin
    Result.AddPair('name', LDatos.Nombre);
    Result.AddPair('limit', TJSONNumber.Create(10));
    Exit;
  end;
  if ASeccion = 'esqueleto' then
  begin
    Result.AddPair('unit', LDatos.Unidad);
    Exit;
  end;
  if (ASeccion = 'copias') or (ASeccion = 'atajos') then
  begin
    Result.AddPair('limit', TJSONNumber.Create(20));
    Exit;
  end;
  if ASeccion = 'lento' then
  begin
    Result.AddPair('minutos', TJSONNumber.Create(30));
    Exit;
  end;
  Result.AddPair('root', LDatos.Raiz);
  // La base de git (una rama, una etiqueta, un commit); la validan las propias herramientas.
  if ((ASeccion = 'diff') or (ASeccion = 'cobertura')) and (LDatos.Base <> '') then
    Result.AddPair('base', LDatos.Base);
  if ASeccion = 'preguntas' then
    Result.AddPair('limit', TJSONNumber.Create(15));
  if ASeccion = 'cobertura_tests' then
    Result.AddPair('limit', TJSONNumber.Create(30));
  if ASeccion = 'plan' then
    Result.AddPair('tarea', LDatos.Tarea);
  if ASeccion = 'donde' then
    Result.AddPair('descripcion', LDatos.Tarea);
  if ASeccion = 'pruebas_unidad' then
    Result.AddPair('unidad', LDatos.Unidad);
  if ASeccion = 'rastro' then
    Result.AddPair('name', LDatos.Rutina);
  if ASeccion = 'pureza' then
    Result.AddPair('modo', 'resumen');
  if ASeccion = 'verificar' then
    Result.AddPair('afirmacion', LDatos.Afirmacion);
end;

class function TControladorAsistentes.ArgumentosDeAccion(const AAccion, ARaiz: string; out AHerramienta: string): TJSONObject;
begin
  AHerramienta := '';
  Result := nil;
  if AAccion = 'reanalizar' then
    AHerramienta := 'reanalizar_codigo'
  else if AAccion = 'limpiar_historial' then
    AHerramienta := 'limpiar_historial_resumenes'
  else if AAccion = 'pureza_lanzar' then
    AHerramienta := 'pureza_rutinas'
  else
    Exit;
  Result := TJSONObject.Create;
  Result.AddPair('root', ARaiz);
  if AAccion = 'limpiar_historial' then
    Result.AddPair('confirmar', '1');
  if AAccion = 'pureza_lanzar' then
  begin
    Result.AddPair('modo', 'lanzar');
    Result.AddPair('confirmar', '1');
  end;
end;

class procedure TControladorAsistentes.AntesDelCommit(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LBase, LParametros, LCuerpo: string;
  LHay: Boolean;
begin
  LHay := TrabajoDe(ARequest, LTrabajo);
  LBase := Trim(ParametroConsulta(ARequest, 'base'));
  LCuerpo := '<p class="resumen">' + Tr('Lo que conviene mirar antes de confirmar los cambios de un trabajo que está en git: ' +
    'qué rutinas cambiaron, qué pruebas los cubren, qué preguntar al revisarlo y si se puede confirmar. Solo lee.') + '</p>' +
    FormularioTrabajo('/antes-del-commit', LTrabajo.Id, '<label>' + Tr('Comparar con (vacío: lo que no está confirmado)') +
    '<input name="base" value="' + Esc(LBase) + '" placeholder="' + Tr('HEAD, main, una etiqueta...') + '"></label>', Tr('Ver'));
  if LHay then
  begin
    LParametros := 'trabajo=' + IntToStr(LTrabajo.Id) + '&base=' + Url(LBase);
    LCuerpo := LCuerpo +
      Seccion(Tr('¿Se puede confirmar?'), Tr('Lo que falta antes del commit: compilación, pruebas, archivos sin indexar...'),
        '/asistentes/seccion?seccion=puerta&' + LParametros) +
      Seccion(Tr('Qué cambió, por rutinas'), Tr('Las rutinas añadidas, quitadas o cambiadas, no las líneas.'),
        '/asistentes/seccion?seccion=diff&' + LParametros) +
      Seccion(Tr('Qué pruebas lo cubren'), Tr('Para cada rutina cambiada, las pruebas que la ejercitan y las que faltan.'),
        '/asistentes/seccion?seccion=cobertura&' + LParametros) +
      Seccion(Tr('Preguntas para revisarlo'), Tr('Lo que una persona debería preguntarse al leer el cambio.'),
        '/asistentes/seccion?seccion=preguntas&' + LParametros) +
      '<section class="asistente-seccion"><h2>' + Tr('Mensaje de commit') + '</h2><p class="asistente-aviso">' +
      Tr('Lo propone el modelo de chat configurado; solo se pide al pulsar.') +
      '</p><div id="asistente-mensaje"><button hx-get="/asistentes/seccion?seccion=mensaje&' +
      Esc(LParametros) + '" hx-target="#asistente-mensaje" hx-swap="innerHTML">' + Tr('Proponer un mensaje') +
      '</button></div></section>';
  end;
  Responder(Tr('Antes del commit'), LCuerpo, AResponse);
end;

class procedure TControladorAsistentes.Planificar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LTarea, LNombre, LParametros, LCuerpo: string;
  LHay: Boolean;
begin
  LHay := TrabajoDe(ARequest, LTrabajo);
  LTarea := Trim(ParametroConsulta(ARequest, 'tarea'));
  LNombre := Trim(ParametroConsulta(ARequest, 'nombre'));
  LCuerpo := '<p class="resumen">' + Tr('Describe con tus palabras lo que quieres hacer y MiGuguel propone los pasos, en qué ' +
    'unidad iría el código nuevo y, si le das un nombre, cómo se usa ya en el proyecto. Solo lee.') + '</p>' +
    FormularioTrabajo('/planificar', LTrabajo.Id, '<label>' + Tr('Qué quieres hacer') + '<textarea name="tarea" placeholder="' +
    Tr('Por ejemplo: exportar los hallazgos a CSV desde su página') + '">' + Esc(LTarea) + '</textarea></label><label>' +
    Tr('Un nombre parecido (opcional)') +
    '<input name="nombre" value="' + Esc(LNombre) + '" placeholder="TExportador.Exportar"></label>', Tr('Planificar'));
  if LHay and (LTarea <> '') then
  begin
    LParametros := 'trabajo=' + IntToStr(LTrabajo.Id) + '&tarea=' + Url(LTarea) + '&nombre=' + Url(LNombre);
    LCuerpo := LCuerpo +
      Seccion(Tr('Plan del cambio'), Tr('Los pasos, las unidades que tocaría y lo que conviene probar.'),
        '/asistentes/seccion?seccion=plan&' + LParametros) +
      Seccion(Tr('Dónde va el código nuevo'), Tr('Las unidades y carpetas donde encaja, por lo que ya hay en ellas.'),
        '/asistentes/seccion?seccion=donde&' + LParametros);
    if LNombre <> '' then
      LCuerpo := LCuerpo + Seccion(TrF('Ejemplos de uso de «%s»', [LNombre]), Tr('Cómo se usa ya en el proyecto.'),
        '/asistentes/seccion?seccion=ejemplos&' + LParametros);
  end
  else if LHay then
    LCuerpo := LCuerpo + '<p class="asistente-aviso">' + Tr('Escribe qué quieres hacer.') + '</p>';
  Responder(Tr('Planificar un cambio'), LCuerpo, AResponse);
end;

class procedure TControladorAsistentes.Seguridad(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LParametros, LCuerpo: string;
  LHay: Boolean;
begin
  LHay := TrabajoDe(ARequest, LTrabajo);
  LCuerpo := '<p class="resumen">' + Tr('Secretos escritos en el código (claves, tokens, contraseñas) y archivos .pas con ' +
    'acentos que Delphi leería mal. Revisar solo lee; corregir pide confirmación y guarda antes una copia de cada archivo.') +
    '</p>' + FormularioTrabajo('/seguridad', LTrabajo.Id, '', Tr('Revisar'));
  if LHay then
  begin
    LParametros := 'trabajo=' + IntToStr(LTrabajo.Id);
    LCuerpo := LCuerpo +
      Seccion(Tr('Secretos en el código'), Tr('Lo que parece una clave, un token o una contraseña escrita en un archivo ' +
        'indexado.'), '/seguridad/seccion?seccion=secretos&' + LParametros) +
      Seccion(Tr('Codificación de los .pas'), Tr('Los que tienen acentos o ñ y no están en UTF-8 con BOM: Delphi los leería ' +
        'como ANSI.'), '/seguridad/seccion?seccion=bom&' + LParametros);
  end;
  Responder(Tr('Seguridad y codificación'), LCuerpo, AResponse);
end;

class procedure TControladorAsistentes.Mapas(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LParametros, LCuerpo: string;
begin
  LCuerpo := '<p class="resumen">' + Tr('Tres mapas de un trabajo que no salen en otras páginas: las pantallas y sus eventos, ' +
    'las tablas de la base que usa el código y el carnet del proyecto. La ficha de cada carpeta (comandos, requisitos, ' +
    'licencia) está en <a href="/explorar">Explorar</a> → Ficha. Solo lee.') + '</p>';
  if TrabajoDe(ARequest, LTrabajo) then
  begin
    LParametros := 'trabajo=' + IntToStr(LTrabajo.Id);
    LCuerpo := LCuerpo + FormularioTrabajo('/mapas', LTrabajo.Id, '', Tr('Ver')) +
      Seccion(Tr('Pantallas'), Tr('Cada formulario con sus eventos (OnClick...) y la unidad donde está el manejador; avisa de ' +
        'eventos sin código.'), '/asistentes/seccion?seccion=pantallas&' + LParametros) +
      Seccion(Tr('Tablas SQL'), Tr('Las tablas que nombran las consultas SQL del código, con cuántas lecturas y escrituras hay ' +
        'y dónde.'), '/asistentes/seccion?seccion=tablas&' + LParametros) +
      Seccion(Tr('Carnet del proyecto'), Tr('Tamaño, edad del código, archivos más antiguos, lo más discutido y quién decide ' +
        'más.'), '/asistentes/seccion?seccion=carnet&' + LParametros);
  end
  else
    LCuerpo := LCuerpo + FormularioTrabajo('/mapas', 0, '', Tr('Ver'));
  Responder(Tr('Mapas del proyecto'), LCuerpo, AResponse);
end;

class procedure TControladorAsistentes.Historia(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LUnidad, LRutina, LParametros, LCuerpo: string;
  LHay: Boolean;
begin
  LHay := TrabajoDe(ARequest, LTrabajo);
  LUnidad := Trim(ParametroConsulta(ARequest, 'unidad'));
  LRutina := Trim(ParametroConsulta(ARequest, 'rutina'));
  LCuerpo := '<p class="resumen">' + Tr('Cómo evoluciona un trabajo según sus indexaciones guardadas y qué pruebas tiene. ' +
    'Con una unidad, sus pruebas y un esqueleto de test; con una rutina, cómo ha cambiado su firma. Solo lee.') + '</p>' +
    FormularioTrabajo('/historia', LTrabajo.Id, '<label>' + Tr('Unidad (opcional)') + '<input name="unidad" value="' +
    Esc(LUnidad) + '" placeholder="MiGuguel.Datos.Conexion"></label><label>' + Tr('Rutina (opcional)') +
    '<input name="rutina" value="' + Esc(LRutina) + '" placeholder="' + Tr('Calcular, sin clase') + '"></label>', Tr('Ver'));
  if LHay then
  begin
    LParametros := 'trabajo=' + IntToStr(LTrabajo.Id) + '&unidad=' + Url(LUnidad) + '&rutina=' + Url(LRutina);
    if LRutina <> '' then
      LCuerpo := LCuerpo + Seccion(TrF('Rastro de «%s»', [LRutina]), Tr('Cómo ha cambiado su firma en las indexaciones ' +
        'guardadas y cuántas llamadas desde tests tenía en cada momento.'), '/asistentes/seccion?seccion=rastro&' + LParametros);
    if LUnidad <> '' then
      LCuerpo := LCuerpo +
        Seccion(TrF('Pruebas de «%s»', [LUnidad]), Tr('Las pruebas del índice que la usan. Si pasan o no lo dice la suite, no ' +
          'MiGuguel.'), '/asistentes/seccion?seccion=pruebas_unidad&' + LParametros) +
        Seccion(Tr('Esqueleto de pruebas'), Tr('Un esqueleto DUnitX con sus clases y rutinas. Los nombres salen del código: ' +
          'cada prueba hay que escribirla.'),
          '/asistentes/seccion?seccion=esqueleto&' + LParametros);
    LCuerpo := LCuerpo +
      Seccion(Tr('Tendencias del trabajo'), Tr('Cómo cambian archivos, unidades y rutinas entre indexaciones: si el código ' +
        'crece, se simplifica o se fragmenta.'), '/asistentes/seccion?seccion=tendencias&' + LParametros) +
      Seccion(Tr('Cobertura por pruebas'), Tr('Qué parte de las rutinas tiene alguna llamada desde los tests. Cuenta llamadas, ' +
        'no líneas ejecutadas.'),
        '/asistentes/seccion?seccion=cobertura_tests&' + LParametros);
  end;
  Responder(Tr('Historia y pruebas'), LCuerpo, AResponse);
end;

class procedure TControladorAsistentes.Mantenimiento(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LParametros, LCuerpo: string;
begin
  LCuerpo := '<p class="resumen">' + Tr('Cuidar el índice de un trabajo: cuánto tardará reindexarlo, el historial de ' +
    'resúmenes que se repite y volver a analizar su código. Lo que escribe pide confirmación y no se hace con el servidor o el ' +
    'trabajo en solo lectura.') + '</p>';
  if TrabajoDe(ARequest, LTrabajo) then
  begin
    LParametros := 'trabajo=' + IntToStr(LTrabajo.Id);
    LCuerpo := LCuerpo + FormularioTrabajo('/mantenimiento', LTrabajo.Id, '', Tr('Ver')) +
      Seccion(Tr('Cuánto tardará reindexar'), Tr('Según lo que tardó la última indexación completa, por archivo.'),
        '/asistentes/seccion?seccion=prever&' + LParametros) +
      Seccion(Tr('Historial de resúmenes repetido'), Tr('Versiones antiguas de los resúmenes de carpeta con el mismo texto que ' +
        'una más reciente. Primero se cuentan; borrarlas pide confirmación.'), '/asistentes/seccion?seccion=historial&' +
        LParametros) +
      '<section class="asistente-seccion"><h2>' + Tr('Volver a analizar el código') + '</h2><p class="asistente-aviso">' +
      Tr('Marca los .pas, .dpr, .dproj y .dfm del trabajo para que el indexador los vuelva a analizar, sin tocar resúmenes ni ' +
      'entidades, y encola la reindexación. Sirve para rellenar datos que el analizador añadió después.') + '</p>' +
      BotonAccion('reanalizar', LTrabajo.Id, Tr('Volver a analizar el código'), TrF('Se volverá a analizar el código de «%s» y ' +
        'se encolará su reindexación. ¿Seguir?', [LTrabajo.Nombre])) + '</section>';
  end
  else
    LCuerpo := LCuerpo + FormularioTrabajo('/mantenimiento', 0, '', Tr('Ver'));
  Responder(Tr('Mantenimiento de un trabajo'), LCuerpo, AResponse);
end;

class procedure TControladorAsistentes.SeccionRevision(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LSeccion, LHtml: string;
begin
  LSeccion := ParametroConsulta(ARequest, 'seccion');
  if not EsDe(LSeccion, SeccionesRevision) then
  begin
    ResponderFragmento('<p class="asistente-aviso">' + Tr('Sección desconocida.') + '</p>', AResponse);
    Exit;
  end;
  if not TrabajoDe(ARequest, LTrabajo) and not SeccionSinTrabajo(LSeccion) then
  begin
    ResponderFragmento('<p class="asistente-aviso">' + Tr('Elige un trabajo.') + '</p>', AResponse);
    Exit;
  end;
  LHtml := TextoDeSeccion(LSeccion, DatosDe(ARequest, LTrabajo.Nombre));
  // Las dos secciones que, tras mirar, ofrecen escribir: con confirmación, por POST.
  if LSeccion = 'historial' then
    LHtml := LHtml + BotonAccion('limpiar_historial', LTrabajo.Id, Tr('Borrar el historial repetido'),
      TrF('Se borrarán del historial de resúmenes de «%s» las versiones repetidas. No se puede deshacer. ¿Seguir?',
      [LTrabajo.Nombre]))
  else if LSeccion = 'pureza' then
    LHtml := LHtml + BotonAccion('pureza_lanzar', LTrabajo.Id, Tr('Clasificar con el modelo'),
      TrF('Se mandarán al modelo de decisión hasta 300 rutinas de «%s» para clasificarlas, en segundo plano. ¿Seguir?',
      [LTrabajo.Nombre]));
  ResponderFragmento(LHtml, AResponse);
end;

class procedure TControladorAsistentes.Accion(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LAccion, LHerramienta, LTexto: string;
  LArgumentos: TJSONObject;
  LError: Boolean;
begin
  LAccion := ParametroCuerpo(ARequest, 'accion');
  if not EsDe(LAccion, Acciones) then
  begin
    ResponderFragmento('<p class="asistente-aviso">' + Tr('Acción desconocida.') + '</p>', AResponse);
    Exit;
  end;
  if not TrabajoDe(ARequest, LTrabajo, True) then
  begin
    ResponderFragmento('<p class="asistente-aviso">' + Tr('Elige un trabajo.') + '</p>', AResponse);
    Exit;
  end;
  LArgumentos := ArgumentosDeAccion(LAccion, LTrabajo.Nombre, LHerramienta);
  try
    // Si el servidor o el trabajo están en solo lectura, la puerta de LlamarHerramienta lo rechaza y aquí se ve su texto.
    LTexto := TControladorPaneles.TextoDe(LHerramienta, LArgumentos, LError);
  finally
    LArgumentos.Free;
  end;
  ResponderFragmento(Bloque(LTexto, LHerramienta, LError), AResponse);
end;

/// <summary>Los .pas del trabajo que bom_revisar señalaría: los calcula el servidor, nunca vienen del cliente.</summary>
function PorCorregir(ATrabajoId: Integer): TArray<string>;
var
  LEstado: TEstadoBom;
begin
  Result := nil;
  for LEstado in TBomArchivos.Revisar(TBomArchivos.DelTrabajo(ATrabajoId)) do
    Result := Result + [LEstado.Ruta];
end;

class procedure TControladorAsistentes.SeccionSeguridad(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LSeccion, LHtml: string;
  LCuantos: Integer;
begin
  LSeccion := ParametroConsulta(ARequest, 'seccion');
  if not EsDe(LSeccion, SeccionesSeguridad) then
  begin
    ResponderFragmento('<p class="asistente-aviso">' + Tr('Sección desconocida.') + '</p>', AResponse);
    Exit;
  end;
  if not TrabajoDe(ARequest, LTrabajo) then
  begin
    ResponderFragmento('<p class="asistente-aviso">' + Tr('Elige un trabajo.') + '</p>', AResponse);
    Exit;
  end;
  LHtml := TextoDeSeccion(LSeccion, DatosDe(ARequest, LTrabajo.Nombre));
  if LSeccion = 'bom' then
  begin
    LCuantos := Integer(Length(PorCorregir(LTrabajo.Id)));
    if LCuantos > 0 then
      LHtml := LHtml + '<div id="asistente-bom"><form hx-post="/seguridad/bom-corregir" hx-target="#asistente-bom" ' +
        'hx-swap="innerHTML" hx-confirm="' + TrF('Se pasarán %d archivos .pas a UTF-8 con BOM, tras copiar cada original. ' +
        '¿Seguir?', [LCuantos]) + '"><input type="hidden" name="trabajo" value="' + IntToStr(LTrabajo.Id) + '">' +
        '<button type="submit">' + TrF('Corregir %d archivos (UTF-8 con BOM)', [LCuantos]) + '</button></form></div>';
  end;
  ResponderFragmento(LHtml, AResponse);
end;

class procedure TControladorAsistentes.CorregirBom(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
  LArchivos: TArray<string>;
  LArgumentos: TJSONObject;
  LTexto: string;
  LError: Boolean;
begin
  if not TrabajoDe(ARequest, LTrabajo, True) then
  begin
    ResponderFragmento('<p class="asistente-aviso">' + Tr('Elige un trabajo.') + '</p>', AResponse);
    Exit;
  end;
  // Si el servidor o el trabajo están en solo lectura, la puerta de LlamarHerramienta lo rechaza y aquí se ve su texto.
  LArchivos := PorCorregir(LTrabajo.Id);
  if Length(LArchivos) = 0 then
  begin
    ResponderFragmento('<p class="asistente-aviso">' + Tr('No queda ningún archivo por corregir.') + '</p>', AResponse);
    Exit;
  end;
  LArgumentos := TJSONObject.Create;
  try
    LArgumentos.AddPair('root', LTrabajo.Nombre);
    LArgumentos.AddPair('archivos', string.Join(';', LArchivos));
    LArgumentos.AddPair('modo', 'utf8');
    LArgumentos.AddPair('confirmar', '1');
    LTexto := TControladorPaneles.TextoDe('bom_corregir', LArgumentos, LError);
  finally
    LArgumentos.Free;
  end;
  ResponderFragmento(Bloque(LTexto, '', LError), AResponse);
end;

end.
