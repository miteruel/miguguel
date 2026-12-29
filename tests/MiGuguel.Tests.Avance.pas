// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Avance;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>
  /// El avance real de las herramientas largas (MiGuguel.Nucleo.Avance): que sin avance fijado no cambie nada, que los tramos
  /// anidados no retrocedan, que una llamada se cancele por su id (notifications/cancelled, también a través del servidor MCP), y
  /// la notificación notifications/progress que lo lleva al cliente.
  /// </summary>
  [TestFixture]
  TTestsAvance = class
  public
    [TearDown] procedure Limpiar;
    [Test] procedure SinAvanceFijadoNoHaceNada;
    [Test] procedure LosTramosAnidadosEncajanYNoRetroceden;
    [Test] procedure UnaLlamadaSeCancelaPorSuId;
    [Test] procedure NotificationsCancelledCancelaLaLlamadaDelMismoCliente;
    [Test] procedure ElAvanceRealSaleEnNotificationsProgress;
    [Test] procedure UnaCancelacionSeDiceTalCualYNoComoErrorInterno;
    /// <summary>
    /// Un trabajo que no admite la acción (pausar uno que no está en marcha) es un motivo para quien llama, no un fallo:
    /// controlar_trabajo lo decía como «error interno».
    /// </summary>
    [Test] procedure UnTrabajoInvalidoSeDiceTalCualYNoComoErrorInterno;
  end;

implementation

uses
  System.Classes,
  System.JSON,
  System.SysUtils,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Avance,
  MiGuguel.Web.Mcp,
  MiGuguel.Web.Mcp.Comun,
  MiGuguel.Web.Mcp.Flujo;

procedure TTestsAvance.Limpiar;
begin
  TAvance.Fijar(nil);
end;

procedure TTestsAvance.SinAvanceFijadoNoHaceNada;
begin
  TAvance.Fijar(nil);
  TAvance.Informar(5, 10, 'nada');
  TAvance.Entrar(1, 3, 'nada');
  TAvance.Salir;
  Assert.IsFalse(TAvance.Cancelado);
  TAvance.ComprobarCancelado;
  Assert.IsTrue(TAvance.Actual = nil);
end;

procedure TTestsAvance.LosTramosAnidadosEncajanYNoRetroceden;
var
  LAvance: IAvance;
  LMilesimas: Integer;
  LMensaje: string;
begin
  LAvance := TAvanceCompartido.Create;
  TAvance.Fijar(LAvance);
  TAvance.Informar(1, 4, 'un cuarto');
  Assert.IsTrue(LAvance.Leer(LMilesimas, LMensaje));
  Assert.AreEqual(250, LMilesimas);
  Assert.AreEqual('un cuarto', LMensaje);
  Assert.IsFalse(LAvance.Leer(LMilesimas, LMensaje), 'sin cambios, Leer lo dice');
  // La parte 2 de 4 es el tramo 0,5..0,75; su mitad, 0,625.
  TAvance.Entrar(2, 4, 'tercera parte');
  TAvance.Informar(1, 2, 'a mitad de la tercera');
  LAvance.Leer(LMilesimas, LMensaje);
  Assert.AreEqual(625, LMilesimas);
  // Dentro de ella, otra partición: la parte 1 de 2 (0,625..0,75), entera.
  TAvance.Entrar(1, 2, 'segunda mitad');
  TAvance.Informar(1, 1, 'hecha');
  LAvance.Leer(LMilesimas, LMensaje);
  Assert.AreEqual(750, LMilesimas);
  TAvance.Salir;
  TAvance.Salir;
  // Volver atrás no baja el avance: solo cambia el mensaje (MCP no admite un progress menor).
  TAvance.Informar(0, 10, 'otra vez al principio');
  Assert.IsTrue(LAvance.Leer(LMilesimas, LMensaje));
  Assert.AreEqual(750, LMilesimas);
  Assert.AreEqual('otra vez al principio', LMensaje);
end;

procedure TTestsAvance.UnaLlamadaSeCancelaPorSuId;
var
  LAvance: IAvance;
begin
  LAvance := TAvanceCompartido.Create;
  TAvance.Fijar(LAvance);
  TAvance.Registrar('cliente|7', LAvance);
  try
    Assert.IsFalse(TAvance.CancelarPeticion('cliente|8'), 'otro id no la toca');
    Assert.IsFalse(TAvance.Cancelado);
    Assert.IsTrue(TAvance.CancelarPeticion('cliente|7'));
    Assert.IsTrue(TAvance.Cancelado);
    Assert.WillRaise(
      procedure
      begin
        TAvance.ComprobarCancelado;
      end, EAvanceCancelado);
  finally
    TAvance.Olvidar('cliente|7');
  end;
  Assert.IsFalse(TAvance.CancelarPeticion('cliente|7'), 'una llamada ya terminada no se encuentra');
end;

procedure TTestsAvance.NotificationsCancelledCancelaLaLlamadaDelMismoCliente;
var
  LAvance: IAvance;
  LEstado: Integer;
  LRespuesta: string;
begin
  LAvance := TAvanceCompartido.Create;
  TAvance.Registrar('127.0.0.1 · prueba|"abc"', LAvance);
  try
    // Otro cliente con el mismo id no cancela nada.
    TServidorMcp.Procesar('{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":"abc"}}', '',
      'otro', LEstado);
    Assert.IsFalse(LAvance.Cancelado, 'un id solo vale para el cliente que hizo la llamada');
    LRespuesta := TServidorMcp.Procesar('{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":"abc",' +
      '"reason":"ya no hace falta"}}', '', '127.0.0.1 · prueba', LEstado);
    Assert.AreEqual(202, LEstado, 'es una notificación: sin respuesta');
    Assert.AreEqual('', LRespuesta);
    Assert.IsTrue(LAvance.Cancelado);
  finally
    TAvance.Olvidar('127.0.0.1 · prueba|"abc"');
  end;
end;

procedure TTestsAvance.ElAvanceRealSaleEnNotificationsProgress;
var
  LJson: TJSONObject;
  LParametros: TJSONObject;
begin
  LJson := TJSONObject.ParseJSONValue(TFlujoMcp.ProgresoReal('"t-1"', 625000, 1000000, 'referencias: "x" 3 de 8')) as TJSONObject;
  try
    Assert.IsNotNull(LJson, 'es JSON válido aunque el mensaje lleve comillas');
    Assert.AreEqual('notifications/progress', LJson.GetValue<string>('method'));
    LParametros := LJson.GetValue<TJSONObject>('params');
    Assert.AreEqual('t-1', LParametros.GetValue<string>('progressToken'));
    Assert.AreEqual(Int64(625000), LParametros.GetValue<Int64>('progress'));
    Assert.AreEqual(Int64(1000000), LParametros.GetValue<Int64>('total'));
    Assert.AreEqual('referencias: "x" 3 de 8', LParametros.GetValue<string>('message'));
  finally
    LJson.Free;
  end;
end;

procedure TTestsAvance.UnaCancelacionSeDiceTalCualYNoComoErrorInterno;
var
  LError: EAvanceCancelado;
begin
  LError := EAvanceCancelado.Create('Cancelada a petición del cliente (notifications/cancelled).');
  try
    Assert.AreEqual('Cancelada a petición del cliente (notifications/cancelled).', ErrorMcp(LError));
  finally
    LError.Free;
  end;
end;

procedure TTestsAvance.UnTrabajoInvalidoSeDiceTalCualYNoComoErrorInterno;
var
  LError: ETrabajoInvalido;
begin
  LError := ETrabajoInvalido.Create('El trabajo 3 no está en ejecución.');
  try
    Assert.AreEqual('El trabajo 3 no está en ejecución.', ErrorMcp(LError));
  finally
    LError.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAvance);

end.
