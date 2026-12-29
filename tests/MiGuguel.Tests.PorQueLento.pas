// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.PorQueLento;

// por_que_lento: lectura del registro y cruce de peticiones lentas con pasos y bloqueos. Todo con líneas escritas aquí.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsPorQueLento = class
  public
    [Test] procedure LeeUnaLineaDelRegistro;
    [Test] procedure UnaLineaSinFormatoSeIgnora;
    [Test] procedure SacaLosMilisegundosDeCadaTipoDeLinea;
    [Test] procedure ClasificaLoLentoYSaltaLoDemas;
    [Test] procedure UnaPeticionLentaSeCruzaConLoQueSeSolapa;
    [Test] procedure LoQueOcurrioAntesNoCoincide;
    [Test] procedure SinCausaRegistradaLaPeticionSaleSinCausas;
    [Test] procedure ElFiltroDeRutaYElUmbralAcotanLasPeticiones;
    [Test] procedure LaVentanaDejaFueraLoQueNoCae;
    [Test] procedure AgrupaLosPasosPorClaveDeMasATotal;
  end;

implementation

uses
  System.DateUtils,
  System.SysUtils,
  MiGuguel.Busqueda.PorQueLento;

function Hora(AHora, AMin, ASeg, AMs: Word): TDateTime;
begin
  Result := EncodeDateTime(2026, 11, 13, AHora, AMin, ASeg, AMs);
end;

const
  Peticion = '2026-11-13 10:00:00.000 [INFO] API GET /api/trabajos 200 5000 ms';
  Paso = '2026-11-13 09:59:58.000 [AVISO] paso lento: indexar.lote, 3000 ms';
  Bloqueo = '2026-11-13 09:59:59.500 [AVISO] bloqueo de la base: retenido por «reindexar» desde hace 4200 ms';
  Antiguo = '2026-11-13 08:00:00.000 [AVISO] paso lento: antiguo, 9000 ms';

procedure TTestsPorQueLento.LeeUnaLineaDelRegistro;
var
  LMomento: TDateTime;
  LNivel, LMensaje: string;
begin
  Assert.IsTrue(TPorQueLento.ParsearLinea('2026-11-13 15:02:14.639 [AVISO] paso lento: x, 2063 ms', LMomento, LNivel, LMensaje));
  Assert.IsTrue(LMomento = Hora(15, 2, 14, 639));
  Assert.AreEqual('AVISO', LNivel);
  Assert.AreEqual('paso lento: x, 2063 ms', LMensaje);
end;

procedure TTestsPorQueLento.UnaLineaSinFormatoSeIgnora;
var
  LMomento: TDateTime;
  LNivel, LMensaje: string;
begin
  Assert.IsFalse(TPorQueLento.ParsearLinea('esto no es una línea de registro', LMomento, LNivel, LMensaje));
  Assert.IsFalse(TPorQueLento.ParsearLinea('2026-13-45 99:99:99.999 [INFO] fecha imposible', LMomento, LNivel, LMensaje));
  Assert.IsFalse(TPorQueLento.ParsearLinea('', LMomento, LNivel, LMensaje));
end;

procedure TTestsPorQueLento.SacaLosMilisegundosDeCadaTipoDeLinea;
begin
  Assert.AreEqual(Int64(2063), TPorQueLento.PrimerMs('paso lento: ollama.embeddings nomic textos=27, 2063 ms'),
    'el 27 no lleva «ms» detrás');
  Assert.AreEqual(Int64(310), TPorQueLento.PrimerMs('consulta lenta (310 ms) modo=contenido'));
  Assert.AreEqual(Int64(5000), TPorQueLento.PrimerMs('API GET /api/x 200 5000 ms'));
  Assert.AreEqual(Int64(86), TPorQueLento.PrimerMs('retenido 86,4 ms'), 'un decimal se redondea');
  Assert.AreEqual(Int64(0), TPorQueLento.PrimerMs('sin tiempo'));
end;

procedure TTestsPorQueLento.ClasificaLoLentoYSaltaLoDemas;
var
  LEvento: TEventoLento;
begin
  Assert.IsTrue(TPorQueLento.Clasificar(Now, 'paso lento: a, 10 ms', LEvento));
  Assert.IsTrue(LEvento.Clase = clPaso);
  Assert.IsTrue(TPorQueLento.Clasificar(Now, 'bloqueo de la base: algo', LEvento));
  Assert.IsTrue(LEvento.Clase = clBloqueo);
  Assert.IsTrue(TPorQueLento.Clasificar(Now, 'consulta lenta (5 ms) modo=x', LEvento));
  Assert.IsTrue(LEvento.Clase = clConsulta);
  Assert.IsTrue(TPorQueLento.Clasificar(Now, 'API GET /a 200 7 ms', LEvento));
  Assert.IsTrue(LEvento.Clase = clPeticion);
  Assert.IsFalse(TPorQueLento.Clasificar(Now, 'MCP paso: antes de algo', LEvento), 'un mensaje normal no es lentitud');
end;

procedure TTestsPorQueLento.UnaPeticionLentaSeCruzaConLoQueSeSolapa;
var
  LAnalisis: TAnalisisLentitud;
begin
  LAnalisis := TPorQueLento.Analizar([Antiguo, Paso, Bloqueo, Peticion], Hora(9, 50, 0, 0), Hora(10, 10, 0, 0), '', 1000);
  Assert.AreEqual(1, Integer(Length(LAnalisis.Peticiones)));
  Assert.AreEqual(1, Integer(Length(LAnalisis.Coincidencias)));
  // La petición duró de 09:59:55 a 10:00:00; el paso (09:59:55 a :58) y el bloqueo (09:59:55,3 a :59,5) caen dentro.
  Assert.AreEqual(2, Integer(Length(LAnalisis.Coincidencias[0].Causas)));
  Assert.IsTrue(LAnalisis.Coincidencias[0].Causas[0].Clase = clBloqueo, 'primero el que más duró: el bloqueo de 4,2 s');
end;

procedure TTestsPorQueLento.LoQueOcurrioAntesNoCoincide;
var
  LAnalisis: TAnalisisLentitud;
begin
  // Un paso que acabó a las 09:00 no puede explicar una petición de las 10:00.
  LAnalisis := TPorQueLento.Analizar(['2026-11-13 09:00:00.000 [AVISO] paso lento: viejo, 3000 ms', Peticion],
    Hora(8, 0, 0, 0), Hora(10, 10, 0, 0), '', 1000);
  Assert.AreEqual(1, Integer(Length(LAnalisis.Coincidencias)));
  Assert.AreEqual(0, Integer(Length(LAnalisis.Coincidencias[0].Causas)));
end;

procedure TTestsPorQueLento.SinCausaRegistradaLaPeticionSaleSinCausas;
var
  LAnalisis: TAnalisisLentitud;
begin
  LAnalisis := TPorQueLento.Analizar([Peticion], Hora(9, 50, 0, 0), Hora(10, 10, 0, 0), '', 1000);
  Assert.AreEqual(1, Integer(Length(LAnalisis.Peticiones)));
  Assert.AreEqual(0, Integer(Length(LAnalisis.Coincidencias[0].Causas)), 'el registro no explica esta lentitud');
end;

procedure TTestsPorQueLento.ElFiltroDeRutaYElUmbralAcotanLasPeticiones;
var
  LAnalisis: TAnalisisLentitud;
begin
  Assert.AreEqual(0, Integer(Length(TPorQueLento.Analizar([Peticion], Hora(9, 50, 0, 0), Hora(10, 10, 0, 0), '/api/otra', 1000).Peticiones)));
  Assert.AreEqual(1, Integer(Length(TPorQueLento.Analizar([Peticion], Hora(9, 50, 0, 0), Hora(10, 10, 0, 0), '/API/TRABAJOS', 1000).Peticiones)),
    'sin distinguir mayúsculas');
  LAnalisis := TPorQueLento.Analizar([Peticion], Hora(9, 50, 0, 0), Hora(10, 10, 0, 0), '', 6000);
  Assert.AreEqual(0, Integer(Length(LAnalisis.Peticiones)), 'con un umbral de 6 s, 5 s no es lenta');
end;

procedure TTestsPorQueLento.LaVentanaDejaFueraLoQueNoCae;
var
  LAnalisis: TAnalisisLentitud;
begin
  LAnalisis := TPorQueLento.Analizar([Antiguo, Paso, Peticion], Hora(9, 59, 0, 0), Hora(10, 0, 30, 0), '', 1000);
  Assert.AreEqual(2, LAnalisis.LineasLeidas, 'el paso antiguo queda fuera de la ventana');
  Assert.AreEqual(1, Integer(Length(LAnalisis.Eventos)));
end;

procedure TTestsPorQueLento.AgrupaLosPasosPorClaveDeMasATotal;
var
  LAnalisis: TAnalisisLentitud;
  LGrupos: TArray<TGrupoPaso>;
begin
  LAnalisis := TPorQueLento.Analizar([
    '2026-11-13 10:00:01.000 [AVISO] paso lento: a, 1000 ms',
    '2026-11-13 10:00:02.000 [AVISO] paso lento: a, 3000 ms',
    '2026-11-13 10:00:03.000 [AVISO] paso lento: b, 9000 ms',
    '2026-11-13 10:00:04.000 [AVISO] bloqueo de la base: no es un paso'], Hora(10, 0, 0, 0), Hora(10, 1, 0, 0), '', 1000);
  LGrupos := TPorQueLento.AgruparPasos(LAnalisis.Eventos);
  Assert.AreEqual(2, Integer(Length(LGrupos)), 'a y b; el bloqueo no es un paso');
  Assert.AreEqual('b', LGrupos[0].Clave, 'b suma 9000, a suma 4000');
  Assert.AreEqual(2, LGrupos[1].Veces);
  Assert.AreEqual(Int64(3000), LGrupos[1].MaxMs);
  Assert.AreEqual(Int64(4000), LGrupos[1].TotalMs);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPorQueLento);

end.