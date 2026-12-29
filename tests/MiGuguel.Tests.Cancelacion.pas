// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Cancelacion;

// Cancelación de llamadas HTTP en curso, con un servidor local que tarda a propósito.

interface

uses
  DUnitX.TestFramework,
  IdContext,
  IdCustomHTTPServer,
  IdHTTPServer;

type
  /// <summary>Servidor HTTP de prueba: /lento tarda 8 s en responder, /rapido responde al momento.</summary>
  TServidorDePrueba = class
  strict private
    FServidor: TIdHTTPServer;
    procedure Atender(AContexto: TIdContext; APeticion: TIdHTTPRequestInfo; ARespuesta: TIdHTTPResponseInfo);
  public
    constructor Create;
    destructor Destroy; override;
    function Url(const ARuta: string): string;
  end;

  [TestFixture]
  TTestsCancelacion = class
  strict private
    FServidor: TServidorDePrueba;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure UnaLlamadaNormalSigueFuncionando;
    [Test] procedure CancelarUnaLlamadaEnCursoLaAbortaAlMomento;
    [Test] procedure CancelarAntesDeLlamarImpideLaLlamada;
    [Test] procedure OlvidarLimpiaLaCancelacionDeUnHiloReutilizado;
    [Test] procedure UnaLlamadaConAbortoPropioSeInterrumpeAlCancelar;
    [Test] procedure UnaLlamadaConAbortoPropioNoEmpiezaSiYaEstabaCancelada;
  end;

implementation

uses
  System.Classes,
  System.Diagnostics,
  System.SyncObjs,
  System.Net.HttpClient,
  System.SysUtils,
  MiGuguel.Nucleo.Cancelacion;

{ TServidorDePrueba }

constructor TServidorDePrueba.Create;
begin
  inherited Create;
  FServidor := TIdHTTPServer.Create(nil);
  FServidor.Bindings.Add;
  FServidor.Bindings[0].IP := '127.0.0.1';
  FServidor.Bindings[0].Port := 0;
  FServidor.OnCommandGet := Atender;
  FServidor.OnCommandOther := Atender;
  FServidor.Active := True;
end;

destructor TServidorDePrueba.Destroy;
begin
  FServidor.Active := False;
  FServidor.Free;
  inherited Destroy;
end;

procedure TServidorDePrueba.Atender(AContexto: TIdContext; APeticion: TIdHTTPRequestInfo;
  ARespuesta: TIdHTTPResponseInfo);
begin
  if APeticion.Document = '/lento' then
    TThread.Sleep(8000);
  ARespuesta.ResponseNo := 200;
  ARespuesta.ContentType := 'text/plain';
  ARespuesta.ContentText := 'ok';
end;

function TServidorDePrueba.Url(const ARuta: string): string;
begin
  Result := 'http://127.0.0.1:' + IntToStr(FServidor.Bindings[0].Port) + ARuta;
end;

{ TTestsCancelacion }

procedure TTestsCancelacion.Preparar;
begin
  FServidor := TServidorDePrueba.Create;
end;

procedure TTestsCancelacion.Limpiar;
begin
  FServidor.Free;
end;

procedure TTestsCancelacion.UnaLlamadaNormalSigueFuncionando;
var
  LCuerpo: TStringStream;
  LRespuesta: IHTTPResponse;
begin
  LCuerpo := TStringStream.Create('{}', TEncoding.UTF8);
  try
    LRespuesta := TLlamadasCancelables.Post(FServidor.Url('/rapido'), LCuerpo, 2000, 5000);
    Assert.AreEqual(200, LRespuesta.StatusCode);
    Assert.AreEqual('ok', LRespuesta.ContentAsString);
  finally
    LCuerpo.Free;
  end;
  Assert.IsFalse(TLlamadasCancelables.EnCurso(TThread.CurrentThread.ThreadID), 'no queda nada registrado');
end;

procedure TTestsCancelacion.CancelarUnaLlamadaEnCursoLaAbortaAlMomento;
var
  LHilo: TThread;
  LClase: string;
  LCuerpo: TStringStream;
  LReloj: TStopwatch;
  I: Integer;
  LId: TThreadID;
begin
  LCuerpo := TStringStream.Create('{}', TEncoding.UTF8);
  try
    LClase := '';
    LHilo := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          TLlamadasCancelables.Post(FServidor.Url('/lento'), LCuerpo, 2000, 30000);
          LClase := 'sin error';
        except
          on E: Exception do
            LClase := E.ClassName;
        end;
      end);
    LHilo.FreeOnTerminate := False;
    LId := LHilo.ThreadID;
    LReloj := TStopwatch.StartNew;
    LHilo.Start;
    try
      // Espera a que la llamada esté en curso y la cancela: no debe esperar los 8 s del servidor.
      for I := 1 to 100 do
      begin
        if TLlamadasCancelables.EnCurso(LId) then
          Break;
        TThread.Sleep(20);
      end;
      Assert.IsTrue(TLlamadasCancelables.EnCurso(LId), 'la llamada está en curso');
      TLlamadasCancelables.CancelarHilo(LId);
      LHilo.WaitFor;
    finally
      TLlamadasCancelables.Olvidar(LId);
      LHilo.Free;
    end;
    Assert.AreEqual('EOperacionCancelada', LClase, 'se distingue de un fallo de Ollama');
    Assert.IsTrue(LReloj.ElapsedMilliseconds < 5000, 'acabó mucho antes de los 8 s: ' + IntToStr(LReloj.ElapsedMilliseconds) + ' ms');
  finally
    LCuerpo.Free;
  end;
end;

procedure TTestsCancelacion.CancelarAntesDeLlamarImpideLaLlamada;
var
  LHilo: TThread;
  LClase: string;
  LCuerpo: TStringStream;
  LId: TThreadID;
  LReloj: TStopwatch;
begin
  // La cancelación puede llegar justo entre dos llamadas: la siguiente no debe lanzarse.
  LCuerpo := TStringStream.Create('{}', TEncoding.UTF8);
  try
    LClase := '';
    LHilo := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          TLlamadasCancelables.Post(FServidor.Url('/lento'), LCuerpo, 2000, 30000);
          LClase := 'sin error';
        except
          on E: Exception do
            LClase := E.ClassName;
        end;
      end);
    LHilo.FreeOnTerminate := False;
    LId := LHilo.ThreadID;
    TLlamadasCancelables.CancelarHilo(LId);
    LReloj := TStopwatch.StartNew;
    LHilo.Start;
    try
      LHilo.WaitFor;
    finally
      TLlamadasCancelables.Olvidar(LId);
      LHilo.Free;
    end;
    Assert.AreEqual('EOperacionCancelada', LClase);
    Assert.IsTrue(LReloj.ElapsedMilliseconds < 3000, 'ni siquiera esperó al servidor: ' + IntToStr(LReloj.ElapsedMilliseconds) + ' ms');
  finally
    LCuerpo.Free;
  end;
end;

procedure TTestsCancelacion.OlvidarLimpiaLaCancelacionDeUnHiloReutilizado;
var
  LCuerpo: TStringStream;
  LRespuesta: IHTTPResponse;
  LId: TThreadID;
begin
  // Los ids de hilo se reutilizan: tras Olvidar, una llamada del mismo hilo ya no se cancela.
  LId := TThread.CurrentThread.ThreadID;
  TLlamadasCancelables.CancelarHilo(LId);
  TLlamadasCancelables.Olvidar(LId);
  LCuerpo := TStringStream.Create('{}', TEncoding.UTF8);
  try
    LRespuesta := TLlamadasCancelables.Post(FServidor.Url('/rapido'), LCuerpo, 2000, 5000);
    Assert.AreEqual(200, LRespuesta.StatusCode);
  finally
    LCuerpo.Free;
  end;
end;

procedure TTestsCancelacion.UnaLlamadaConAbortoPropioSeInterrumpeAlCancelar;
var
  LHilo: TThread;
  LClase: string;
  LId: TThreadID;
  LReloj: TStopwatch;
  LLiberar, LEmpezada: TEvent;
begin
  // Como la llamada de MakerAI: no es HTTP directo, se interrumpe con un «abortar» que da quien llama.
  LLiberar := TEvent.Create;
  LEmpezada := TEvent.Create;
  try
    LClase := '';
    LHilo := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          TLlamadasCancelables.Ejecutar(
            procedure
            begin
              LLiberar.SetEvent;
            end,
            function: string
            begin
              LEmpezada.SetEvent;
              LLiberar.WaitFor(8000);
              Result := 'respuesta vacía tras abortar';
            end);
          LClase := 'sin error';
        except
          on E: Exception do
            LClase := E.ClassName;
        end;
      end);
    LHilo.FreeOnTerminate := False;
    LId := LHilo.ThreadID;
    LReloj := TStopwatch.StartNew;
    LHilo.Start;
    try
      Assert.AreEqual(wrSignaled, LEmpezada.WaitFor(3000), 'la llamada empezó');
      Assert.IsTrue(TLlamadasCancelables.EnCurso(LId), 'consta como en curso');
      TLlamadasCancelables.CancelarHilo(LId);
      LHilo.WaitFor;
    finally
      TLlamadasCancelables.Olvidar(LId);
      LHilo.Free;
    end;
    Assert.AreEqual('EOperacionCancelada', LClase);
    Assert.IsTrue(LReloj.ElapsedMilliseconds < 5000, 'no esperó los 8 s');
  finally
    LEmpezada.Free;
    LLiberar.Free;
  end;
end;

procedure TTestsCancelacion.UnaLlamadaConAbortoPropioNoEmpiezaSiYaEstabaCancelada;
var
  LHilo: TThread;
  LClase: string;
  LEjecutada: Boolean;
  LId: TThreadID;
begin
  LClase := '';
  LEjecutada := False;
  LHilo := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        TLlamadasCancelables.Ejecutar(
          procedure
          begin
          end,
          function: string
          begin
            LEjecutada := True;
            Result := '';
          end);
        LClase := 'sin error';
      except
        on E: Exception do
          LClase := E.ClassName;
      end;
    end);
  LHilo.FreeOnTerminate := False;
  LId := LHilo.ThreadID;
  TLlamadasCancelables.CancelarHilo(LId);
  LHilo.Start;
  try
    LHilo.WaitFor;
  finally
    TLlamadasCancelables.Olvidar(LId);
    LHilo.Free;
  end;
  Assert.AreEqual('EOperacionCancelada', LClase);
  Assert.IsFalse(LEjecutada, 'la llamada no llegó a ejecutarse');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCancelacion);

end.
