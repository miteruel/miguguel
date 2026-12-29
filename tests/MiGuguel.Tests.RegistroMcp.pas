// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.RegistroMcp;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsRegistroMcp = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LaLineaTrasladaMetodoHerramientaYEstado;
    [Test] procedure RecortaLosMensajesLargos;
    [Test] procedure DesactivadoNoEscribeNada;
    [Test] procedure ActivadoAnotaUnaLineaPorIntercambio;
    [Test] procedure LimpiarBorraSoloLosViejosDelRegistro;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.RegistroMcp;

procedure TTestsRegistroMcp.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-regmcp-' + TGUID.NewGuid.ToString);
end;

procedure TTestsRegistroMcp.Limpiar;
begin
  TRegistroMcp.Configurar(False, '', 30, 20000);
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsRegistroMcp.LaLineaTrasladaMetodoHerramientaYEstado;
var
  LLinea: string;
  LObjeto: TJSONObject;
begin
  LLinea := TRegistroMcp.Linea('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"search_code",' +
    '"arguments":{"query":"áé"}}}', '{"result":{}}', 200, 12, '127.0.0.1', 20000, EncodeDateTime(2026, 10, 26, 9, 30, 0, 5));
  Assert.IsFalse(ContainsText(LLinea, #13) or ContainsText(LLinea, #10), 'una sola línea');
  LObjeto := TJSONObject(TJSONObject.ParseJSONValue(LLinea));
  try
    Assert.AreEqual('2026-10-26T09:30:00.005', LObjeto.GetValue<string>('t'));
    Assert.AreEqual('tools/call', LObjeto.GetValue<string>('metodo'));
    Assert.AreEqual('search_code', LObjeto.GetValue<string>('herramienta'));
    Assert.AreEqual(200, LObjeto.GetValue<Integer>('estado'));
    Assert.AreEqual(12, LObjeto.GetValue<Integer>('ms'));
    Assert.AreEqual('127.0.0.1', LObjeto.GetValue<string>('cliente'));
    Assert.IsTrue(ContainsText(LObjeto.GetValue<string>('entrada'), 'áé'), 'la entrada va entera, con sus acentos');
  finally
    LObjeto.Free;
  end;
  // Un cuerpo que no es JSON se guarda igual, sin método.
  LLinea := TRegistroMcp.Linea('esto no es json', 'Origen no permitido.', 403, 0, '', 20000, Now);
  LObjeto := TJSONObject(TJSONObject.ParseJSONValue(LLinea));
  try
    Assert.AreEqual('', LObjeto.GetValue<string>('metodo'));
    Assert.AreEqual(403, LObjeto.GetValue<Integer>('estado'));
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsRegistroMcp.RecortaLosMensajesLargos;
var
  LLinea: string;
  LObjeto: TJSONObject;
begin
  LLinea := TRegistroMcp.Linea(StringOfChar('a', 1000), StringOfChar('b', 50), 200, 1, '', 300, Now);
  LObjeto := TJSONObject(TJSONObject.ParseJSONValue(LLinea));
  try
    Assert.IsTrue(StartsStr(StringOfChar('a', 300), LObjeto.GetValue<string>('entrada')));
    Assert.IsTrue(ContainsText(LObjeto.GetValue<string>('entrada'), '1000 caracteres'), 'dice cuánto había');
    Assert.AreEqual(StringOfChar('b', 50), LObjeto.GetValue<string>('salida'), 'lo corto no se toca');
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsRegistroMcp.DesactivadoNoEscribeNada;
begin
  TRegistroMcp.Configurar(False, FCarpeta, 30, 20000);
  TRegistroMcp.Anotar('{}', '{}', 200, 1, '');
  Assert.IsFalse(TDirectory.Exists(FCarpeta), 'ni siquiera crea la carpeta');
end;

procedure TTestsRegistroMcp.ActivadoAnotaUnaLineaPorIntercambio;
var
  LRuta: string;
  LLineas: TArray<string>;
begin
  TRegistroMcp.Configurar(True, FCarpeta, 30, 20000);
  TRegistroMcp.Anotar('{"method":"ping","id":1}', '{"result":{}}', 200, 1, '127.0.0.1');
  TRegistroMcp.Anotar('{"method":"tools/list","id":2}', '{"result":{"tools":[]}}', 200, 2, '127.0.0.1');
  LRuta := TRegistroMcp.RutaDelDia(FCarpeta, Now);
  Assert.IsTrue(TFile.Exists(LRuta), 'archivo del día: ' + LRuta);
  LLineas := TFile.ReadAllLines(LRuta, TEncoding.UTF8);
  Assert.AreEqual(2, Integer(Length(LLineas)));
  Assert.IsTrue(ContainsText(LLineas[1], 'tools/list'));
end;

procedure TTestsRegistroMcp.LimpiarBorraSoloLosViejosDelRegistro;
var
  LHoy: TDateTime;
begin
  LHoy := EncodeDate(2026, 10, 26);
  TDirectory.CreateDirectory(FCarpeta);
  TFile.WriteAllText(TRegistroMcp.RutaDelDia(FCarpeta, LHoy - 40), 'x');
  TFile.WriteAllText(TRegistroMcp.RutaDelDia(FCarpeta, LHoy - 5), 'x');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'notas.jsonl'), 'ajeno');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'mcp-viejo.jsonl'), 'ajeno');
  Assert.AreEqual(1, TRegistroMcp.Limpiar(FCarpeta, 30, LHoy), 'solo el de hace 40 días');
  Assert.IsFalse(TFile.Exists(TRegistroMcp.RutaDelDia(FCarpeta, LHoy - 40)));
  Assert.IsTrue(TFile.Exists(TRegistroMcp.RutaDelDia(FCarpeta, LHoy - 5)));
  Assert.IsTrue(TFile.Exists(TPath.Combine(FCarpeta, 'notas.jsonl')), 'lo que no es del registro no se toca');
  Assert.IsTrue(TFile.Exists(TPath.Combine(FCarpeta, 'mcp-viejo.jsonl')), 'ni lo que solo se le parece');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRegistroMcp);

end.
