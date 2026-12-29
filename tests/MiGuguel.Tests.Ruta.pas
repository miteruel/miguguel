// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Ruta;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Orden de lectura: primero lo que no depende de nada indexado, y los ciclos al final.</summary>
  [TestFixture]
  TTestsRutaLectura = class
  public
    [Test] procedure LasBasesVanAntesQueQuienLasUsa;
    [Test] procedure LosCiclosVanAlFinalPorNombre;
    [Test] procedure IgnoraDependenciasDeUnidadesNoIndexadas;
  end;

implementation

uses
  MiGuguel.Busqueda.Ruta;

procedure TTestsRutaLectura.LasBasesVanAntesQueQuienLasUsa;
var
  LOrden: TArray<string>;
begin
  // c usa b, b usa a: el orden de lectura es a, b, c.
  LOrden := TRutaLectura.Ordenar(['c', 'b', 'a'],
    [TArista.Create('c', 'b'), TArista.Create('b', 'a')]);
  Assert.AreEqual(3, Integer(Length(LOrden)));
  Assert.AreEqual('a', LOrden[0]);
  Assert.AreEqual('b', LOrden[1]);
  Assert.AreEqual('c', LOrden[2]);
end;

procedure TTestsRutaLectura.LosCiclosVanAlFinalPorNombre;
var
  LOrden: TArray<string>;
begin
  // x e y se usan entre sí; z no depende de nadie y va primero.
  LOrden := TRutaLectura.Ordenar(['y', 'x', 'z'],
    [TArista.Create('x', 'y'), TArista.Create('y', 'x')]);
  Assert.AreEqual('z', LOrden[0]);
  Assert.AreEqual('x', LOrden[1], 'en el ciclo, el nombre menor primero');
  Assert.AreEqual('y', LOrden[2]);
end;

procedure TTestsRutaLectura.IgnoraDependenciasDeUnidadesNoIndexadas;
var
  LOrden: TArray<string>;
begin
  // System.SysUtils no está indexada: no cuenta como dependencia, y no aparece en el orden.
  LOrden := TRutaLectura.Ordenar(['a', 'b'],
    [TArista.Create('b', 'system.sysutils'), TArista.Create('b', 'a')]);
  Assert.AreEqual(2, Integer(Length(LOrden)));
  Assert.AreEqual('a', LOrden[0]);
  Assert.AreEqual('b', LOrden[1]);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRutaLectura);

end.
