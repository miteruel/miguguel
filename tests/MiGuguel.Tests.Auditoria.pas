// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Auditoria;

// Redaccion de secretos y auditoria de las llamadas al MCP: que los tokens, claves y firmas no lleguen a ningun registro, que
// cada tools/call deje su fila (ok, error, rechazada, desconocida) con riesgo, cliente y un resumen sin secretos, y que se
// pueda consultar con la herramienta auditoria_mcp.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client;

type
  [TestFixture]
  TTestsRedaccion = class
  public
    [Test] procedure ReconoceLosNombresDeCamposSecretos;
    [Test] procedure QuitaElValorDeUnCampoJsonSecretoYConservaLoDemas;
    [Test] procedure NoConfundeConfirmarNiAfirmacionConUnaFirma;
    [Test] procedure QuitaElTokenQueDevuelveRegistrarSesion;
    [Test] procedure QuitaElTokenAunqueElJsonEscapeLasComillas;
    [Test] procedure QuitaLaFirmaDeUnEnlace;
    [Test] procedure UnTextoSinSecretosQuedaIgual;
    [Test] procedure ElRegistroDeMensajesNoGuardaTokens;
  end;

  [TestFixture]
  TTestsAuditoriaMcp = class
  strict private
    FCarpeta: string;
    FConexion: TFDConnection;
    function Llamar(const ACuerpo, AModulos: string): string;
    function Herramienta(const ANombre, AArgumentos, AModulos: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ElResumenDeArgumentosNoLlevaSecretosNiValoresLargos;
    [Test] procedure ElHashDeArgumentosCambiaConLosArgumentosYNoLosContiene;
    [Test] procedure RegistrarYListarDevuelvenLoAnotado;
    [Test] procedure ListarFiltraPorHerramientaYResultadoYRespetaElLimite;
    [Test] procedure PurgarBorraLoAnteriorALosDiasDeRetencion;
    [Test] procedure UnaLlamadaCorrectaDejaSuFilaConRiesgoYCliente;
    [Test] procedure UnaHerramientaDesconocidaYUnErrorQuedanAnotados;
    [Test] procedure UnaHerramientaFueraDeLosModulosDelClienteSeAnotaComoRechazada;
    [Test] procedure LosSecretosDeLosArgumentosNoLlegaranALaAuditoria;
    [Test] procedure LaHerramientaAuditoriaMcpListaYRechazaUnFiltroInvalido;
    [Test] procedure ElAgenteSeSacaDelClienteSinIpNiVersion;
    [Test] procedure ElUsoSeAgrupaPorSemanaYAgenteJuntandoVersiones;
    [Test] procedure ElResumenPorAgenteCuentaCadaHerramientaUnaVez;
    [Test] procedure UsoHerramientasPorSemanaYPorClienteDaLoMismoQueLaConsulta;
    [Test] procedure PorHerramientaCuentaErroresYTiempos;
    [Test] procedure LasTendenciasSumanAgentesYSemanasYDetectanElAbandono;
  private
    procedure AnotarConFecha(const AEtiqueta, AHerramienta, AResultado, ACliente, AFecha: string);
    procedure AnotarSemanasDeEjemplo;
  end;

implementation

uses
  System.IOUtils,
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.AuditoriaMcp,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Nucleo.Redaccion,
  MiGuguel.Nucleo.RegistroMcp,
  MiGuguel.Web.Mcp;

const
  RutaDllRelativa = '..\sqlite3.dll';
  Secreto = 'S3CR3T0-no-debe-salir';

function Izq: string;
begin
  Result := Char($00AB);
end;

function Der: string;
begin
  Result := Char($00BB);
end;

{ TTestsRedaccion }

procedure TTestsRedaccion.ReconoceLosNombresDeCamposSecretos;
begin
  Assert.IsTrue(TRedaccion.EsClaveSecreta('token'));
  Assert.IsTrue(TRedaccion.EsClaveSecreta('Token'));
  Assert.IsTrue(TRedaccion.EsClaveSecreta('api_key'));
  Assert.IsTrue(TRedaccion.EsClaveSecreta('clave'));
  Assert.IsTrue(TRedaccion.EsClaveSecreta('password'));
  Assert.IsTrue(TRedaccion.EsClaveSecreta('firma'));
  Assert.IsTrue(TRedaccion.EsClaveSecreta('Authorization'));
  Assert.IsFalse(TRedaccion.EsClaveSecreta('root'));
  Assert.IsFalse(TRedaccion.EsClaveSecreta('unidad'));
  Assert.IsFalse(TRedaccion.EsClaveSecreta('confirmar'));
  Assert.IsFalse(TRedaccion.EsClaveSecreta('max_unidades'));
  Assert.IsFalse(TRedaccion.EsClaveSecreta(''));
end;

procedure TTestsRedaccion.NoConfundeConfirmarNiAfirmacionConUnaFirma;
var
  LTexto: string;
begin
  // «confirmar» y «afirmacion» contienen «firma» pero no son firmas: su valor debe verse.
  LTexto := TRedaccion.Texto('{"confirmar":"1","afirmacion":"X llama a Y","root":"r"}');
  Assert.IsTrue(Pos('"confirmar":"1"', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('X llama a Y', LTexto) > 0, LTexto);
  Assert.IsFalse(Pos('[redactado]', LTexto) > 0, LTexto);
  // Una firma de verdad sigue redactada, también con prefijo o con mayúscula inicial.
  LTexto := TRedaccion.Texto('{"firma":"abc123","x_firma":"def456","Firma":"ghi789"}');
  Assert.IsFalse(Pos('abc123', LTexto) > 0, LTexto);
  Assert.IsFalse(Pos('def456', LTexto) > 0, LTexto);
  Assert.IsFalse(Pos('ghi789', LTexto) > 0, LTexto);
end;

procedure TTestsRedaccion.QuitaElValorDeUnCampoJsonSecretoYConservaLoDemas;
var
  LTexto: string;
begin
  LTexto := TRedaccion.Texto('{"root":"a","token":"' + Secreto + '","password" : "otra clave","x":1}');
  Assert.IsFalse(Pos(Secreto, LTexto) > 0, LTexto);
  Assert.IsFalse(Pos('otra clave', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('"root":"a"', LTexto) > 0, 'lo demas se conserva: ' + LTexto);
  Assert.IsTrue(Pos('"x":1', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos(TRedaccion.Marca, LTexto) > 0, LTexto);
end;

procedure TTestsRedaccion.QuitaElTokenQueDevuelveRegistrarSesion;
var
  LTexto: string;
begin
  LTexto := TRedaccion.Texto('Sesion registrada. Tu token es ' + Izq + Secreto + Der + ': guardalo y pasalo como token.');
  Assert.IsFalse(Pos(Secreto, LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('Tu token es', LTexto) > 0, 'el resto del mensaje queda: ' + LTexto);
end;

procedure TTestsRedaccion.QuitaElTokenAunqueElJsonEscapeLasComillas;
var
  LRespuesta: TJSONObject;
  LJson, LTexto: string;
begin
  // Asi viaja de verdad: dentro de un JSON las comillas angulares y los acentos salen escapados (barra, u y cuatro cifras).
  LRespuesta := TJSONObject.Create;
  try
    LRespuesta.AddPair('text', 'Sesion registrada. Tu token es ' + Izq + Secreto + Der + ': guardalo. Enlace http://x/i?id=1&firma=' +
      Secreto + '&v=2');
    LJson := LRespuesta.ToJSON;
  finally
    LRespuesta.Free;
  end;
  Assert.IsTrue(Pos(Secreto, LJson) > 0, 'el JSON lleva el secreto: ' + LJson);
  LTexto := TRedaccion.Texto(LJson);
  Assert.IsFalse(Pos(Secreto, LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('Tu token es', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('v=2', LTexto) > 0, 'el resto del enlace se conserva: ' + LTexto);
end;

procedure TTestsRedaccion.QuitaLaFirmaDeUnEnlace;
var
  LTexto: string;
begin
  LTexto := TRedaccion.Texto('http://192.168.1.20:8081/informe?id=3&hasta=99&firma=' + Secreto + '&v=2');
  Assert.IsFalse(Pos(Secreto, LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('id=3', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('&v=2', LTexto) > 0, 'lo que viene despues de la firma se conserva: ' + LTexto);
end;

procedure TTestsRedaccion.UnTextoSinSecretosQuedaIgual;
begin
  Assert.AreEqual('Unidad Uno usa Dos (3 hallazgos, linea 7).', TRedaccion.Texto('Unidad Uno usa Dos (3 hallazgos, linea 7).'));
  Assert.AreEqual('', TRedaccion.Texto(''));
end;

procedure TTestsRedaccion.ElRegistroDeMensajesNoGuardaTokens;
var
  LLinea: string;
begin
  LLinea := TRegistroMcp.Linea(
    '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"enviar","arguments":{"token":"' + Secreto + '","to":"x"}}}',
    '{"result":{"content":[{"type":"text","text":"Tu token es ' + Izq + Secreto + Der + ' guardalo"}]}}', 200, 5, '127.0.0.1', 10000, Now);
  Assert.IsFalse(Pos(Secreto, LLinea) > 0, LLinea);
  Assert.IsTrue(Pos('enviar', LLinea) > 0, 'sigue diciendo que herramienta fue: ' + LLinea);
end;

{ TTestsAuditoriaMcp }

procedure TTestsAuditoriaMcp.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-audmcp-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  FConexion := TFabricaConexiones.Conexion;
end;

procedure TTestsAuditoriaMcp.Limpiar;
begin
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsAuditoriaMcp.Llamar(const ACuerpo, AModulos: string): string;
var
  LEstado: Integer;
begin
  Result := TServidorMcp.Procesar(ACuerpo, AModulos, 'test-cliente', LEstado);
  Assert.AreEqual(200, LEstado, Result);
end;

function TTestsAuditoriaMcp.Herramienta(const ANombre, AArgumentos, AModulos: string): string;
begin
  Result := Llamar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"' + ANombre + '","arguments":' + AArgumentos +
    '}}', AModulos);
end;

procedure TTestsAuditoriaMcp.ElResumenDeArgumentosNoLlevaSecretosNiValoresLargos;
var
  LArgumentos: TJSONObject;
  LResumen: string;
begin
  LArgumentos := TJSONObject.ParseJSONValue('{"root":"a","token":"' + Secreto + '","texto":"' + StringOfChar('x', 300) +
    '","n":5,"clave_x":"' + Secreto + '"}') as TJSONObject;
  try
    LResumen := TAuditoriaMcp.ResumirArgumentos(LArgumentos);
  finally
    LArgumentos.Free;
  end;
  Assert.IsTrue(Pos('root=a', LResumen) > 0, LResumen);
  Assert.IsTrue(Pos('token=' + TRedaccion.Marca, LResumen) > 0, LResumen);
  Assert.IsFalse(Pos(Secreto, LResumen) > 0, LResumen);
  Assert.IsTrue(Pos('n=5', LResumen) > 0, 'un numero se resume tal cual: ' + LResumen);
  Assert.IsFalse(Pos(StringOfChar('x', 100), LResumen) > 0, 'un valor largo se recorta: ' + LResumen);
  Assert.IsTrue(Length(LResumen) <= TAuditoriaMcp.MaxResumen);
  Assert.AreEqual('', TAuditoriaMcp.ResumirArgumentos(nil));
end;

procedure TTestsAuditoriaMcp.ElHashDeArgumentosCambiaConLosArgumentosYNoLosContiene;
var
  LUno, LDos: TJSONObject;
  LHashUno, LHashDos: string;
begin
  LUno := TJSONObject.ParseJSONValue('{"root":"a","token":"' + Secreto + '"}') as TJSONObject;
  LDos := TJSONObject.ParseJSONValue('{"root":"b","token":"' + Secreto + '"}') as TJSONObject;
  try
    LHashUno := TAuditoriaMcp.HashArgumentos(LUno);
    LHashDos := TAuditoriaMcp.HashArgumentos(LDos);
    Assert.AreEqual(64, Length(LHashUno), 'SHA-256 en hexadecimal');
    Assert.AreNotEqual(LHashUno, LHashDos);
    Assert.AreEqual(LHashUno, TAuditoriaMcp.HashArgumentos(LUno), 'el mismo argumento da el mismo hash');
    Assert.IsFalse(Pos(Secreto, LHashUno) > 0);
  finally
    LUno.Free;
    LDos.Free;
  end;
  Assert.AreEqual('', TAuditoriaMcp.HashArgumentos(nil));
end;

procedure TTestsAuditoriaMcp.RegistrarYListarDevuelvenLoAnotado;
var
  LEventos: TArray<TEventoAuditoria>;
begin
  Assert.AreEqual(0, TAuditoriaMcp.Total);
  TAuditoriaMcp.Registrar('ejecutar_script', 'critical', 'parametro', 'ok', '', '127.0.0.1 agente', 'miguguel', 'abc', 'script=x', 42, 90);
  LEventos := TAuditoriaMcp.Listar('', '', 10);
  Assert.AreEqual(1, Integer(Length(LEventos)));
  Assert.AreEqual('ejecutar_script', LEventos[0].Herramienta);
  Assert.AreEqual('critical', LEventos[0].Riesgo);
  Assert.AreEqual('parametro', LEventos[0].Confirmacion);
  Assert.AreEqual('ok', LEventos[0].Resultado);
  Assert.AreEqual(42, LEventos[0].Ms);
  Assert.AreEqual('127.0.0.1 agente', LEventos[0].Cliente);
  Assert.AreEqual('miguguel', LEventos[0].Trabajo);
  Assert.AreEqual('script=x', LEventos[0].Resumen);
  Assert.IsTrue(LEventos[0].Fecha <> '');
  Assert.AreEqual(1, TAuditoriaMcp.Total);
end;

procedure TTestsAuditoriaMcp.ListarFiltraPorHerramientaYResultadoYRespetaElLimite;
var
  I: Integer;
begin
  for I := 1 to 5 do
    TAuditoriaMcp.Registrar('a', 'low', 'ninguna', 'ok', '', '', '', '', '', I, 90);
  TAuditoriaMcp.Registrar('a', 'low', 'ninguna', 'error', 'fallo', '', '', '', '', 1, 90);
  TAuditoriaMcp.Registrar('b', 'low', 'ninguna', 'ok', '', '', '', '', '', 1, 90);
  Assert.AreEqual(6, Integer(Length(TAuditoriaMcp.Listar('a', '', 100))));
  Assert.AreEqual(1, Integer(Length(TAuditoriaMcp.Listar('a', 'error', 100))));
  Assert.AreEqual(1, Integer(Length(TAuditoriaMcp.Listar('b', '', 100))));
  Assert.AreEqual(3, Integer(Length(TAuditoriaMcp.Listar('', '', 3))), 'el limite');
  Assert.AreEqual('b', TAuditoriaMcp.Listar('', '', 1)[0].Herramienta, 'lo mas reciente primero');
end;

procedure TTestsAuditoriaMcp.PurgarBorraLoAnteriorALosDiasDeRetencion;
begin
  TAuditoriaMcp.Registrar('vieja', 'low', 'ninguna', 'ok', '', '', '', '', '', 1, 90);
  TAuditoriaMcp.Registrar('nueva', 'low', 'ninguna', 'ok', '', '', '', '', '', 1, 90);
  // La escritura es en segundo plano: hay que esperar a que estén las filas antes de cambiar sus fechas.
  TAuditoriaMcp.Vaciar;
  FConexion.ExecSQL('UPDATE mcp_auditoria SET fecha = ? WHERE herramienta = ''vieja''',
    [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now - 100)]);
  Assert.AreEqual(1, TAuditoriaMcp.Purgar(90), 'solo la de hace cien dias');
  Assert.AreEqual(1, TAuditoriaMcp.Total);
  Assert.AreEqual('nueva', TAuditoriaMcp.Listar('', '', 10)[0].Herramienta);
  Assert.AreEqual(0, TAuditoriaMcp.Purgar(0), 'sin dias no borra nada');
end;

procedure TTestsAuditoriaMcp.UnaLlamadaCorrectaDejaSuFilaConRiesgoYCliente;
var
  LEventos: TArray<TEventoAuditoria>;
begin
  Assert.IsTrue(Herramienta('auditoria_mcp', '{}', '').Contains('"isError":false'));
  LEventos := TAuditoriaMcp.Listar('auditoria_mcp', '', 10);
  Assert.AreEqual(1, Integer(Length(LEventos)));
  Assert.AreEqual('ok', LEventos[0].Resultado);
  Assert.AreEqual('low', LEventos[0].Riesgo);
  Assert.AreEqual('ninguna', LEventos[0].Confirmacion);
  Assert.AreEqual('test-cliente', LEventos[0].Cliente);
  Assert.IsTrue(LEventos[0].Ms >= 0);
end;

procedure TTestsAuditoriaMcp.UnaHerramientaDesconocidaYUnErrorQuedanAnotados;
var
  LEventos: TArray<TEventoAuditoria>;
begin
  Llamar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"no_existe","arguments":{"x":"1"}}}', '');
  LEventos := TAuditoriaMcp.Listar('no_existe', '', 10);
  Assert.AreEqual(1, Integer(Length(LEventos)));
  Assert.AreEqual('desconocida', LEventos[0].Resultado);
  Assert.AreEqual('', LEventos[0].Riesgo, 'sin ficha no hay riesgo');
  // Sin el argumento obligatorio, la herramienta responde con isError.
  Assert.IsTrue(Herramienta('leer_archivo', '{}', '').Contains('"isError":true'));
  LEventos := TAuditoriaMcp.Listar('leer_archivo', '', 10);
  Assert.AreEqual(1, Integer(Length(LEventos)));
  Assert.AreEqual('error', LEventos[0].Resultado);
  Assert.IsTrue(LEventos[0].Motivo <> '', 'guarda el principio del mensaje');
end;

procedure TTestsAuditoriaMcp.UnaHerramientaFueraDeLosModulosDelClienteSeAnotaComoRechazada;
var
  LEventos: TArray<TEventoAuditoria>;
begin
  // enviar es del grupo coordinacion: un cliente que solo pidio calidad no la ve, y el intento queda anotado.
  Assert.IsTrue(Herramienta('enviar', '{"from":"a","to":"b","text":"hola"}', 'calidad').Contains('"isError":true'));
  LEventos := TAuditoriaMcp.Listar('enviar', '', 10);
  Assert.AreEqual(1, Integer(Length(LEventos)));
  Assert.AreEqual('rechazada', LEventos[0].Resultado);
  Assert.AreEqual('critical', LEventos[0].Riesgo, 'comunicar hacia fuera es critico como minimo');
  Assert.IsTrue(Pos('modulos', LowerCase(StringReplace(LEventos[0].Motivo, #$00F3, 'o', [rfReplaceAll]))) > 0, LEventos[0].Motivo);
end;

procedure TTestsAuditoriaMcp.LosSecretosDeLosArgumentosNoLlegaranALaAuditoria;
var
  LEventos: TArray<TEventoAuditoria>;
  LEvento: TEventoAuditoria;
begin
  Herramienta('no_existe', '{"token":"' + Secreto + '","clave":"' + Secreto + '","x":"visible"}', '');
  LEventos := TAuditoriaMcp.Listar('', '', 10);
  Assert.AreEqual(1, Integer(Length(LEventos)));
  LEvento := LEventos[0];
  Assert.IsFalse(Pos(Secreto, LEvento.Resumen) > 0, LEvento.Resumen);
  Assert.IsFalse(Pos(Secreto, LEvento.Motivo) > 0, LEvento.Motivo);
  Assert.IsTrue(Pos('x=visible', LEvento.Resumen) > 0, LEvento.Resumen);
  Assert.AreEqual(64, Length(LEvento.ArgsHash), 'queda el hash para poder comparar');
end;

procedure TTestsAuditoriaMcp.LaHerramientaAuditoriaMcpListaYRechazaUnFiltroInvalido;
var
  LRespuesta: string;
begin
  Herramienta('no_existe', '{}', '');
  Herramienta('leer_archivo', '{}', '');
  LRespuesta := Herramienta('auditoria_mcp', '{"resultado":"error"}', '');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('leer_archivo'), LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('no_existe'), 'el filtro deja fuera las desconocidas: ' + LRespuesta);
  LRespuesta := Herramienta('auditoria_mcp', '{"herramienta":"herramienta_que_no_se_llamo"}', '');
  Assert.IsTrue(LRespuesta.Contains('No hay llamadas anotadas'), LRespuesta);
  Assert.IsTrue(Herramienta('auditoria_mcp', '{"resultado":"magia"}', '').Contains('"isError":true'));
end;

function Cliente(const AUserAgent: string): string;
begin
  // Así guarda la auditoría al cliente: «IP · User-Agent».
  Result := '127.0.0.1 ' + Char($00B7) + ' ' + AUserAgent;
end;

procedure TTestsAuditoriaMcp.AnotarConFecha(const AEtiqueta, AHerramienta, AResultado, ACliente, AFecha: string);
begin
  TAuditoriaMcp.Registrar(AHerramienta, 'low', 'ninguna', AResultado, '', ACliente, '', '', AEtiqueta, 1, 90);
  // La escritura es en segundo plano: hay que esperar a que esté la fila antes de cambiarle la fecha.
  TAuditoriaMcp.Vaciar;
  FConexion.ExecSQL('UPDATE mcp_auditoria SET fecha = ? WHERE resumen = ?', [AFecha, AEtiqueta]);
end;

procedure TTestsAuditoriaMcp.AnotarSemanasDeEjemplo;
begin
  // Semana del lunes 2026-11-02 (miércoles 4) y del lunes 2026-11-09 (martes 10 y domingo 15).
  AnotarConFecha('r1', 'a', 'ok', Cliente('claude-code/2.1.325 (cli)'), '2026-11-04 10:00:00');
  AnotarConFecha('r2', 'b', 'error', Cliente('claude-code/2.1.326 (cli)'), '2026-11-04 11:00:00');
  AnotarConFecha('r3', 'a', 'ok', Cliente('claude-code/2.1.326 (cli)'), '2026-11-10 09:00:00');
  AnotarConFecha('r4', 'a', 'ok', Cliente('codex'), '2026-11-15 23:59:59');
end;

procedure TTestsAuditoriaMcp.PorHerramientaCuentaErroresYTiempos;
var
  LFilas: TArray<TEstadisticaHerramienta>;
begin
  TAuditoriaMcp.Registrar('a', 'low', 'ninguna', 'ok', '', 'c', '', '', 'x1', 100, 90);
  TAuditoriaMcp.Registrar('a', 'low', 'ninguna', 'tiempo_agotado', '', 'c', '', '', 'x2', 60000, 90);
  TAuditoriaMcp.Registrar('a', 'low', 'ninguna', 'error', '', 'c', '', '', 'x3', 200, 90);
  TAuditoriaMcp.Registrar('b', 'low', 'ninguna', 'ok', '', 'c', '', '', 'x4', 10, 90);
  LFilas := TAuditoriaMcp.PorHerramienta;
  Assert.AreEqual(2, Integer(Length(LFilas)));
  Assert.AreEqual('a', LFilas[0].Herramienta, 'por nombre');
  Assert.AreEqual(3, LFilas[0].Llamadas);
  Assert.AreEqual(2, LFilas[0].Errores, 'el tiempo agotado también es error');
  Assert.AreEqual(1, LFilas[0].Agotadas);
  Assert.AreEqual(20100, LFilas[0].MsMedio);
  Assert.AreEqual(60000, LFilas[0].MsMaximo);
  Assert.AreEqual(0, LFilas[1].Errores);
end;

procedure TTestsAuditoriaMcp.LasTendenciasSumanAgentesYSemanasYDetectanElAbandono;
var
  LFilas: TArray<TUsoAgrupado>;
  LTendencias: TArray<TTendenciaHerramienta>;

  function Fila(const ASemana, AAgente, AHerramienta: string; ALlamadas: Integer): TUsoAgrupado;
  begin
    Result := Default(TUsoAgrupado);
    Result.Semana := ASemana;
    Result.Agente := AAgente;
    Result.Herramienta := AHerramienta;
    Result.Llamadas := ALlamadas;
  end;

begin
  // Hoy es el jueves 2026-11-19: la semana en curso empieza el lunes 16. Cuatro semanas: 26-oct, 2, 9 y 16 de noviembre.
  LFilas := [Fila('2026-11-16', 'claude-code', 'a', 2), Fila('2026-11-16', 'codex', 'a', 1),
    Fila('2026-11-02', 'claude-code', 'a', 4), Fila('2026-10-19', 'claude-code', 'a', 7),
    Fila('2026-11-02', 'claude-code', 'b', 5), Fila('no-es-fecha', 'claude-code', 'c', 1)];
  Assert.IsTrue(EncodeDate(2026, 11, 16) = TAuditoriaMcp.LunesDe(EncodeDate(2026, 11, 19)), 'el jueves 19 es de la semana del lunes 16');
  Assert.IsTrue(EncodeDate(2026, 11, 16) = TAuditoriaMcp.LunesDe(EncodeDate(2026, 11, 16)), 'un lunes es su propio lunes');
  LTendencias := TAuditoriaMcp.Tendencias(LFilas, EncodeDate(2026, 11, 19), 4);
  Assert.AreEqual(2, Integer(Length(LTendencias)), 'una semana que no es fecha no cuenta');
  Assert.AreEqual('a', LTendencias[0].Herramienta);
  Assert.AreEqual(3, LTendencias[0].Semanas[3], 'los dos agentes juntos en la semana en curso');
  Assert.AreEqual(0, LTendencias[0].Semanas[2]);
  Assert.AreEqual(4, LTendencias[0].Semanas[1]);
  Assert.AreEqual(0, LTendencias[0].Semanas[0]);
  Assert.AreEqual(7, LTendencias[0].Antes, 'la semana del 19 de octubre queda fuera de las cuatro');
  Assert.IsFalse(LTendencias[0].DejoDeUsarse, 'se usa esta semana');
  Assert.AreEqual('b', LTendencias[1].Herramienta);
  Assert.IsTrue(LTendencias[1].DejoDeUsarse, 'se usó hace tres semanas y nada en las dos últimas');
end;

procedure TTestsAuditoriaMcp.ElAgenteSeSacaDelClienteSinIpNiVersion;
begin
  Assert.AreEqual('claude-code', TAuditoriaMcp.AgenteDe(Cliente('claude-code/2.1.325 (cli)')));
  Assert.AreEqual('claude-code', TAuditoriaMcp.AgenteDe(Cliente('claude-code/2.1.326')), 'otra versión, mismo agente');
  Assert.AreEqual('codex', TAuditoriaMcp.AgenteDe(Cliente('codex')));
  Assert.AreEqual('Mozilla', TAuditoriaMcp.AgenteDe(Cliente('Mozilla/5.0 (Windows NT 10.0)')));
  Assert.AreEqual('claude-code', TAuditoriaMcp.AgenteDe('claude-code (cli)'), 'sin IP');
  Assert.AreEqual(TAuditoriaMcp.AgenteSinNombre, TAuditoriaMcp.AgenteDe(''));
  Assert.AreEqual(TAuditoriaMcp.AgenteSinNombre, TAuditoriaMcp.AgenteDe(Cliente('')));
end;

procedure TTestsAuditoriaMcp.ElUsoSeAgrupaPorSemanaYAgenteJuntandoVersiones;
var
  LResumenes: TArray<TResumenUso>;
begin
  AnotarSemanasDeEjemplo;
  Assert.AreEqual('2026-11-04 10:00:00', TAuditoriaMcp.PrimeraLlamada);
  LResumenes := TAuditoriaMcp.Resumir(TAuditoriaMcp.UsoAgrupado, True);
  // Lo más reciente primero; en la misma semana, el que más llama.
  Assert.AreEqual(3, Integer(Length(LResumenes)));
  Assert.AreEqual('2026-11-09', LResumenes[0].Semana, 'el domingo 15 es de la semana del lunes 9');
  Assert.AreEqual('claude-code', LResumenes[0].Agente);
  Assert.AreEqual(1, LResumenes[0].Llamadas);
  Assert.AreEqual('2026-11-09', LResumenes[1].Semana);
  Assert.AreEqual('codex', LResumenes[1].Agente);
  Assert.AreEqual('2026-11-02', LResumenes[2].Semana);
  Assert.AreEqual('claude-code', LResumenes[2].Agente, 'las versiones 2.1.325 y 2.1.326 cuentan juntas');
  Assert.AreEqual(2, LResumenes[2].Llamadas);
  Assert.AreEqual(2, LResumenes[2].Herramientas);
  Assert.AreEqual(1, LResumenes[2].Errores);
end;

procedure TTestsAuditoriaMcp.ElResumenPorAgenteCuentaCadaHerramientaUnaVez;
var
  LResumenes: TArray<TResumenUso>;
begin
  AnotarSemanasDeEjemplo;
  LResumenes := TAuditoriaMcp.Resumir(TAuditoriaMcp.UsoAgrupado, False);
  Assert.AreEqual(2, Integer(Length(LResumenes)));
  Assert.AreEqual('claude-code', LResumenes[0].Agente, 'el que más llama primero');
  Assert.AreEqual('', LResumenes[0].Semana);
  Assert.AreEqual(3, LResumenes[0].Llamadas);
  Assert.AreEqual(2, LResumenes[0].Herramientas, 'a se llamó en dos semanas y cuenta una vez; b una');
  Assert.AreEqual(1, LResumenes[0].Errores);
  Assert.AreEqual('2026-11-04 10:00:00', LResumenes[0].Primera);
  Assert.AreEqual('2026-11-10 09:00:00', LResumenes[0].Ultima);
  Assert.AreEqual('codex', LResumenes[1].Agente);
  Assert.AreEqual(0, Integer(Length(TAuditoriaMcp.Resumir(nil, True))), 'sin filas no hay resumen');
end;

procedure TTestsAuditoriaMcp.UsoHerramientasPorSemanaYPorClienteDaLoMismoQueLaConsulta;
var
  LRespuesta: string;
begin
  AnotarSemanasDeEjemplo;
  LRespuesta := Herramienta('uso_herramientas', '{"por":"semana"}', '');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('2026-11-04 10:00:00'), 'dice desde cuándo hay datos: ' + LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('2026-11-09'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('2026-11-02'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('codex'), LRespuesta);
  LRespuesta := Herramienta('uso_herramientas', '{"por":"cliente"}', '');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('claude-code: 3 llamadas'), LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('2026-11-02 ·'), 'por cliente no reparte por semana: ' + LRespuesta);
  Assert.IsTrue(Herramienta('uso_herramientas', '{"por":"mes"}', '').Contains('"isError":true'), 'solo semana o cliente');
  Assert.IsTrue(Herramienta('uso_herramientas', '{}', '').Contains('"isError":false'), 'sin el argumento sigue como antes');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRedaccion);
  TDUnitX.RegisterTestFixture(TTestsAuditoriaMcp);

end.
