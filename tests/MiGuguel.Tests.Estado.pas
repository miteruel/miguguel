// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Estado;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsFormato = class
  public
    [Test] procedure TamanoEnBytesKilobytesYMegabytes;
    [Test] procedure TamanoUsaComaDecimalYGigabytes;
    [Test] procedure ModeloDescargadoAceptaLaVarianteLatest;
    [Test] procedure ModeloDescargadoNoConfundePEtiquetas;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.Formato;

procedure TTestsFormato.TamanoEnBytesKilobytesYMegabytes;
begin
  Assert.AreEqual('0 B', TFormato.Tamano(0));
  Assert.AreEqual('512 B', TFormato.Tamano(512));
  Assert.AreEqual('1,0 KB', TFormato.Tamano(1024));
  Assert.AreEqual('1,5 KB', TFormato.Tamano(1536));
  Assert.AreEqual('5,0 MB', TFormato.Tamano(5242880));
end;

procedure TTestsFormato.TamanoUsaComaDecimalYGigabytes;
begin
  Assert.AreEqual('3,0 GB', TFormato.Tamano(Int64(3) * 1024 * 1024 * 1024));
  Assert.IsFalse(TFormato.Tamano(1536).Contains('.'), 'nada de punto decimal');
end;

procedure TTestsFormato.ModeloDescargadoAceptaLaVarianteLatest;
var
  LNombres: TArray<string>;
begin
  LNombres := ['nomic-embed-text:latest', 'llama3.2:latest'];
  Assert.IsTrue(TFormato.ModeloDescargado('nomic-embed-text', LNombres), 'sin etiqueta: equivale a :latest');
  Assert.IsTrue(TFormato.ModeloDescargado('llama3.2:latest', LNombres), 'nombre exacto');
  Assert.IsFalse(TFormato.ModeloDescargado('', LNombres), 'modelo vacío no está descargado');
end;

procedure TTestsFormato.ModeloDescargadoNoConfundePEtiquetas;
var
  LNombres: TArray<string>;
begin
  LNombres := ['nomic-embed-text:latest', 'llama3.2:latest'];
  Assert.IsFalse(TFormato.ModeloDescargado('nomic-embed-text:v1.5', LNombres), 'otra etiqueta no cuenta');
  Assert.IsFalse(TFormato.ModeloDescargado('llama', LNombres), 'un prefijo no cuenta');
  Assert.IsFalse(TFormato.ModeloDescargado('llama3.2', []), 'sin modelos descargados');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsFormato);

end.
