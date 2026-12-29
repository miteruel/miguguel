// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Conversaciones;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Buscador falso que siempre devuelve un fragmento y recuerda la consulta que recibió.</summary>
  TBuscadorUnico = class(TInterfacedObject, IBuscadorSemantico)
  public
    UltimaConsulta: string;
    function Buscar(const AConsulta: string; const AAmbito: TAmbitoBusqueda; AInicio, ACuenta: Integer;
      out ATotal: Integer): TArray<TResultadoSemantico>;
  end;

  [TestFixture]
  TTestsConversaciones = class
  public
    [Test] procedure LosIdsSonUnicosYSeValidan;
    [Test] procedure GuardaLosTurnosEnOrden;
    [Test] procedure IdInvalidoNoGuardaNiDevuelveNada;
    [Test] procedure ConservaSoloLosUltimosTurnos;
    [Test] procedure DescartaLaMasAntiguaAlLlenarse;
    [Test] procedure ElPromptIncluyeLaConversacionAnterior;
    [Test] procedure LaBusquedaUsaLaPreguntaAnterior;
    [Test] procedure ElModeloRecibeElHistorial;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Semantica.Conversaciones,
  MiGuguel.Semantica.Falso,
  MiGuguel.Semantica.Preguntas;

function TBuscadorUnico.Buscar(const AConsulta: string; const AAmbito: TAmbitoBusqueda; AInicio, ACuenta: Integer;
  out ATotal: Integer): TArray<TResultadoSemantico>;
begin
  UltimaConsulta := AConsulta;
  ATotal := 1;
  SetLength(Result, 1);
  Result[0] := Default(TResultadoSemantico);
  Result[0].Ruta := 'c:/fuente.pas';
  Result[0].LineaInicio := 1;
  Result[0].LineaFin := 2;
  Result[0].Texto := 'begin end;';
end;

function Turno(const APregunta, ARespuesta: string): TTurnoPregunta;
begin
  Result.Pregunta := APregunta;
  Result.Respuesta := ARespuesta;
  Result.Fuentes := ['u.pas:1-5'];
end;

procedure TTestsConversaciones.LosIdsSonUnicosYSeValidan;
var
  A, B: string;
begin
  A := TAlmacenConversaciones.NuevoId;
  B := TAlmacenConversaciones.NuevoId;
  Assert.AreNotEqual(A, B);
  Assert.IsTrue(TAlmacenConversaciones.IdValido(A));
  Assert.IsFalse(TAlmacenConversaciones.IdValido(''));
  Assert.IsFalse(TAlmacenConversaciones.IdValido('../etc/passwd'));
  Assert.IsFalse(TAlmacenConversaciones.IdValido(UpperCase(A) + 'x'));
end;

procedure TTestsConversaciones.GuardaLosTurnosEnOrden;
var
  LAlmacen: TAlmacenConversaciones;
  LId: string;
  LHistorial: TArray<TTurnoPregunta>;
begin
  LAlmacen := TAlmacenConversaciones.Create;
  try
    LId := TAlmacenConversaciones.NuevoId;
    Assert.AreEqual(0, Integer(Length(LAlmacen.Historial(LId))), 'una conversación nueva está vacía');
    LAlmacen.Agregar(LId, Turno('p1', 'r1'));
    LAlmacen.Agregar(LId, Turno('p2', 'r2'));
    LHistorial := LAlmacen.Historial(LId);
    Assert.AreEqual(2, Integer(Length(LHistorial)));
    Assert.AreEqual('p1', LHistorial[0].Pregunta);
    Assert.AreEqual('r2', LHistorial[1].Respuesta);
  finally
    LAlmacen.Free;
  end;
end;

procedure TTestsConversaciones.IdInvalidoNoGuardaNiDevuelveNada;
var
  LAlmacen: TAlmacenConversaciones;
begin
  LAlmacen := TAlmacenConversaciones.Create;
  try
    LAlmacen.Agregar('no-valido', Turno('p', 'r'));
    Assert.AreEqual(0, LAlmacen.Cantidad);
    Assert.AreEqual(0, Integer(Length(LAlmacen.Historial('no-valido'))));
  finally
    LAlmacen.Free;
  end;
end;

procedure TTestsConversaciones.ConservaSoloLosUltimosTurnos;
var
  LAlmacen: TAlmacenConversaciones;
  LId: string;
  I: Integer;
  LHistorial: TArray<TTurnoPregunta>;
begin
  LAlmacen := TAlmacenConversaciones.Create;
  try
    LId := TAlmacenConversaciones.NuevoId;
    for I := 1 to TAlmacenConversaciones.MaxTurnosPorConversacion + 5 do
      LAlmacen.Agregar(LId, Turno('p' + IntToStr(I), 'r'));
    LHistorial := LAlmacen.Historial(LId);
    Assert.AreEqual(TAlmacenConversaciones.MaxTurnosPorConversacion, Integer(Length(LHistorial)));
    Assert.AreEqual('p6', LHistorial[0].Pregunta, 'se descartan los más antiguos');
  finally
    LAlmacen.Free;
  end;
end;

procedure TTestsConversaciones.DescartaLaMasAntiguaAlLlenarse;
var
  LAlmacen: TAlmacenConversaciones;
  LPrimera: string;
  I: Integer;
begin
  LAlmacen := TAlmacenConversaciones.Create;
  try
    LPrimera := TAlmacenConversaciones.NuevoId;
    LAlmacen.Agregar(LPrimera, Turno('primera', 'r'));
    Sleep(5);
    for I := 1 to TAlmacenConversaciones.MaxConversaciones + 3 do
      LAlmacen.Agregar(TAlmacenConversaciones.NuevoId, Turno('otra', 'r'));
    Assert.IsTrue(LAlmacen.Cantidad <= TAlmacenConversaciones.MaxConversaciones, 'no crece sin límite');
    Assert.AreEqual(0, Integer(Length(LAlmacen.Historial(LPrimera))), 'la más antigua se descartó');
  finally
    LAlmacen.Free;
  end;
end;

procedure TTestsConversaciones.ElPromptIncluyeLaConversacionAnterior;
var
  LHistorial: TArray<TTurnoPregunta>;
  LFuentes: TArray<TResultadoSemantico>;
  LPrompt: string;
begin
  LHistorial := [Turno('¿Qué hace Guardar?', 'Guarda el cliente.')];
  SetLength(LFuentes, 1);
  LFuentes[0].Ruta := 'c:\u.pas';
  LFuentes[0].Texto := 'begin end;';
  LPrompt := TPreguntador.ConstruirPrompt('¿y dónde se usa?', LFuentes, LHistorial);
  Assert.IsTrue(LPrompt.Contains('Conversación anterior'));
  Assert.IsTrue(LPrompt.Contains('¿Qué hace Guardar?'));
  Assert.IsTrue(LPrompt.Contains('Guarda el cliente.'));
  Assert.IsTrue(LPrompt.Contains('Pregunta: ¿y dónde se usa?'));
  Assert.IsFalse(TPreguntador.ConstruirPrompt('x', LFuentes).Contains('Conversación anterior'),
    'sin historial no hay sección de conversación');
end;

procedure TTestsConversaciones.LaBusquedaUsaLaPreguntaAnterior;
begin
  Assert.AreEqual('¿y dónde se usa?', TPreguntador.ConsultaDeBusqueda('¿y dónde se usa?', nil));
  Assert.AreEqual('¿Qué hace Guardar? ¿y dónde se usa?',
    TPreguntador.ConsultaDeBusqueda('¿y dónde se usa?', [Turno('¿Qué hace Guardar?', 'r')]));
end;

procedure TTestsConversaciones.ElModeloRecibeElHistorial;
var
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
  LBuscadorFalso: TBuscadorUnico;
  LBuscador: IBuscadorSemantico;
  LAmbito: TAmbitoBusqueda;
  LRespuesta: TRespuestaPregunta;
begin
  LChat := TProveedorChatFalso.Create('ok');
  LRef := LChat;
  LBuscadorFalso := TBuscadorUnico.Create;
  LBuscador := LBuscadorFalso;
  LAmbito.Raiz := '';
  LAmbito.Dentro := '';
  LRespuesta := TPreguntador.Preguntar(LBuscador, LRef, 'otra', LAmbito, [Turno('antes', 'dicho')]);
  Assert.AreEqual(1, LChat.Llamadas);
  Assert.IsTrue(LChat.UltimoUsuario.Contains('antes'));
  Assert.AreEqual('ok', LRespuesta.Texto);
  Assert.AreEqual('antes otra', LBuscadorFalso.UltimaConsulta, 'la búsqueda incluye la pregunta anterior');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsConversaciones);

end.
