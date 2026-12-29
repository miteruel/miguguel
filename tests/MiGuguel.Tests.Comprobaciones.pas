// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Comprobaciones;

// La ejecución de la comprobación completa, con scripts falsos de PowerShell (nunca el comprobar-todo.ps1 real).

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsComprobaciones = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FLogs: string;
    procedure EscribirScript(const ALineas: array of string);
    function Lanzar(const ATrabajo: string; AEnfriamientoSeg: Integer; out AId, AMotivo: string): Boolean;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure UnaComprobacionQuePasaSeLeeEntera;
    [Test] procedure UnaQueFallaDaLosFallosYElCodigo;
    [Test] procedure CancelarMataElProcesoAlMomento;
    [Test] procedure PasadoElTiempoMaximoQuedaAgotada;
    [Test] procedure SoloUnaALaVezYConEnfriamiento;
    [Test] procedure UnScriptFueraDeLaRaizOInexistenteSeRechaza;
    [Test] procedure UnBloqueoDeOtraCompilacionImpideLanzar;
    [Test] procedure InterpretarSacaPasoPruebasYFallos;
    [Test] procedure InterpretarReconoceSubpasosYSuTexto;
    [Test] procedure ElProcesoRecibeLaRutaDeProgresoYSeVenSusProcesos;
    [Test] procedure LasDuracionesDeLaUltimaQuePasoDanLoQueFalta;
    [Test] procedure UnaTerminadaSeLeeDelDiscoConSuFicha;
    [Test] procedure UnaQueQuedoEnMarchaAlCerrarSeVeComoAnterior;
    [Test] procedure ElInterpreteSeResuelveYUnPythonExeMaloSeDice;
    [Test] procedure TextoDuracionEsCorto;
  end;

implementation

uses
  System.DateUtils,
  System.Diagnostics,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Comprobaciones;

procedure TTestsComprobaciones.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-comprobar-test-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'proyecto');
  FLogs := TPath.Combine(FCarpeta, 'logs');
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'tools'));
  TComprobaciones.RutaScript := 'tools\comprobar-todo.ps1';
  TComprobaciones.ArgumentosFijos := '';
  TComprobaciones.SegundosPorMinuto := 60;
end;

procedure TTestsComprobaciones.Limpiar;
begin
  TComprobaciones.DetenerTodo;
  TComprobaciones.RutaScript := 'tools\comprobar-todo.ps1';
  TComprobaciones.ArgumentosFijos := '-SoloVerificar';
  TComprobaciones.SegundosPorMinuto := 60;
  try
    TDirectory.Delete(FCarpeta, True);
  except
    on E: Exception do
      ;
  end;
end;

procedure TTestsComprobaciones.EscribirScript(const ALineas: array of string);
var
  LTexto: string;
  LLinea: string;
begin
  LTexto := 'param([string]$Raiz, [switch]$SoloVerificar)' + sLineBreak;
  for LLinea in ALineas do
    LTexto := LTexto + LLinea + sLineBreak;
  TFile.WriteAllText(TPath.Combine(FRaiz, 'tools\comprobar-todo.ps1'), LTexto, TEncoding.ASCII);
end;

function TTestsComprobaciones.Lanzar(const ATrabajo: string; AEnfriamientoSeg: Integer; out AId, AMotivo: string): Boolean;
begin
  Result := TComprobaciones.Iniciar(ATrabajo, FRaiz, FLogs, 'prueba', 20, AEnfriamientoSeg, AId, AMotivo);
end;

procedure TTestsComprobaciones.UnaComprobacionQuePasaSeLeeEntera;
var
  LId, LMotivo: string;
  LInfo: TInfoComprobacion;
begin
  EscribirScript([
    'Write-Host "1/6 Pruebas (probar.cmd)..."',
    'Write-Host "  Tests Found   : 10"',
    'Write-Host "  Tests Passed  : 10"',
    'Write-Host "  Tests Failed  : 0"',
    'Write-Host "  ok"',
    'Write-Host "6/6 Ciclos"',
    'Write-Host "Todo correcto: se puede hacer commit."',
    'exit 0']);
  Assert.IsTrue(Lanzar('a', 0, LId, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 60000), 'terminó');
  Assert.IsTrue(TComprobaciones.Estado(LId, LInfo));
  Assert.AreEqual(Ord(ecOk), Ord(LInfo.Estado), LInfo.Cola);
  Assert.AreEqual(0, LInfo.CodigoSalida);
  Assert.AreEqual(6, LInfo.Paso, 'último paso visto');
  Assert.AreEqual(10, LInfo.PruebasEncontradas);
  Assert.AreEqual(10, LInfo.PruebasPasadas);
  Assert.AreEqual(0, LInfo.PruebasFalladas);
  Assert.IsTrue(LInfo.Cola.Contains('Todo correcto'), LInfo.Cola);
  Assert.IsTrue(TFile.Exists(LInfo.RutaLog), 'el log existe');
  Assert.AreEqual('prueba', LInfo.Agente);
  Assert.IsFalse(TFile.Exists(TPath.Combine(FRaiz, 'dcu\comprobando.lock')), 'el bloqueo se quita al acabar');
  Assert.IsFalse(TComprobaciones.HayEnMarcha);
end;

procedure TTestsComprobaciones.UnaQueFallaDaLosFallosYElCodigo;
var
  LId, LMotivo: string;
  LInfo: TInfoComprobacion;
begin
  EscribirScript([
    'Write-Host "1/6 Pruebas (probar.cmd)..."',
    'Write-Host "  FALLA"',
    'Write-Host "Fallos:"',
    'Write-Host "  - pruebas: probar.cmd ha fallado"',
    'Write-Host "  - compilacion (completo): 1 aviso(s)"',
    'exit 1']);
  Assert.IsTrue(Lanzar('b', 0, LId, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 60000));
  TComprobaciones.Estado(LId, LInfo);
  Assert.AreEqual(Ord(ecFallo), Ord(LInfo.Estado));
  Assert.AreEqual(1, LInfo.CodigoSalida);
  Assert.AreEqual(2, Integer(Length(LInfo.Fallos)));
  Assert.IsTrue(LInfo.Fallos[1].Contains('compilacion'), LInfo.Fallos[1]);
end;

procedure TTestsComprobaciones.CancelarMataElProcesoAlMomento;
var
  LId, LMotivo: string;
  LInfo: TInfoComprobacion;
  LReloj: TStopwatch;
begin
  EscribirScript(['Write-Host "1/6 Empieza"', 'Start-Sleep -Seconds 120', 'exit 0']);
  Assert.IsTrue(Lanzar('c', 0, LId, LMotivo), LMotivo);
  Sleep(1500);
  TComprobaciones.Estado(LId, LInfo);
  Assert.AreEqual(Ord(ecEnMarcha), Ord(LInfo.Estado));
  Assert.IsTrue(TComprobaciones.HayEnMarcha);
  LReloj := TStopwatch.StartNew;
  Assert.IsTrue(TComprobaciones.Cancelar(LId));
  Assert.IsTrue(TComprobaciones.Esperar(LId, 20000), 'terminó tras cancelar');
  Assert.IsTrue(LReloj.ElapsedMilliseconds < 15000, 'no esperó los 120 s: ' + IntToStr(LReloj.ElapsedMilliseconds));
  TComprobaciones.Estado(LId, LInfo);
  Assert.AreEqual(Ord(ecCancelada), Ord(LInfo.Estado));
  Assert.IsFalse(TComprobaciones.Cancelar(LId), 'una terminada ya no se cancela');
end;

procedure TTestsComprobaciones.PasadoElTiempoMaximoQuedaAgotada;
var
  LId, LMotivo: string;
  LInfo: TInfoComprobacion;
begin
  // Con «un minuto» = 1 segundo y un máximo de 2 «minutos», a los 2 s se corta.
  TComprobaciones.SegundosPorMinuto := 1;
  EscribirScript(['Write-Host "1/6 Empieza"', 'Start-Sleep -Seconds 120', 'exit 0']);
  Assert.IsTrue(TComprobaciones.Iniciar('d', FRaiz, FLogs, 'prueba', 2, 0, LId, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 30000), 'se cortó sola');
  TComprobaciones.Estado(LId, LInfo);
  Assert.AreEqual(Ord(ecAgotada), Ord(LInfo.Estado));
end;

procedure TTestsComprobaciones.SoloUnaALaVezYConEnfriamiento;
var
  LId, LOtro, LMotivo: string;
begin
  EscribirScript(['Write-Host "1/6 Empieza"', 'Start-Sleep -Seconds 120', 'exit 0']);
  Assert.IsTrue(Lanzar('e', 0, LId, LMotivo), LMotivo);
  Sleep(500);
  // Mientras hay una en marcha, ni la misma ni otra de otro trabajo.
  Assert.IsFalse(Lanzar('e', 0, LOtro, LMotivo));
  Assert.IsTrue(LMotivo.Contains(LId), LMotivo);
  Assert.IsFalse(Lanzar('otro', 0, LOtro, LMotivo));
  TComprobaciones.Cancelar(LId);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 20000));

  // Recién terminada, el mismo trabajo está en enfriamiento; otro trabajo no.
  Assert.IsFalse(Lanzar('e', 60, LOtro, LMotivo));
  Assert.IsTrue(LMotivo.StartsWith('Enfriamiento'), LMotivo);
  EscribirScript(['Write-Host "1/6 Rapido"', 'exit 0']);
  Assert.IsTrue(Lanzar('otro', 60, LOtro, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LOtro, 60000));
  // Con enfriamiento 0, vuelve a poderse.
  Assert.IsTrue(Lanzar('e', 0, LOtro, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LOtro, 60000));
end;

procedure TTestsComprobaciones.UnScriptFueraDeLaRaizOInexistenteSeRechaza;
var
  LId, LMotivo: string;
begin
  // Sin script en la raíz.
  Assert.IsFalse(Lanzar('f', 0, LId, LMotivo));
  Assert.IsTrue(LMotivo.Contains('no tiene'), LMotivo);
  // Un script que sale de la raíz, aunque exista.
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'fuera.ps1'), 'exit 0', TEncoding.ASCII);
  TComprobaciones.RutaScript := '..\fuera.ps1';
  Assert.IsFalse(Lanzar('f', 0, LId, LMotivo));
  Assert.IsTrue(LMotivo.Contains('dentro de la ra'), LMotivo);
  Assert.IsFalse(TComprobaciones.HayEnMarcha);
end;

procedure TTestsComprobaciones.UnBloqueoDeOtraCompilacionImpideLanzar;
var
  LId, LMotivo: string;
begin
  EscribirScript(['exit 0']);
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'dcu'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'dcu\comprobando.lock'), 'otro');
  Assert.IsFalse(Lanzar('g', 0, LId, LMotivo));
  Assert.IsTrue(LMotivo.Contains('bloqueo'), LMotivo);
  // Un bloqueo viejo (más que el tiempo máximo) se ignora.
  TFile.SetLastWriteTime(TPath.Combine(FRaiz, 'dcu\comprobando.lock'), Now - 1);
  Assert.IsTrue(Lanzar('g', 0, LId, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 60000));
end;

procedure TTestsComprobaciones.InterpretarSacaPasoPruebasYFallos;
var
  LInfo: TInfoComprobacion;
begin
  LInfo := Default(TInfoComprobacion);
  LInfo.PruebasEncontradas := -1;
  LInfo.PruebasPasadas := -1;
  LInfo.PruebasFalladas := -1;
  TComprobaciones.Interpretar(
    '1/6 Pruebas (probar.cmd)...' + #13#10 + '  Tests Found   : 915' + #13#10 + '  Tests Passed  : 914' + #13#10 +
    '  Tests Failed  : 1' + #13#10 + '  FALLA' + #13#10 + '2/6 Compilaci' + #243 + 'n sin avisos' + #13#10 +
    'Fallos:' + #13#10 + '  - pruebas: probar.cmd ha fallado' + #13#10, LInfo);
  Assert.AreEqual(2, LInfo.Paso);
  Assert.AreEqual(915, LInfo.PruebasEncontradas);
  Assert.AreEqual(914, LInfo.PruebasPasadas);
  Assert.AreEqual(1, LInfo.PruebasFalladas);
  Assert.AreEqual(1, Integer(Length(LInfo.Fallos)));
  Assert.IsTrue(LInfo.Cola.Contains('Fallos:'));
end;

procedure TTestsComprobaciones.InterpretarReconoceSubpasosYSuTexto;
var
  LInfo: TInfoComprobacion;
begin
  LInfo := Default(TInfoComprobacion);
  TComprobaciones.Interpretar('1/7 Pruebas (probar.cmd)...' + #13#10 + '  ok' + #13#10 +
    '4b/7 OpenAPI al d' + #237 + 'a (comprobar-swagger.ps1)...' + #13#10, LInfo);
  Assert.AreEqual(4, LInfo.Paso);
  Assert.AreEqual(7, LInfo.PasosTotales);
  Assert.AreEqual('4b', LInfo.PasoClave);
  Assert.AreEqual('OpenAPI al d' + #237 + 'a (comprobar-swagger.ps1)', LInfo.PasoTexto);
  // Una línea con una barra que no es un paso no lo cambia.
  TComprobaciones.Interpretar('4b/7 OpenAPI' + #13#10 + '12/3 no es un paso' + #13#10 + 'a/b' + #13#10, LInfo);
  Assert.AreEqual('4b', LInfo.PasoClave);
end;

procedure TTestsComprobaciones.ElProcesoRecibeLaRutaDeProgresoYSeVenSusProcesos;
var
  LId, LMotivo, LLinea: string;
  LInfo: TInfoComprobacion;
  LVisto: Boolean;
  LProceso: TProcesoCorrida;
begin
  EscribirScript([
    'Write-Host "1/2 Empieza"',
    '[IO.File]::WriteAllText($env:MIGUGUEL_PROGRESO, "haciendo la prueba X")',
    'Start-Sleep -Seconds 60',
    'exit 0']);
  Assert.IsTrue(Lanzar('h', 0, LId, LMotivo), LMotivo);
  Sleep(3000);
  Assert.IsTrue(TComprobaciones.Estado(LId, LInfo));
  Assert.AreEqual(Ord(ecEnMarcha), Ord(LInfo.Estado));
  Assert.AreEqual('haciendo la prueba X', LInfo.Ahora);
  Assert.IsTrue(LInfo.AhoraDesde > 0, 'fecha del progreso');
  Assert.IsTrue(LInfo.Interprete.EndsWith('powershell.exe', True), LInfo.Interprete);
  LVisto := False;
  for LProceso in LInfo.Procesos do
    if SameText(LProceso.Nombre, 'powershell.exe') then
      LVisto := True;
  Assert.IsTrue(LVisto, 'powershell.exe entre los procesos vivos del job');
  Assert.AreEqual('1', LInfo.PasoClave);
  Assert.IsTrue(LInfo.PasoDesde > 0, 'se vio empezar el paso');
  Assert.IsTrue(LInfo.UltimaActividad > 0);
  Assert.AreEqual('', TComprobaciones.AvisoInactividad(LInfo), 'recién lanzada no hay aviso');
  LVisto := False;
  for LLinea in TComprobaciones.Seguimiento(LInfo) do
    if LLinea.StartsWith('Ahora: haciendo la prueba X') then
      LVisto := True;
  Assert.IsTrue(LVisto, 'el seguimiento dice lo que hace');
  TComprobaciones.Cancelar(LId);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 20000));
  // Terminada, el progreso se conserva: dice dónde estaba cuando se paró.
  TComprobaciones.Estado(LId, LInfo);
  Assert.AreEqual('haciendo la prueba X', LInfo.Ahora);
  Assert.AreEqual(0, Integer(Length(LInfo.Procesos)));
end;

procedure TTestsComprobaciones.LasDuracionesDeLaUltimaQuePasoDanLoQueFalta;
var
  LId, LMotivo: string;
  LInfo: TInfoComprobacion;
  LDuraciones: TArray<string>;
begin
  EscribirScript([
    'Write-Host "1/2 Primero"',
    'Start-Sleep -Seconds 4',
    'Write-Host "2/2 Segundo"',
    'Start-Sleep -Seconds 2',
    'exit 0']);
  Assert.IsTrue(Lanzar('i', 0, LId, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 60000));
  LDuraciones := TFile.ReadAllLines(TPath.Combine(FLogs, 'duraciones-i-comprobacion.txt'));
  Assert.AreEqual(3, Integer(Length(LDuraciones)), string.Join('|', LDuraciones));
  Assert.IsTrue(LDuraciones[1].StartsWith('1='), LDuraciones[1]);
  Assert.IsTrue(StrToInt(Copy(LDuraciones[1], 3, 9)) >= 3, LDuraciones[1]);

  // La siguiente sabe cuánto le falta.
  EscribirScript(['Write-Host "1/2 Primero"', 'Start-Sleep -Seconds 60', 'exit 0']);
  Assert.IsTrue(Lanzar('i', 0, LId, LMotivo), LMotivo);
  Sleep(2000);
  TComprobaciones.Estado(LId, LInfo);
  Assert.IsTrue(LInfo.TipicaSeg >= 5, IntToStr(LInfo.TipicaSeg));
  Assert.IsTrue(LInfo.FaltanSeg > 0, IntToStr(LInfo.FaltanSeg));
  TComprobaciones.Cancelar(LId);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 20000));
  // Una cancelada no cambia las duraciones guardadas.
  Assert.AreEqual(3, Integer(Length(TFile.ReadAllLines(TPath.Combine(FLogs, 'duraciones-i-comprobacion.txt')))));
end;

procedure TTestsComprobaciones.UnaTerminadaSeLeeDelDiscoConSuFicha;
var
  LId, LMotivo: string;
  LInfo: TInfoComprobacion;
begin
  EscribirScript(['Write-Host "1/1 Unico"', 'Write-Host "  Tests Found   : 3"', 'exit 0']);
  Assert.IsTrue(Lanzar('j', 0, LId, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 60000));
  Assert.IsTrue(TFile.Exists(TPath.Combine(FLogs, LId + '.json')), 'deja su ficha');
  Assert.IsTrue(TComprobaciones.DelDisco(FLogs, LId, LInfo));
  Assert.AreEqual(Ord(ecOk), Ord(LInfo.Estado));
  Assert.AreEqual('j', LInfo.Trabajo);
  Assert.AreEqual('prueba', LInfo.Agente);
  Assert.AreEqual(0, LInfo.CodigoSalida);
  Assert.AreEqual(3, LInfo.PruebasEncontradas, 'el log se interpreta');
  // Mientras está en memoria, Anteriores no la repite.
  Assert.AreEqual(0, Integer(Length(TComprobaciones.Anteriores(FLogs, 10))));
  // Un id que no tiene su forma no se lee, aunque apunte a un archivo.
  Assert.IsFalse(TComprobaciones.DelDisco(FLogs, '..\' + LId, LInfo));
  Assert.IsFalse(TComprobaciones.IdValido('20261201-221556-97AE.log'));
  Assert.IsTrue(TComprobaciones.IdValido('20261201-221556-97AE'));
end;

procedure TTestsComprobaciones.UnaQueQuedoEnMarchaAlCerrarSeVeComoAnterior;
var
  LInfo: TInfoComprobacion;
  LAnteriores: TArray<TInfoComprobacion>;
begin
  TDirectory.CreateDirectory(FLogs);
  TFile.WriteAllText(TPath.Combine(FLogs, '20200101-101010-ABCD.log'), '1/7 Pruebas (probar.cmd)...' + sLineBreak);
  TFile.WriteAllText(TPath.Combine(FLogs, '20200101-101010-ABCD.json'), '{"id":"20200101-101010-ABCD",' +
    '"trabajo":"k","script":"","agente":"web","inicio":"2020-01-01T10:10:10","fin":"",' +
    '"estado":"en_marcha","codigo":-1}', TEncoding.UTF8);
  // Un log viejo sin ficha (de antes de que hubiera fichas) también se lista.
  TFile.WriteAllText(TPath.Combine(FLogs, '20190101-101010-0000.log'), 'algo' + sLineBreak);
  Assert.IsTrue(TComprobaciones.DelDisco(FLogs, '20200101-101010-ABCD', LInfo));
  Assert.AreEqual(Ord(ecAnterior), Ord(LInfo.Estado));
  Assert.IsTrue(LInfo.Detalle.Contains('servidor se cerr'), LInfo.Detalle);
  Assert.AreEqual('k', LInfo.Trabajo);
  Assert.AreEqual('1', LInfo.PasoClave);
  Assert.IsTrue(SameDateTime(EncodeDateTime(2020, 1, 1, 10, 10, 10, 0), LInfo.Inicio), DateTimeToStr(LInfo.Inicio));
  LAnteriores := TComprobaciones.Anteriores(FLogs, 10);
  Assert.AreEqual(2, Integer(Length(LAnteriores)));
  Assert.AreEqual('20200101-101010-ABCD', LAnteriores[0].Id, 'la más reciente primero');
  Assert.AreEqual('20190101-101010-0000', LAnteriores[1].Id);
  Assert.AreEqual(1, Integer(Length(TComprobaciones.Anteriores(FLogs, 1))), 'respeta el máximo');
end;

procedure TTestsComprobaciones.ElInterpreteSeResuelveYUnPythonExeMaloSeDice;
var
  LRuta, LMotivo, LFalso: string;
begin
  Assert.IsTrue(TComprobaciones.ResolverInterprete('powershell', '', LRuta, LMotivo), LMotivo);
  Assert.IsTrue(LRuta.EndsWith('powershell.exe', True), LRuta);
  Assert.IsTrue(TPath.IsPathRooted(LRuta), 'ruta completa: ' + LRuta);

  Assert.IsFalse(TComprobaciones.ResolverInterprete('python', 'C:\no\existe\python.exe', LRuta, LMotivo));
  Assert.IsTrue(LMotivo.Contains('PythonExe'), LMotivo);

  // La clave manda sobre el PATH.
  TDirectory.CreateDirectory(FCarpeta);
  LFalso := TPath.Combine(FCarpeta, 'python.exe');
  TFile.WriteAllText(LFalso, '');
  Assert.IsTrue(TComprobaciones.ResolverInterprete('python', LFalso, LRuta, LMotivo), LMotivo);
  Assert.AreEqual(LFalso, LRuta);

  Assert.IsFalse(TComprobaciones.ResolverInterprete('bash', '', LRuta, LMotivo));
  Assert.IsTrue(LMotivo.Contains('no admitido'), LMotivo);
end;

procedure TTestsComprobaciones.TextoDuracionEsCorto;
begin
  Assert.AreEqual('45 s', TComprobaciones.TextoDuracion(45));
  Assert.AreEqual('3 min 20 s', TComprobaciones.TextoDuracion(200));
  Assert.AreEqual('2 min', TComprobaciones.TextoDuracion(120));
  Assert.AreEqual('1 h 05 min', TComprobaciones.TextoDuracion(3900));
  Assert.AreEqual('?', TComprobaciones.TextoDuracion(-1));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsComprobaciones);

end.
