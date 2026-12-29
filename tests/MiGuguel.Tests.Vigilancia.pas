// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Vigilancia;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client;

type
  [TestFixture]
  TTestsFiltroCambios = class
  public
    [Test] procedure UnaExtensionDelTrabajoEsRelevante;
    [Test] procedure OtraExtensionNoLoEs;
    [Test] procedure UnaCarpetaExcluidaEnElCaminoNoLoEs;
    [Test] procedure UnNombreSinExtensionPuedeSerUnaCarpeta;
    [Test] procedure ElPuntoInicialDeLaExtensionSeTolera;
  end;

  [TestFixture]
  TTestsVigilancia = class
  strict private
    FCarpeta: string;
    FConexion: TFDConnection;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure UnArchivoNuevoAvisaUnaVez;
    [Test] procedure UnCambioIrrelevanteNoAvisa;
    [Test] procedure VariosCambiosSeAgrupanEnUnAviso;
    [Test] procedure ReintentaCuandoElTrabajoNoSePudoEncolar;
    [Test] procedure UnaCarpetaInexistenteNoVigilaNiFalla;
    [Test] procedure SincronizarArrancaYParaSegunElTrabajo;
    [Test] procedure PonerseAlDiaReindexaLosTerminados;
  end;

implementation

uses
  System.Diagnostics,
  System.IOUtils,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Vigilancia;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  EsperaMs = 300;

{ TTestsFiltroCambios }

procedure TTestsFiltroCambios.UnaExtensionDelTrabajoEsRelevante;
begin
  Assert.IsTrue(TFiltroCambios.Relevante('src\uCliente.pas', ['pas', 'dfm'], []));
  Assert.IsTrue(TFiltroCambios.Relevante('uCliente.DFM', ['pas', 'dfm'], []), 'sin distinguir mayúsculas');
end;

procedure TTestsFiltroCambios.OtraExtensionNoLoEs;
begin
  Assert.IsFalse(TFiltroCambios.Relevante('src\uCliente.exe', ['pas'], []));
  Assert.IsFalse(TFiltroCambios.Relevante('src\uCliente.pas.bak', ['pas'], []));
  Assert.IsFalse(TFiltroCambios.Relevante('', ['pas'], []));
end;

procedure TTestsFiltroCambios.UnaCarpetaExcluidaEnElCaminoNoLoEs;
begin
  Assert.IsFalse(TFiltroCambios.Relevante('__history\u.pas.~1~', ['pas'], ['__history']));
  Assert.IsFalse(TFiltroCambios.Relevante('Win64\Debug\u.pas', ['pas'], ['Win64']));
  Assert.IsTrue(TFiltroCambios.Relevante('src\u.pas', ['pas'], ['__history', 'Win64']));
end;

procedure TTestsFiltroCambios.UnNombreSinExtensionPuedeSerUnaCarpeta;
begin
  Assert.IsTrue(TFiltroCambios.Relevante('src\nueva', ['pas'], []), 'una carpeta movida arrastra archivos');
  Assert.IsFalse(TFiltroCambios.Relevante('__history\nueva', ['pas'], ['__history']));
end;

procedure TTestsFiltroCambios.ElPuntoInicialDeLaExtensionSeTolera;
begin
  Assert.IsTrue(TFiltroCambios.Relevante('u.pas', ['.pas'], []));
end;

{ TTestsVigilancia }

procedure TTestsVigilancia.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-vig-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'obs'));
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
end;

procedure TTestsVigilancia.Limpiar;
begin
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsVigilancia.UnArchivoNuevoAvisaUnaVez;
var
  LAviso: TEvent;
  LVeces: Integer;
  LHilo: THiloVigilante;
begin
  LAviso := TEvent.Create(nil, True, False, '');
  LVeces := 0;
  LHilo := THiloVigilante.Create(TPath.Combine(FCarpeta, 'obs'), 7, ['pas'], [], EsperaMs,
    function(ATrabajoId: Integer): Boolean
    begin
      Assert.AreEqual(7, ATrabajoId);
      TInterlocked.Increment(LVeces);
      LAviso.SetEvent;
      Result := True;
    end);
  try
    LHilo.Start;
    Sleep(200);
    TFile.WriteAllText(TPath.Combine(FCarpeta, 'obs\nuevo.pas'), 'unit nuevo; end.');
    Assert.AreEqual(Integer(wrSignaled), Integer(LAviso.WaitFor(5000)), 'el cambio se detecta');
    Sleep(EsperaMs * 3);
    Assert.AreEqual(1, LVeces, 'un solo aviso');
    Assert.AreEqual('', LHilo.Error);
  finally
    LHilo.Detener;
    LHilo.Free;
    LAviso.Free;
  end;
end;

procedure TTestsVigilancia.UnCambioIrrelevanteNoAvisa;
var
  LAviso: TEvent;
  LHilo: THiloVigilante;
begin
  LAviso := TEvent.Create(nil, True, False, '');
  LHilo := THiloVigilante.Create(TPath.Combine(FCarpeta, 'obs'), 1, ['pas'], [], EsperaMs,
    function(ATrabajoId: Integer): Boolean
    begin
      LAviso.SetEvent;
      Result := True;
    end);
  try
    LHilo.Start;
    Sleep(200);
    TFile.WriteAllText(TPath.Combine(FCarpeta, 'obs\notas.txt'), 'nada');
    Assert.AreEqual(Integer(wrTimeout), Integer(LAviso.WaitFor(EsperaMs * 4)), 'un .txt no reindexa');
  finally
    LHilo.Detener;
    LHilo.Free;
    LAviso.Free;
  end;
end;

procedure TTestsVigilancia.VariosCambiosSeAgrupanEnUnAviso;
var
  LAviso: TEvent;
  LVeces, I, LHuecosLargos: Integer;
  LHilo: THiloVigilante;
  LReloj: TStopwatch;
begin
  LAviso := TEvent.Create(nil, True, False, '');
  LVeces := 0;
  LHuecosLargos := 0;
  LHilo := THiloVigilante.Create(TPath.Combine(FCarpeta, 'obs'), 1, ['pas'], [], EsperaMs,
    function(ATrabajoId: Integer): Boolean
    begin
      TInterlocked.Increment(LVeces);
      LAviso.SetEvent;
      Result := True;
    end);
  try
    LHilo.Start;
    Sleep(200);
    // Una ráfaga de escrituras separadas por menos que la espera: es un único aviso al final. Con la máquina cargada,
    // un Sleep de 100 ms puede durar más que la espera y partir la ráfaga de verdad: se mide cada hueco y cada uno que
    // pasa de la mitad de la espera permite un aviso más. Sin huecos largos, se exige exactamente uno.
    for I := 1 to 6 do
    begin
      if I > 1 then
      begin
        LReloj := TStopwatch.StartNew;
        Sleep(EsperaMs div 3);
        if LReloj.ElapsedMilliseconds > EsperaMs div 2 then
          Inc(LHuecosLargos);
      end;
      TFile.WriteAllText(TPath.Combine(FCarpeta, 'obs\u' + IntToStr(I) + '.pas'), 'unit u; end.');
    end;
    Assert.AreEqual(Integer(wrSignaled), Integer(LAviso.WaitFor(5000)));
    Sleep(EsperaMs * 3);
    Assert.IsTrue((LVeces >= 1) and (LVeces <= 1 + LHuecosLargos),
      Format('%d avisos con %d huecos largos en la ráfaga', [LVeces, LHuecosLargos]));
  finally
    LHilo.Detener;
    LHilo.Free;
    LAviso.Free;
  end;
end;

procedure TTestsVigilancia.ReintentaCuandoElTrabajoNoSePudoEncolar;
var
  LListo: TEvent;
  LIntentos: Integer;
  LHilo: THiloVigilante;
begin
  LListo := TEvent.Create(nil, True, False, '');
  LIntentos := 0;
  LHilo := THiloVigilante.Create(TPath.Combine(FCarpeta, 'obs'), 1, ['pas'], [], EsperaMs,
    function(ATrabajoId: Integer): Boolean
    begin
      // El primer intento falla (por ejemplo, ya está indexando); el segundo funciona.
      Result := TInterlocked.Increment(LIntentos) >= 2;
      if Result then
        LListo.SetEvent;
    end);
  try
    LHilo.Start;
    Sleep(200);
    TFile.WriteAllText(TPath.Combine(FCarpeta, 'obs\a.pas'), 'unit a; end.');
    Assert.AreEqual(Integer(wrSignaled), Integer(LListo.WaitFor(5000)), 'se reintenta hasta que se puede');
    Assert.IsTrue(LIntentos >= 2);
  finally
    LHilo.Detener;
    LHilo.Free;
    LListo.Free;
  end;
end;

procedure TTestsVigilancia.UnaCarpetaInexistenteNoVigilaNiFalla;
var
  LHilo: THiloVigilante;
begin
  LHilo := THiloVigilante.Create(TPath.Combine(FCarpeta, 'no existe'), 1, ['pas'], [], EsperaMs, nil);
  try
    LHilo.Start;
    LHilo.WaitFor;
    Assert.IsTrue(LHilo.Error <> '', 'el motivo queda registrado');
  finally
    LHilo.Free;
  end;
end;

procedure TTestsVigilancia.SincronizarArrancaYParaSegunElTrabajo;
var
  LVigilancia: TVigilancia;
  LId, LOtro: Integer;
  LTrabajo: TTrabajo;
begin
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'otra'));
  LId := TRepositorioTrabajos.Crear(FConexion, 'obs', TPath.Combine(FCarpeta, 'obs'), ['pas'], [], MegaByte, False, True);
  LOtro := TRepositorioTrabajos.Crear(FConexion, 'otra', TPath.Combine(FCarpeta, 'otra'), ['pas'], [], MegaByte);
  LVigilancia := TVigilancia.Create(1, nil);
  try
    LVigilancia.Sincronizar(FConexion);
    Assert.AreEqual(1, LVigilancia.Cantidad);
    Assert.IsTrue(LVigilancia.EstaVigilado(LId));
    Assert.IsFalse(LVigilancia.EstaVigilado(LOtro), 'solo los que lo piden');

    LTrabajo := TRepositorioTrabajos.Obtener(FConexion, LOtro);
    LTrabajo.Vigilar := True;
    TRepositorioTrabajos.Actualizar(FConexion, LTrabajo);
    LVigilancia.Sincronizar(FConexion);
    Assert.AreEqual(2, LVigilancia.Cantidad, 'se activa al marcar la casilla');

    LTrabajo := TRepositorioTrabajos.Obtener(FConexion, LId);
    LTrabajo.Vigilar := False;
    TRepositorioTrabajos.Actualizar(FConexion, LTrabajo);
    LVigilancia.Sincronizar(FConexion);
    Assert.AreEqual(1, LVigilancia.Cantidad, 'se para al desmarcarla');

    TRepositorioTrabajos.Eliminar(FConexion, LOtro);
    LVigilancia.Sincronizar(FConexion);
    Assert.AreEqual(0, LVigilancia.Cantidad, 'se para al eliminar el trabajo');
  finally
    LVigilancia.Free;
  end;
end;

procedure TTestsVigilancia.PonerseAlDiaReindexaLosTerminados;
var
  LVigilancia: TVigilancia;
  LTerminado, LNuevo, LVistos: Integer;
  LCola: string;
begin
  LTerminado := TRepositorioTrabajos.Crear(FConexion, 'a', TPath.Combine(FCarpeta, 'obs'), ['pas'], [], MegaByte, False, True);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'b'));
  LNuevo := TRepositorioTrabajos.Crear(FConexion, 'b', TPath.Combine(FCarpeta, 'b'), ['pas'], [], MegaByte, False, True);
  TRepositorioTrabajos.MarcarFin(FConexion, LTerminado, EstadoTerminado, '');
  LCola := '';
  LVistos := 0;
  LVigilancia := TVigilancia.Create(1, nil);
  try
    // Sin callback no hay a quién avisar: no debe fallar.
    LVigilancia.Sincronizar(FConexion, True);
    Assert.AreEqual(2, LVigilancia.Cantidad);
  finally
    LVigilancia.Free;
  end;

  LVigilancia := TVigilancia.Create(1,
    function(ATrabajoId: Integer): Boolean
    begin
      LCola := LCola + IntToStr(ATrabajoId) + ',';
      Inc(LVistos);
      Result := True;
    end);
  try
    LVigilancia.Sincronizar(FConexion, True);
    Assert.AreEqual(1, LVistos, 'solo el trabajo ya terminado se pone al día');
    Assert.AreEqual(IntToStr(LTerminado) + ',', LCola);
    Assert.AreNotEqual(LTerminado, LNuevo);
  finally
    LVigilancia.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsFiltroCambios);
  TDUnitX.RegisterTestFixture(TTestsVigilancia);

end.
