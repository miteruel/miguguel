// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.A2A;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsA2A = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LaTarjetaListaLasCuatroHabilidades;
    [Test] procedure MetodoDesconocidoDaErrorDeProtocolo;
    [Test] procedure CuerpoNoJsonDaErrorDeParseo;
    [Test] procedure HabilidadFueraDeLaListaSeRechaza;
    [Test] procedure SendMessageDevuelveUnaTareaYTasksGetLaRecupera;
    [Test] procedure CancelarUnaTareaSincronaNoEsPosible;
  end;

implementation

uses
  System.IOUtils,
  System.JSON,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Web.A2A;

const
  RutaDllRelativa = '..\sqlite3.dll';
  Base = 'http://127.0.0.1:8080';

procedure TTestsA2A.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-a2a-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

procedure TTestsA2A.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

/// <summary>Respuesta JSON-RPC de una petición, como objeto.</summary>
function Responder(const ACuerpo: string; out AEstado: Integer): TJSONObject;
var
  LTexto: string;
begin
  LTexto := TServidorA2A.Procesar(ACuerpo, Base, AEstado);
  Result := TJSONObject(TJSONObject.ParseJSONValue(LTexto));
end;

procedure TTestsA2A.LaTarjetaListaLasCuatroHabilidades;
var
  LTarjeta: TJSONObject;
  LSkills: TJSONArray;
begin
  LTarjeta := TJSONObject(TJSONObject.ParseJSONValue(TServidorA2A.TarjetaAgente(Base)));
  try
    Assert.AreEqual(Base + '/a2a', LTarjeta.GetValue('url').Value, 'la url apunta al endpoint');
    LSkills := TJSONArray(LTarjeta.GetValue('skills'));
    Assert.AreEqual(4, Integer(LSkills.Count), 'cuatro habilidades de solo lectura');
  finally
    LTarjeta.Free;
  end;
end;

procedure TTestsA2A.MetodoDesconocidoDaErrorDeProtocolo;
var
  LEstado: Integer;
  LRespuesta: TJSONObject;
begin
  LRespuesta := Responder('{"jsonrpc":"2.0","id":1,"method":"tasks/inventar"}', LEstado);
  try
    Assert.AreEqual(200, LEstado);
    Assert.AreEqual(-32601, Integer(TJSONNumber(LRespuesta.GetValue<TJSONObject>('error').GetValue('code')).AsInt));
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsA2A.CuerpoNoJsonDaErrorDeParseo;
var
  LEstado: Integer;
  LRespuesta: TJSONObject;
begin
  LRespuesta := Responder('esto no es json', LEstado);
  try
    Assert.AreEqual(400, LEstado);
    Assert.AreEqual(-32700, Integer(TJSONNumber(LRespuesta.GetValue<TJSONObject>('error').GetValue('code')).AsInt));
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsA2A.HabilidadFueraDeLaListaSeRechaza;
var
  LEstado: Integer;
  LRespuesta: TJSONObject;
begin
  // reindexar_trabajo escribe: no está entre las habilidades, aunque exista en el MCP.
  LRespuesta := Responder('{"jsonrpc":"2.0","id":2,"method":"message/send","params":{"message":{"role":"user",' +
    '"parts":[],"metadata":{"skill":"reindexar_trabajo","arguments":{"root":"x"}}}}}', LEstado);
  try
    Assert.AreEqual(-32602, Integer(TJSONNumber(LRespuesta.GetValue<TJSONObject>('error').GetValue('code')).AsInt));
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsA2A.SendMessageDevuelveUnaTareaYTasksGetLaRecupera;
var
  LEstado: Integer;
  LRespuesta, LTarea, LRecuperada: TJSONObject;
  LId, LEstadoTarea: string;
begin
  // Un trabajo que no existe: la herramienta devuelve error y la tarea queda como «failed», con el motivo en el artefacto.
  LRespuesta := Responder('{"jsonrpc":"2.0","id":3,"method":"message/send","params":{"message":{"role":"user",' +
    '"parts":[],"metadata":{"skill":"carnet_proyecto","arguments":{"root":"no-existe-xyz"}}}}}', LEstado);
  try
    Assert.AreEqual(200, LEstado);
    LTarea := TJSONObject(LRespuesta.GetValue('result'));
    Assert.IsNotNull(LTarea, 'hay resultado, no error');
    LId := LTarea.GetValue('id').Value;
    LEstadoTarea := TJSONObject(LTarea.GetValue('status')).GetValue('state').Value;
    Assert.AreEqual('failed', LEstadoTarea, 'un trabajo inexistente da tarea fallida');
  finally
    LRespuesta.Free;
  end;

  LRespuesta := Responder('{"jsonrpc":"2.0","id":4,"method":"tasks/get","params":{"id":"' + LId + '"}}', LEstado);
  try
    LRecuperada := TJSONObject(LRespuesta.GetValue('result'));
    Assert.IsNotNull(LRecuperada, 'tasks/get devuelve la tarea guardada');
    Assert.AreEqual(LId, LRecuperada.GetValue('id').Value);
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsA2A.CancelarUnaTareaSincronaNoEsPosible;
var
  LEstado: Integer;
  LRespuesta: TJSONObject;
begin
  LRespuesta := Responder('{"jsonrpc":"2.0","id":5,"method":"tasks/cancel","params":{"id":"cualquiera"}}', LEstado);
  try
    Assert.AreEqual(-32002, Integer(TJSONNumber(LRespuesta.GetValue<TJSONObject>('error').GetValue('code')).AsInt));
  finally
    LRespuesta.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsA2A);

end.