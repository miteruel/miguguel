// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.FalsosPositivos;

// falsos_positivos_de: el veredicto por detector. Función pura: sin base de datos.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsFalsosPositivos = class
  public
    [Test] procedure SinCincoDecisionesNoJuzga;
    [Test] procedure LaMayoriaFalsaConvieneAjustar;
    [Test] procedure LaMitadFalsaTambienConvieneAjustar;
    [Test] procedure LaMayoriaAciertaNoSeAjusta;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.FalsosPositivos;

procedure TTestsFalsosPositivos.SinCincoDecisionesNoJuzga;
begin
  Assert.IsTrue(Pos('pocos casos', TFalsosPositivos.Veredicto(2, 2)) > 0, 'cuatro decisiones: no basta');
  Assert.IsTrue(Pos('pocos casos', TFalsosPositivos.Veredicto(0, 0)) > 0, 'sin decisiones');
end;

procedure TTestsFalsosPositivos.LaMayoriaFalsaConvieneAjustar;
begin
  Assert.IsTrue(Pos('conviene ajustar', TFalsosPositivos.Veredicto(2, 4)) > 0, 'cuatro de seis son falsos positivos');
end;

procedure TTestsFalsosPositivos.LaMitadFalsaTambienConvieneAjustar;
begin
  Assert.IsTrue(Pos('conviene ajustar', TFalsosPositivos.Veredicto(3, 3)) > 0, 'la mitad: se considera ajustar');
end;

procedure TTestsFalsosPositivos.LaMayoriaAciertaNoSeAjusta;
begin
  Assert.IsTrue(Pos('acierta', TFalsosPositivos.Veredicto(4, 1)) > 0, 'una de cinco es falsa');
  Assert.IsTrue(Pos('acierta', TFalsosPositivos.Veredicto(3, 2)) > 0, 'dos de cinco es falsa');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsFalsosPositivos);

end.