// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Registro;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsRegistro = class
  strict private
    FCarpeta: string;
    FRuta: string;
    function Lineas: TArray<string>;
    function UltimaLinea: string;
  public
    [Setup]
    procedure Preparar;
    [TearDown]
    procedure Limpiar;

    [Test]
    procedure EscribeLineaConFechaNivelYMensaje;
    [Test]
    procedure UsaLosNivelesInfoAvisoYError;
    [Test]
    procedure CreaLaCarpetaSiNoExiste;
    [Test]
    procedure MensajeConSaltosDeLineaOcupaUnaSolaLinea;
    [Test]
    procedure RotaAlSuperarElTamanoYConservaTresCopias;
    [Test]
    procedure EscriturasConcurrentesNoSeMezclanNiPierden;
    [Test]
    procedure RutaImposibleNoLanzaExcepcion;
    [Test]
    procedure SinRutaQuedaDesactivado;
    [Test]
    procedure ResumirQuitaControlesYTruncaA200;
  end;

  [TestFixture]
  TTestsMetricas = class
  public
    [Setup]
    procedure Preparar;
    [TearDown]
    procedure Limpiar;

    [Test]
    procedure MediaDeTiemposDeLasBusquedas;
    [Test]
    procedure SoloSonLentasLasQueSuperanElUmbral;
    [Test]
    procedure ListaCircularGuardaLasDiezUltimasLaMasRecientePrimero;
    [Test]
    procedure TextoDeLaConsultaLentaSeTrunca;
  end;

  [TestFixture]
  TTestsConfiguracionLenta = class
  public
    [Test]
    procedure ConsultaLentaTieneDefectoDeMilisegundos;
    [Test]
    procedure RechazaUnUmbralFueraDeRango;
  end;

  /// <summary>Registro de vuelo: marca de cierre limpio.</summary>
  [TestFixture]
  TTestsRegistroVuelo = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SinMarcaElCierreAnteriorFueLimpio;
    [Test] procedure SiQuedaLaMarcaLoDiceConElProceso;
    [Test] procedure AterrizarBorraLaMarca;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.Math,
  System.RegularExpressions,
  System.SysUtils,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Nucleo.RegistroVuelo;

const
  // Forma de una línea: «AAAA-MM-DD hh:nn:ss.zzz [NIVEL] mensaje».
  PatronLinea = '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3} \[(INFO|AVISO|ERROR)\] ';

// Crea un hilo que escribe ACuantas líneas identificadas por AId. AId se copia como parámetro, no como variable del bucle.
function CrearEscritor(AId, ACuantas: Integer): TThread;
begin
  Result := TThread.CreateAnonymousThread(
    procedure
    var
      LK: Integer;
    begin
      for LK := 1 to ACuantas do
        TRegistro.Info('hilo ' + IntToStr(AId) + ' linea ' + IntToStr(LK) + ' fin');
    end);
end;

{ TTestsRegistro }

procedure TTestsRegistro.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-reg-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  FRuta := TPath.Combine(FCarpeta, 'miguguel.log');
  TRegistro.Inicializar(FRuta);
end;

procedure TTestsRegistro.Limpiar;
begin
  TRegistro.Inicializar('');
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsRegistro.Lineas: TArray<string>;
begin
  Result := TFile.ReadAllText(FRuta, TEncoding.UTF8).Split([#13, #10], TStringSplitOptions.ExcludeEmpty);
end;

function TTestsRegistro.UltimaLinea: string;
var
  LLineas: TArray<string>;
begin
  LLineas := Lineas;
  Result := LLineas[High(LLineas)];
end;

procedure TTestsRegistro.EscribeLineaConFechaNivelYMensaje;
var
  LLineas: TArray<string>;
begin
  TRegistro.Info('Búsqueda de prueba');
  LLineas := Lineas;
  Assert.AreEqual(1, Integer(Length(LLineas)), 'una línea');
  Assert.IsTrue(TRegEx.IsMatch(LLineas[0], PatronLinea + 'Búsqueda de prueba$'), 'formato: ' + LLineas[0]);
end;

procedure TTestsRegistro.UsaLosNivelesInfoAvisoYError;
var
  LLineas: TArray<string>;
begin
  TRegistro.Info('uno');
  TRegistro.Aviso('dos');
  TRegistro.Error('tres');
  LLineas := Lineas;
  Assert.AreEqual(3, Integer(Length(LLineas)), 'tres líneas');
  Assert.IsTrue(TRegEx.IsMatch(LLineas[0], PatronLinea + 'uno$'), 'INFO');
  Assert.IsTrue(TRegEx.IsMatch(LLineas[1], '\[AVISO\] dos$'), 'AVISO');
  Assert.IsTrue(TRegEx.IsMatch(LLineas[2], '\[ERROR\] tres$'), 'ERROR');
end;

procedure TTestsRegistro.CreaLaCarpetaSiNoExiste;
begin
  TRegistro.Inicializar(TPath.Combine(FCarpeta, 'datos\miguguel.log'));
  TRegistro.Info('primera');
  Assert.IsTrue(TFile.Exists(TPath.Combine(FCarpeta, 'datos\miguguel.log')), 'se crea la carpeta y el archivo');
end;

procedure TTestsRegistro.MensajeConSaltosDeLineaOcupaUnaSolaLinea;
var
  LLineas: TArray<string>;
begin
  TRegistro.Info('primera parte'#13#10'segunda parte'#10'tercera');
  LLineas := Lineas;
  Assert.AreEqual(1, Integer(Length(LLineas)), 'sin saltos extra en el archivo');
  Assert.IsTrue(LLineas[0].Contains('primera parte  segunda parte tercera'), 'los saltos pasan a espacio');
end;

procedure TTestsRegistro.RotaAlSuperarElTamanoYConservaTresCopias;
var
  LI: Integer;
  LBase: string;
begin
  TRegistro.Inicializar(FRuta, 300);
  for LI := 1 to 60 do
    TRegistro.Info('Linea de relleno numero ' + IntToStr(LI) + ' con texto para ocupar espacio');

  LBase := TPath.Combine(FCarpeta, 'miguguel');
  Assert.IsTrue(TFile.Exists(LBase + '.1.log'), 'existe la copia .1');
  Assert.IsTrue(TFile.Exists(LBase + '.2.log'), 'existe la copia .2');
  Assert.IsTrue(TFile.Exists(LBase + '.3.log'), 'existe la copia .3');
  Assert.IsFalse(TFile.Exists(LBase + '.4.log'), 'no se conserva una cuarta copia');
  Assert.IsTrue(TFile.GetSize(FRuta) <= 300, 'el archivo actual respeta el tamaño máximo');
  Assert.IsTrue(UltimaLinea.Contains('numero 60 '), 'lo último escrito está en el archivo actual');
end;

procedure TTestsRegistro.EscriturasConcurrentesNoSeMezclanNiPierden;
const
  Hilos = 8;
  PorHilo = 150;
var
  LTareas: TArray<TThread>;
  LI: Integer;
  LLineas: TArray<string>;
  LLinea: string;
  LMalas: Integer;
begin
  SetLength(LTareas, Hilos);
  try
    for LI := 0 to Hilos - 1 do
    begin
      LTareas[LI] := CrearEscritor(LI, PorHilo);
      // Los hilos anónimos se liberan solos al terminar: aquí se espera y se libera a mano.
      LTareas[LI].FreeOnTerminate := False;
      LTareas[LI].Start;
    end;
    for LI := 0 to Hilos - 1 do
      LTareas[LI].WaitFor;
  finally
    for LI := 0 to Hilos - 1 do
      LTareas[LI].Free;
  end;

  LLineas := Lineas;
  Assert.AreEqual(Hilos * PorHilo, Integer(Length(LLineas)), 'ninguna línea perdida');
  LMalas := 0;
  for LLinea in LLineas do
    if not TRegEx.IsMatch(LLinea, PatronLinea + 'hilo \d+ linea \d+ fin$') then
      Inc(LMalas);
  Assert.AreEqual(0, LMalas, 'ninguna línea mezclada con otra');
end;

procedure TTestsRegistro.RutaImposibleNoLanzaExcepcion;
begin
  // Caracteres no válidos en una ruta de Windows: la carpeta no se puede crear.
  TRegistro.Inicializar('C:\no<existe>|\' + TGUID.NewGuid.ToString + '\x.log');
  TRegistro.Info('no debe lanzar');
  TRegistro.Aviso('tampoco');
  TRegistro.Error('ni esto');
  Assert.IsTrue(TRegistro.Ruta.Contains('no<existe>'), 'la ruta queda asignada y el registro sigue vivo');
end;

procedure TTestsRegistro.SinRutaQuedaDesactivado;
begin
  TRegistro.Inicializar('');
  TRegistro.Info('nada se escribe');
  Assert.AreEqual('', TRegistro.Ruta, 'sin ruta no hay registro');
  Assert.IsFalse(TFile.Exists(FRuta), 'no se crea ningún archivo');
end;

procedure TTestsRegistro.ResumirQuitaControlesYTruncaA200;
var
  LTexto: string;
begin
  LTexto := TRegistro.Resumir('a'#13#10'b'#9'c', 200);
  Assert.IsFalse(LTexto.Contains(#13), 'sin CR');
  Assert.IsFalse(LTexto.Contains(#10), 'sin LF');
  Assert.IsFalse(LTexto.Contains(#9), 'sin tabulaciones');
  LTexto := TRegistro.Resumir(StringOfChar('x', 500), TRegistro.LongitudMaximaConsulta);
  Assert.AreEqual(TRegistro.LongitudMaximaConsulta, Integer(Length(LTexto)), 'truncado a 200 con puntos suspensivos');
end;

{ TTestsMetricas }

procedure TTestsMetricas.Preparar;
begin
  TRegistro.Inicializar('');
  TMetricasBusqueda.Reiniciar;
end;

procedure TTestsMetricas.Limpiar;
begin
  TMetricasBusqueda.Reiniciar;
end;

procedure TTestsMetricas.MediaDeTiemposDeLasBusquedas;
begin
  TMetricasBusqueda.Registrar('contenido', 'a', 10, 100, 1);
  TMetricasBusqueda.Registrar('contenido', 'b', 20, 100, 1);
  TMetricasBusqueda.Registrar('contenido', 'c', 30, 100, 1);
  Assert.AreEqual(3, Integer(TMetricasBusqueda.Busquedas), 'tres búsquedas');
  Assert.AreEqual(0, Integer(TMetricasBusqueda.Lentas), 'ninguna lenta');
  Assert.IsTrue(Abs(TMetricasBusqueda.TiempoMedioMs - 20) < 0.001, 'media de 10, 20 y 30 es 20');
end;

procedure TTestsMetricas.SoloSonLentasLasQueSuperanElUmbral;
begin
  Assert.IsFalse(TMetricasBusqueda.Registrar('contenido', 'igual', 100, 100, 0), 'igual al umbral no es lenta');
  Assert.IsTrue(TMetricasBusqueda.Registrar('contenido', 'supera', 101, 100, 0), 'por encima del umbral sí');
  Assert.AreEqual(1, Integer(TMetricasBusqueda.Lentas), 'una lenta');
  Assert.AreEqual(2, Integer(TMetricasBusqueda.Busquedas), 'dos búsquedas');
end;

procedure TTestsMetricas.ListaCircularGuardaLasDiezUltimasLaMasRecientePrimero;
var
  LI: Integer;
  LUltimas: TArray<TConsultaLenta>;
begin
  for LI := 1 to 12 do
    TMetricasBusqueda.Registrar('contenido', 'consulta' + IntToStr(LI), 100 + LI, 50, 3);
  Assert.AreEqual(12, Integer(TMetricasBusqueda.Lentas), 'doce lentas contadas');
  LUltimas := TMetricasBusqueda.UltimasLentas;
  Assert.AreEqual(10, Integer(Length(LUltimas)), 'la lista guarda diez');
  Assert.AreEqual('consulta12', LUltimas[0].Texto, 'la más reciente primero');
  Assert.AreEqual(112, Integer(LUltimas[0].Milisegundos), 'duración de la más reciente');
  Assert.AreEqual('consulta3', LUltimas[9].Texto, 'la más antigua conservada es la tercera');
  Assert.AreEqual(103, Integer(LUltimas[9].Milisegundos), 'duración de la más antigua conservada');
end;

procedure TTestsMetricas.TextoDeLaConsultaLentaSeTrunca;
var
  LUltimas: TArray<TConsultaLenta>;
begin
  TMetricasBusqueda.Registrar('archivos', StringOfChar('q', 300), 900, 100, -1);
  LUltimas := TMetricasBusqueda.UltimasLentas;
  Assert.AreEqual(1, Integer(Length(LUltimas)), 'una lenta guardada');
  Assert.AreEqual(200, Integer(Length(LUltimas[0].Texto)), 'texto truncado a 200');
  Assert.AreEqual('archivos', LUltimas[0].Modo, 'modo guardado');
end;

{ TTestsConfiguracionLenta }

procedure TTestsConfiguracionLenta.ConsultaLentaTieneDefectoDeMilisegundos;
var
  LCarpeta: string;
  LConfig: TConfiguracion;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-lenta-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(LCarpeta);
  try
    LConfig := TConfiguracion.Create(TPath.Combine(LCarpeta, TConfiguracion.NombreArchivoIni));
    try
      Assert.AreEqual(1000, LConfig.ConsultaLentaMs, 'defecto 1000 ms');
    finally
      LConfig.Free;
    end;
  finally
    TDirectory.Delete(LCarpeta, True);
  end;
end;

procedure TTestsConfiguracionLenta.RechazaUnUmbralFueraDeRango;
var
  LCarpeta: string;
  LConfig: TConfiguracion;
  LRechazado: Boolean;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-lenta-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(LCarpeta);
  try
    TFile.WriteAllText(TPath.Combine(LCarpeta, TConfiguracion.NombreArchivoIni),
      '[General]' + sLineBreak + 'ConsultaLentaMs=49' + sLineBreak, TEncoding.UTF8);
    LRechazado := False;
    try
      LConfig := TConfiguracion.Create(TPath.Combine(LCarpeta, TConfiguracion.NombreArchivoIni));
      LConfig.Free;
    except
      on EConfiguracionInvalida do
        LRechazado := True;
    end;
    Assert.IsTrue(LRechazado, '49 ms está fuera de 50..600000');
  finally
    TDirectory.Delete(LCarpeta, True);
  end;
end;

procedure TTestsRegistroVuelo.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'mg-vuelo-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsRegistroVuelo.Limpiar;
begin
  TRegistroVuelo.Aterrizar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsRegistroVuelo.SinMarcaElCierreAnteriorFueLimpio;
begin
  TRegistroVuelo.Despegar(TPath.Combine(FCarpeta, 'en-marcha.txt'), '');
  Assert.AreEqual('', TRegistroVuelo.CierreAnterior);
  Assert.IsTrue(TFile.Exists(TPath.Combine(FCarpeta, 'en-marcha.txt')), 'deja su marca');
end;

procedure TTestsRegistroVuelo.SiQuedaLaMarcaLoDiceConElProceso;
var
  LRegistro: string;
begin
  LRegistro := TPath.Combine(FCarpeta, 'r.log');
  TFile.WriteAllText(LRegistro, 'x');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'en-marcha.txt'), 'proceso=4242' + sLineBreak + 'inicio=2026-11-22 10:00:00');
  TRegistroVuelo.Despegar(TPath.Combine(FCarpeta, 'en-marcha.txt'), LRegistro);
  Assert.Contains(TRegistroVuelo.CierreAnterior, 'no se cerró limpia');
  Assert.Contains(TRegistroVuelo.CierreAnterior, '4242');
  Assert.Contains(TRegistroVuelo.CierreAnterior, '2026-11-22 10:00:00');
end;

procedure TTestsRegistroVuelo.AterrizarBorraLaMarca;
begin
  TRegistroVuelo.Despegar(TPath.Combine(FCarpeta, 'en-marcha.txt'), '');
  TRegistroVuelo.Aterrizar;
  Assert.IsFalse(TFile.Exists(TPath.Combine(FCarpeta, 'en-marcha.txt')));
  TRegistroVuelo.Despegar(TPath.Combine(FCarpeta, 'en-marcha.txt'), '');
  Assert.AreEqual('', TRegistroVuelo.CierreAnterior, 'tras un cierre limpio no avisa');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRegistro);
  TDUnitX.RegisterTestFixture(TTestsRegistroVuelo);
  TDUnitX.RegisterTestFixture(TTestsMetricas);
  TDUnitX.RegisterTestFixture(TTestsConfiguracionLenta);
end.
