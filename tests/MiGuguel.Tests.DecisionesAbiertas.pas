// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.DecisionesAbiertas;

// decisiones_abiertas: el convenio de «[abierta]» y «[cerrada]» (puro) y el recuento de lo que depende de una unidad.

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Tests.BaseIndice;

type
  [TestFixture]
  TTestsConvenioDecisiones = class
  public
    [Test] procedure ReconoceLasMarcasSinImportarMayusculas;
    [Test] procedure QuitaLaMarcaDelTexto;
    [Test] procedure ReconoceUnCierreConIdOSinEl;
    [Test] procedure UnaAbiertaSinCierreSigueAbierta;
    [Test] procedure UnCierreConIdCierraSoloEsa;
    [Test] procedure UnCierreSinIdCierraTodasLasAnterioresDelArchivo;
    [Test] procedure UnCierreNoCierraLoPosterior;
    [Test] procedure UnCierreDeOtroArchivoNoCuenta;
    [Test] procedure UnCierreQueApuntaAUnIdInexistenteNoCierraNada;
    [Test] procedure LasDecisionesNormalesNoSonAbiertas;
    [Test] procedure CuentaLosDiasYOrdenaPorAntiguedad;
  end;

  [TestFixture]
  TTestsDependientesDeUnaDecision = class(TBaseIndice)
  protected
    procedure Montar; override;
  public
    [Test] procedure CuentaLosArchivosQueUsanLaUnidad;
    [Test] procedure UnArchivoQueNadieUsaTieneCero;
    [Test] procedure LosArchivosDeTestsNoCuentan;
    [Test] procedure ElTrabajoCeroCuentaEnTodosLosTrabajos;
  end;

implementation

uses
  System.DateUtils,
  System.SysUtils,
  MiGuguel.Busqueda.DecisionesAbiertas,
  MiGuguel.Datos.Decisiones;

function D(AId: Integer; const ARuta, ATexto, ACreada: string): TDecision;
begin
  Result.Id := AId;
  Result.Ruta := ARuta;
  Result.Texto := ATexto;
  Result.Autor := 'alguien';
  Result.Creada := ACreada;
end;

{ TTestsConvenioDecisiones }

procedure TTestsConvenioDecisiones.ReconoceLasMarcasSinImportarMayusculas;
begin
  Assert.IsTrue(TDecisionesAbiertas.EsAbierta('[abierta] ¿Archivar?'));
  Assert.IsTrue(TDecisionesAbiertas.EsAbierta('  [Abierta] con espacios delante'));
  Assert.IsTrue(TDecisionesAbiertas.EsAbierta('[PENDIENTE] otra forma'));
  Assert.IsFalse(TDecisionesAbiertas.EsAbierta('una decisión normal'));
  Assert.IsFalse(TDecisionesAbiertas.EsAbierta('hablo de la [abierta] en medio'));
end;

procedure TTestsConvenioDecisiones.QuitaLaMarcaDelTexto;
begin
  Assert.AreEqual('¿Archivar DJsonSchema?', TDecisionesAbiertas.QuitarMarca('[abierta] ¿Archivar DJsonSchema?'));
  Assert.AreEqual('sin marca', TDecisionesAbiertas.QuitarMarca('sin marca'));
end;

procedure TTestsConvenioDecisiones.ReconoceUnCierreConIdOSinEl;
var
  LId: Integer;
begin
  Assert.IsTrue(TDecisionesAbiertas.EsCierre('[cerrada #12] hecho', LId));
  Assert.AreEqual(12, LId);
  Assert.IsTrue(TDecisionesAbiertas.EsCierre('[cerrada] hecho', LId));
  Assert.AreEqual(0, LId, 'sin id: cierra todas las anteriores');
  Assert.IsFalse(TDecisionesAbiertas.EsCierre('[abierta] no es un cierre', LId));
end;

procedure TTestsConvenioDecisiones.UnaAbiertaSinCierreSigueAbierta;
var
  LAbiertas: TArray<TDecisionAbierta>;
begin
  LAbiertas := TDecisionesAbiertas.Abiertas([D(1, 'a.pas', '[abierta] ¿Qué hacemos?', '2026-11-01 10:00:00')], EncodeDate(2026, 11, 13));
  Assert.AreEqual(1, Integer(Length(LAbiertas)));
  Assert.AreEqual('¿Qué hacemos?', LAbiertas[0].Texto, 'sin la marca');
  Assert.AreEqual(-1, LAbiertas[0].Bloquea, 'la parte pura no cuenta dependientes');
end;

procedure TTestsConvenioDecisiones.UnCierreConIdCierraSoloEsa;
var
  LAbiertas: TArray<TDecisionAbierta>;
begin
  LAbiertas := TDecisionesAbiertas.Abiertas([
    D(1, 'a.pas', '[abierta] uno', '2026-11-01 10:00:00'),
    D(2, 'a.pas', '[abierta] dos', '2026-11-02 10:00:00'),
    D(3, 'a.pas', '[cerrada #1] resuelta', '2026-11-05 10:00:00')], EncodeDate(2026, 11, 13));
  Assert.AreEqual(1, Integer(Length(LAbiertas)));
  Assert.AreEqual(2, LAbiertas[0].Id, 'solo se cerró la 1');
end;

procedure TTestsConvenioDecisiones.UnCierreSinIdCierraTodasLasAnterioresDelArchivo;
var
  LAbiertas: TArray<TDecisionAbierta>;
begin
  LAbiertas := TDecisionesAbiertas.Abiertas([
    D(1, 'b.pas', '[abierta] uno', '2026-11-01 10:00:00'),
    D(2, 'b.pas', '[abierta] dos', '2026-11-02 10:00:00'),
    D(3, 'b.pas', '[cerrada] todo resuelto', '2026-11-05 10:00:00')], EncodeDate(2026, 11, 13));
  Assert.AreEqual(0, Integer(Length(LAbiertas)));
end;

procedure TTestsConvenioDecisiones.UnCierreNoCierraLoPosterior;
var
  LAbiertas: TArray<TDecisionAbierta>;
begin
  LAbiertas := TDecisionesAbiertas.Abiertas([
    D(1, 'b.pas', '[cerrada] resuelto lo anterior', '2026-11-01 10:00:00'),
    D(2, 'b.pas', '[abierta] duda nueva', '2026-11-05 10:00:00')], EncodeDate(2026, 11, 13));
  Assert.AreEqual(1, Integer(Length(LAbiertas)), 'la duda es posterior al cierre');
end;

procedure TTestsConvenioDecisiones.UnCierreDeOtroArchivoNoCuenta;
var
  LAbiertas: TArray<TDecisionAbierta>;
begin
  LAbiertas := TDecisionesAbiertas.Abiertas([
    D(1, 'a.pas', '[abierta] duda', '2026-11-01 10:00:00'),
    D(2, 'b.pas', '[cerrada] sin id, pero de otro archivo', '2026-11-05 10:00:00')], EncodeDate(2026, 11, 13));
  Assert.AreEqual(1, Integer(Length(LAbiertas)));
end;

procedure TTestsConvenioDecisiones.UnCierreQueApuntaAUnIdInexistenteNoCierraNada;
var
  LAbiertas: TArray<TDecisionAbierta>;
begin
  LAbiertas := TDecisionesAbiertas.Abiertas([
    D(1, 'a.pas', '[abierta] duda', '2026-11-01 10:00:00'),
    D(2, 'a.pas', '[cerrada #99] apunta a la nada', '2026-11-05 10:00:00')], EncodeDate(2026, 11, 13));
  Assert.AreEqual(1, Integer(Length(LAbiertas)));
end;

procedure TTestsConvenioDecisiones.LasDecisionesNormalesNoSonAbiertas;
begin
  Assert.AreEqual(0, Integer(Length(TDecisionesAbiertas.Abiertas([D(1, 'a.pas', 'se deja como está porque sí', '2026-11-01 10:00:00')],
    EncodeDate(2026, 11, 13)))));
end;

procedure TTestsConvenioDecisiones.CuentaLosDiasYOrdenaPorAntiguedad;
var
  LAbiertas: TArray<TDecisionAbierta>;
begin
  // Llegan al revés: la más antigua debe salir primera.
  LAbiertas := TDecisionesAbiertas.Abiertas([
    D(2, 'b.pas', '[abierta] reciente', '2026-11-12 09:00:00'),
    D(1, 'a.pas', '[abierta] antigua', '2026-11-03 09:00:00')], EncodeDate(2026, 11, 13));
  Assert.AreEqual(2, Integer(Length(LAbiertas)));
  Assert.AreEqual('antigua', LAbiertas[0].Texto);
  Assert.AreEqual(10, LAbiertas[0].Dias, 'del 3 al 13 de noviembre');
  Assert.AreEqual(1, LAbiertas[1].Dias);
end;

{ TTestsDependientesDeUnaDecision }

procedure TTestsDependientesDeUnaDecision.Montar;
begin
  Escribir(Raiz + '\proy\base.pas', 'unit base;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Raiz + '\proy\uno.pas', 'unit uno;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'uses base;' +
    sLineBreak + 'end.');
  Escribir(Raiz + '\proy\dos.pas', 'unit dos;' + sLineBreak + 'interface' + sLineBreak + 'uses base;' + sLineBreak + 'implementation' +
    sLineBreak + 'end.');
  // Un archivo de tests que también usa base: no cuenta como dependiente.
  Escribir(Raiz + '\proy\tests\prueba.pas', 'unit prueba;' + sLineBreak + 'interface' + sLineBreak + 'uses base;' + sLineBreak + 'implementation' +
    sLineBreak + 'end.');
  CrearEIndexar('proy', Raiz + '\proy', ['pas']);
end;

procedure TTestsDependientesDeUnaDecision.CuentaLosArchivosQueUsanLaUnidad;
begin
  Assert.AreEqual(2, TDecisionesAbiertas.ContarDependientes(1, Raiz + '\proy\base.pas'), 'uno.pas y dos.pas usan base');
end;

procedure TTestsDependientesDeUnaDecision.UnArchivoQueNadieUsaTieneCero;
begin
  Assert.AreEqual(0, TDecisionesAbiertas.ContarDependientes(1, Raiz + '\proy\uno.pas'));
end;

procedure TTestsDependientesDeUnaDecision.LosArchivosDeTestsNoCuentan;
begin
  // uno.pas, dos.pas y tests\prueba.pas usan base, pero el de tests no cuenta.
  Assert.AreEqual(2, TDecisionesAbiertas.ContarDependientes(1, Raiz + '\proy\base.pas'));
end;

procedure TTestsDependientesDeUnaDecision.ElTrabajoCeroCuentaEnTodosLosTrabajos;
begin
  // /decisiones no es de un trabajo: con 0 se cuenta en todos, y aquí hay uno solo.
  Assert.AreEqual(TDecisionesAbiertas.ContarDependientes(1, Raiz + '\proy\base.pas'), TDecisionesAbiertas.ContarDependientes(0, Raiz + '\proy\base.pas'));
  Assert.AreEqual(0, TDecisionesAbiertas.ContarDependientes(99, Raiz + '\proy\base.pas'), 'un trabajo que no existe no cuenta nada');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsConvenioDecisiones);
  TDUnitX.RegisterTestFixture(TTestsDependientesDeUnaDecision);

end.