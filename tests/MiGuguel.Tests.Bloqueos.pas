// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Bloqueos;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Diagnóstico del cerrojo de la conexión compartida: esperas, retenciones y casos lentos.</summary>
  [TestFixture]
  TTestsBloqueos = class
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure CuentaUnaAdquisicionSinEspera;
    [Test] procedure LasEntradasAnidadasCuentanComoUna;
    [Test] procedure UnaEsperaLargaSeRegistraComoCasoLento;
    [Test] procedure ElPasoDelPoseedorSeRegistra;
    [Test] procedure ConTrazadoDesactivadoNoHayPasos;
    [Test] procedure DetenerVigilanciaVuelveSinEsperarElPeriodo;
    [Test] procedure DetenerVigilanciaSinIniciarORepetidaNoFalla;
    [Test] procedure LaPilaDeOtroHiloNombraSuRutina;
    [Test] procedure SinRetencionLargaNoHayVolcado;
  end;

implementation

uses
  System.Classes,
  System.Diagnostics,
  System.SysUtils,
  System.IOUtils,
  System.SyncObjs,
  MiGuguel.Datos.Bloqueos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.PilaHilo;

procedure TTestsBloqueos.Preparar;
begin
  TBloqueos.Reiniciar;
end;

procedure TTestsBloqueos.Limpiar;
begin
  // El hilo principal vuelve sin etiqueta, para no contaminar la siguiente prueba.
  TBloqueos.FijarEtiqueta('');
  TBloqueos.Reiniciar;
end;

procedure TTestsBloqueos.CuentaUnaAdquisicionSinEspera;
var
  LResumen: TResumenBloqueos;
begin
  TFabricaConexiones.Bloquear;
  TFabricaConexiones.Desbloquear;
  LResumen := TBloqueos.Resumen;
  Assert.AreEqual(Int64(1), LResumen.Adquisiciones);
  Assert.IsTrue(LResumen.EsperaMaximaMs < TBloqueos.UmbralMs, 'Sin contención no hay espera lenta');
  Assert.AreEqual(0, Integer(LResumen.EnEsperaAhora));
  Assert.AreEqual('', LResumen.PoseedorEtiqueta, 'Tras liberar nadie lo retiene');
end;

procedure TTestsBloqueos.LasEntradasAnidadasCuentanComoUna;
var
  LResumen: TResumenBloqueos;
begin
  TFabricaConexiones.Bloquear;
  TFabricaConexiones.Bloquear;
  TFabricaConexiones.Desbloquear;
  TFabricaConexiones.Desbloquear;
  LResumen := TBloqueos.Resumen;
  Assert.AreEqual(Int64(1), LResumen.Adquisiciones, 'El cerrojo es recursivo: la entrada anidada no cuenta');
end;

procedure TTestsBloqueos.UnaEsperaLargaSeRegistraComoCasoLento;
var
  LHilo: TThread;
  LResumen: TResumenBloqueos;
  LEventos: TArray<TEventoBloqueo>;
begin
  // Un hilo retiene el cerrojo 700 ms; el hilo principal espera a que lo suelte.
  LHilo := TThread.CreateAnonymousThread(
    procedure
    begin
      TBloqueos.FijarEtiqueta('hilo de prueba');
      TFabricaConexiones.Bloquear;
      try
        Sleep(700);
      finally
        TFabricaConexiones.Desbloquear;
      end;
    end);
  LHilo.FreeOnTerminate := False;
  LHilo.Start;
  try
    Sleep(150);
    TBloqueos.FijarEtiqueta('hilo principal');
    TFabricaConexiones.Bloquear;
    TFabricaConexiones.Desbloquear;
  finally
    LHilo.WaitFor;
    LHilo.Free;
  end;

  LResumen := TBloqueos.Resumen;
  Assert.IsTrue(LResumen.EsperaMaximaMs >= 400, 'La espera del hilo principal debe reflejar los 700 ms del otro');
  Assert.IsTrue(LResumen.EsperasLentas >= 1, 'Una espera de más de 500 ms es un caso lento');
  LEventos := TBloqueos.Eventos(10);
  Assert.IsTrue(Length(LEventos) >= 1, 'El caso lento debe guardarse con su origen');
  Assert.AreEqual('hilo principal', LEventos[0].Etiqueta);
end;

procedure TTestsBloqueos.ElPasoDelPoseedorSeRegistra;
var
  LTexto: string;
begin
  TFabricaConexiones.Bloquear;
  try
    TBloqueos.Paso('paso de prueba');
    Assert.AreEqual('paso de prueba', TBloqueos.Resumen.PasoPoseedor);
    // Un paso corto no es un estancamiento.
    Assert.IsFalse(TBloqueos.Estancado(LTexto), LTexto);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

procedure TTestsBloqueos.ConTrazadoDesactivadoNoHayPasos;
begin
  TBloqueos.Activar(False);
  try
    TFabricaConexiones.Bloquear;
    try
      TBloqueos.Paso('paso oculto');
      Assert.AreEqual('', TBloqueos.Resumen.PasoPoseedor, 'Con Trazado=0 no se registra ningún paso');
    finally
      TFabricaConexiones.Desbloquear;
    end;
  finally
    TBloqueos.Activar(True);
  end;
end;

procedure TTestsBloqueos.DetenerVigilanciaVuelveSinEsperarElPeriodo;
var
  LCronometro: TStopwatch;
begin
  TBloqueos.IniciarVigilancia;
  LCronometro := TStopwatch.StartNew;
  TBloqueos.DetenerVigilancia;
  // El hilo duerme PeriodoVigilanciaMs entre revisiones; al pedir parar debe despertar y volver ya.
  Assert.IsTrue(LCronometro.ElapsedMilliseconds < TBloqueos.PeriodoVigilanciaMs,
    'DetenerVigilancia no debe esperar a que venza el periodo de revisión');
end;

procedure TTestsBloqueos.DetenerVigilanciaSinIniciarORepetidaNoFalla;
var
  LCronometro: TStopwatch;
begin
  // Sin haber iniciado nunca: no hace nada.
  TBloqueos.DetenerVigilancia;
  // Iniciar, parar y volver a parar: la segunda parada no tiene hilo al que esperar.
  TBloqueos.IniciarVigilancia;
  TBloqueos.DetenerVigilancia;
  LCronometro := TStopwatch.StartNew;
  TBloqueos.DetenerVigilancia;
  Assert.IsTrue(LCronometro.ElapsedMilliseconds < TBloqueos.PeriodoVigilanciaMs,
    'Una segunda parada no debe esperar nada');
end;

/// <summary>Una rutina con nombre propio en la que un hilo se queda esperando, para buscarla en su pila.</summary>
procedure EsperaParaLaCajaNegra(AEvento: TEvent);
begin
  AEvento.WaitFor(20000);
end;

procedure TTestsBloqueos.LaPilaDeOtroHiloNombraSuRutina;
var
  LEvento: TEvent;
  LHilo: TThread;
  LPila: TArray<string>;
  LMapa: string;
begin
  LMapa := ChangeFileExt(ParamStr(0), '.map');
  if not TFile.Exists(LMapa) then
    Assert.Pass('Sin .map junto al ejecutable de pruebas (compila con -GD): no se puede simbolizar.');
  LEvento := TEvent.Create(nil, True, False, '');
  try
    LHilo := TThread.CreateAnonymousThread(
      procedure
      begin
        EsperaParaLaCajaNegra(LEvento);
      end);
    LHilo.FreeOnTerminate := False;
    LHilo.Start;
    try
      Sleep(300);
      LPila := TPilaHilo.Simbolizar(TPilaHilo.Capturar(LHilo.ThreadID), LMapa);
      Assert.IsTrue(Length(LPila) > 2, 'debe haber varios marcos');
      Assert.IsTrue(string.Join(sLineBreak, LPila).Contains('EsperaParaLaCajaNegra'),
        'la pila debe nombrar la rutina en la que espera el hilo:' + sLineBreak + string.Join(sLineBreak, LPila));
    finally
      LEvento.SetEvent;
      LHilo.WaitFor;
      LHilo.Free;
    end;
  finally
    LEvento.Free;
  end;
end;

procedure TTestsBloqueos.SinRetencionLargaNoHayVolcado;
var
  LCarpeta: string;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'mg-caja-' + TGUID.NewGuid.ToString);
  TBloqueos.CarpetaCajaNegra := LCarpeta;
  try
    Assert.AreEqual('', TBloqueos.VolcarCajaNegra, 'nadie retiene nada: no se vuelca');
    Assert.IsFalse(TDirectory.Exists(LCarpeta));
  finally
    TBloqueos.CarpetaCajaNegra := '';
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsBloqueos);

end.
