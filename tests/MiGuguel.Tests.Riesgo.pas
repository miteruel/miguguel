// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Riesgo;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Puntuación de riesgo de cambio y formato del borrador de revisión.</summary>
  [TestFixture]
  TTestsRiesgoRevision = class
  public
    [Test] procedure PuntuacionDeLasSenalesPonderadas;
    [Test] procedure UnaSenalSinMaximoNoSuma;
    [Test] procedure ElBorradorLlevaLasTresSecciones;
    [Test] procedure SinCambiosLoDiceEnElBorrador;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.BorradorRevision,
  MiGuguel.Busqueda.Riesgo;

procedure TTestsRiesgoRevision.PuntuacionDeLasSenalesPonderadas;
var
  LSenales, LMaximos: TSenalesCarpeta;
begin
  LMaximos.Dependientes := 10;
  LMaximos.Cambios := 10;
  LMaximos.Derivas := 10;
  LSenales.Dependientes := 10;
  LSenales.Cambios := 0;
  LSenales.Derivas := 0;
  Assert.AreEqual(40, TRiesgoCarpeta.Puntuar(LSenales, LMaximos), 'solo dependientes: 40');
  LSenales.Cambios := 10;
  LSenales.Derivas := 10;
  Assert.AreEqual(100, TRiesgoCarpeta.Puntuar(LSenales, LMaximos), 'todas al máximo: 100');
end;

procedure TTestsRiesgoRevision.UnaSenalSinMaximoNoSuma;
var
  LSenales, LMaximos: TSenalesCarpeta;
begin
  LMaximos.Dependientes := 0;
  LMaximos.Cambios := 4;
  LMaximos.Derivas := 0;
  LSenales.Dependientes := 3;
  LSenales.Cambios := 2;
  LSenales.Derivas := 1;
  Assert.AreEqual(15, TRiesgoCarpeta.Puntuar(LSenales, LMaximos), 'solo cambios cuenta: 2 de 4 es 15');
end;

procedure TTestsRiesgoRevision.ElBorradorLlevaLasTresSecciones;
var
  LCambios: TArray<TCambioRevision>;
  LDependientes: TArray<TDependienteRevision>;
  LTexto: string;
begin
  SetLength(LCambios, 1);
  LCambios[0].Ruta := 'pagos.pas';
  LCambios[0].Unidad := 'pagos';
  LCambios[0].Resumen := 'Calcula el total.';
  LCambios[0].CarpetaRuta := 'C:\proy\src';
  LCambios[0].CarpetaResumen := 'Módulos de facturación.';
  SetLength(LDependientes, 1);
  LDependientes[0].Ruta := 'informes.pas';
  LDependientes[0].Unidad := 'pagos';
  LTexto := TRevision.Markdown('proy', LCambios, LDependientes, ['pagos']);
  Assert.IsTrue(Pos('## Qué cambia', LTexto) > 0);
  Assert.IsTrue(Pos('## Qué revisar', LTexto) > 0);
  Assert.IsTrue(Pos('informes.pas usa `pagos`', LTexto) > 0);
  Assert.IsTrue(Pos('1. `pagos`', LTexto) > 0);
end;

procedure TTestsRiesgoRevision.SinCambiosLoDiceEnElBorrador;
var
  LTexto: string;
begin
  LTexto := TRevision.Markdown('proy', nil, nil, nil);
  Assert.IsTrue(Pos('no tiene unidades cambiadas', LTexto) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRiesgoRevision);

end.
