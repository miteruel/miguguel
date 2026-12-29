// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.PlanDeCambio;

// plan_de_cambio: el orden de edición (puro) y el plan completo sobre un índice real.

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Tests.BaseIndice;

type
  [TestFixture]
  TTestsOrdenDeEdicion = class
  public
    [Test] procedure LaDependenciaSeEditaAntesQueQuienLaUsa;
    [Test] procedure UnaCadenaSeOrdenaDeLaHojaALaRaiz;
    [Test] procedure SinDependenciasVaPrimeroLaCapaMasBaja;
    [Test] procedure ATigualCapaVaPrimeroElDeMasPuntos;
    [Test] procedure UnCicloSeRompeSinPerderNinguna;
  end;

  [TestFixture]
  TTestsPlanDeCambio = class(TBaseIndice)
  protected
    procedure Montar; override;
  public
    [Test] procedure ProponeLasUnidadesEnOrdenDeEdicion;
    [Test] procedure CuentaDependientesYPruebas;
    [Test] procedure SeNotaLaFaltaDePruebasYLaDecisionAbierta;
    [Test] procedure UnaTareaSinVocabularioComunNoProponeNada;
    [Test] procedure LasPruebasNoSalenComoUnidadesAfectadas;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.PlanDeCambio,
  MiGuguel.Datos.Decisiones;

function U(const ANombre, ACapa: string; APuntos: Integer): TUnidadDelPlan;
begin
  Result := Default(TUnidadDelPlan);
  Result.Unidad := ANombre;
  Result.Capa := ACapa;
  Result.Puntos := APuntos;
end;

function Uso(const AUsa, AUsada: string): TUsoEntreUnidades;
begin
  Result.Usa := AUsa;
  Result.Usada := AUsada;
end;

function Nombres(const AUnidades: TArray<TUnidadDelPlan>): string;
var
  LUnidad: TUnidadDelPlan;
begin
  Result := '';
  for LUnidad in AUnidades do
    Result := Result + IfThen(Result <> '', ',', '') + LUnidad.Unidad;
end;

{ TTestsOrdenDeEdicion }

procedure TTestsOrdenDeEdicion.LaDependenciaSeEditaAntesQueQuienLaUsa;
begin
  // Web.A tiene más puntos, pero usa a Datos.B: B va primero.
  Assert.AreEqual('Datos.B,Web.A', Nombres(TPlanes.Ordenar([U('Web.A', 'Web', 50), U('Datos.B', 'Datos', 5)],
    [Uso('Web.A', 'Datos.B')])));
end;

procedure TTestsOrdenDeEdicion.UnaCadenaSeOrdenaDeLaHojaALaRaiz;
begin
  Assert.AreEqual('C,B,A', Nombres(TPlanes.Ordenar([U('A', 'Nucleo', 90), U('B', 'Nucleo', 50), U('C', 'Nucleo', 10)],
    [Uso('A', 'B'), Uso('B', 'C')])), 'A usa B y B usa C: C, luego B, luego A, aunque C tenga menos puntos');
end;

procedure TTestsOrdenDeEdicion.SinDependenciasVaPrimeroLaCapaMasBaja;
begin
  Assert.AreEqual('Nucleo.X,Datos.X,Busqueda.X,Web.X', Nombres(TPlanes.Ordenar(
    [U('Web.X', 'Web', 99), U('Busqueda.X', 'Busqueda', 80), U('Nucleo.X', 'Nucleo', 1), U('Datos.X', 'Datos', 50)], [])));
end;

procedure TTestsOrdenDeEdicion.ATigualCapaVaPrimeroElDeMasPuntos;
begin
  Assert.AreEqual('Datos.Alta,Datos.Baja', Nombres(TPlanes.Ordenar([U('Datos.Baja', 'Datos', 3), U('Datos.Alta', 'Datos', 9)], [])));
end;

procedure TTestsOrdenDeEdicion.UnCicloSeRompeSinPerderNinguna;
var
  LOrden: TArray<TUnidadDelPlan>;
begin
  LOrden := TPlanes.Ordenar([U('Web.A', 'Web', 5), U('Datos.B', 'Datos', 5)], [Uso('Web.A', 'Datos.B'), Uso('Datos.B', 'Web.A')]);
  Assert.AreEqual(2, Integer(Length(LOrden)), 'las dos aparecen, una sola vez cada una');
  Assert.AreEqual('Datos.B', LOrden[0].Unidad, 'el ciclo se rompe por la capa más baja');
end;

{ TTestsPlanDeCambio }

procedure TTestsPlanDeCambio.Montar;
begin
  Escribir(Raiz + '\proy\MiGuguel.Datos.Hallazgos.pas', 'unit MiGuguel.Datos.Hallazgos;' + sLineBreak + 'interface' + sLineBreak +
    'procedure GuardarHallazgo;' + sLineBreak + 'implementation' + sLineBreak + 'procedure GuardarHallazgo;' + sLineBreak + 'begin' +
    sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Raiz + '\proy\MiGuguel.Web.Paneles.pas', 'unit MiGuguel.Web.Paneles;' + sLineBreak + 'interface' + sLineBreak +
    'procedure MostrarHallazgos;' + sLineBreak + 'implementation' + sLineBreak + 'uses MiGuguel.Datos.Hallazgos;' + sLineBreak +
    'procedure MostrarHallazgos;' + sLineBreak + 'begin' + sLineBreak + '  GuardarHallazgo;' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Raiz + '\proy\tests\MiGuguel.Tests.Hallazgos.pas', 'unit MiGuguel.Tests.Hallazgos;' + sLineBreak + 'interface' + sLineBreak +
    'type' + sLineBreak + '  [TestFixture]' + sLineBreak + '  TTestsHallazgos = class' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'uses MiGuguel.Datos.Hallazgos;' + sLineBreak + 'end.');
  CrearEIndexar('proy', Raiz + '\proy', ['pas']);
  // Una decisión abierta sobre la unidad de datos.
  TDecisiones.Agregar(Raiz + '\proy\MiGuguel.Datos.Hallazgos.pas', '[abierta] ¿Cambiamos el formato de la huella?', 'prueba');
end;

procedure TTestsPlanDeCambio.ProponeLasUnidadesEnOrdenDeEdicion;
var
  LPlan: TPlanDeCambio;
begin
  LPlan := TPlanes.Construir(1, Raiz + '\proy', 'mostrar los hallazgos guardados en el panel', 8);
  Assert.IsTrue(Integer(Length(LPlan.Unidades)) >= 2, 'las dos unidades');
  Assert.AreEqual('MiGuguel.Datos.Hallazgos', LPlan.Unidades[0].Unidad, 'Paneles usa Hallazgos: los datos primero');
  Assert.AreEqual('MiGuguel.Web.Paneles', LPlan.Unidades[1].Unidad);
  Assert.IsTrue(LPlan.ConCarpetaDePruebas);
end;

procedure TTestsPlanDeCambio.CuentaDependientesYPruebas;
var
  LPlan: TPlanDeCambio;
begin
  LPlan := TPlanes.Construir(1, Raiz + '\proy', 'mostrar los hallazgos guardados en el panel', 8);
  Assert.AreEqual(1, LPlan.Unidades[0].Dependientes, 'Paneles usa Hallazgos');
  Assert.AreEqual(0, LPlan.Unidades[1].Dependientes, 'nadie usa Paneles');
  Assert.AreEqual(1, Integer(Length(LPlan.Unidades[0].Pruebas)), 'Tests.Hallazgos la nombra');
  Assert.AreEqual('MiGuguel.Tests.Hallazgos.pas', LPlan.Unidades[0].Pruebas[0]);
end;

procedure TTestsPlanDeCambio.SeNotaLaFaltaDePruebasYLaDecisionAbierta;
var
  LPlan: TPlanDeCambio;
  LRiesgos: string;
  LRiesgo: string;
begin
  LPlan := TPlanes.Construir(1, Raiz + '\proy', 'mostrar los hallazgos guardados en el panel', 8);
  LRiesgos := '';
  for LRiesgo in LPlan.Unidades[0].Riesgos do
    LRiesgos := LRiesgos + LRiesgo + ' | ';
  Assert.IsTrue(Pos('decisión', LRiesgos) > 0, 'Hallazgos tiene una decisión abierta: ' + LRiesgos);
  LRiesgos := '';
  for LRiesgo in LPlan.Unidades[1].Riesgos do
    LRiesgos := LRiesgos + LRiesgo + ' | ';
  Assert.IsTrue(Pos('ninguna prueba', LRiesgos) > 0, 'Paneles no tiene pruebas: ' + LRiesgos);
end;

procedure TTestsPlanDeCambio.UnaTareaSinVocabularioComunNoProponeNada;
var
  LPlan: TPlanDeCambio;
begin
  LPlan := TPlanes.Construir(1, Raiz + '\proy', 'zzzqqq xyzzy', 8);
  Assert.AreEqual(0, Integer(Length(LPlan.Unidades)));
  Assert.IsTrue(Integer(Length(LPlan.Palabras)) > 0);
end;

procedure TTestsPlanDeCambio.LasPruebasNoSalenComoUnidadesAfectadas;
var
  LPlan: TPlanDeCambio;
  LUnidad: TUnidadDelPlan;
begin
  // La tarea nombra «hallazgos», como MiGuguel.Tests.Hallazgos: la prueba sale en las pruebas, no entre las afectadas.
  LPlan := TPlanes.Construir(1, Raiz + '\proy', 'mostrar los hallazgos guardados en el panel', 8);
  for LUnidad in LPlan.Unidades do
    Assert.AreNotEqual('MiGuguel.Tests.Hallazgos', LUnidad.Unidad, 'una unidad de tests\ no es una unidad afectada');
  Assert.AreEqual(2, Integer(Length(LPlan.Unidades)), 'quedan las dos de código');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsOrdenDeEdicion);
  TDUnitX.RegisterTestFixture(TTestsPlanDeCambio);

end.