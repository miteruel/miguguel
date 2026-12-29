// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Estructura;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsEstructura = class
  strict private
    FCarpeta: string;
    function Ruta(const ANombre: string): string;
    procedure Escribir(const ANombre, ATexto: string);
    procedure EscribirXlsx(const ANombre: string; const AColumnas: array of string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure FiltrarDejaCsvTsvYXlsx;
    [Test] procedure XlsxSeAgrupaConLosCsv;
    [Test] procedure AgrupaAunqueCambieElOrdenDeLasColumnas;
    [Test] procedure UmbralAltoSeparaLasVariantes;
    [Test] procedure SinCabeceraVaAFallos;
    [Test] procedure CodificacionAnsiSeLeeBien;
    [Test] procedure TextoListaGruposYFallos;
  end;

implementation

uses
  System.IOUtils,
  System.Zip,
  MiGuguel.Busqueda.Estructura;

procedure TTestsEstructura.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-estructura-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsEstructura.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsEstructura.Ruta(const ANombre: string): string;
begin
  Result := TPath.Combine(FCarpeta, ANombre);
end;

procedure TTestsEstructura.Escribir(const ANombre, ATexto: string);
begin
  TFile.WriteAllText(Ruta(ANombre), ATexto, TEncoding.UTF8);
end;

procedure TTestsEstructura.EscribirXlsx(const ANombre: string; const AColumnas: array of string);
var
  LZip: TZipFile;
  LCadenas, LHoja: string;
  I: Integer;
begin
  // Un XLSX mínimo: el libro, su relación con la hoja, las cadenas compartidas y una fila de cabecera.
  LCadenas := '<sst>';
  LHoja := '<worksheet><sheetData><row r="1">';
  for I := 0 to Integer(High(AColumnas)) do
  begin
    LCadenas := LCadenas + '<si><t>' + AColumnas[I] + '</t></si>';
    LHoja := LHoja + '<c r="' + Chr(Ord('A') + I) + '1" t="s"><v>' + IntToStr(I) + '</v></c>';
  end;
  LCadenas := LCadenas + '</sst>';
  LHoja := LHoja + '</row></sheetData></worksheet>';
  LZip := TZipFile.Create;
  try
    LZip.Open(Ruta(ANombre), zmWrite);
    LZip.Add(TEncoding.UTF8.GetBytes('<workbook><sheets><sheet name="Hoja1" sheetId="1" r:id="rId1"/></sheets></workbook>'),
      'xl/workbook.xml');
    LZip.Add(TEncoding.UTF8.GetBytes('<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>'),
      'xl/_rels/workbook.xml.rels');
    LZip.Add(TEncoding.UTF8.GetBytes(LCadenas), 'xl/sharedStrings.xml');
    LZip.Add(TEncoding.UTF8.GetBytes(LHoja), 'xl/worksheets/sheet1.xml');
    LZip.Close;
  finally
    LZip.Free;
  end;
end;

procedure TTestsEstructura.FiltrarDejaCsvTsvYXlsx;
var
  LFiltradas: TArray<string>;
begin
  LFiltradas := TEstructuras.Filtrar(['a.csv', 'b.TSV', 'c.xls', 'd.xlsx', 'e.pas']);
  Assert.AreEqual(3, Integer(Length(LFiltradas)), 'csv, tsv y xlsx; el xls queda fuera');
  Assert.AreEqual('d.xlsx', LFiltradas[2]);
end;

procedure TTestsEstructura.XlsxSeAgrupaConLosCsv;
var
  LInforme: TInformeEstructura;
begin
  EscribirXlsx('libro.xlsx', ['XNIF', 'CULTIVO', 'SUPERFICIE']);
  Escribir('lista.csv', 'SUPERFICIE;XNIF;CULTIVO' + sLineBreak + '2;111A;Trigo' + sLineBreak);
  Escribir('roto.xlsx', 'esto no es un libro');
  LInforme := TEstructuras.Analizar([Ruta('libro.xlsx'), Ruta('lista.csv'), Ruta('roto.xlsx')],
    TEstructuras.UmbralPorDefecto);
  Assert.AreEqual(1, Integer(Length(LInforme.Grupos)), 'el xlsx y el csv tienen la misma estructura');
  Assert.AreEqual(2, Integer(Length(LInforme.Grupos[0].Archivos)));
  Assert.AreEqual(1, Integer(Length(LInforme.Fallos)), 'el xlsx roto queda como fallo');
end;

procedure TTestsEstructura.AgrupaAunqueCambieElOrdenDeLasColumnas;
var
  LInforme: TInformeEstructura;
begin
  Escribir('cultivos1.csv', 'XNIF;CULTIVO;SUPERFICIE' + sLineBreak + '111A;Trigo;2' + sLineBreak);
  Escribir('cultivos2.csv', 'SUPERFICIE;XNIF;CULTIVO' + sLineBreak + '3;222B;Colza' + sLineBreak);
  Escribir('declaracion.csv', 'NIF;NOM;SUP_DECL' + sLineBreak + '333C;Ana;4' + sLineBreak);
  LInforme := TEstructuras.Analizar([Ruta('cultivos1.csv'), Ruta('cultivos2.csv'), Ruta('declaracion.csv')],
    TEstructuras.UmbralPorDefecto);
  Assert.AreEqual(2, Integer(Length(LInforme.Grupos)), 'dos estructuras distintas');
  Assert.AreEqual(2, Integer(Length(LInforme.Grupos[0].Archivos)), 'el grupo más grande primero');
  Assert.AreEqual(0, Integer(Length(LInforme.Fallos)), 'ningún archivo sin leer');
end;

procedure TTestsEstructura.UmbralAltoSeparaLasVariantes;
var
  LRutas: TArray<string>;
begin
  // Comparten 3 de 4 columnas: 75 % de parecido.
  Escribir('con-destino.csv', 'XNIF;CULTIVO;SUPERFICIE;DESTINO' + sLineBreak + '111A;Trigo;2;9' + sLineBreak);
  Escribir('sin-destino.csv', 'XNIF;CULTIVO;SUPERFICIE' + sLineBreak + '222B;Colza;3' + sLineBreak);
  LRutas := [Ruta('con-destino.csv'), Ruta('sin-destino.csv')];
  Assert.AreEqual(1, Integer(Length(TEstructuras.Analizar(LRutas, 0.7).Grupos)), 'con 70 % se unen');
  Assert.AreEqual(2, Integer(Length(TEstructuras.Analizar(LRutas, 1.0).Grupos)), 'con 100 % se separan');
end;

procedure TTestsEstructura.SinCabeceraVaAFallos;
var
  LInforme: TInformeEstructura;
begin
  Escribir('vacio.csv', '');
  Escribir('bueno.csv', 'NIF;NOM' + sLineBreak + '111A;Ana' + sLineBreak);
  LInforme := TEstructuras.Analizar([Ruta('vacio.csv'), Ruta('bueno.csv')], TEstructuras.UmbralPorDefecto);
  Assert.AreEqual(1, Integer(Length(LInforme.Grupos)), 'el archivo bueno sí se agrupa');
  Assert.AreEqual(1, Integer(Length(LInforme.Fallos)), 'el vacío queda como fallo');
  Assert.AreEqual('sin cabecera', LInforme.Fallos[0].Motivo);
end;

procedure TTestsEstructura.CodificacionAnsiSeLeeBien;
var
  LEncoding: TEncoding;
  LInforme: TInformeEstructura;
begin
  // Windows-1252: la Ó va como un byte $D3, como en los archivos reales de origen.
  LEncoding := TEncoding.GetEncoding(1252);
  try
    TFile.WriteAllBytes(Ruta('ansi.csv'),
      LEncoding.GetBytes('NIF;SISTEMA EXPLOTACI' + Chr($00D3) + 'N' + sLineBreak + '1;x' + sLineBreak));
  finally
    LEncoding.Free;
  end;
  LInforme := TEstructuras.Analizar([Ruta('ansi.csv')], TEstructuras.UmbralPorDefecto);
  Assert.AreEqual(1, Integer(Length(LInforme.Grupos)));
  Assert.AreEqual(Chr($00D3), LInforme.Grupos[0].Columnas[1][18], 'la Ó de la cabecera se decodifica');
end;

procedure TTestsEstructura.TextoListaGruposYFallos;
var
  LTexto: string;
begin
  Escribir('cultivos.csv', 'XNIF;CULTIVO' + sLineBreak + '111A;Trigo' + sLineBreak);
  Escribir('vacio.csv', '');
  LTexto := TEstructuras.Texto(TEstructuras.Analizar([Ruta('cultivos.csv'), Ruta('vacio.csv')],
    TEstructuras.UmbralPorDefecto));
  Assert.IsTrue(Pos('Estructura 1: 1 archivo(s)', LTexto) > 0, 'lista el grupo: ' + LTexto);
  Assert.IsTrue(Pos('cultivos.csv', LTexto) > 0, 'nombra el archivo del grupo');
  Assert.IsTrue(Pos('Sin leer:', LTexto) > 0, 'avisa de los que no se leyeron');
  Assert.IsTrue(Pos('vacio.csv: sin cabecera', LTexto) > 0, 'con su motivo');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEstructura);

end.
