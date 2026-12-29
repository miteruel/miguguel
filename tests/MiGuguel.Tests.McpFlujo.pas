// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.McpFlujo;

// Las partes del prototipo SSE de /mcp (MiGuguel.Web.Mcp.Flujo) que no necesitan red: cuándo se usa, el formato de los
// eventos, el progressToken, la notificación de progreso y el anuncio de listChanged. El flujo de verdad se prueba en
// vivo con una copia aislada (tools\probar-mcp-sse.ps1).

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsMcpFlujo = class
  public
    [Test] procedure SoloConSseYAcceptALaVez;
    [Test] procedure EventoConUnaLineaDataPorLinea;
    [Test] procedure TokenDeProgresoCadenaNumeroYAusente;
    [Test] procedure ProgresoEsJsonValido;
    [Test] procedure PeticionTieneMethodEId;
    [Test] procedure PublicarSinFlujosNoFalla;
    [Test] procedure InitializeAnunciaListChanged;
    [Test] procedure OtrasRespuestasSalenTalCual;
  end;

implementation

uses
  System.JSON,
  MiGuguel.Web.Mcp.Flujo;

procedure TTestsMcpFlujo.SoloConSseYAcceptALaVez;
begin
  Assert.IsTrue(TFlujoMcp.PideFlujo('1', 'application/json, text/event-stream'));
  Assert.IsTrue(TFlujoMcp.PideFlujo('true', 'text/event-stream'));
  // Claude Code manda siempre los dos Accept: sin ?sse=1 sigue el JSON de siempre.
  Assert.IsFalse(TFlujoMcp.PideFlujo('', 'application/json, text/event-stream'), 'sin sse=1 no hay flujo');
  Assert.IsFalse(TFlujoMcp.PideFlujo('1', 'application/json'), 'sin Accept de SSE no hay flujo');
  Assert.IsFalse(TFlujoMcp.PideFlujo('0', 'text/event-stream'));
end;

procedure TTestsMcpFlujo.EventoConUnaLineaDataPorLinea;
begin
  Assert.AreEqual('event: message'#10'data: {"a":1}'#10#10, TFlujoMcp.Evento('message', '{"a":1}'));
  Assert.AreEqual('data: uno'#10'data: dos'#10#10, TFlujoMcp.Evento('', 'uno'#13#10'dos'),
    'un salto de línea dentro de los datos abre otra línea data:, no termina el evento');
  Assert.AreEqual('data: '#10#10, TFlujoMcp.Evento('', ''));
end;

procedure TTestsMcpFlujo.TokenDeProgresoCadenaNumeroYAusente;
begin
  Assert.AreEqual('"abc"', TFlujoMcp.TokenDeProgreso(
    '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"x","_meta":{"progressToken":"abc"}}}'));
  Assert.AreEqual('7', TFlujoMcp.TokenDeProgreso(
    '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"_meta":{"progressToken":7}}}'));
  Assert.AreEqual('', TFlujoMcp.TokenDeProgreso('{"jsonrpc":"2.0","id":1,"method":"tools/list"}'));
  Assert.AreEqual('', TFlujoMcp.TokenDeProgreso('esto no es JSON'));
  Assert.AreEqual('', TFlujoMcp.TokenDeProgreso('{"params":{"_meta":{"progressToken":{"no":"vale"}}}}'),
    'el token solo puede ser cadena o número');
end;

procedure TTestsMcpFlujo.ProgresoEsJsonValido;
var
  LValor: TJSONValue;
  LParams: TJSONObject;
begin
  LValor := TJSONObject.ParseJSONValue(TFlujoMcp.Progreso('"abc"', 10));
  try
    Assert.IsTrue(LValor is TJSONObject);
    Assert.AreEqual('notifications/progress', TJSONObject(LValor).GetValue<string>('method'));
    LParams := TJSONObject(LValor).GetValue('params') as TJSONObject;
    Assert.AreEqual('abc', LParams.GetValue<string>('progressToken'));
    Assert.AreEqual(10, LParams.GetValue<Integer>('progress'));
  finally
    LValor.Free;
  end;
end;

procedure TTestsMcpFlujo.PeticionTieneMethodEId;
begin
  Assert.IsTrue(TFlujoMcp.EsPeticion('{"jsonrpc":"2.0","id":1,"method":"tools/list"}'));
  Assert.IsFalse(TFlujoMcp.EsPeticion('{"jsonrpc":"2.0","method":"notifications/initialized"}'), 'notificación');
  Assert.IsFalse(TFlujoMcp.EsPeticion('{"jsonrpc":"2.0","id":1,"result":{}}'), 'respuesta del cliente');
  Assert.IsFalse(TFlujoMcp.EsPeticion('[{"jsonrpc":"2.0","id":1,"method":"x"}]'), 'lote');
  Assert.IsFalse(TFlujoMcp.EsPeticion(''));
end;

procedure TTestsMcpFlujo.PublicarSinFlujosNoFalla;
begin
  Assert.AreEqual(0, TFlujoMcp.FlujosAbiertos);
  TFlujoMcp.Publicar('{"jsonrpc":"2.0","method":"notifications/tools/list_changed"}');
  TFlujoMcp.AvisarCambioHerramientas;
  Assert.AreEqual(0, TFlujoMcp.FlujosAbiertos);
end;

procedure TTestsMcpFlujo.InitializeAnunciaListChanged;
var
  LValor: TJSONValue;
  LHerramientas: TJSONObject;
begin
  LValor := TJSONObject.ParseJSONValue(TFlujoMcp.AnunciarListChanged(
    '{"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2025-06-18","capabilities":{"tools":{},"prompts":{}},' +
    '"serverInfo":{"name":"MiGuguel"}}}'));
  try
    Assert.IsTrue(LValor is TJSONObject);
    LHerramientas := TJSONObject(LValor).GetValue<TJSONObject>('result.capabilities.tools');
    Assert.IsTrue(LHerramientas.GetValue<Boolean>('listChanged'));
    Assert.AreEqual(1, Integer(LHerramientas.Count), 'una sola vez aunque ya viniera');
    Assert.AreEqual('MiGuguel', TJSONObject(LValor).GetValue<string>('result.serverInfo.name'), 'el resto no cambia');
  finally
    LValor.Free;
  end;
  LValor := TJSONObject.ParseJSONValue(TFlujoMcp.AnunciarListChanged(
    '{"jsonrpc":"2.0","id":1,"result":{"capabilities":{"tools":{"listChanged":false}}}}'));
  try
    LHerramientas := TJSONObject(LValor).GetValue<TJSONObject>('result.capabilities.tools');
    Assert.IsTrue(LHerramientas.GetValue<Boolean>('listChanged'));
    Assert.AreEqual(1, Integer(LHerramientas.Count), 'se sustituye, no se repite');
  finally
    LValor.Free;
  end;
end;

procedure TTestsMcpFlujo.OtrasRespuestasSalenTalCual;
const
  Lista = '{"jsonrpc":"2.0","id":2,"result":{"tools":[]}}';
  Texto = '{"jsonrpc":"2.0","id":3,"result":{"content":[{"type":"text","text":"\"capabilities\""}]}}';
begin
  Assert.AreEqual(Lista, TFlujoMcp.AnunciarListChanged(Lista));
  Assert.AreEqual(Texto, TFlujoMcp.AnunciarListChanged(Texto), 'la palabra en un texto no basta');
  Assert.AreEqual('', TFlujoMcp.AnunciarListChanged(''));
  Assert.AreEqual('no es JSON "capabilities"', TFlujoMcp.AnunciarListChanged('no es JSON "capabilities"'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMcpFlujo);

end.
