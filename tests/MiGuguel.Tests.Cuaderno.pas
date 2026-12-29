// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Cuaderno;

// Lista de archivos cambiados del cuaderno de sesion: uno a uno si son pocos, agrupados por carpeta si son muchos.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsCuaderno = class
  public
    [Test] procedure PocosArchivosSeListanUnoAUno;
    [Test] procedure MuchosArchivosSeAgrupanPorCarpetaDeMasAMenos;
    [Test] procedure LasCarpetasQueSobranSeCuentan;
    [Test] procedure SinArchivosNoHayLineas;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Cuaderno;

const
  Raiz = 'C:\proy';

function Rutas(const ACarpeta: string; ACuantas: Integer; const AInicio: Integer = 1): TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, ACuantas);
  for I := 0 to ACuantas - 1 do
    Result[I] := Raiz + '\' + ACarpeta + '\f' + IntToStr(AInicio + I) + '.pas';
end;

procedure TTestsCuaderno.PocosArchivosSeListanUnoAUno;
var
  LTexto: string;
begin
  LTexto := TCuaderno.ListarArchivos(Rutas('src', 3), Raiz);
  Assert.IsTrue(LTexto.Contains('- C:\proy\src\f1.pas'), LTexto);
  Assert.IsTrue(LTexto.Contains('- C:\proy\src\f3.pas'), LTexto);
end;

procedure TTestsCuaderno.MuchosArchivosSeAgrupanPorCarpetaDeMasAMenos;
var
  LRutas: TArray<string>;
  LTexto: string;
  LPosicionGrande, LPosicionPequena: Integer;
begin
  // 30 archivos en src\web y 20 en src\datos: 50 en total, mas que el maximo de listado individual.
  LRutas := Rutas('src\web', 30) + Rutas('src\datos', 20);
  LTexto := TCuaderno.ListarArchivos(LRutas, Raiz);
  Assert.IsFalse(LTexto.Contains('f1.pas'), 'no se listan los archivos: ' + LTexto);
  LPosicionGrande := LTexto.IndexOf('src\web');
  LPosicionPequena := LTexto.IndexOf('src\datos');
  Assert.IsTrue(LPosicionGrande >= 0, LTexto);
  Assert.IsTrue(LTexto.Contains('30 archivos') and LTexto.Contains('20 archivos'), LTexto);
  Assert.IsTrue(LPosicionPequena > LPosicionGrande, 'la carpeta con mas cambios va primero: ' + LTexto);
end;

procedure TTestsCuaderno.LasCarpetasQueSobranSeCuentan;
var
  LRutas: TArray<string>;
  LTexto: string;
  I: Integer;
begin
  // Una carpeta por archivo: 45 carpetas distintas, y solo se muestran las primeras.
  SetLength(LRutas, 45);
  for I := 0 to 44 do
    LRutas[I] := Raiz + '\c' + IntToStr(I) + '\u.pas';
  LTexto := TCuaderno.ListarArchivos(LRutas, Raiz);
  Assert.IsTrue(LTexto.Contains('y ' + IntToStr(45 - TCuaderno.MaxCarpetas) + ' carpetas'), LTexto);
end;

procedure TTestsCuaderno.SinArchivosNoHayLineas;
begin
  Assert.AreEqual('', TCuaderno.ListarArchivos(nil, Raiz));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCuaderno);

end.
