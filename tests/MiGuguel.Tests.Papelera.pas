// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Papelera;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>
  /// La Papelera solo se prueba por sus rechazos: un envío real dejaría restos en la Papelera del usuario cada vez
  /// que se pasan las pruebas.
  /// </summary>
  [TestFixture]
  TTestsPapelera = class
  public
    [Test] procedure UnaRutaVaciaSeRechaza;
    [Test] procedure UnaRutaRelativaSeRechaza;
    [Test] procedure UnaRutaSinUnidadSeRechaza;
    [Test] procedure LosComodinesSeRechazan;
    [Test] procedure LaRaizDeUnaUnidadSeRechaza;
    [Test] procedure UnaRutaAbsolutaNormalSeAcepta;
    [Test] procedure EnviarUnaRutaRechazadaNoLlamaAWindows;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Papelera;

procedure TTestsPapelera.UnaRutaVaciaSeRechaza;
begin
  Assert.AreNotEqual('', TPapelera.MotivoRechazo(''));
  Assert.AreNotEqual('', TPapelera.MotivoRechazo('   '));
end;

procedure TTestsPapelera.UnaRutaRelativaSeRechaza;
begin
  Assert.AreNotEqual('', TPapelera.MotivoRechazo('src\Unidad.pas'));
  Assert.AreNotEqual('', TPapelera.MotivoRechazo('..\otra'));
end;

procedure TTestsPapelera.UnaRutaSinUnidadSeRechaza;
begin
  // «\Windows» cuelga de la unidad actual: sin unidad explícita no se sabe qué se borraría.
  Assert.AreNotEqual('', TPapelera.MotivoRechazo('\Windows'));
end;

procedure TTestsPapelera.LosComodinesSeRechazan;
begin
  Assert.AreNotEqual('', TPapelera.MotivoRechazo('C:\proyecto\*.pas'));
  Assert.AreNotEqual('', TPapelera.MotivoRechazo('C:\proyecto\Unidad?.pas'));
end;

procedure TTestsPapelera.LaRaizDeUnaUnidadSeRechaza;
begin
  Assert.AreNotEqual('', TPapelera.MotivoRechazo('C:\'));
  Assert.AreNotEqual('', TPapelera.MotivoRechazo('D:'));
end;

procedure TTestsPapelera.UnaRutaAbsolutaNormalSeAcepta;
begin
  Assert.AreEqual('', TPapelera.MotivoRechazo('C:\proyecto\src\Unidad.pas'));
  Assert.AreEqual('', TPapelera.MotivoRechazo('\\servidor\recurso\carpeta'));
end;

procedure TTestsPapelera.EnviarUnaRutaRechazadaNoLlamaAWindows;
var
  LCarpeta, LError: string;
begin
  // Un archivo real que casa con el comodín: si Enviar no lo rechazara antes, acabaría en la Papelera.
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-papelera-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(LCarpeta);
  try
    TFile.WriteAllText(TPath.Combine(LCarpeta, 'a.pas'), 'x');
    Assert.IsFalse(TPapelera.Enviar(TPath.Combine(LCarpeta, '*.pas'), LError));
    Assert.AreNotEqual('', LError, 'explica el rechazo');
    Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, 'a.pas')), 'el archivo sigue en su sitio');
  finally
    TDirectory.Delete(LCarpeta, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPapelera);

end.