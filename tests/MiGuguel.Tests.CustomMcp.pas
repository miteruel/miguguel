// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CustomMcp;

// Consultas, API JSON y servidor MCP de los proyectos custom de TuGuguel (MiGuguel.Web.Custom.Consultas y .Mcp), sobre un
// índice pequeño. Las rutas (MiGuguel.Web.Custom.Codigo) no se enlazan aquí: se prueban arrancando un proyecto custom en
// las pruebas de TuGuguel.

interface

uses
  DUnitX.TestFramework,
  System.JSON,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsCustomMcp = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARelativa, AContenido: string);
    function Ruta(const ARelativa: string): string;
    /// <summary>La respuesta JSON-RPC a un mensaje, ya analizada. El llamador la libera.</summary>
    function Mcp(const AMensaje: string): TJSONObject;
    function TextoHerramienta(const ANombre, AArgumentos: string; out AEsError: Boolean): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure BuscarUsosYDependenciasDanLoIndexado;
    [Test] procedure LeerArchivoSoloLeeLoQueEstaEnElIndice;
    [Test] procedure LaApiDevuelveJson;
    [Test] procedure ElMcpSeInicializaYListaSusCuatroHerramientas;
    [Test] procedure LasHerramientasDelMcpResponden;
    [Test] procedure ElMcpRechazaLoQueNoEsJsonRpcYCallaConLasNotificaciones;
    [Test] procedure SoloSeAtiendeAClientesLocales;
    [Test] procedure ElTokenDelMcpEsOpcionalYSeExigeEntero;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Nucleo.ConfiguracionMinima,
  MiGuguel.Nucleo.DireccionLocal,
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Web.Custom.Consultas,
  MiGuguel.Web.Custom.Mcp;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsCustomMcp.Preparar;
var
  LMotor: TMotorIndexador;
  LId: Integer;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-custom-' + TGUID.NewGuid.ToString);
  FRaiz := TRutas.Normalizar(TPath.Combine(FCarpeta, 'raiz'));
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  FRegistro := CrearRegistroPorDefecto;
  Escribir('Calculo.pas', 'unit Calculo;' + sLineBreak + 'interface' + sLineBreak + 'function Sumar(A, B: Integer): Integer;' +
    sLineBreak + 'implementation' + sLineBreak + 'function Sumar(A, B: Integer): Integer;' + sLineBreak + 'begin' + sLineBreak +
    '  Result := A + B;' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir('Caja.pas', 'unit Caja;' + sLineBreak + 'interface' + sLineBreak + 'uses Calculo;' + sLineBreak +
    'function Total: Integer;' + sLineBreak + 'implementation' + sLineBreak + 'function Total: Integer;' + sLineBreak +
    'begin' + sLineBreak + '  Result := Sumar(1, 2);' + sLineBreak + 'end;' + sLineBreak + 'end.');
  LId := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'custom', FRaiz, ['pas'], [], 1024 * 1024);
  LMotor := TMotorIndexador.Create(TFabricaConexiones.Conexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsCustomMcp.Limpiar;
begin
  FreeAndNil(FRegistro);
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsCustomMcp.Escribir(const ARelativa, AContenido: string);
begin
  TFile.WriteAllText(Ruta(ARelativa), AContenido, TEncoding.UTF8);
end;

function TTestsCustomMcp.Ruta(const ARelativa: string): string;
begin
  Result := TPath.Combine(FRaiz, ARelativa);
end;

function TTestsCustomMcp.Mcp(const AMensaje: string): TJSONObject;
begin
  Result := TJSONObject.ParseJSONValue(TMcpCustom.Procesar(AMensaje)) as TJSONObject;
  Assert.IsNotNull(Result, 'la respuesta debe ser un objeto JSON');
end;

function TTestsCustomMcp.TextoHerramienta(const ANombre, AArgumentos: string; out AEsError: Boolean): string;
var
  LRespuesta, LResultado: TJSONObject;
begin
  LRespuesta := Mcp('{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"' + ANombre + '","arguments":' +
    AArgumentos + '}}');
  try
    LResultado := LRespuesta.GetValue('result') as TJSONObject;
    Assert.IsNotNull(LResultado, LRespuesta.ToJSON);
    AEsError := LResultado.GetValue<Boolean>('isError');
    Result := (LResultado.GetValue('content') as TJSONArray).Items[0].GetValue<string>('text');
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsCustomMcp.BuscarUsosYDependenciasDanLoIndexado;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
  LUsa, LUsadaPor: TArray<TRelacionUnidad>;
begin
  LArchivos := TConsultasCustom.Buscar('Sumar', 20, LTotal);
  Assert.AreEqual(2, LTotal, 'Sumar está en los dos archivos');
  Assert.AreEqual(2, Integer(Length(LArchivos)));
  LArchivos := TConsultasCustom.Buscar('Sumar', 1, LTotal);
  Assert.AreEqual(1, Integer(Length(LArchivos)), 'el límite manda');
  LArchivos := TConsultasCustom.Usos('Sumar', 20, LTotal);
  Assert.IsTrue(LTotal >= 1, 'Caja usa Sumar');
  TConsultasCustom.Dependencias('Caja', LUsa, LUsadaPor);
  Assert.AreEqual(1, Integer(Length(LUsa)));
  Assert.AreEqual('Calculo', LUsa[0].Nombre);
  TConsultasCustom.Dependencias('Calculo', LUsa, LUsadaPor);
  Assert.AreEqual(1, Integer(Length(LUsadaPor)));
  Assert.AreEqual('Caja', LUsadaPor[0].Nombre);
  Assert.AreEqual(0, Integer(Length(TConsultasCustom.Buscar('  ', 20, LTotal))), 'sin texto no se busca');
end;

procedure TTestsCustomMcp.LeerArchivoSoloLeeLoQueEstaEnElIndice;
var
  LId: Integer;
  LLeido: TArchivoLeido;
begin
  // La ruta se encuentra con / y con otras mayúsculas.
  LId := TConsultasCustom.IdDeRuta(UpperCase(Ruta('Calculo.pas')).Replace('\', '/'));
  Assert.IsTrue(LId > 0, 'la ruta indexada se encuentra');
  LLeido := TConsultasCustom.LeerArchivo(LId);
  Assert.AreEqual('', LLeido.Motivo);
  Assert.AreEqual('unit Calculo;', LLeido.Lineas[0]);
  Assert.AreEqual(9, Integer(Length(LLeido.Lineas)));
  // Un archivo que existe pero no está en el índice no se lee.
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'fuera.txt'), 'secreto');
  Assert.AreEqual(0, TConsultasCustom.IdDeRuta(TPath.Combine(FCarpeta, 'fuera.txt')));
  Assert.AreNotEqual('', TConsultasCustom.LeerArchivo(0).Motivo);
  Assert.AreNotEqual('', TConsultasCustom.LeerArchivo(999999).Motivo);
end;

procedure TTestsCustomMcp.LaApiDevuelveJson;
var
  LObjeto: TJSONObject;
begin
  LObjeto := TConsultasCustom.BuscarJson('Sumar', 20);
  try
    Assert.AreEqual(2, LObjeto.GetValue<Integer>('total'));
    Assert.AreEqual(2, (LObjeto.GetValue('archivos') as TJSONArray).Count);
    Assert.IsTrue((LObjeto.GetValue('archivos') as TJSONArray).Items[0].GetValue<Integer>('id') > 0);
  finally
    LObjeto.Free;
  end;
  LObjeto := TConsultasCustom.DependenciasJson('Caja');
  try
    Assert.AreEqual('Calculo', (LObjeto.GetValue('usa') as TJSONArray).Items[0].GetValue<string>('nombre'));
    Assert.AreEqual(0, (LObjeto.GetValue('usada_por') as TJSONArray).Count);
  finally
    LObjeto.Free;
  end;
  LObjeto := TConsultasCustom.UsosJson('Sumar', 20);
  try
    Assert.AreEqual('Sumar', LObjeto.GetValue<string>('nombre'));
    Assert.IsTrue(LObjeto.GetValue<Integer>('total') >= 1);
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsCustomMcp.ElMcpSeInicializaYListaSusCuatroHerramientas;
var
  LRespuesta: TJSONObject;
  LHerramientas: TJSONArray;
begin
  LRespuesta := Mcp('{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}');
  try
    Assert.AreEqual(1, LRespuesta.GetValue<Integer>('id'));
    Assert.AreEqual('2025-03-26', LRespuesta.GetValue<string>('result.protocolVersion'), 'se respeta la versión conocida');
    Assert.IsNotNull((LRespuesta.GetValue('result') as TJSONObject).FindValue('capabilities.tools'));
  finally
    LRespuesta.Free;
  end;
  LRespuesta := Mcp('{"jsonrpc":"2.0","id":2,"method":"initialize","params":{"protocolVersion":"1999-01-01"}}');
  try
    Assert.AreEqual(TMcpCustom.VersionProtocolo, LRespuesta.GetValue<string>('result.protocolVersion'));
  finally
    LRespuesta.Free;
  end;
  LRespuesta := Mcp('{"jsonrpc":"2.0","id":"a","method":"tools/list"}');
  try
    Assert.AreEqual('a', LRespuesta.GetValue<string>('id'), 'el id de texto vuelve igual');
    LHerramientas := LRespuesta.FindValue('result.tools') as TJSONArray;
    Assert.AreEqual(4, LHerramientas.Count);
    Assert.AreEqual('search_code', LHerramientas.Items[0].GetValue<string>('name'));
    Assert.IsTrue(LHerramientas.Items[3].GetValue<Boolean>('annotations.readOnlyHint'), 'todas solo leen');
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsCustomMcp.LasHerramientasDelMcpResponden;
var
  LTexto: string;
  LError: Boolean;
begin
  LTexto := TextoHerramienta('search_code', '{"query":"Sumar"}', LError);
  Assert.IsFalse(LError, LTexto);
  Assert.IsTrue(Pos('2 archivo(s)', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('Caja.pas', LTexto) > 0, LTexto);
  LTexto := TextoHerramienta('find_usages', '{"name":"Sumar"}', LError);
  Assert.IsFalse(LError, LTexto);
  Assert.IsTrue(Pos('Caja.pas', LTexto) > 0, LTexto);
  LTexto := TextoHerramienta('unit_dependencies', '{"unit":"Caja"}', LError);
  Assert.IsTrue(Pos('- Calculo (interface)', LTexto) > 0, LTexto);
  LTexto := TextoHerramienta('leer_archivo', '{"path":"' + Ruta('Calculo.pas').Replace('\', '\\') + '"' +
    ',"desde":7,"hasta":8}', LError);
  Assert.IsFalse(LError, LTexto);
  Assert.IsTrue(Pos('7:   Result := A + B;', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('(líneas 7-8 de 9)', LTexto) > 0, LTexto);
  // Fuera del índice, o sin el argumento: error de la herramienta, no del protocolo.
  LTexto := TextoHerramienta('leer_archivo', '{"path":"C:\\Windows\\win.ini"}', LError);
  Assert.IsTrue(LError, LTexto);
  Assert.IsTrue(Pos('no está en el índice', LTexto) > 0, LTexto);
  LTexto := TextoHerramienta('search_code', '{}', LError);
  Assert.IsTrue(LError, LTexto);
end;

procedure TTestsCustomMcp.ElMcpRechazaLoQueNoEsJsonRpcYCallaConLasNotificaciones;
var
  LRespuesta: TJSONObject;
begin
  LRespuesta := Mcp('esto no es json');
  try
    Assert.AreEqual(-32700, LRespuesta.GetValue<Integer>('error.code'));
  finally
    LRespuesta.Free;
  end;
  LRespuesta := Mcp('{"jsonrpc":"2.0","id":3,"method":"resources/list"}');
  try
    Assert.AreEqual(-32601, LRespuesta.GetValue<Integer>('error.code'));
  finally
    LRespuesta.Free;
  end;
  LRespuesta := Mcp('{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"archivar_archivos","arguments":{}}}');
  try
    Assert.AreEqual(-32602, LRespuesta.GetValue<Integer>('error.code'), 'una herramienta de MiGuguel que aquí no está');
  finally
    LRespuesta.Free;
  end;
  Assert.AreEqual('', TMcpCustom.Procesar('{"jsonrpc":"2.0","method":"notifications/initialized"}'),
    'una notificación no lleva respuesta');
end;

procedure TTestsCustomMcp.ElTokenDelMcpEsOpcionalYSeExigeEntero;
var
  LIni: string;
  LConfiguracion: TConfiguracionMinima;
begin
  // Sin token en custom.ini, basta con ser local (lo de siempre).
  Assert.IsTrue(TMcpCustom.TokenValido('', ''));
  Assert.IsTrue(TMcpCustom.TokenValido('Bearer cualquiera', ''));
  // Con token, solo «Bearer <token>» exacto.
  Assert.IsTrue(TMcpCustom.TokenValido('Bearer s3creto', 's3creto'));
  Assert.IsTrue(TMcpCustom.TokenValido('bearer s3creto', 's3creto'), 'el esquema no distingue mayúsculas');
  Assert.IsFalse(TMcpCustom.TokenValido('', 's3creto'));
  Assert.IsFalse(TMcpCustom.TokenValido('Bearer s3cret', 's3creto'), 'un prefijo no vale');
  Assert.IsFalse(TMcpCustom.TokenValido('Bearer s3creto2', 's3creto'), 'ni uno más largo');
  Assert.IsFalse(TMcpCustom.TokenValido('Bearer S3CRETO', 's3creto'), 'el token sí distingue mayúsculas');
  Assert.IsFalse(TMcpCustom.TokenValido('Basic s3creto', 's3creto'));

  LIni := TPath.Combine(FCarpeta, 'custom.ini');
  TFile.WriteAllText(LIni, '[Servidor]' + sLineBreak + 'Puerto=7001' + sLineBreak);
  LConfiguracion := TConfiguracionMinima.Create(LIni);
  try
    Assert.AreEqual('', LConfiguracion.McpToken, 'por defecto, sin token');
  finally
    LConfiguracion.Free;
  end;
  TFile.WriteAllText(LIni, '[Servidor]' + sLineBreak + 'McpToken= s3creto ' + sLineBreak);
  LConfiguracion := TConfiguracionMinima.Create(LIni);
  try
    Assert.AreEqual('s3creto', LConfiguracion.McpToken);
  finally
    LConfiguracion.Free;
  end;
end;

procedure TTestsCustomMcp.SoloSeAtiendeAClientesLocales;
begin
  Assert.IsTrue(TDireccionLocal.EsLocal(''));
  Assert.IsTrue(TDireccionLocal.EsLocal('127.0.0.1:6969'));
  Assert.IsTrue(TDireccionLocal.EsLocal('localhost:6969'));
  Assert.IsTrue(TDireccionLocal.EsLocal('http://localhost:6969'));
  Assert.IsTrue(TDireccionLocal.EsLocal('[::1]:6969'));
  Assert.IsFalse(TDireccionLocal.EsLocal('http://malo.example'));
  Assert.IsFalse(TDireccionLocal.EsLocal('127.0.0.1.malo.example:6969'));
  Assert.IsTrue(TDireccionLocal.OrigenPermitido('127.0.0.1:6969', 'http://127.0.0.1:6969'));
  Assert.IsFalse(TDireccionLocal.OrigenPermitido('127.0.0.1:6969', 'http://malo.example'));
  Assert.IsFalse(TDireccionLocal.OrigenPermitido('malo.example:6969', ''), 'un Host de fuera (rebinding) no vale');
  Assert.IsFalse(TDireccionLocal.OrigenPermitido('127.0.0.1:6969', 'null'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCustomMcp);

end.
