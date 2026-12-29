// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Paquete;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsPaquete = class
  strict private
    FRaiz: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SinCarpetaDescargasNoHayPaquete;
    [Test] procedure ElPaqueteMasRecienteGana;
    [Test] procedure SoloCuentanLosZipDeMiGuguel;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Web.Controladores.Paquete;

procedure TTestsPaquete.Preparar;
begin
  FRaiz := TPath.Combine(TPath.GetTempPath, 'miguguel-paquete-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FRaiz);
end;

procedure TTestsPaquete.Limpiar;
begin
  if TDirectory.Exists(FRaiz) then
    TDirectory.Delete(FRaiz, True);
end;

procedure TTestsPaquete.SinCarpetaDescargasNoHayPaquete;
var
  LRuta: string;
begin
  Assert.IsFalse(TControladorPaquete.RutaUltimoPaquete(FRaiz, LRuta));
end;

procedure TTestsPaquete.ElPaqueteMasRecienteGana;
var
  LCarpeta, LRuta: string;
begin
  LCarpeta := TPath.Combine(FRaiz, 'descargas');
  TDirectory.CreateDirectory(LCarpeta);
  TFile.WriteAllText(TPath.Combine(LCarpeta, 'MiGuguel-1.0.zip'), 'viejo');
  TFile.SetLastWriteTime(TPath.Combine(LCarpeta, 'MiGuguel-1.0.zip'), Now - 2);
  TFile.WriteAllText(TPath.Combine(LCarpeta, 'MiGuguel-1.1.zip'), 'nuevo');

  Assert.IsTrue(TControladorPaquete.RutaUltimoPaquete(FRaiz, LRuta));
  Assert.AreEqual('MiGuguel-1.1.zip', TPath.GetFileName(LRuta));
end;

procedure TTestsPaquete.SoloCuentanLosZipDeMiGuguel;
var
  LCarpeta, LRuta: string;
begin
  LCarpeta := TPath.Combine(FRaiz, 'descargas');
  TDirectory.CreateDirectory(LCarpeta);
  TFile.WriteAllText(TPath.Combine(LCarpeta, 'otra-cosa.zip'), 'x');
  TFile.WriteAllText(TPath.Combine(LCarpeta, 'MiGuguel-1.0.txt'), 'x');
  Assert.IsFalse(TControladorPaquete.RutaUltimoPaquete(FRaiz, LRuta), 'solo MiGuguel-*.zip');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPaquete);

end.
