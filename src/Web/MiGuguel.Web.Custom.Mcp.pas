// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Custom.Mcp;

// Servidor MCP de los proyectos custom de TuGuguel: JSON-RPC por POST /mcp con cuatro herramientas de solo lectura
// (search_code, find_usages, unit_dependencies y leer_archivo) sobre el índice del proyecto. Así un proyecto generado sirve
// a Claude Code o a Codex sin llevarse el MCP entero de MiGuguel (MiGuguel.Web.Mcp arrastra todos los grupos).
// Los nombres y los argumentos principales son los de MiGuguel, para que un cliente pueda usar uno u otro.
// No registra rutas (lo hace MiGuguel.Web.Custom.Codigo), así que se puede probar con las pruebas de MiGuguel.

interface

uses
  System.JSON;

type
  TMcpCustom = class sealed
  public const
    /// <summary>La versión del protocolo que se ofrece si el cliente pide una que no se conoce.</summary>
    VersionProtocolo = '2025-06-18';
    MaxCuerpo = 1024 * 1024;
    /// <summary>Líneas como mucho en una lectura de leer_archivo.</summary>
    MaxLineasLectura = 400;
  public
    /// <summary>Respuesta JSON-RPC al cuerpo recibido. Vacía para las notificaciones (el llamador responde 202).</summary>
    class function Procesar(const ACuerpo: string): string; static;
    /// <summary>La lista de tools/list. El llamador la libera.</summary>
    class function Herramientas: TJSONArray; static;
    /// <summary>Texto de una herramienta. AEsError: la herramienta no ha podido (argumento que falta, archivo que no está).</summary>
    class function Llamar(const ANombre: string; AArgumentos: TJSONObject; out AEsError: Boolean): string; static;
    /// <summary>
    /// True si la cabecera Authorization vale para el token del proyecto (McpToken de custom.ini): sin token, siempre;
    /// con token, solo «Bearer &lt;token&gt;» exacto. Compara en tiempo constante, para no dar pistas por lo que tarda.
    /// </summary>
    class function TokenValido(const ACabecera, AToken: string): Boolean; static;
  end;

implementation

uses
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Web.Custom.Consultas;

const
  NombresHerramientas: array[0..3] of string = ('search_code', 'find_usages', 'unit_dependencies', 'leer_archivo');
  VersionesConocidas: array[0..2] of string = ('2025-06-18', '2025-03-26', '2024-11-05');

function Propiedad(const ATipo, ADescripcion: string): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('type', ATipo);
  Result.AddPair('description', ADescripcion);
end;

function Herramienta(const ANombre, ADescripcion: string; const APropiedades: array of TJSONPair;
  const AObligatorios: array of string): TJSONObject;
var
  LEsquema, LPropiedades: TJSONObject;
  LObligatorios: TJSONArray;
  LPar: TJSONPair;
  LNombre: string;
  LAnotaciones: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('name', ANombre);
  Result.AddPair('description', ADescripcion);
  LEsquema := TJSONObject.Create;
  Result.AddPair('inputSchema', LEsquema);
  LEsquema.AddPair('type', 'object');
  LPropiedades := TJSONObject.Create;
  LEsquema.AddPair('properties', LPropiedades);
  for LPar in APropiedades do
    LPropiedades.AddPair(LPar);
  LObligatorios := TJSONArray.Create;
  LEsquema.AddPair('required', LObligatorios);
  for LNombre in AObligatorios do
    LObligatorios.Add(LNombre);
  // Todas leen el índice y nada más.
  LAnotaciones := TJSONObject.Create;
  Result.AddPair('annotations', LAnotaciones);
  LAnotaciones.AddPair('readOnlyHint', TJSONBool.Create(True));
  LAnotaciones.AddPair('openWorldHint', TJSONBool.Create(False));
end;

class function TMcpCustom.Herramientas: TJSONArray;
begin
  Result := TJSONArray.Create;
  Result.AddElement(Herramienta('search_code',
    'Busca texto en el código indexado de este proyecto y devuelve los archivos con las líneas que casan. Admite la ' +
    'sintaxis de búsqueda de MiGuguel: varias palabras (todas), "frase exacta", ext:pas, dentro:carpeta.',
    [TJSONPair.Create('query', Propiedad('string', 'Lo que se busca.')),
     TJSONPair.Create('limit', Propiedad('integer', 'Archivos como mucho (20 por defecto, hasta 50).'))], ['query']));
  Result.AddElement(Herramienta('find_usages',
    'Dónde se usa un identificador (rutina, clase, variable, constante) en el código indexado, con las líneas. Con un ' +
    'nombre calificado (TClase.Metodo) solo cuenta los archivos que nombran también la clase.',
    [TJSONPair.Create('name', Propiedad('string', 'El identificador.')),
     TJSONPair.Create('limit', Propiedad('integer', 'Archivos como mucho (20 por defecto, hasta 50).'))], ['name']));
  Result.AddElement(Herramienta('unit_dependencies',
    'Qué unidades usa una unidad (sus cláusulas uses) y qué unidades la usan a ella.',
    [TJSONPair.Create('unit', Propiedad('string', 'Nombre de la unidad, también con puntos (Datos.Conexion).'))], ['unit']));
  Result.AddElement(Herramienta('leer_archivo',
    'Lee un archivo del índice, con números de línea. Solo archivos indexados: una ruta fuera del índice se rechaza. ' +
    'Como mucho 400 líneas por llamada: usa desde y hasta para leer por tramos.',
    [TJSONPair.Create('path', Propiedad('string', 'Ruta absoluta del archivo, como la dan search_code o find_usages.')),
     TJSONPair.Create('desde', Propiedad('integer', 'Primera línea (1 por defecto).')),
     TJSONPair.Create('hasta', Propiedad('integer', 'Última línea (desde + 199 por defecto).'))], ['path']));
end;

function Texto(AArgumentos: TJSONObject; const ANombre: string): string;
var
  LValor: TJSONValue;
begin
  Result := '';
  if AArgumentos = nil then
    Exit;
  LValor := AArgumentos.GetValue(ANombre);
  if LValor <> nil then
    Result := Trim(LValor.Value);
end;

function Entero(AArgumentos: TJSONObject; const ANombre: string; APorDefecto: Integer): Integer;
begin
  Result := StrToIntDef(Texto(AArgumentos, ANombre), APorDefecto);
end;

function ListadoArchivos(const ACabecera: string; const AArchivos: TArray<TArchivoEncontrado>; ATotal: Integer): string;
var
  LTexto: TStringBuilder;
  LArchivo: TArchivoEncontrado;
  LLinea: TLineaEncontrada;
begin
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(ACabecera + ': ' + IntToStr(ATotal) + ' archivo(s)' +
      IfThen(Length(AArchivos) < ATotal, ', se muestran ' + IntToStr(Length(AArchivos)), '') + '.');
    for LArchivo in AArchivos do
    begin
      LTexto.AppendLine;
      LTexto.AppendLine(LArchivo.Ruta);
      for LLinea in LArchivo.Lineas do
        LTexto.Append('  ').Append(LLinea.Numero).Append(': ').AppendLine(Trim(LLinea.Texto));
    end;
    Result := LTexto.ToString.TrimRight;
  finally
    LTexto.Free;
  end;
end;

function ListadoRelaciones(const ATitulo: string; const ARelaciones: TArray<TRelacionUnidad>): string;
var
  LRelacion: TRelacionUnidad;
begin
  Result := ATitulo + ' (' + IntToStr(Length(ARelaciones)) + '):';
  if Length(ARelaciones) = 0 then
    Exit(Result + ' ninguna.');
  for LRelacion in ARelaciones do
    Result := Result + sLineBreak + '- ' + LRelacion.Nombre + ' (' + LRelacion.Seccion + ')' +
      IfThen(LRelacion.ArchivoId = 0, ' [no indexada]', '');
end;

function LeerTramo(AArgumentos: TJSONObject; out AEsError: Boolean): string;
var
  LRuta: string;
  LLeido: TArchivoLeido;
  LDesde, LHasta, I: Integer;
  LTexto: TStringBuilder;
begin
  AEsError := True;
  LRuta := Texto(AArgumentos, 'path');
  LLeido := TConsultasCustom.LeerArchivo(TConsultasCustom.IdDeRuta(LRuta));
  if LLeido.Motivo <> '' then
    Exit(LLeido.Motivo + ' (' + LRuta + ')');
  LDesde := Max(1, Entero(AArgumentos, 'desde', 1));
  LHasta := Entero(AArgumentos, 'hasta', LDesde + 199);
  LHasta := Min(Min(LHasta, LDesde + TMcpCustom.MaxLineasLectura - 1), Integer(Length(LLeido.Lineas)));
  if LDesde > Length(LLeido.Lineas) then
    Exit('El archivo tiene ' + IntToStr(Length(LLeido.Lineas)) + ' líneas: «desde» se pasa.');
  AEsError := False;
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(LLeido.Ruta + ' (líneas ' + IntToStr(LDesde) + '-' + IntToStr(LHasta) + ' de ' +
      IntToStr(Length(LLeido.Lineas)) + ')');
    for I := LDesde to LHasta do
      LTexto.Append(I).Append(': ').AppendLine(LLeido.Lineas[I - 1]);
    Result := LTexto.ToString.TrimRight;
  finally
    LTexto.Free;
  end;
end;

class function TMcpCustom.Llamar(const ANombre: string; AArgumentos: TJSONObject; out AEsError: Boolean): string;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
  LUsa, LUsadaPor: TArray<TRelacionUnidad>;
  LValor: string;
begin
  AEsError := False;
  if ANombre = 'search_code' then
  begin
    LValor := Texto(AArgumentos, 'query');
    if LValor = '' then
    begin
      AEsError := True;
      Exit('Falta «query».');
    end;
    LArchivos := TConsultasCustom.Buscar(LValor, Entero(AArgumentos, 'limit', 20), LTotal);
    Result := ListadoArchivos('Búsqueda «' + LValor + '»', LArchivos, LTotal);
  end
  else if ANombre = 'find_usages' then
  begin
    LValor := Texto(AArgumentos, 'name');
    if LValor = '' then
    begin
      AEsError := True;
      Exit('Falta «name».');
    end;
    LArchivos := TConsultasCustom.Usos(LValor, Entero(AArgumentos, 'limit', 20), LTotal);
    Result := ListadoArchivos('Usos de «' + LValor + '»', LArchivos, LTotal);
  end
  else if ANombre = 'unit_dependencies' then
  begin
    LValor := Texto(AArgumentos, 'unit');
    if LValor = '' then
    begin
      AEsError := True;
      Exit('Falta «unit».');
    end;
    TConsultasCustom.Dependencias(LValor, LUsa, LUsadaPor);
    Result := 'Unidad ' + LValor + sLineBreak + ListadoRelaciones('Usa', LUsa) + sLineBreak +
      ListadoRelaciones('La usan', LUsadaPor);
  end
  else if ANombre = 'leer_archivo' then
  begin
    if Texto(AArgumentos, 'path') = '' then
    begin
      AEsError := True;
      Exit('Falta «path».');
    end;
    Result := LeerTramo(AArgumentos, AEsError);
  end
  else
  begin
    AEsError := True;
    Result := 'Herramienta desconocida: ' + ANombre;
  end;
end;

function RespuestaError(AId: TJSONValue; ACodigo: Integer; const AMensaje: string): string;
var
  LRespuesta, LError: TJSONObject;
begin
  LRespuesta := TJSONObject.Create;
  try
    LRespuesta.AddPair('jsonrpc', '2.0');
    if AId <> nil then
      LRespuesta.AddPair('id', AId.Clone as TJSONValue)
    else
      LRespuesta.AddPair('id', TJSONNull.Create);
    LError := TJSONObject.Create;
    LRespuesta.AddPair('error', LError);
    LError.AddPair('code', TJSONNumber.Create(ACodigo));
    LError.AddPair('message', AMensaje);
    Result := LRespuesta.ToJSON;
  finally
    LRespuesta.Free;
  end;
end;

function RespuestaResultado(AId: TJSONValue; AResultado: TJSONObject): string;
var
  LRespuesta: TJSONObject;
begin
  LRespuesta := TJSONObject.Create;
  try
    LRespuesta.AddPair('jsonrpc', '2.0');
    LRespuesta.AddPair('id', AId.Clone as TJSONValue);
    LRespuesta.AddPair('result', AResultado);
    Result := LRespuesta.ToJSON;
  finally
    LRespuesta.Free;
  end;
end;

function Inicializar(AParametros: TJSONObject): TJSONObject;
var
  LVersion: string;
  LCapacidades, LServidor: TJSONObject;
begin
  // Se devuelve la versión que pide el cliente si se conoce; si no, la más reciente.
  LVersion := Texto(AParametros, 'protocolVersion');
  if not MatchStr(LVersion, VersionesConocidas) then
    LVersion := TMcpCustom.VersionProtocolo;
  Result := TJSONObject.Create;
  Result.AddPair('protocolVersion', LVersion);
  LCapacidades := TJSONObject.Create;
  Result.AddPair('capabilities', LCapacidades);
  LCapacidades.AddPair('tools', TJSONObject.Create);
  LServidor := TJSONObject.Create;
  Result.AddPair('serverInfo', LServidor);
  LServidor.AddPair('name', 'proyecto-custom-tuguguel');
  LServidor.AddPair('version', '1.0');
  Result.AddPair('instructions', 'Índice local de código de un proyecto generado con TuGuguel. search_code busca texto, ' +
    'find_usages dice dónde se usa un nombre, unit_dependencies da los uses de una unidad y leer_archivo lee un archivo ' +
    'del índice por tramos. Todas solo leen.');
end;

function LlamarHerramienta(AParametros: TJSONObject; out AError: string): TJSONObject;
var
  LNombre, LTexto: string;
  LArgumentos: TJSONObject;
  LValor: TJSONValue;
  LEsError: Boolean;
  LContenido: TJSONArray;
  LBloque: TJSONObject;
begin
  Result := nil;
  AError := '';
  LNombre := Texto(AParametros, 'name');
  if not MatchStr(LNombre, NombresHerramientas) then
  begin
    AError := 'Herramienta desconocida: ' + LNombre;
    Exit;
  end;
  LArgumentos := nil;
  if AParametros <> nil then
  begin
    LValor := AParametros.GetValue('arguments');
    if LValor is TJSONObject then
      LArgumentos := TJSONObject(LValor);
  end;
  try
    LTexto := TMcpCustom.Llamar(LNombre, LArgumentos, LEsError);
  except
    on E: Exception do
    begin
      LEsError := True;
      LTexto := 'Error al ejecutar ' + LNombre + ': ' + E.Message;
    end;
  end;
  Result := TJSONObject.Create;
  LContenido := TJSONArray.Create;
  Result.AddPair('content', LContenido);
  LBloque := TJSONObject.Create;
  LContenido.AddElement(LBloque);
  LBloque.AddPair('type', 'text');
  LBloque.AddPair('text', LTexto);
  Result.AddPair('isError', TJSONBool.Create(LEsError));
end;

class function TMcpCustom.TokenValido(const ACabecera, AToken: string): Boolean;
var
  LRecibido: string;
  LDiferencia, I: Integer;
begin
  if AToken = '' then
    Exit(True);
  if not StartsText('Bearer ', ACabecera) then
    Exit(False);
  LRecibido := Trim(Copy(ACabecera, Length('Bearer ') + 1, MaxInt));
  LDiferencia := Length(LRecibido) xor Length(AToken);
  for I := 1 to Length(AToken) do
    if I <= Length(LRecibido) then
      LDiferencia := LDiferencia or (Ord(LRecibido[I]) xor Ord(AToken[I]))
    else
      LDiferencia := LDiferencia or 1;
  Result := LDiferencia = 0;
end;

class function TMcpCustom.Procesar(const ACuerpo: string): string;
var
  LValor, LId: TJSONValue;
  LMensaje, LParametros, LResultado: TJSONObject;
  LMetodo, LError: string;
begin
  try
    LValor := TJSONObject.ParseJSONValue(ACuerpo);
  except
    LValor := nil;
  end;
  try
    if not (LValor is TJSONObject) then
      Exit(RespuestaError(nil, -32700, 'JSON no válido (se espera un objeto JSON-RPC; los lotes no se admiten).'));
    LMensaje := TJSONObject(LValor);
    LId := LMensaje.GetValue('id');
    LMetodo := Texto(LMensaje, 'method');
    LParametros := nil;
    if LMensaje.GetValue('params') is TJSONObject then
      LParametros := TJSONObject(LMensaje.GetValue('params'));
    // Sin id es una notificación (initialized, cancelled...): no lleva respuesta.
    if LId = nil then
      Exit('');
    if LMetodo = 'initialize' then
      Result := RespuestaResultado(LId, Inicializar(LParametros))
    else if LMetodo = 'ping' then
      Result := RespuestaResultado(LId, TJSONObject.Create)
    else if LMetodo = 'tools/list' then
    begin
      LResultado := TJSONObject.Create;
      LResultado.AddPair('tools', Herramientas);
      Result := RespuestaResultado(LId, LResultado);
    end
    else if LMetodo = 'tools/call' then
    begin
      LResultado := LlamarHerramienta(LParametros, LError);
      if LResultado = nil then
        Result := RespuestaError(LId, -32602, LError)
      else
        Result := RespuestaResultado(LId, LResultado);
    end
    else
      Result := RespuestaError(LId, -32601, 'Método no admitido: ' + LMetodo);
  finally
    LValor.Free;
  end;
end;

end.
