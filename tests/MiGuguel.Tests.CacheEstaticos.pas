// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CacheEstaticos;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsCacheEstaticos = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ElEtagEsEstableYCambiaConElArchivo;
    [Test] procedure UnArchivoQueNoExisteNoTieneEtag;
    [Test] procedure CoincideConLaEtiquetaExacta;
    [Test] procedure CoincideAdmiteVariasDebilesYComodin;
    [Test] procedure UnaCabeceraVaciaOAjenaNoCoincide;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Web.CacheEstaticos;

procedure TTestsCacheEstaticos.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-cache-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsCacheEstaticos.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsCacheEstaticos.ElEtagEsEstableYCambiaConElArchivo;
var
  LArchivo, LAntes: string;
begin
  LArchivo := TPath.Combine(FCarpeta, 'tema.css');
  TFile.WriteAllText(LArchivo, 'body { color: red }');
  LAntes := TCacheEstaticos.EtagDe(LArchivo);
  Assert.IsTrue(LAntes.StartsWith('"') and LAntes.EndsWith('"'), 'va entre comillas');
  Assert.AreEqual(LAntes, TCacheEstaticos.EtagDe(LArchivo), 'sin cambios, la misma etiqueta');
  TFile.WriteAllText(LArchivo, 'body { color: blue; margin: 0 }');
  Assert.AreNotEqual(LAntes, TCacheEstaticos.EtagDe(LArchivo), 'otro contenido, otra etiqueta');
end;

procedure TTestsCacheEstaticos.UnArchivoQueNoExisteNoTieneEtag;
begin
  Assert.AreEqual('', TCacheEstaticos.EtagDe(TPath.Combine(FCarpeta, 'no-existe.css')));
end;

procedure TTestsCacheEstaticos.CoincideConLaEtiquetaExacta;
begin
  Assert.IsTrue(TCacheEstaticos.Coincide('"abc-123"', '"abc-123"'));
  Assert.IsFalse(TCacheEstaticos.Coincide('"abc-124"', '"abc-123"'), 'otra etiqueta: hay que enviar el archivo');
end;

procedure TTestsCacheEstaticos.CoincideAdmiteVariasDebilesYComodin;
begin
  Assert.IsTrue(TCacheEstaticos.Coincide('"x", "abc-123" , "y"', '"abc-123"'), 'una entre varias');
  Assert.IsTrue(TCacheEstaticos.Coincide('W/"abc-123"', '"abc-123"'), 'etiqueta débil');
  Assert.IsTrue(TCacheEstaticos.Coincide('*', '"abc-123"'), 'comodín');
end;

procedure TTestsCacheEstaticos.UnaCabeceraVaciaOAjenaNoCoincide;
begin
  Assert.IsFalse(TCacheEstaticos.Coincide('', '"abc-123"'), 'sin cabecera, se envía el archivo');
  Assert.IsFalse(TCacheEstaticos.Coincide('"abc-123"', ''), 'sin etiqueta propia, nunca hay 304');
  Assert.IsFalse(TCacheEstaticos.Coincide('"otra"', '"abc-123"'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCacheEstaticos);

end.