// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Rafagas;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsRafagas = class
  public
    [Test] procedure SinTamanoNuncaDescansa;
    [Test] procedure DescansaDespuesDeCadaRafaga;
    [Test] procedure UnLoteCuentaTantoComoPeticionesLleva;
    [Test] procedure CancelarDuranteElDescansoLoInterrumpe;
    [Test] procedure ConfigurarAplicaALosDosTipos;
    [Test] procedure ElDescansoEnCursoSeVeDesdeFuera;
  end;

implementation

uses
  System.Classes,
  System.Diagnostics,
  System.SysUtils,
  MiGuguel.Nucleo.Rafagas;

procedure TTestsRafagas.SinTamanoNuncaDescansa;
var
  LRafaga: IRafaga;
  I: Integer;
begin
  LRafaga := TRafagas.Nueva(0, 500, nil, 'prueba');
  for I := 1 to 50 do
    Assert.IsTrue(LRafaga.Turno);
  Assert.AreEqual(0, LRafaga.Descansos);
end;

procedure TTestsRafagas.DescansaDespuesDeCadaRafaga;
var
  LRafaga: IRafaga;
  I: Integer;
  LReloj: TStopwatch;
begin
  // Ráfaga de 3 con 120 ms: las llamadas 1 a 3 van seguidas, la 4 espera; la 5 y la 6 no; la 7 espera otra vez.
  LRafaga := TRafagas.Nueva(3, 120, nil, 'prueba');
  LReloj := TStopwatch.StartNew;
  for I := 1 to 3 do
    Assert.IsTrue(LRafaga.Turno);
  Assert.IsTrue(LReloj.ElapsedMilliseconds < 100, 'la primera ráfaga va seguida');
  Assert.AreEqual(0, LRafaga.Descansos);

  Assert.IsTrue(LRafaga.Turno, 'la cuarta');
  Assert.IsTrue(LReloj.ElapsedMilliseconds >= 110, 'antes de la cuarta hubo una pausa');
  Assert.AreEqual(1, LRafaga.Descansos);

  Assert.IsTrue(LRafaga.Turno);
  Assert.IsTrue(LRafaga.Turno);
  Assert.AreEqual(1, LRafaga.Descansos, 'la segunda ráfaga aún no ha terminado');
  Assert.IsTrue(LRafaga.Turno, 'la séptima');
  Assert.AreEqual(2, LRafaga.Descansos);
end;

procedure TTestsRafagas.UnLoteCuentaTantoComoPeticionesLleva;
var
  LRafaga: IRafaga;
begin
  // Ráfaga de 100 y lotes de 16: tras 7 lotes (112) se ha pasado de 100, así que el octavo descansa.
  LRafaga := TRafagas.Nueva(100, 30, nil, 'prueba');
  Assert.IsTrue(LRafaga.Turno(16));
  Assert.IsTrue(LRafaga.Turno(16));
  Assert.IsTrue(LRafaga.Turno(16));
  Assert.IsTrue(LRafaga.Turno(16));
  Assert.IsTrue(LRafaga.Turno(16));
  Assert.IsTrue(LRafaga.Turno(16));
  Assert.AreEqual(0, LRafaga.Descansos, 'con 96 aún no se ha completado la ráfaga');
  Assert.IsTrue(LRafaga.Turno(16));
  Assert.AreEqual(0, LRafaga.Descansos, 'el lote 7 empieza con 96 hechas: va seguido y deja 112');
  Assert.IsTrue(LRafaga.Turno(16));
  Assert.AreEqual(1, LRafaga.Descansos, 'el lote 8 empieza con 112 hechas: descansa');
end;

procedure TTestsRafagas.CancelarDuranteElDescansoLoInterrumpe;
var
  LRafaga: IRafaga;
  LReloj: TStopwatch;
  LCancelado: Boolean;
begin
  LCancelado := False;
  LRafaga := TRafagas.Nueva(1, 5000, function: Boolean
    begin
      Result := not LCancelado;
    end, 'prueba');
  Assert.IsTrue(LRafaga.Turno);
  // Se cancela antes del descanso: no hay que esperar los 5 s, y la fase debe parar.
  LCancelado := True;
  LReloj := TStopwatch.StartNew;
  Assert.IsFalse(LRafaga.Turno, 'cancelada: devuelve False');
  Assert.IsTrue(LReloj.ElapsedMilliseconds < 1000, 'no espera el descanso entero: ' + IntToStr(LReloj.ElapsedMilliseconds));
end;

procedure TTestsRafagas.ElDescansoEnCursoSeVeDesdeFuera;
var
  LRafaga: IRafaga;
  LHilo: TThread;
  LActivos: TArray<TDescansoActivo>;
  LTotalAntes, I: Integer;
begin
  LTotalAntes := TRafagas.DescansosTotales;
  Assert.AreEqual(0, Integer(Length(TRafagas.DescansosActivos)), 'nadie descansa antes de empezar');
  LRafaga := TRafagas.Nueva(1, 1500, nil, 'de prueba');
  LRafaga.Turno;
  LHilo := TThread.CreateAnonymousThread(
    procedure
    begin
      LRafaga.Turno;
    end);
  LHilo.FreeOnTerminate := False;
  LHilo.Start;
  try
    // El hilo entra en su descanso de 1,5 s: desde aquí se tiene que ver, con lo que queda.
    LActivos := nil;
    for I := 1 to 50 do
    begin
      LActivos := TRafagas.DescansosActivos;
      if Length(LActivos) > 0 then
        Break;
      TThread.Sleep(20);
    end;
    Assert.AreEqual(1, Integer(Length(LActivos)), 'hay un descanso en curso');
    Assert.AreEqual('de prueba', LActivos[0].Etiqueta);
    Assert.IsTrue((LActivos[0].RestanteMs > 0) and (LActivos[0].RestanteMs <= 1500), 'queda algo: ' + IntToStr(LActivos[0].RestanteMs));
  finally
    LHilo.WaitFor;
    LHilo.Free;
  end;
  Assert.AreEqual(0, Integer(Length(TRafagas.DescansosActivos)), 'al acabar ya no figura');
  Assert.AreEqual(LTotalAntes + 1, TRafagas.DescansosTotales, 'cuenta como un descanso hecho');
end;

procedure TTestsRafagas.ConfigurarAplicaALosDosTipos;
var
  LChat, LEmbeddings: IRafaga;
  I: Integer;
begin
  TRafagas.Configurar(2, 20, 0, 0);
  try
    LChat := TRafagas.Chat(nil);
    LEmbeddings := TRafagas.Embeddings(nil);
    for I := 1 to 5 do
    begin
      Assert.IsTrue(LChat.Turno);
      Assert.IsTrue(LEmbeddings.Turno);
    end;
    Assert.AreEqual(2, LChat.Descansos, 'el chat tiene ráfaga de 2: descansa antes de la 3.ª y de la 5.ª');
    Assert.AreEqual(0, LEmbeddings.Descansos, 'los embeddings no tienen ráfagas configuradas');
  finally
    TRafagas.Configurar(0, 0, 0, 0);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRafagas);

end.
