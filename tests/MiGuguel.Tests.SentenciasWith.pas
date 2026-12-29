// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.SentenciasWith;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Parsers.Pascal.SentenciasWith;

type
  /// <summary>El detector de sentencias with sobre textos conocidos, sin base ni disco.</summary>
  [TestFixture]
  TTestsSentenciasWith = class
  strict private
    /// <summary>Las sentencias de un cuerpo metido en «procedure TFoo.Hacer» (el cuerpo empieza en la línea 5).</summary>
    function EnCuerpo(const ALineas: array of string): TArray<TSentenciaWith>;
  public
    [Test] procedure UnoSencilloDiceObjetoRutinaYFinal;
    [Test] procedure VariosObjetosCuentanSinLasComasDeDentro;
    [Test] procedure DentroDeOtroSubeElNivelYDespuesBaja;
    [Test] procedure SinBeginAcabaConSuSentencia;
    [Test] procedure ComentariosYCadenasNoCuentan;
    [Test] procedure LaRutinaLocalNoSeQuedaConLoDeFuera;
    [Test] procedure ElProgramaYInitializationNoTienenRutina;
    [Test] procedure UnTextoRotoNoFalla;
    [Test] procedure LasCarpetasOcultasVanPorNombreEntero;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.SentenciasWith;

function TTestsSentenciasWith.EnCuerpo(const ALineas: array of string): TArray<TSentenciaWith>;
begin
  Result := TDetectorWith.Buscar('unit U; interface' + sLineBreak + 'implementation' + sLineBreak +
    'procedure TFoo.Hacer(A: Integer; const B: string);' + sLineBreak + 'begin' + sLineBreak +
    string.Join(sLineBreak, ALineas) + sLineBreak + 'end;' + sLineBreak + 'end.');
end;

procedure TTestsSentenciasWith.UnoSencilloDiceObjetoRutinaYFinal;
var
  L: TArray<TSentenciaWith>;
begin
  L := EnCuerpo(['with Cliente do', 'begin', '  Nombre := B;', 'end;', 'Otra;']);
  Assert.AreEqual(1, Integer(Length(L)));
  Assert.AreEqual('Cliente', L[0].Objetos);
  Assert.AreEqual('TFoo.Hacer', L[0].Rutina);
  Assert.AreEqual(5, L[0].Linea);
  Assert.AreEqual(8, L[0].LineaFin);
  Assert.AreEqual(4, L[0].Lineas);
  Assert.IsFalse(L[0].Mezcla);
end;

procedure TTestsSentenciasWith.VariosObjetosCuentanSinLasComasDeDentro;
var
  L: TArray<TSentenciaWith>;
begin
  L := EnCuerpo(['with Lista[1, 2], Buscar(A, B) as TCliente do X := 1;', 'with Uno(A, B) do X := 1;']);
  Assert.AreEqual(2, Integer(Length(L)));
  Assert.AreEqual(2, L[0].Cuantos);
  Assert.AreEqual('Lista[1, 2], Buscar(A, B) as TCliente', L[0].Objetos);
  Assert.IsTrue(L[0].Mezcla, 'dos objetos ya mezclan nombres');
  Assert.AreEqual(1, L[1].Cuantos);
  Assert.AreEqual(1, L[1].Nivel, 'el segundo va después, no dentro');
end;

procedure TTestsSentenciasWith.DentroDeOtroSubeElNivelYDespuesBaja;
var
  L: TArray<TSentenciaWith>;
begin
  L := EnCuerpo(['with A1 do', 'begin', '  with A2 do', '    with A3 do', '      X := 1;', '  Y := 2;', 'end;', 'with A4 do Z := 1;']);
  Assert.AreEqual(4, Integer(Length(L)));
  Assert.AreEqual(1, L[0].Nivel);
  Assert.AreEqual(2, L[1].Nivel);
  Assert.AreEqual(3, L[2].Nivel);
  Assert.AreEqual(9, L[1].LineaFin, 'el de dentro sin begin acaba con su sentencia');
  Assert.AreEqual(11, L[0].LineaFin);
  Assert.AreEqual(1, L[3].Nivel);
end;

procedure TTestsSentenciasWith.SinBeginAcabaConSuSentencia;
var
  L: TArray<TSentenciaWith>;
begin
  L := EnCuerpo([
    'with A1 do',
    '  if X then',
    '    Y := 1',
    '  else',
    '    Y := 2;',
    'if X then with A2 do Y := 1 else',
    '  Y := 3;',
    'with A3 do repeat',
    '  Y := 1;',
    'until Y = 1;',
    'with A4 do for I := 0 to 3 do try',
    '  Y := 1;',
    'finally',
    'end;']);
  Assert.AreEqual(4, Integer(Length(L)));
  Assert.AreEqual(9, L[0].LineaFin, 'el else es de su if');
  Assert.AreEqual(10, L[1].LineaFin, 'el else de fuera no es suyo');
  Assert.AreEqual(14, L[2].LineaFin);
  Assert.AreEqual(18, L[3].LineaFin);
end;

procedure TTestsSentenciasWith.ComentariosYCadenasNoCuentan;
begin
  Assert.AreEqual(0, Integer(Length(EnCuerpo(['// with A do', '{ with B do } (* with C do *)', 'S := ''with D do'';',
    'S := &with;', 'WithCosa(1);']))));
  Assert.AreEqual(1, Integer(Length(EnCuerpo(['WITH { nota } A { do } DO X := 1;']))));
end;

procedure TTestsSentenciasWith.LaRutinaLocalNoSeQuedaConLoDeFuera;
var
  L: TArray<TSentenciaWith>;
begin
  L := TDetectorWith.Buscar('unit U; interface procedure Fuera; implementation procedure Adelantada; forward; ' +
    'function TLista<T>.Hacer: Integer; procedure Local; begin with A do case X of 1: Y; end; end; ' +
    'begin with B do Y := 1; end; procedure Adelantada; begin with C do Y := 1; end; end.');
  Assert.AreEqual(3, Integer(Length(L)));
  Assert.AreEqual('Local', L[0].Rutina);
  Assert.AreEqual('TLista.Hacer', L[1].Rutina);
  Assert.AreEqual('Adelantada', L[2].Rutina);
end;

procedure TTestsSentenciasWith.ElProgramaYInitializationNoTienenRutina;
var
  L: TArray<TSentenciaWith>;
begin
  L := TDetectorWith.Buscar('program P; procedure Una; begin with A do X; end; begin with B do X; end.');
  Assert.AreEqual(2, Integer(Length(L)));
  Assert.AreEqual('Una', L[0].Rutina);
  Assert.AreEqual('', L[1].Rutina);
  L := TDetectorWith.Buscar('unit U; interface implementation initialization with B do X := 1; end.');
  Assert.AreEqual(1, Integer(Length(L)));
  Assert.AreEqual('', L[0].Rutina);
end;

procedure TTestsSentenciasWith.UnTextoRotoNoFalla;
begin
  Assert.AreEqual(0, Integer(Length(TDetectorWith.Buscar(''))));
  Assert.AreEqual(0, Integer(Length(TDetectorWith.Buscar('with'))));
  Assert.AreEqual(0, Integer(Length(TDetectorWith.Buscar('with do'))));
  Assert.AreEqual(0, Integer(Length(TDetectorWith.Buscar('with A; do'))));
  Assert.AreEqual(1, Integer(Length(TDetectorWith.Buscar('with A do'))), 'sin nada detrás: cuenta y acaba ahí');
  Assert.AreEqual(1, Integer(Length(TDetectorWith.Buscar('with A do begin if X then'))));
end;

procedure TTestsSentenciasWith.LasCarpetasOcultasVanPorNombreEntero;
var
  L: TArray<string>;
begin
  L := TSentenciasWith.Carpetas(' Libs , ,terceros/informes/, \ ,');
  Assert.AreEqual(2, Integer(Length(L)));
  Assert.AreEqual('Libs', L[0]);
  Assert.AreEqual('terceros\informes', L[1]);
  Assert.IsTrue(TSentenciasWith.EnCarpeta('libs\Uno.pas', L), 'en la raíz y sin mirar mayúsculas');
  Assert.IsTrue(TSentenciasWith.EnCarpeta('src\LIBS\x\Uno.pas', L), 'a cualquier altura');
  Assert.IsTrue(TSentenciasWith.EnCarpeta('Terceros\Informes\Uno.pas', L));
  Assert.IsFalse(TSentenciasWith.EnCarpeta('terceros\Uno.pas', L), 'la ruta de dos carpetas pide las dos');
  Assert.IsFalse(TSentenciasWith.EnCarpeta('mislibs\Uno.pas', L), 'un trozo del nombre no vale');
  Assert.IsFalse(TSentenciasWith.EnCarpeta('src\libs.pas', L), 'es un archivo, no una carpeta');
  Assert.IsFalse(TSentenciasWith.EnCarpeta('libs\Uno.pas', TSentenciasWith.Carpetas('')));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsSentenciasWith);

end.
