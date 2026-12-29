// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.PerfilCsv;

// Perfil de un CSV: separador, campos entre comillas, tipos de columna, estadísticas con atípicos, fechas, categorías,
// vacíos y filas repetidas. Sobre texto en memoria: sin disco ni base de datos.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsPerfilCsv = class
  public
    [Test] procedure DetectaElPuntoYComa;
    [Test] procedure CamposEntreComillasConSaltosDeLinea;
    [Test] procedure NumericoConEstadisticasYAtipicos;
    [Test] procedure FechasEnDosFormatos;
    [Test] procedure BooleanoYCategorico;
    [Test] procedure VaciosYFilasRepetidas;
  end;

implementation

uses
  System.Math,
  System.SysUtils,
  MiGuguel.Estructuras.Perfil;

procedure TTestsPerfilCsv.DetectaElPuntoYComa;
var
  LInforme: TInformePerfil;
begin
  LInforme := TPerfilCsv.Analizar('a;b' + #10 + '1;2' + #10 + '3;4');
  Assert.AreEqual(';', LInforme.Separador);
  Assert.AreEqual(2, LInforme.Columnas);
  Assert.AreEqual(2, LInforme.Filas);
end;

procedure TTestsPerfilCsv.CamposEntreComillasConSaltosDeLinea;
var
  LFilas: TArray<TArray<string>>;
  LTruncado: Boolean;
begin
  LFilas := TPerfilCsv.Filas('nombre,nota' + #10 + '"Ana, la ""mejor""' + #10 + 'segunda linea",5', ',',
    100, LTruncado);
  Assert.AreEqual(2, Integer(Length(LFilas)), 'cabecera y una fila');
  Assert.AreEqual('nombre', LFilas[0][0]);
  Assert.AreEqual('Ana, la "mejor"' + #10 + 'segunda linea', LFilas[1][0], 'comillas escapadas y salto dentro');
  Assert.AreEqual('5', LFilas[1][1]);
  Assert.IsFalse(LTruncado);
end;

procedure TTestsPerfilCsv.NumericoConEstadisticasYAtipicos;
var
  LInforme: TInformePerfil;
  LColumna: TColumnaPerfil;
begin
  LInforme := TPerfilCsv.Analizar('v' + #10 + '1' + #10 + '2' + #10 + '3' + #10 + '4' + #10 + '100');
  LColumna := LInforme.Perfiles[0];
  Assert.AreEqual('numérico', LColumna.Tipo);
  Assert.IsTrue(SameValue(1, LColumna.Minimo), 'mínimo');
  Assert.IsTrue(SameValue(100, LColumna.Maximo), 'máximo');
  Assert.IsTrue(SameValue(22, LColumna.Media), 'media');
  Assert.IsTrue(SameValue(3, LColumna.Mediana), 'mediana');
  Assert.AreEqual(1, LColumna.Atipicos, 'el 100 es atípico por IQR');
  Assert.AreEqual(0, LColumna.Vacios);
end;

procedure TTestsPerfilCsv.FechasEnDosFormatos;
var
  LInforme: TInformePerfil;
  LColumna: TColumnaPerfil;
begin
  LInforme := TPerfilCsv.Analizar('f' + #10 + '05/01/2024' + #10 + '31/12/2023' + #10 + '2024-02-01');
  LColumna := LInforme.Perfiles[0];
  Assert.AreEqual('fecha', LColumna.Tipo);
  Assert.AreEqual('2023-12-31', LColumna.FechaMinima);
  Assert.AreEqual('2024-02-01', LColumna.FechaMaxima);
end;

procedure TTestsPerfilCsv.BooleanoYCategorico;
var
  LInforme: TInformePerfil;
begin
  LInforme := TPerfilCsv.Analizar('b,c' + #10 + 'si,rojo' + #10 + 'no,rojo' + #10 + 'si,azul' + #10 + 'si,rojo');
  Assert.AreEqual('booleano', LInforme.Perfiles[0].Tipo);
  Assert.AreEqual('categórico', LInforme.Perfiles[1].Tipo);
  Assert.AreEqual(2, LInforme.Perfiles[1].Distintos);
  Assert.AreEqual('rojo', LInforme.Perfiles[1].MasFrecuentes[0].Valor, 'el más frecuente primero');
  Assert.AreEqual(3, LInforme.Perfiles[1].MasFrecuentes[0].Cantidad);
end;

procedure TTestsPerfilCsv.VaciosYFilasRepetidas;
var
  LInforme: TInformePerfil;
begin
  LInforme := TPerfilCsv.Analizar('x,y' + #10 + '1,a' + #10 + '1,a' + #10 + '2,');
  Assert.AreEqual(3, LInforme.Filas);
  Assert.AreEqual(1, LInforme.FilasDuplicadas, 'la segunda aparición de 1,a');
  Assert.AreEqual(1, LInforme.Perfiles[1].Vacios, 'el campo vacío de la última fila');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPerfilCsv);

end.
