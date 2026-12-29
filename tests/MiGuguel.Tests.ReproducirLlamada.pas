// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ReproducirLlamada;

// reproducir_llamada: lectura del registro MCP, qué se puede repetir y la comparación. Las líneas se generan con la misma
// función que las escribe en producción (TRegistroMcp.Linea).

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsReproducirLlamada = class
  strict private
    FCarpeta: string;
    function Llamada(const AHerramienta, AArgumentos: string): string;
    function Respuesta(const ATexto: string): string;
    function Guardada(const AHerramienta, AArgumentos: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure LeeUnaLlamadaDeHerramienta;
    [Test] procedure LoQueNoEsUnaLlamadaDeHerramientaSeSalta;
    [Test] procedure UnaHerramientaDeLecturaSePuedeRepetir;
    [Test] procedure UnaQueEscribeNoSeRepite;
    [Test] procedure UnaQueLanzaProcesosNoSeRepite;
    [Test] procedure UnaEntradaRecortadaNoSeRepite;
    [Test] procedure UnaEntradaRedactadaNoSeRepite;
    [Test] procedure UnaHerramientaQueYaNoExisteNoSeRepite;
    [Test] procedure ElNoRepetirseASiMisma;
    [Test] procedure SacaElTextoDeLaRespuesta;
    [Test] procedure DosRespuestasIgualesSeDanPorIguales;
    [Test] procedure UnaDiferenciaDiceEnQueLinea;
    [Test] procedure UnaRespuestaGuardadaRecortadaSeComparaHastaDondeLlega;
    [Test] procedure ListaDeMasRecienteAMasAntiguaYCuentaLosDias;
    [Test] procedure BuscaUnaLlamadaPorSuId;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.ReproducirLlamada,
  MiGuguel.Nucleo.RegistroMcp;

function TTestsReproducirLlamada.Llamada(const AHerramienta, AArgumentos: string): string;
begin
  Result := '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"' + AHerramienta + '","arguments":' + AArgumentos + '}}';
end;

function TTestsReproducirLlamada.Respuesta(const ATexto: string): string;
begin
  Result := '{"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text","text":"' + ATexto + '"}]}}';
end;

function TTestsReproducirLlamada.Guardada(const AHerramienta, AArgumentos: string): string;
begin
  Result := TRegistroMcp.Linea(Llamada(AHerramienta, AArgumentos), Respuesta('hecho'), 200, 12, 'prueba', 20000,
    EncodeDateTime(2026, 11, 13, 10, 0, 0, 0));
end;

procedure TTestsReproducirLlamada.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-repro-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsReproducirLlamada.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsReproducirLlamada.LeeUnaLlamadaDeHerramienta;
var
  LLlamada: TLlamadaGuardada;
begin
  Assert.IsTrue(TReproducirLlamada.LeerLinea(Guardada('hallazgos', '{"root":"x"}'), '20261113#1', LLlamada));
  Assert.AreEqual('hallazgos', LLlamada.Herramienta);
  Assert.AreEqual('20261113#1', LLlamada.Id);
  Assert.AreEqual(200, LLlamada.Estado);
  Assert.AreEqual(12, LLlamada.Milisegundos);
  Assert.IsTrue(Pos('"root":"x"', LLlamada.Entrada) > 0, 'la entrada completa');
end;

procedure TTestsReproducirLlamada.LoQueNoEsUnaLlamadaDeHerramientaSeSalta;
var
  LLlamada: TLlamadaGuardada;
  LInicio: string;
begin
  LInicio := TRegistroMcp.Linea('{"jsonrpc":"2.0","id":1,"method":"initialize"}', '{}', 200, 1, 'prueba', 20000, Now);
  Assert.IsFalse(TReproducirLlamada.LeerLinea(LInicio, '1#1', LLlamada), 'initialize no es una herramienta');
  Assert.IsFalse(TReproducirLlamada.LeerLinea('no es json', '1#2', LLlamada));
  Assert.IsFalse(TReproducirLlamada.LeerLinea('', '1#3', LLlamada));
end;

procedure TTestsReproducirLlamada.UnaHerramientaDeLecturaSePuedeRepetir;
var
  LLlamada: TLlamadaGuardada;
begin
  TReproducirLlamada.LeerLinea(Guardada('hallazgos', '{"root":"x"}'), '1#1', LLlamada);
  Assert.AreEqual('', TReproducirLlamada.MotivoNoReproducible(LLlamada));
end;

procedure TTestsReproducirLlamada.UnaQueEscribeNoSeRepite;
var
  LLlamada: TLlamadaGuardada;
begin
  TReproducirLlamada.LeerLinea(Guardada('reindexar_trabajo', '{"root":"x"}'), '1#1', LLlamada);
  Assert.IsTrue(Pos('escribe', TReproducirLlamada.MotivoNoReproducible(LLlamada)) > 0);
end;

procedure TTestsReproducirLlamada.UnaQueLanzaProcesosNoSeRepite;
var
  LLlamada: TLlamadaGuardada;
begin
  TReproducirLlamada.LeerLinea(Guardada('compilar_unidad', '{"root":"x","unidad":"y"}'), '1#1', LLlamada);
  Assert.IsTrue(TReproducirLlamada.MotivoNoReproducible(LLlamada) <> '', 'ejecuta código: no es de riesgo bajo');
end;

procedure TTestsReproducirLlamada.UnaEntradaRecortadaNoSeRepite;
var
  LLlamada: TLlamadaGuardada;
  LLinea: string;
begin
  // Un tope de 30 caracteres recorta la entrada.
  LLinea := TRegistroMcp.Linea(Llamada('hallazgos', '{"root":"un-nombre-largo-de-trabajo"}'), Respuesta('x'), 200, 1, 'prueba', 30, Now);
  TReproducirLlamada.LeerLinea(LLinea, '1#1', LLlamada);
  Assert.IsTrue(Pos('recortada', TReproducirLlamada.MotivoNoReproducible(LLlamada)) > 0);
end;

procedure TTestsReproducirLlamada.UnaEntradaRedactadaNoSeRepite;
var
  LLlamada: TLlamadaGuardada;
  LLinea: string;
begin
  LLinea := TRegistroMcp.Linea(Llamada('hallazgos', '{"root":"x","token":"abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789"}'),
    Respuesta('x'), 200, 1, 'prueba', 20000, Now);
  TReproducirLlamada.LeerLinea(LLinea, '1#1', LLlamada);
  Assert.IsTrue(Pos('redactados', TReproducirLlamada.MotivoNoReproducible(LLlamada)) > 0, TReproducirLlamada.MotivoNoReproducible(LLlamada));
end;

procedure TTestsReproducirLlamada.UnaHerramientaQueYaNoExisteNoSeRepite;
var
  LLlamada: TLlamadaGuardada;
begin
  TReproducirLlamada.LeerLinea(Guardada('herramienta_que_no_existe', '{}'), '1#1', LLlamada);
  Assert.IsTrue(Pos('ya no existe', TReproducirLlamada.MotivoNoReproducible(LLlamada)) > 0);
end;

procedure TTestsReproducirLlamada.ElNoRepetirseASiMisma;
var
  LLlamada: TLlamadaGuardada;
begin
  TReproducirLlamada.LeerLinea(Guardada('reproducir_llamada', '{"accion":"listar"}'), '1#1', LLlamada);
  Assert.IsTrue(Pos('misma', TReproducirLlamada.MotivoNoReproducible(LLlamada)) > 0);
end;

procedure TTestsReproducirLlamada.SacaElTextoDeLaRespuesta;
begin
  Assert.AreEqual('hola', TReproducirLlamada.TextoDeSalida(Respuesta('hola')));
  Assert.AreEqual('ERROR: fallo', TReproducirLlamada.TextoDeSalida('{"jsonrpc":"2.0","id":1,"error":{"code":-1,"message":"fallo"}}'));
  Assert.AreEqual('no es json', TReproducirLlamada.TextoDeSalida('no es json'));
end;

procedure TTestsReproducirLlamada.DosRespuestasIgualesSeDanPorIguales;
var
  LDetalle: string;
begin
  Assert.IsTrue(TReproducirLlamada.Comparar(Respuesta('igual'), Respuesta('igual'), LDetalle));
end;

procedure TTestsReproducirLlamada.UnaDiferenciaDiceEnQueLinea;
var
  LDetalle: string;
begin
  Assert.IsFalse(TReproducirLlamada.Comparar(Respuesta('uno\ndos\ntres'), Respuesta('uno\nDOS\ntres'), LDetalle));
  Assert.IsTrue(Pos('línea 2', LDetalle) > 0, LDetalle);
end;

procedure TTestsReproducirLlamada.UnaRespuestaGuardadaRecortadaSeComparaHastaDondeLlega;
var
  LDetalle, LRecortada: string;
begin
  // El envoltorio JSON-RPC ocupa los primeros 66 caracteres de cualquier respuesta: el prefijo debe llegar al texto.
  LRecortada := Copy(Respuesta('un texto bastante largo de respuesta'), 1, 85) + '…[recortado: 90 caracteres en total]';
  Assert.IsTrue(TReproducirLlamada.Comparar(LRecortada, Respuesta('un texto bastante largo de respuesta'), LDetalle), LDetalle);
  Assert.IsFalse(TReproducirLlamada.Comparar(LRecortada, Respuesta('otro texto distinto'), LDetalle));
end;

procedure TTestsReproducirLlamada.ListaDeMasRecienteAMasAntiguaYCuentaLosDias;
var
  LLlamadas: TArray<TLlamadaGuardada>;
begin
  TFile.WriteAllLines(TPath.Combine(FCarpeta, 'mcp-20261112.jsonl'), [Guardada('hallazgos', '{"root":"ayer"}')], TEncoding.UTF8);
  TFile.WriteAllLines(TPath.Combine(FCarpeta, 'mcp-20261113.jsonl'), [
    TRegistroMcp.Linea('{"jsonrpc":"2.0","id":1,"method":"initialize"}', '{}', 200, 1, 'p', 20000, Now),
    Guardada('hallazgos', '{"root":"hoy1"}'),
    Guardada('estado_indice', '{}')], TEncoding.UTF8);
  LLlamadas := TReproducirLlamada.Listar(FCarpeta, 2, 10, EncodeDate(2026, 11, 13));
  Assert.AreEqual(3, Integer(Length(LLlamadas)), 'dos de hoy (el initialize no cuenta) y una de ayer');
  Assert.AreEqual('estado_indice', LLlamadas[0].Herramienta, 'la última línea de hoy primero');
  Assert.AreEqual('20261113#3', LLlamadas[0].Id);
  Assert.AreEqual('20261112#1', LLlamadas[2].Id);
  Assert.AreEqual(2, Integer(Length(TReproducirLlamada.Listar(FCarpeta, 1, 10, EncodeDate(2026, 11, 13)))), 'con un día, solo hoy');
  Assert.AreEqual(1, Integer(Length(TReproducirLlamada.Listar(FCarpeta, 2, 1, EncodeDate(2026, 11, 13)))), 'el límite se respeta');
end;

procedure TTestsReproducirLlamada.BuscaUnaLlamadaPorSuId;
var
  LLlamada: TLlamadaGuardada;
begin
  TFile.WriteAllLines(TPath.Combine(FCarpeta, 'mcp-20261113.jsonl'), [Guardada('hallazgos', '{"root":"a"}'),
    Guardada('estado_indice', '{}')], TEncoding.UTF8);
  Assert.IsTrue(TReproducirLlamada.Buscar(FCarpeta, '20261113#2', LLlamada));
  Assert.AreEqual('estado_indice', LLlamada.Herramienta);
  Assert.IsFalse(TReproducirLlamada.Buscar(FCarpeta, '20261113#9', LLlamada), 'línea que no existe');
  Assert.IsFalse(TReproducirLlamada.Buscar(FCarpeta, '20261101#1', LLlamada), 'día sin archivo');
  Assert.IsFalse(TReproducirLlamada.Buscar(FCarpeta, 'basura', LLlamada), 'id mal formado');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsReproducirLlamada);

end.