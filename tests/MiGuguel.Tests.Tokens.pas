// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Tokens;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsTokens = class
  public
    [Test] procedure ElCosteUsaElPrecioDeCadaClase;
    [Test] procedure UnModeloParecidoNoPrestaSuPrecio;
    [Test]
    [TestCase('Faltan precios', 'claude-x=4/5/8/20')]
    [TestCase('Sin modelo', '=4/5/8/0.2/20')]
    [TestCase('No es un numero', 'claude-x=4/5/8/gratis/20')]
    procedure LosPreciosMalEscritosSeRechazan(const ATexto: string);
    [Test] procedure SumarJuntaPorModeloSinTocarElOriginal;
    [Test]
    [TestCase('Cero', '0;0', ';')]
    [TestCase('Justo', '999;999', ';')]
    [TestCase('Miles', '12345;12,3 k', ';')]
    [TestCase('Millones', '69124197;69,1 M', ';')]
    procedure LasCantidadesSeLeen(ACantidad: Int64; const AEsperado: string);
  end;

implementation

uses
  MiGuguel.Nucleo.Tokens;

function Precios(const ATexto: string): TArray<TPrecioModelo>;
var
  LMal: string;
begin
  Assert.IsTrue(TTokens.LeerPrecios(ATexto, Result, LMal), LMal);
end;

function Tokens(const AModelo: string; AEntrada, A5m, A1h, ALectura, ASalida: Int64): TTokensModelo;
begin
  Result.Modelo := AModelo;
  Result.Entrada := AEntrada;
  Result.Escritura5m := A5m;
  Result.Escritura1h := A1h;
  Result.Lectura := ALectura;
  Result.Salida := ASalida;
end;

procedure TTestsTokens.ElCosteUsaElPrecioDeCadaClase;
var
  LDolares: Double;
begin
  Assert.IsTrue(TTokens.Coste(Tokens('claude-x', 1000000, 2000000, 3000000, 10000000, 500000),
    Precios(' claude-x = 4/5/8/0.20/20 , '), LDolares));
  // 4 + 10 + 24 + 2 + 10.
  Assert.AreEqual(Double(50), LDolares, 0.0001);
end;

procedure TTestsTokens.UnModeloParecidoNoPrestaSuPrecio;
var
  LDolares: Double;
begin
  Assert.IsFalse(TTokens.Coste(Tokens('claude-opus-5-6', 1, 0, 0, 0, 0), Precios('claude-opus-5=5/6.25/10/0.5/25'), LDolares));
  Assert.IsTrue(TTokens.Coste(Tokens('claude-haiku-4-5-20251001', 1, 0, 0, 0, 0), Precios('claude-haiku-4-5=1/1.25/2/0.1/5'),
    LDolares), 'el mismo modelo con su fecha');
end;

procedure TTestsTokens.LosPreciosMalEscritosSeRechazan(const ATexto: string);
var
  LPrecios: TArray<TPrecioModelo>;
  LMal: string;
begin
  Assert.IsFalse(TTokens.LeerPrecios('bien=1/1/1/1/1,' + ATexto, LPrecios, LMal));
  Assert.AreEqual(ATexto, LMal);
end;

procedure TTestsTokens.SumarJuntaPorModeloSinTocarElOriginal;
var
  LUnos, LSuma: TArray<TTokensModelo>;
begin
  LUnos := [Tokens('a', 1, 2, 3, 4, 5)];
  LSuma := TTokens.Sumar(LUnos, [Tokens('A', 1, 1, 1, 1, 1), Tokens('b', 7, 0, 0, 0, 7)]);
  Assert.AreEqual(2, Integer(Length(LSuma)));
  Assert.AreEqual(Int64(14), LSuma[0].EntradaTotal);
  Assert.AreEqual(Int64(6), LSuma[0].Salida);
  Assert.AreEqual(Int64(5), LUnos[0].Salida);
end;

procedure TTestsTokens.LasCantidadesSeLeen(ACantidad: Int64; const AEsperado: string);
begin
  Assert.AreEqual(AEsperado, TTokens.EnCorto(ACantidad));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsTokens);

end.
