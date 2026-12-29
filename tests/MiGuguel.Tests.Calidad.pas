// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Calidad;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsCalidad = class
  public
    [Test] procedure NumerosDeUnaCifraNoCuentan;
    [Test] procedure NumerosDeDosCifrasSi;
    [Test] procedure NumerosDentroDeUnIdentificadorNo;
    [Test] procedure TextosDeCuatroONMasCaracteresSi;
    [Test] procedure ElComentarioNoCuenta;
    [Test] procedure LasComillasDobleSeLeenBien;
    [Test] procedure DosTextosEnUnaLineaNoSeMezclan;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Calidad;

procedure TTestsCalidad.NumerosDeUnaCifraNoCuentan;
begin
  Assert.AreEqual(1, Integer(Length(TCalidad.Literales('  if A = 1 then B := 100;'))), 'solo 100');
end;

procedure TTestsCalidad.NumerosDeDosCifrasSi;
var
  LLista: TArray<string>;
begin
  LLista := TCalidad.Literales('  x := 42 + Total * 365;');
  Assert.AreEqual(2, Integer(Length(LLista)));
  Assert.AreEqual('42', LLista[0]);
  Assert.AreEqual('365', LLista[1]);
end;

procedure TTestsCalidad.NumerosDentroDeUnIdentificadorNo;
var
  LLista: TArray<string>;
begin
  LLista := TCalidad.Literales('  Id := Tabla2 + 1234;');
  Assert.AreEqual(1, Integer(Length(LLista)));
  Assert.AreEqual('1234', LLista[0], 'el 2 de Tabla2 forma parte del nombre');
end;

procedure TTestsCalidad.TextosDeCuatroONMasCaracteresSi;
var
  LLista: TArray<string>;
begin
  LLista := TCalidad.Literales('  Caption := ''Guardar datos'';');
  Assert.AreEqual(1, Integer(Length(LLista)));
  Assert.AreEqual('''Guardar datos''', LLista[0]);
  Assert.AreEqual(0, Integer(Length(TCalidad.Literales('  Mensaje := ''ok'';'))), 'dos caracteres son demasiado cortos');
end;

procedure TTestsCalidad.ElComentarioNoCuenta;
begin
  Assert.AreEqual(0, Integer(Length(TCalidad.Literales('  // 999 y ''texto largo'' en un comentario'))));
end;

procedure TTestsCalidad.DosTextosEnUnaLineaNoSeMezclan;
var
  LLista: TArray<string>;
begin
  // Antes salía también « then Valor := », lo que hay entre los dos textos.
  LLista := TCalidad.Literales('  if Nombre = ''Alfa'' then Valor := ''Bravo'';');
  Assert.AreEqual(2, Integer(Length(LLista)), string.Join(' | ', LLista));
  Assert.AreEqual('''Alfa''', LLista[0]);
  Assert.AreEqual('''Bravo''', LLista[1]);
  LLista := TCalidad.Literales('  S := ''it''''s'' + '' and more'';');
  Assert.AreEqual(2, Integer(Length(LLista)), string.Join(' | ', LLista));
  Assert.AreEqual('''it''s''', LLista[0]);
end;

procedure TTestsCalidad.LasComillasDobleSeLeenBien;
var
  LLista: TArray<string>;
begin
  LLista := TCalidad.Literales('  S := ''it''''s fine'';');
  Assert.AreEqual(1, Integer(Length(LLista)));
  Assert.AreEqual('''it''s fine''', LLista[0], 'la comilla doblada es una sola comilla dentro del texto');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCalidad);

end.
