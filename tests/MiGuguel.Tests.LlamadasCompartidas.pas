// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.LlamadasCompartidas;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsLlamadasCompartidas = class
  public
    [Test] procedure DosLlamadasIgualesALaVezCalculanUnaVez;
    [Test] procedure DespuesDeAcabarSeCalculaOtraVez;
    [Test] procedure SiLaPrimeraFallaLaQueEsperaCalculaPorSuCuenta;
  end;

implementation

uses
  System.Classes,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Nucleo.LlamadasCompartidas;

function Resultado(const ATexto: string): TResultadoCompartido;
begin
  Result.Texto := ATexto;
  Result.EsError := False;
end;

/// <summary>Espera (hasta 5 s) a que haya una clave en curso: la llamada del hilo ya está calculando.</summary>
procedure EsperarEnCurso;
var
  I: Integer;
begin
  for I := 1 to 500 do
  begin
    if TLlamadasCompartidas.EnCurso > 0 then
      Exit;
    Sleep(10);
  end;
  Assert.Fail('la llamada del hilo no empezó');
end;

procedure TTestsLlamadasCompartidas.DosLlamadasIgualesALaVezCalculanUnaVez;
var
  LCalculos: Integer;
  LHilo: TThread;
  LDelHilo, LMio: TResultadoCompartido;
  LCompartidaHilo, LCompartidaMia: Boolean;
  LSuelta: TEvent;
begin
  LCalculos := 0;
  LSuelta := TEvent.Create(nil, True, False, '');
  try
    LHilo := TThread.CreateAnonymousThread(
      procedure
      begin
        LDelHilo := TLlamadasCompartidas.Ejecutar('tablas_sql|proyecto-a',
          function: TResultadoCompartido
          begin
            TInterlocked.Increment(LCalculos);
            LSuelta.WaitFor(5000);
            Result := Resultado('del hilo');
          end, LCompartidaHilo);
      end);
    LHilo.FreeOnTerminate := False;
    try
      LHilo.Start;
      EsperarEnCurso;
      // La segunda espera a la primera: se suelta a la primera cuando la segunda ya está esperando.
      TThread.CreateAnonymousThread(
        procedure
        begin
          Sleep(200);
          LSuelta.SetEvent;
        end).Start;
      LMio := TLlamadasCompartidas.Ejecutar('tablas_sql|proyecto-a',
        function: TResultadoCompartido
        begin
          TInterlocked.Increment(LCalculos);
          Result := Resultado('mío');
        end, LCompartidaMia);
      LHilo.WaitFor;
    finally
      LHilo.Free;
    end;
  finally
    LSuelta.Free;
  end;
  Assert.AreEqual(1, LCalculos, 'dos llamadas iguales a la vez calculan una vez');
  Assert.AreEqual('del hilo', LMio.Texto, 'la segunda se lleva el resultado de la primera');
  Assert.IsTrue(LCompartidaMia);
  Assert.IsFalse(LCompartidaHilo, 'la primera calculó');
  Assert.AreEqual('del hilo', LDelHilo.Texto);
  Assert.AreEqual(0, TLlamadasCompartidas.EnCurso, 'al acabar no queda ninguna en curso');
end;

procedure TTestsLlamadasCompartidas.DespuesDeAcabarSeCalculaOtraVez;
var
  LCalculos: Integer;
  LCompartida: Boolean;
  LCalcular: TFunc<TResultadoCompartido>;
begin
  LCalculos := 0;
  LCalcular :=
    function: TResultadoCompartido
    begin
      Inc(LCalculos);
      Result := Resultado(IntToStr(LCalculos));
    end;
  Assert.AreEqual('1', TLlamadasCompartidas.Ejecutar('clave', LCalcular, LCompartida).Texto);
  Assert.AreEqual('2', TLlamadasCompartidas.Ejecutar('clave', LCalcular, LCompartida).Texto,
    'no es una caché: una llamada posterior calcula de nuevo');
  Assert.IsFalse(LCompartida);
  Assert.AreEqual('3', TLlamadasCompartidas.Ejecutar('otra', LCalcular, LCompartida).Texto);
  Assert.AreEqual(0, TLlamadasCompartidas.EnCurso);
end;

procedure TTestsLlamadasCompartidas.SiLaPrimeraFallaLaQueEsperaCalculaPorSuCuenta;
var
  LHilo: TThread;
  LErrorHilo: string;
  LMio: TResultadoCompartido;
  LCompartida, LDummy: Boolean;
  LSuelta: TEvent;
begin
  LErrorHilo := '';
  LSuelta := TEvent.Create(nil, True, False, '');
  try
    LHilo := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          TLlamadasCompartidas.Ejecutar('clave-que-falla',
            function: TResultadoCompartido
            begin
              LSuelta.WaitFor(5000);
              raise Exception.Create('base ocupada');
            end, LDummy);
        except
          on E: Exception do
            LErrorHilo := E.Message;
        end;
      end);
    LHilo.FreeOnTerminate := False;
    try
      LHilo.Start;
      EsperarEnCurso;
      TThread.CreateAnonymousThread(
        procedure
        begin
          Sleep(200);
          LSuelta.SetEvent;
        end).Start;
      LMio := TLlamadasCompartidas.Ejecutar('clave-que-falla',
        function: TResultadoCompartido
        begin
          Result := Resultado('calculado aparte');
        end, LCompartida);
      LHilo.WaitFor;
    finally
      LHilo.Free;
    end;
  finally
    LSuelta.Free;
  end;
  Assert.AreEqual('base ocupada', LErrorHilo, 'la primera relanza su excepción');
  Assert.AreEqual('calculado aparte', LMio.Texto, 'la que esperaba calcula por su cuenta');
  Assert.IsFalse(LCompartida);
  Assert.AreEqual(0, TLlamadasCompartidas.EnCurso);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsLlamadasCompartidas);

end.
