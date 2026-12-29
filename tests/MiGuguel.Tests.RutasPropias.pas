// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.RutasPropias;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsRutasPropias = class
  public
    [Test] procedure LaBaseActivaEsPropia;
    [Test] procedure LaCarpetaDatosEsPropia;
    [Test] procedure UnArchivoCualquieraNoEsPropio;
    [Test] procedure UnaBaseConOtroNombreFueraDeDatosNoEsPropia;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.RutasPropias;

const
  Carpeta = 'C:\app\';

procedure TTestsRutasPropias.LaBaseActivaEsPropia;
begin
  TRutasPropias.Fijar('C:\otra\base2.db', Carpeta);
  Assert.IsTrue(TRutasPropias.EsPropia('C:\otra\base2.db'));
end;

procedure TTestsRutasPropias.LaCarpetaDatosEsPropia;
begin
  TRutasPropias.Fijar('C:\otra\base2.db', Carpeta);
  Assert.IsTrue(TRutasPropias.EsPropia('C:\app\datos\bases\proyecto-b.db'));
end;

procedure TTestsRutasPropias.UnArchivoCualquieraNoEsPropio;
begin
  TRutasPropias.Fijar('C:\otra\base2.db', Carpeta);
  Assert.IsFalse(TRutasPropias.EsPropia('C:\proyecto\src\MiGuguel.Nucleo.pas'));
end;

procedure TTestsRutasPropias.UnaBaseConOtroNombreFueraDeDatosNoEsPropia;
begin
  TRutasPropias.Fijar('C:\otra\base2.db', Carpeta);
  Assert.IsFalse(TRutasPropias.EsPropia('C:\proyecto\notas.db'), 'solo cuentan la base activa, datos\ y miguguel.db');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRutasPropias);

end.