// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Comun;

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.JSON,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Cambio,
{$IFNDEF SIN_REVISION}
{$ENDIF}
{$IFNDEF SIN_REVISION}
{$ENDIF}
{$IFNDEF SIN_REVISION}
{$ENDIF}
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Busqueda.Estilo,
{$IFNDEF SIN_REVISION}
{$ENDIF}
{$IFNDEF SIN_REVISION}
{$ENDIF}
{$IFNDEF SIN_REVISION}
{$ENDIF}
{$IFNDEF SIN_REVISION}
{$ENDIF}
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Busqueda.Federada,
{$IFNDEF SIN_REVISION}
{$ENDIF}
{$IFNDEF SIN_REVISION}
{$ENDIF}
{$IFNDEF SIN_REVISION}
{$ENDIF}
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Ollama;

const
  /// <summary>
  /// Argumento interno con el cliente que llama (dirección y User-Agent). Lo pone TServidorMcp.Procesar en las llamadas a
  /// registrar_accion, quitando el que mande el cliente: así nadie anota acciones a nombre de otro cliente.
  /// </summary>
  ArgumentoClienteMcp = '_cliente';
  /// <summary>Tope de resultados que se devuelven por herramienta. Debe coincidir con TServidorMcp.MaxResultados.</summary>
  MaximoResultadosMcp = 20;

  /// <summary>
  /// Informes de calidad que reúne auditoria_completa, y los que dejan fuera vendor\ por defecto (ver MiGuguel.Datos.Ambito).
  /// Una sola lista: antes estaba copiada en dos sitios y no coincidían (acoplamiento solo estaba en una).
  /// </summary>
  InformesDeCalidad: array[0..12] of string = ('bloques_comentados', 'excepciones_vacias', 'cadenas_heredadas',
    'anidamiento', 'aridad_llamadas', 'mezcla_indentacion', 'sin_prueba', 'constantes_repetidas', 'unidades_dios',
    'nombres_mejorables', 'codigo_dificil', 'muertas_confianza', 'acoplamiento');

function SemanticaDisponible: Boolean;
function Esquema(const APropiedades: array of string; const ARequeridos: array of string): TJSONObject;
function EsquemaSalida(const ANombre: string): TJSONObject;
function ConEstructura(AResultado, AEstructura: TJSONObject): TJSONObject;
function Herramienta(const ANombre, ADescripcion: string; AEsquema: TJSONObject): TJSONObject;
function PerfilActivo: string;
function ArgumentoTexto(AArgumentos: TJSONObject; const ANombre: string): string;
function ArgumentoEntero(AArgumentos: TJSONObject; const ANombre: string; AValorPorDefecto: Integer): Integer;
/// <summary>Número del argumento, acotado a [AMinimo, AMaximo]. Para líneas y límites que no son recuentos de resultados.</summary>
function ArgumentoEnteroEntre(AArgumentos: TJSONObject; const ANombre: string; AValorPorDefecto, AMinimo, AMaximo: Integer): Integer;
function ResultadoTexto(const ATexto: string; AEsError: Boolean): TJSONObject;
/// <summary>
/// Texto de error de una herramienta MCP a partir de una excepción. Una EArgumentException tal cual (no sus descendientes,
/// como EArgumentOutOfRangeException, que son fallos internos) es un mensaje pensado para quien llama («No se puede llegar
/// a la pareja», «El formato no es…»): se devuelve tal cual para que el agente pueda corregir la llamada. Igual una
/// ETrabajoInvalido, que dice por qué no se puede hacer algo con un trabajo («El trabajo 3 no está en ejecución»). Lo demás
/// se registra y se devuelve como «error interno» con su código, como siempre.
/// </summary>
function ErrorMcp(E: Exception): string;
/// <summary>
/// ATexto con AMaximo caracteres como mucho (0 o menos: sin tope). Corta por la última línea entera de la segunda mitad
/// (si no hay ninguna, por el carácter) y añade un aviso con cuánto se ha quitado.
/// </summary>
function RecortarTextoMcp(const ATexto: string; AMaximo: Integer): string;
/// <summary>Aplica RecortarTextoMcp a cada bloque de texto del resultado de una herramienta. Lo cambia en el sitio.</summary>
procedure RecortarResultadoMcp(AResultado: TJSONObject; AMaximo: Integer);
/// <summary>Aviso si el trabajo ARaiz (cualquiera, si está vacío) se indexó con un analizador anterior; si no, vacío.</summary>
function AvisoIndice(const ARaiz: string): string;
function FormatearArchivos(const AArchivos: TArray<TArchivoEncontrado>): string;
function UnirPaginas(const A, B: TArray<TArchivoEncontrado>): TArray<TArchivoEncontrado>;
function Obligatorio(AArgumentos: TJSONObject; const ANombre: string; out AValor: string): TJSONObject;
function TextoFrescura(const AFrescura: TFrescura): string;
function ListaNombres(const ARelaciones: TArray<TRelacionUnidad>): string;
function TrabajoPorNombre(const ANombre: string; out ATrabajo: TTrabajo): Boolean;
function TrabajoDeArgumento(AArgumentos: TJSONObject; out ATrabajo: TTrabajo): TJSONObject;
function HallazgosTexto(const ATitulo: string; const AHallazgos: TArray<THallazgo>): TJSONObject;
function ArchivosFederadosTexto(const AArchivos: TArray<TArchivoFederado>; ATexto: TStringBuilder): TStringBuilder;
/// <summary>
/// True si la herramienta escribe algo (rasgo rhEscribe de su ficha). Es lo mismo que da readOnlyHint=false y lo que
/// usa el modo SoloLectura para rechazarla: así las dos cosas no pueden discrepar.
/// </summary>
function HerramientaEscribe(const ANombre: string): Boolean;

type
  /// <summary>Un uso que un motor externo encontró por palabra y no pudo resolver.</summary>
  TUsoSinResolver = record
    Ruta: string;
    Linea: Integer;
    Texto: string;
  end;

  /// <summary>Lo que da a find_usages un motor de usos de un grupo opcional (pastree).</summary>
  TUsosExternos = record
    /// <summary>
    /// False si el motor no se puede usar ahora (apagado, sin ejecutable, sin autorizar, sin proyecto...): no se ha lanzado nada
    /// y Motivo dice qué falta.
    /// </summary>
    Disponible: Boolean;
    /// <summary>True si respondió con la lista de usos; si no, Motivo dice por qué.</summary>
    Correcto: Boolean;
    /// <summary>Por qué no se pudo; o, si se pidió sin ejecutar, qué se lanzaría (la vista previa).</summary>
    Motivo: string;
    /// <summary>Dónde está declarado el símbolo, tal como lo dice el motor.</summary>
    Declaracion: string;
    /// <summary>Los usos resueltos, por archivo, con rutas absolutas.</summary>
    Archivos: TArray<TArchivoEncontrado>;
    SinResolver: TArray<TUsoSinResolver>;
    Notas: string;
  end;

  /// <summary>
  /// Los usos de un nombre en un trabajo según un motor externo. Con AEjecutar=False solo comprueba que se puede y describe en
  /// Motivo lo que lanzaría, sin lanzar nada.
  /// </summary>
  TMotorUsos = function(const ARaiz, ANombre: string; AEjecutar: Boolean): TUsosExternos;

  /// <summary>Anuncia en la lista de herramientas las de un grupo.</summary>
  TRegistrarHerramientas = procedure(ALista: TJSONArray);
  /// <summary>Ejecuta una herramienta de un grupo; devuelve nil si el nombre no es suyo.</summary>
  TDespacharHerramienta = reference to function(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;

  /// <summary>
  /// Herramientas MCP de los grupos compilados en este binario. Cada grupo se registra en su initialization: el
  /// servidor no importa los grupos, solo consulta este registro.
  /// </summary>
  TRegistroMcp = class sealed
  public
    class procedure FijarListado(AListado: TFunc<TJSONObject>); static;
    class function Listado: TJSONObject; static;
    class procedure Registrar(AListar: TRegistrarHerramientas; ADespachar: TDespacharHerramienta); static;
    class procedure Listar(ALista: TJSONArray); static;
    class function Despachar(const ANombre: string; AArgumentos: TJSONObject): TJSONObject; static;
    /// <summary>
    /// El motor de usos alternativo de find_usages: lo fija el grupo pastree al cargarse. nil si el ejecutable se compiló sin él
    /// (SIN_PASTREE): entonces find_usages solo tiene el índice.
    /// </summary>
    class procedure FijarMotorUsos(AMotor: TMotorUsos); static;
    class function HayMotorUsos: Boolean; static;
    /// <summary>Lo que da el motor de usos; sin motor, Disponible=False.</summary>
    class function UsosExternos(const ARaiz, ANombre: string; AEjecutar: Boolean): TUsosExternos; static;
  end;

/// <summary>Herramientas que modifican algo (índice, buzón, coordinación, decisiones o notas). Con SoloLectura se rechazan.</summary>
function EsHerramientaDeEscritura(const ANombre: string): Boolean;

implementation
// Los rasgos de cada herramienta (escribe, destructiva, no idempotente, red) están en su ficha de
// MiGuguel.Nucleo.Herramientas.
uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.AuditoriaMcp,
  MiGuguel.Nucleo.Avance,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.ErroresMcp,
  MiGuguel.Nucleo.Registro;

function AvisoIndice(const ARaiz: string): string;
var
  LTrabajo: TTrabajo;
  LId: Integer;
begin
  Result := '';
  LId := 0;
  if ARaiz <> '' then
  begin
    LId := -1;
    for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
      if SameText(LTrabajo.Nombre, ARaiz) then
        LId := LTrabajo.Id;
    if LId < 0 then
      Exit;
  end;
  if TRepositorioTrabajos.PascalAntiguo(TFabricaConexiones.Conexion, LId) then
    Result := Tr('Aviso: el índice se hizo con una versión anterior del analizador de Pascal. Reindexa el trabajo para ' +
      'que los datos (herencia, líneas de fin de rutina) estén completos.');
end;

/// <summary>True si la búsqueda semántica está activada en la configuración.</summary>
function SemanticaDisponible: Boolean;
begin
  Result := Assigned(TAplicacion.Configuracion) and TAplicacion.Configuracion.SemanticaActiva;
end;


function Esquema(const APropiedades: array of string; const ARequeridos: array of string): TJSONObject;
var
  LPropiedades, LPropiedad: TJSONObject;
  LRequeridos: TJSONArray;
  I: Integer;
  LNombre, LDescripcion, LTipo: string;
  LPartes: TArray<string>;
begin
  // Cada propiedad se pasa como «nombre|tipo|descripción».
  Result := TJSONObject.Create;
  Result.AddPair('type', 'object');
  LPropiedades := TJSONObject.Create;
  for I := 0 to Integer(Length(APropiedades)) - 1 do
  begin
    // La descripción es todo lo que sigue al segundo «|»: así no se corta si lleva otro (una traducción, por ejemplo).
    LPartes := APropiedades[I].Split(['|'], 3);
    LNombre := LPartes[0];
    LTipo := LPartes[1];
    LDescripcion := LPartes[2];
    LPropiedad := TJSONObject.Create;
    LPropiedad.AddPair('type', LTipo);
    LPropiedad.AddPair('description', LDescripcion);
    LPropiedades.AddPair(LNombre, LPropiedad);
  end;
  Result.AddPair('properties', LPropiedades);
  LRequeridos := TJSONArray.Create;
  for LNombre in ARequeridos do
    LRequeridos.Add(LNombre);
  Result.AddPair('required', LRequeridos);
end;


function HerramientaEscribe(const ANombre: string): Boolean;
begin
  Result := TCatalogoHerramientas.Tiene(ANombre, rhEscribe);
end;


/// <summary>
/// Anotaciones MCP de una herramienta, según su ficha del catálogo. Sin rasgos (o sin ficha) es de solo lectura,
/// idempotente y local.
/// </summary>
function AnotacionesDe(const ANombre: string): TJSONObject;
var
  LSoloLectura: Boolean;
begin
  LSoloLectura := not HerramientaEscribe(ANombre);
  Result := TJSONObject.Create;
  Result.AddPair('readOnlyHint', TJSONBool.Create(LSoloLectura));
  // Solo puede ser destructiva la que escribe.
  Result.AddPair('destructiveHint', TJSONBool.Create((not LSoloLectura) and
    TCatalogoHerramientas.Tiene(ANombre, rhDestructiva)));
  Result.AddPair('idempotentHint', TJSONBool.Create(not TCatalogoHerramientas.Tiene(ANombre, rhNoIdempotente)));
  Result.AddPair('openWorldHint', TJSONBool.Create(TCatalogoHerramientas.Tiene(ANombre, rhRed)));
end;


/// <summary>
/// Metadatos de gobierno de una herramienta, según su ficha: riesgo (low a forbidden), si puede ir sin confirmar, qué
/// confirmación pide (ninguna, parametro o humana), qué ámbitos usa y qué evento de auditoría deja cada llamada. Salen en
/// el campo _meta de tools/list. Una herramienta sin ficha se declara de riesgo bajo y sin permisos.
/// </summary>
function MetaDe(const ANombre: string): TJSONObject;
var
  LFicha: TFichaHerramienta;
  LPermisos, LErrores: TJSONArray;
  LPermiso, LCodigo: string;
begin
  Result := TJSONObject.Create;
  LPermisos := TJSONArray.Create;
  if TCatalogoHerramientas.Buscar(ANombre, LFicha) then
  begin
    Result.AddPair('miguguel/riesgo', TCatalogoHerramientas.NombreRiesgo(LFicha.Riesgo));
    Result.AddPair('miguguel/autonoma', TJSONBool.Create(LFicha.Autonoma));
    Result.AddPair('miguguel/confirmacion', TCatalogoHerramientas.NombreConfirmacion(LFicha.Confirmacion));
    for LPermiso in LFicha.Permisos.Split([',']) do
      if LPermiso <> '' then
        LPermisos.Add(LPermiso);
  end
  else
  begin
    Result.AddPair('miguguel/riesgo', TCatalogoHerramientas.NombreRiesgo(rrLow));
    Result.AddPair('miguguel/autonoma', TJSONBool.Create(True));
    Result.AddPair('miguguel/confirmacion', TCatalogoHerramientas.NombreConfirmacion(cfNinguna));
  end;
  Result.AddPair('miguguel/permisos', LPermisos);
  // Los códigos de error que puede dar (R8): un resultado con isError lleva uno de ellos en _meta.miguguel/error.
  LErrores := TJSONArray.Create;
  for LCodigo in TErroresMcp.Declarados(ANombre) do
    LErrores.Add(LCodigo);
  Result.AddPair('miguguel/errores', LErrores);
  Result.AddPair('miguguel/evento_auditoria', TAuditoriaMcp.Evento);
end;


/// <summary>
/// Esquema de salida (outputSchema, regla R7) de las herramientas que dan contenido estructurado, o nil. Si una
/// herramienta lo declara, cada resultado sin error lleva structuredContent conforme a él, además del texto de siempre.
/// Empieza por las más usadas cuyos datos son pequeños (en leer_archivo el contenido repetiría el archivo entero).
/// </summary>
function EsquemaSalida(const ANombre: string): TJSONObject;

  // Valor JSON de una descripción: el texto, ya traducido, entre comillas y escapado (una traducción podría llevar
  // comillas o barras).
  function D(const ATexto: string): string;
  var
    LValor: TJSONString;
  begin
    LValor := TJSONString.Create(ATexto);
    try
      Result := LValor.ToJSON;
    finally
      LValor.Free;
    end;
  end;

  function Usos: string;
  begin
    Result := '{"type":"object","properties":{' +
      '"nombre":{"type":"string","description":' + D(Tr('Identificador buscado.')) + '},' +
      '"motor":{"type":"string","enum":["nativo","pastree"],"description":' + D(Tr('Quién encontró los usos: el índice de MiGuguel ' +
        '(por nombre) o pastree (por identidad resuelta).')) + '},' +
      '"declaracion":{"type":"string","description":' + D(Tr('Con pastree, dónde está declarado el símbolo.')) + '},' +
      '"vista_previa":{"type":"boolean","description":' + D(Tr('Con motor=pastree sin confirmar=1: no se ha lanzado nada y no hay ' +
        'usos; el texto dice qué se lanzaría.')) + '},' +
      '"sin_resolver":{"type":"array","description":' + D(Tr('Con pastree, la palabra en archivos que el proyecto no compila: pueden ' +
        'ser homónimos o comentarios.')) + ',"items":{"type":"object","properties":{"ruta":{"type":"string"},' +
        '"linea":{"type":"integer"},"texto":{"type":"string"}},"required":["ruta","linea","texto"]}},' +
      '"total_archivos":{"type":"integer","description":' + D(Tr('Archivos que lo usan en total.')) + '},' +
      '"mostrados":{"type":"integer","description":' + D(Tr('Archivos incluidos aquí (como mucho limit).')) + '},' +
      '"offset":{"type":"integer","description":' + D(Tr('Archivos saltados desde el principio.')) + '},' +
      '"filtro_clase":{"type":"string","description":' + D(Tr('Con un nombre calificado (TClase.Metodo), la clase: solo cuentan los ' +
        'archivos que la nombran. Ausente sin calificar.')) + '},' +
      '"total_sin_filtro":{"type":"integer","description":' + D(Tr('Con filtro_clase, los archivos que usan el nombre suelto, de ' +
        'cualquier clase.')) + '},' +
      '"archivos":{"type":"array","items":{"type":"object","properties":{' +
        '"ruta":{"type":"string"},' +
        '"tipo":{"type":"string","enum":["código","test","formulario"]},' +
        '"lineas":{"type":"array","items":{"type":"object","properties":{' +
          '"linea":{"type":"integer"},"texto":{"type":"string"},' +
          '"rutina":{"type":"string","description":' + D(Tr('Rutina que contiene la línea; vacío si ninguna.')) + '}},' +
          '"required":["linea","texto"]}}},' +
        '"required":["ruta","tipo","lineas"]}}},' +
      '"required":["nombre","motor","total_archivos","mostrados","archivos"]}';
  end;

  function Dependencias: string;
  begin
    Result := '{"type":"object","properties":{' +
      '"unidad":{"type":"string"},' +
      '"usa":{"type":"array","items":{"$ref":"#/$defs/relacion"}},' +
      '"usada_por":{"type":"array","items":{"$ref":"#/$defs/relacion"}},' +
      '"circulares":{"type":"array","items":{"type":"string"},"description":' + D(Tr('Unidades con dependencia mutua directa.')) + '}},' +
      '"required":["unidad","usa","usada_por","circulares"],' +
      '"$defs":{"relacion":{"type":"object","properties":{"unidad":{"type":"string"},' +
        '"seccion":{"type":"string","description":' + D(Tr('interface, implementation o programa.')) + '}},' +
        '"required":["unidad","seccion"]}}}';
  end;

  function Busqueda: string;
  begin
    Result := '{"type":"object","properties":{' +
      '"modo":{"type":"string","enum":["simbolos","contenido","archivos","carpetas","semantica"]},' +
      '"total":{"type":"integer","description":' + D(Tr('Resultados en total.')) + '},' +
      '"mostrados":{"type":"integer","description":' + D(Tr('Resultados incluidos aquí.')) + '},' +
      '"resultados":{"type":"array","items":{"type":"object","properties":{' +
        '"ruta":{"type":"string"},' +
        '"linea":{"type":"integer","description":' + D(Tr('Línea del símbolo o inicio del fragmento.')) + '},' +
        '"linea_fin":{"type":"integer"},"tipo":{"type":"string"},"nombre":{"type":"string"},"firma":{"type":"string"},' +
        '"simbolo":{"type":"string","description":' + D(Tr('Rutina que contiene el fragmento (semántica).')) + '},' +
        '"lineas":{"type":"array","items":{"type":"object","properties":{' +
          '"linea":{"type":"integer"},"texto":{"type":"string"},"rutina":{"type":"string"}},' +
          '"required":["linea","texto"]}}},' +
        '"required":["ruta"]}}},' +
      '"required":["modo","total","mostrados","resultados"]}';
  end;

  function Camino: string;
  begin
    Result := '{"type":"object","properties":{' +
      '"desde":{"type":"string"},"hasta":{"type":"string"},' +
      '"existe":{"type":"boolean","description":' + D(Tr('Si hay camino de dependencias de desde a hasta.')) + '},' +
      '"saltos":{"type":"integer"},' +
      '"camino":{"type":"array","items":{"type":"string"},"description":' + D(Tr('Unidades del camino, en orden; vacío si no hay.')) + '}},' +
      '"required":["desde","hasta","existe","saltos","camino"]}';
  end;

  function BuscarFirma: string;
  begin
    Result := '{"type":"object","properties":{' +
      '"texto":{"type":"string"},"pagina":{"type":"integer"},' +
      '"resultados":{"type":"array","items":{"type":"object","properties":{' +
        '"ruta":{"type":"string"},"linea":{"type":"integer"},"firma":{"type":"string"}},' +
        '"required":["ruta","linea","firma"]}}},' +
      '"required":["texto","pagina","resultados"]}';
  end;

  function RiesgoCambio: string;
  begin
    Result := '{"type":"object","properties":{' +
      '"nombre":{"type":"string"},' +
      '"conocido":{"type":"boolean","description":' + D(Tr('False si el identificador no está indexado.')) + '},' +
      '"riesgo":{"type":"string","description":' + D(Tr('bajo, medio, alto o desconocido.')) + '},' +
      '"motivos":{"type":"array","items":{"type":"string"}},' +
      '"usos_codigo":{"type":"integer"},"usos_tests":{"type":"integer"},"definiciones":{"type":"integer"}},' +
      '"required":["nombre","conocido","riesgo","motivos","usos_codigo","usos_tests","definiciones"]}';
  end;

var
  LTexto: string;
begin
  if ANombre = 'find_usages' then
    LTexto := Usos
  else if ANombre = 'buscar_firma' then
    LTexto := BuscarFirma
  else if ANombre = 'riesgo_cambio' then
    LTexto := RiesgoCambio
  else if ANombre = 'search_code' then
    LTexto := Busqueda
  else if ANombre = 'camino' then
    LTexto := Camino
  else if ANombre = 'unit_dependencies' then
    LTexto := Dependencias
  else
    Exit(nil);
  Result := TJSONObject.ParseJSONValue(LTexto) as TJSONObject;
end;

/// <summary>Añade structuredContent (AEstructura, que pasa a ser suya) a un resultado de herramienta.</summary>
function ConEstructura(AResultado, AEstructura: TJSONObject): TJSONObject;
begin
  AResultado.AddPair('structuredContent', AEstructura);
  Result := AResultado;
end;


function Herramienta(const ANombre, ADescripcion: string; AEsquema: TJSONObject): TJSONObject;
var
  LPropiedades, LAmbito: TJSONObject;
  LSalida: TJSONObject;
begin
  if MatchText(ANombre, InformesDeCalidad) and (AEsquema.GetValue('properties') is TJSONObject) then
  begin
    LPropiedades := AEsquema.GetValue('properties') as TJSONObject;
    if LPropiedades.GetValue('incluir_vendor') = nil then
    begin
      LAmbito := TJSONObject.Create;
      LAmbito.AddPair('type', 'string');
      LAmbito.AddPair('description', Tr('Pon true para incluir también el código bajo vendor\ (de terceros). Por defecto se deja fuera.'));
      LPropiedades.AddPair('incluir_vendor', LAmbito);
    end;
  end;
  Result := TJSONObject.Create;
  Result.AddPair('name', ANombre);
  Result.AddPair('description', ADescripcion);
  Result.AddPair('inputSchema', AEsquema);
  LSalida := EsquemaSalida(ANombre);
  if LSalida <> nil then
    Result.AddPair('outputSchema', LSalida);
  Result.AddPair('annotations', AnotacionesDe(ANombre));
  Result.AddPair('_meta', MetaDe(ANombre));
end;


/// <summary>Perfil de módulos activo. Sin configuración cargada (p. ej. en pruebas), todos.</summary>
function PerfilActivo: string;
begin
  if Assigned(TAplicacion.Configuracion) then
    Result := TAplicacion.Configuracion.Modulos
  else
    Result := TModulos.Todos;
end;


/// <summary>
/// Lee un argumento entero tanto si llega como número JSON (7) como si llega como texto ("7"): muchos clientes mandan
/// todo como texto. Antes el texto se ignoraba sin avisar y se usaba el valor por defecto; con un mínimo de 1, un id
/// "999" acababa siendo el 1 (tarea_rechazar rechazaba la tarea equivocada).
/// </summary>
function LeerArgumentoEntero(AArgumentos: TJSONObject; const ANombre: string; out AValor: Integer): Boolean;
var
  LValor: TJSONValue;
begin
  Result := False;
  AValor := 0;
  if not Assigned(AArgumentos) or not AArgumentos.TryGetValue<TJSONValue>(ANombre, LValor) then
    Exit;
  if LValor is TJSONNumber then
  begin
    AValor := TJSONNumber(LValor).AsInt;
    Result := True;
  end
  else if LValor is TJSONString then
    Result := TryStrToInt(Trim(LValor.Value), AValor);
end;

function ArgumentoEnteroEntre(AArgumentos: TJSONObject; const ANombre: string; AValorPorDefecto, AMinimo, AMaximo: Integer): Integer;
begin
  if not LeerArgumentoEntero(AArgumentos, ANombre, Result) then
    Result := AValorPorDefecto;
  if Result < AMinimo then
    Result := AMinimo;
  if Result > AMaximo then
    Result := AMaximo;
end;

function ArgumentoTexto(AArgumentos: TJSONObject; const ANombre: string): string;
var
  LValor: TJSONValue;
begin
  Result := '';
  if Assigned(AArgumentos) and AArgumentos.TryGetValue<TJSONValue>(ANombre, LValor) and (LValor is TJSONString) then
    Result := Trim(LValor.Value);
end;


function ArgumentoEntero(AArgumentos: TJSONObject; const ANombre: string; AValorPorDefecto: Integer): Integer;
begin
  if not LeerArgumentoEntero(AArgumentos, ANombre, Result) then
    Result := AValorPorDefecto;
  if Result < 1 then
    Result := 1;
  if Result > MaximoResultadosMcp then
    Result := MaximoResultadosMcp;
end;


/// <summary>Resultado de una herramienta: un bloque de texto, con isError si falló.</summary>
function RecortarTextoMcp(const ATexto: string; AMaximo: Integer): string;
var
  LCorte: Integer;
begin
  if (AMaximo <= 0) or (Length(ATexto) <= AMaximo) then
    Exit(ATexto);
  LCorte := AMaximo;
  while (LCorte > AMaximo div 2) and (ATexto[LCorte] <> #10) do
    Dec(LCorte);
  if ATexto[LCorte] <> #10 then
  begin
    // Sin línea entera: se corta por el carácter, sin partir un par sustituto.
    LCorte := AMaximo;
    if (Ord(ATexto[LCorte]) >= $D800) and (Ord(ATexto[LCorte]) <= $DBFF) then
      Dec(LCorte);
  end;
  Result := Copy(ATexto, 1, LCorte);
  if ATexto[LCorte] <> #10 then
    Result := Result + sLineBreak;
  Result := Result + TrF('[Respuesta recortada: se muestran %d de %d caracteres (tope McpMaxCaracteres). Acota la ' +
    'consulta (root, carpeta, limit...) para ver el resto.]', [LCorte, Length(ATexto)]);
end;

procedure RecortarResultadoMcp(AResultado: TJSONObject; AMaximo: Integer);
var
  LContenido, LTexto: TJSONValue;
  LBloque: TJSONObject;
  LNuevo: string;
  I: Integer;
begin
  if (AMaximo <= 0) or (AResultado = nil) then
    Exit;
  LContenido := AResultado.GetValue('content');
  if not (LContenido is TJSONArray) then
    Exit;
  for I := 0 to TJSONArray(LContenido).Count - 1 do
  begin
    if not (TJSONArray(LContenido).Items[I] is TJSONObject) then
      Continue;
    LBloque := TJSONObject(TJSONArray(LContenido).Items[I]);
    LTexto := LBloque.GetValue('text');
    if not (LTexto is TJSONString) or (Length(LTexto.Value) <= AMaximo) then
      Continue;
    LNuevo := RecortarTextoMcp(LTexto.Value, AMaximo);
    LBloque.RemovePair('text').Free;
    LBloque.AddPair('text', LNuevo);
  end;
end;

function ResultadoTexto(const ATexto: string; AEsError: Boolean): TJSONObject;
var
  LContenido: TJSONArray;
  LBloque: TJSONObject;
begin
  LBloque := TJSONObject.Create;
  LBloque.AddPair('type', 'text');
  LBloque.AddPair('text', ATexto);
  LContenido := TJSONArray.Create;
  LContenido.AddElement(LBloque);
  Result := TJSONObject.Create;
  Result.AddPair('content', LContenido);
  Result.AddPair('isError', TJSONBool.Create(AEsError));
end;

function ErrorMcp(E: Exception): string;
begin
  // Cancelada por el cliente (notifications/cancelled): no es un fallo, se dice tal cual y no va al registro de errores.
  if E is EAvanceCancelado then
    Exit(E.Message);
  if (E.ClassType = EArgumentException) or (E is ETrabajoInvalido) then
  begin
    TRegistro.Aviso('MCP: ' + E.Message);
    Exit(E.Message);
  end;
  Result := TRegistro.ErrorInterno(E, 'MCP');
end;


/// <summary>Una línea de texto por línea de código: «  42  texto   (en TFactura.Calcular)».</summary>
function FormatearArchivos(const AArchivos: TArray<TArchivoEncontrado>): string;
var
  LSalida: TStringBuilder;
  LArchivo: TArchivoEncontrado;
  LLinea: TLineaEncontrada;
begin
  LSalida := TStringBuilder.Create;
  try
    for LArchivo in AArchivos do
    begin
      LSalida.Append(LArchivo.Ruta).AppendLine;
      if LArchivo.Resumen <> '' then
        LSalida.Append('  ').AppendLine(TrF('Resumen: %s', [LArchivo.Resumen]));
      for LLinea in LArchivo.Lineas do
      begin
        LSalida.Append('  ').Append(LLinea.Numero).Append(': ').Append(Trim(LLinea.Texto));
        if LLinea.Contexto <> '' then
          LSalida.Append('   ').Append(TrF('(en %s)', [LLinea.Contexto]));
        LSalida.AppendLine;
      end;
      if LArchivo.TotalLineas > Integer(Length(LArchivo.Lineas)) then
        LSalida.Append('  ... ').AppendLine(TrF('%d líneas más', [LArchivo.TotalLineas - Integer(Length(LArchivo.Lineas))]));
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;


function UnirPaginas(const A, B: TArray<TArchivoEncontrado>): TArray<TArchivoEncontrado>;
var
  I: Integer;
begin
  Result := A;
  SetLength(Result, Integer(Length(A)) + Integer(Length(B)));
  for I := 0 to Integer(Length(B)) - 1 do
    Result[Integer(Length(A)) + I] := B[I];
end;


/// <summary>Texto de un argumento obligatorio, o el error de la herramienta si falta.</summary>
function Obligatorio(AArgumentos: TJSONObject; const ANombre: string; out AValor: string): TJSONObject;
begin
  AValor := ArgumentoTexto(AArgumentos, ANombre);
  if AValor = '' then
    Result := ResultadoTexto(TrF('Falta el argumento «%s».', [ANombre]), True)
  else
    Result := nil;
end;


function TextoFrescura(const AFrescura: TFrescura): string;
var
  LEstado: string;
begin
  if not AFrescura.Existe then
    LEstado := Tr('ya no existe en disco')
  else if AFrescura.Cambiado then
    LEstado := Tr('ha cambiado desde la última indexación')
  else
    LEstado := Tr('al día');
  Result := TrF('Archivo: %s', [AFrescura.Ruta]) + sLineBreak +
    TrF('Trabajo: %s (indexado %s)', [AFrescura.Trabajo, AFrescura.FechaIndexado]) + sLineBreak +
    TrF('Estado: %s.', [LEstado]);
  if AFrescura.Cambiado then
    Result := Result + sLineBreak + TrF('Las demás herramientas usan el índice: reindexa el trabajo «%s» antes de ' +
      'confiar en ellas.', [AFrescura.Trabajo]);
end;


function ListaNombres(const ARelaciones: TArray<TRelacionUnidad>): string;
var
  LRelacion: TRelacionUnidad;
begin
  Result := '';
  for LRelacion in ARelaciones do
    Result := Result + '  ' + LRelacion.Nombre + ' (' + LRelacion.Seccion + ')' + sLineBreak;
  if Result = '' then
    Result := '  ' + Tr('ninguna') + sLineBreak;
end;


/// <summary>Ejecuta la herramienta. Un fallo de la herramienta es un resultado con isError, no un error del protocolo.</summary>
/// <summary>Trabajo por su nombre (sin distinguir mayúsculas), como lo acepta el argumento root.</summary>
function TrabajoPorNombre(const ANombre: string; out ATrabajo: TTrabajo): Boolean;
var
  LTrabajo: TTrabajo;
begin
  Result := False;
  for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
    if SameText(LTrabajo.Nombre, ANombre) then
    begin
      ATrabajo := LTrabajo;
      Exit(True);
    end;
end;


/// <summary>Trabajo del argumento root, o un error de herramienta si no existe.</summary>
function TrabajoDeArgumento(AArgumentos: TJSONObject; out ATrabajo: TTrabajo): TJSONObject;
var
  LNombre: string;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombre);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombre, ATrabajo) then
    Result := ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombre]), True);
end;


/// <summary>Hallazgos de un archivo como líneas de texto, con un máximo de líneas.</summary>
function HallazgosTexto(const ATitulo: string; const AHallazgos: TArray<THallazgo>): TJSONObject;
var
  LHallazgo: THallazgo;
  LTexto: TStringBuilder;
begin
  if Length(AHallazgos) = 0 then
    Exit(ResultadoTexto(TrF('Sin hallazgos: %s.', [ATitulo]), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(ATitulo + ':');
    for LHallazgo in AHallazgos do
      LTexto.Append('- ').Append(LHallazgo.Ruta).Append(':').Append(LHallazgo.Linea).Append(' · ')
        .AppendLine(LHallazgo.Texto);
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function ArchivosFederadosTexto(const AArchivos: TArray<TArchivoFederado>; ATexto: TStringBuilder): TStringBuilder;
var
  LArchivo: TArchivoFederado;
  LLinea: TLineaFederada;
begin
  for LArchivo in AArchivos do
  begin
    ATexto.Append('  ').Append(LArchivo.Trabajo).Append(' · ').AppendLine(LArchivo.Ruta);
    for LLinea in LArchivo.Lineas do
      ATexto.Append('      ').Append(LLinea.Numero).Append(': ').AppendLine(LLinea.Texto);
  end;
  Result := ATexto;
end;



type
  TGrupoMcp = record
    Listar: TRegistrarHerramientas;
    Despachar: TDespacharHerramienta;
  end;

var
  GGruposMcp: TList<TGrupoMcp>;
  GListadoMcp: TFunc<TJSONObject>;
  GMotorUsos: TMotorUsos;

class procedure TRegistroMcp.FijarMotorUsos(AMotor: TMotorUsos);
begin
  GMotorUsos := AMotor;
end;

class function TRegistroMcp.HayMotorUsos: Boolean;
begin
  Result := Assigned(GMotorUsos);
end;

class function TRegistroMcp.UsosExternos(const ARaiz, ANombre: string; AEjecutar: Boolean): TUsosExternos;
begin
  if Assigned(GMotorUsos) then
    Result := GMotorUsos(ARaiz, ANombre, AEjecutar)
  else
    Result := Default(TUsosExternos);
end;

class procedure TRegistroMcp.FijarListado(AListado: TFunc<TJSONObject>);
begin
  GListadoMcp := AListado;
end;

class function TRegistroMcp.Listado: TJSONObject;
begin
  if Assigned(GListadoMcp) then
    Result := GListadoMcp()
  else
    Result := nil;
end;

class procedure TRegistroMcp.Registrar(AListar: TRegistrarHerramientas; ADespachar: TDespacharHerramienta);
var
  LGrupo: TGrupoMcp;
begin
  LGrupo.Listar := AListar;
  LGrupo.Despachar := ADespachar;
  GGruposMcp.Add(LGrupo);
end;

class procedure TRegistroMcp.Listar(ALista: TJSONArray);
var
  LGrupo: TGrupoMcp;
begin
  for LGrupo in GGruposMcp do
    LGrupo.Listar(ALista);
end;

class function TRegistroMcp.Despachar(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;
var
  LGrupo: TGrupoMcp;
begin
  for LGrupo in GGruposMcp do
  begin
    Result := LGrupo.Despachar(ANombre, AArgumentos);
    if Assigned(Result) then
      Exit;
  end;
  Result := nil;
end;

function EsHerramientaDeEscritura(const ANombre: string): Boolean;
begin
  // La lista está en MiGuguel.Web.Mcp.Comun, la misma que da las anotaciones readOnlyHint. Antes había otra aquí,
  // y le faltaban auditar_cambios, importar_conocimiento y enlace_revision.
  Result := HerramientaEscribe(ANombre);
end;

initialization
  GGruposMcp := TList<TGrupoMcp>.Create;

finalization
  GGruposMcp.Free;

end.