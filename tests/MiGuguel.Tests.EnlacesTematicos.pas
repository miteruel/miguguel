// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.EnlacesTematicos;

// Enlaces por temas: cada tema tiene secciones y enlaces, todas las direcciones son https, ninguna se repite y los temas
// desconocidos no devuelven nada.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsEnlacesTematicos = class
  public
    [Test] procedure HayTresTemasConTitulo;
    [Test] procedure CadaTemaTieneSeccionesYEnlaces;
    [Test] procedure TodasLasDireccionesSonHttpsYTienenTexto;
    [Test] procedure NingunaDireccionSeRepite;
    [Test] procedure UnTemaDesconocidoNoExiste;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.Enlaces;

procedure TTestsEnlacesTematicos.HayTresTemasConTitulo;
var
  LTema: string;
begin
  Assert.AreEqual(3, Integer(Length(TEnlaces.Temas)), 'herramientas, delphi e ia');
  for LTema in TEnlaces.Temas do
    Assert.IsTrue(TEnlaces.TituloTema(LTema) <> '', LTema + ': tiene titulo');
end;

procedure TTestsEnlacesTematicos.CadaTemaTieneSeccionesYEnlaces;
var
  LTema: string;
  LSeccion: TSeccionEnlaces;
begin
  for LTema in TEnlaces.Temas do
  begin
    Assert.IsTrue(Length(TEnlaces.Secciones(LTema)) > 0, LTema + ': tiene secciones');
    for LSeccion in TEnlaces.Secciones(LTema) do
    begin
      Assert.IsTrue(LSeccion.Titulo <> '', LTema + ': la seccion tiene titulo');
      Assert.IsTrue(Length(LSeccion.Enlaces) > 0, LSeccion.Titulo + ': tiene enlaces');
    end;
  end;
end;

procedure TTestsEnlacesTematicos.TodasLasDireccionesSonHttpsYTienenTexto;
var
  LTema: string;
  LSeccion: TSeccionEnlaces;
  LEnlace: TEnlace;
begin
  for LTema in TEnlaces.Temas do
    for LSeccion in TEnlaces.Secciones(LTema) do
      for LEnlace in LSeccion.Enlaces do
      begin
        Assert.IsTrue(LEnlace.Url.StartsWith('https://'), LEnlace.Titulo + ': ' + LEnlace.Url);
        Assert.IsTrue(LEnlace.Titulo <> '', LEnlace.Url + ': tiene titulo');
        Assert.IsTrue(LEnlace.Descripcion <> '', LEnlace.Titulo + ': tiene descripcion');
      end;
end;

procedure TTestsEnlacesTematicos.NingunaDireccionSeRepite;
var
  LVistas: TArray<string>;
  LTema, LUrl: string;
  LSeccion: TSeccionEnlaces;
  LEnlace: TEnlace;
  I: Integer;
begin
  LVistas := nil;
  for LTema in TEnlaces.Temas do
    for LSeccion in TEnlaces.Secciones(LTema) do
      for LEnlace in LSeccion.Enlaces do
      begin
        LUrl := LowerCase(LEnlace.Url);
        for I := 0 to Integer(High(LVistas)) do
          Assert.AreNotEqual(LUrl, LVistas[I], 'direccion repetida: ' + LUrl);
        SetLength(LVistas, Length(LVistas) + 1);
        LVistas[High(LVistas)] := LUrl;
      end;
end;

procedure TTestsEnlacesTematicos.UnTemaDesconocidoNoExiste;
begin
  Assert.IsFalse(TEnlaces.EsTema('nope'));
  Assert.AreEqual('', TEnlaces.TituloTema('nope'));
  Assert.AreEqual(0, Integer(Length(TEnlaces.Secciones('nope'))));
  Assert.IsTrue(TEnlaces.EsTema('DELPHI'), 'sin distinguir mayusculas');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEnlacesTematicos);

end.
