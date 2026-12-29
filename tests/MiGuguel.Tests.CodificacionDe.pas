// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CodificacionDe;

// codificacion_de: la clasificación de los bytes de un archivo Pascal. Los bytes de cada caso van escritos a mano para
// no depender de la codificación con que se guarde este propio archivo.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsCodificacionDe = class
  public
    [Test] procedure SoloAsciiNoTieneProblema;
    [Test] procedure Utf8ConBomEstaBien;
    [Test] procedure Utf8SinBomSeMarca;
    [Test] procedure AnsiSinBomSeMarca;
    [Test] procedure BomConBytesAnsiEsMezclado;
    [Test] procedure Utf16ConBomNoSeMarca;
    [Test] procedure CadaProblemaTieneTexto;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.CodificacionDe;

const
  // «ñandú» en Windows-1252: ñ = F1, ú = FA.
  NanduAnsi: array[0..4] of Byte = ($F1, $61, $6E, $64, $FA);

procedure TTestsCodificacionDe.SoloAsciiNoTieneProblema;
begin
  Assert.IsTrue(TCodificacionDe.Clasificar(TEncoding.ASCII.GetBytes('unit Uno; interface implementation end.')) = pcNinguno);
end;

procedure TTestsCodificacionDe.Utf8ConBomEstaBien;
var
  LBytes: TBytes;
begin
  LBytes := TEncoding.UTF8.GetPreamble + TEncoding.UTF8.GetBytes('ñandú');
  Assert.IsTrue(TCodificacionDe.Clasificar(LBytes) = pcNinguno, 'UTF-8 con BOM es la regla del proyecto');
end;

procedure TTestsCodificacionDe.Utf8SinBomSeMarca;
begin
  Assert.IsTrue(TCodificacionDe.Clasificar(TEncoding.UTF8.GetBytes('ñandú')) = pcUtf8SinBom,
    'UTF-8 sin BOM con acentos: Delphi lo lee como ANSI');
end;

procedure TTestsCodificacionDe.AnsiSinBomSeMarca;
var
  LBytes: TBytes;
  I: Integer;
begin
  SetLength(LBytes, Length(NanduAnsi));
  for I := 0 to High(NanduAnsi) do
    LBytes[I] := NanduAnsi[I];
  Assert.IsTrue(TCodificacionDe.Clasificar(LBytes) = pcAnsiSinBom, 'ANSI sin BOM con acentos');
end;

procedure TTestsCodificacionDe.BomConBytesAnsiEsMezclado;
var
  LBytes: TBytes;
  I: Integer;
begin
  // El caso real de la regla: un BOM UTF-8 pegado a un texto ANSI; el archivo entero se lee mal.
  SetLength(LBytes, 3 + Length(NanduAnsi));
  LBytes[0] := $EF;
  LBytes[1] := $BB;
  LBytes[2] := $BF;
  for I := 0 to High(NanduAnsi) do
    LBytes[3 + I] := NanduAnsi[I];
  Assert.IsTrue(TCodificacionDe.Clasificar(LBytes) = pcBomConAnsi, 'BOM con bytes ANSI');
end;

procedure TTestsCodificacionDe.Utf16ConBomNoSeMarca;
var
  LBytes: TBytes;
begin
  LBytes := TEncoding.Unicode.GetPreamble + TEncoding.Unicode.GetBytes('ñandú');
  Assert.IsTrue(TCodificacionDe.Clasificar(LBytes) = pcNinguno, 'UTF-16 con BOM lo reconoce el compilador');
end;

procedure TTestsCodificacionDe.CadaProblemaTieneTexto;
begin
  Assert.IsTrue(TCodificacionDe.Nombre(pcBomConAnsi) <> '');
  Assert.IsTrue(TCodificacionDe.Nombre(pcUtf8SinBom) <> '');
  Assert.IsTrue(TCodificacionDe.Nombre(pcAnsiSinBom) <> '');
  Assert.IsTrue(TCodificacionDe.Nombre(pcIlegible) <> '');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCodificacionDe);

end.
