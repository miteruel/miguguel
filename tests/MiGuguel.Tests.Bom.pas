// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Bom;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsBom = class
  strict private
    FCarpeta: string;
    function Ruta(const ANombre: string): string;
    function CopiasHechas: Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure RevisarEncuentraSinBomConAcentos;
    [Test] procedure CorregirUtf8AnadeBomSinCambiarElTexto;
    [Test] procedure CorregirAnsiPasaAUtf8ConBom;
    [Test] procedure ModoAnsiConvierteUtf8Acentuado;
    [Test] procedure ModoAnsiOmiteLoQueAnsiNoTiene;
    [Test] procedure LaCopiaDeUnArchivoHondoTieneNombreCortoYDiceDeDondeViene;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Bom;

procedure TTestsBom.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-bom-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsBom.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsBom.Ruta(const ANombre: string): string;
begin
  Result := TPath.Combine(FCarpeta, ANombre);
end;

function TTestsBom.CopiasHechas: Integer;
begin
  if TDirectory.Exists(Ruta('copias')) then
    Result := Integer(Length(TDirectory.GetFiles(Ruta('copias'), '*.pas')))
  else
    Result := 0;
end;

procedure TTestsBom.RevisarEncuentraSinBomConAcentos;
var
  LEstados: TArray<TEstadoBom>;
begin
  TFile.WriteAllBytes(Ruta('con_acento.pas'), TEncoding.UTF8.GetBytes('unit A; // año' + sLineBreak));
  TFile.WriteAllBytes(Ruta('solo_ascii.pas'), TEncoding.ANSI.GetBytes('unit B;' + sLineBreak));
  TFile.WriteAllBytes(Ruta('con_bom.pas'),
    TEncoding.UTF8.GetPreamble + TEncoding.UTF8.GetBytes('unit C; // año' + sLineBreak));
  LEstados := TBomArchivos.Revisar(TArray<string>.Create(Ruta('con_acento.pas'), Ruta('solo_ascii.pas'),
    Ruta('con_bom.pas')));
  Assert.AreEqual(1, Integer(Length(LEstados)), 'solo el que tiene acentos sin BOM');
  Assert.IsTrue(LEstados[0].Ruta.EndsWith('con_acento.pas'), 'es el archivo sin BOM');
end;

procedure TTestsBom.CorregirUtf8AnadeBomSinCambiarElTexto;
var
  LBytes: TBytes;
  LResultados: TArray<TResultadoBom>;
begin
  TFile.WriteAllBytes(Ruta('u.pas'), TEncoding.UTF8.GetBytes('unit U; // ñandú' + sLineBreak));
  LResultados := TBomArchivos.Corregir(TArray<string>.Create(Ruta('u.pas')), mbUtf8Bom, Ruta('copias'));
  Assert.IsTrue(LResultados[0].Corregido, 'se corrige');
  LBytes := TFile.ReadAllBytes(Ruta('u.pas'));
  Assert.AreEqual($EF, Integer(LBytes[0]), 'empieza por el BOM');
  Assert.AreEqual($BB, Integer(LBytes[1]));
  Assert.AreEqual($BF, Integer(LBytes[2]));
  Assert.AreEqual('unit U; // ñandú' + sLineBreak, TEncoding.UTF8.GetString(LBytes, 3, Integer(Length(LBytes)) - 3),
    'el texto no cambia');
  Assert.AreEqual(1, CopiasHechas, 'el original queda en la carpeta de copias');
end;

procedure TTestsBom.CorregirAnsiPasaAUtf8ConBom;
var
  LBytes: TBytes;
  LResultados: TArray<TResultadoBom>;
begin
  // «año» en Windows-1252: la ñ es el byte $F1.
  TFile.WriteAllBytes(Ruta('a.pas'), TBytes.Create(Ord('a'), $F1, Ord('o'), 13, 10));
  LResultados := TBomArchivos.Corregir(TArray<string>.Create(Ruta('a.pas')), mbUtf8Bom, Ruta('copias'));
  Assert.IsTrue(LResultados[0].Corregido, 'se corrige');
  LBytes := TFile.ReadAllBytes(Ruta('a.pas'));
  Assert.AreEqual($EF, Integer(LBytes[0]), 'con BOM');
  Assert.AreEqual('año' + sLineBreak, TEncoding.UTF8.GetString(LBytes, 3, Integer(Length(LBytes)) - 3), 'la ñ sale bien');
end;

procedure TTestsBom.ModoAnsiConvierteUtf8Acentuado;
var
  LBytes: TBytes;
  LResultados: TArray<TResultadoBom>;
  I: Integer;
  LHayNoventa: Boolean;
begin
  TFile.WriteAllBytes(Ruta('m.pas'), TEncoding.UTF8.GetBytes('unit M; // año' + sLineBreak));
  LResultados := TBomArchivos.Corregir(TArray<string>.Create(Ruta('m.pas')), mbAnsi, Ruta('copias'));
  Assert.IsTrue(LResultados[0].Corregido, 'año cabe en ANSI');
  LBytes := TFile.ReadAllBytes(Ruta('m.pas'));
  Assert.AreNotEqual($EF, Integer(LBytes[0]), 'ya no tiene BOM');
  LHayNoventa := False;
  for I := 0 to Integer(Length(LBytes)) - 1 do
    if LBytes[I] = $F1 then
      LHayNoventa := True;
  Assert.IsTrue(LHayNoventa, 'la ñ se guarda como el byte $F1 de Windows-1252');
end;

procedure TTestsBom.ModoAnsiOmiteLoQueAnsiNoTiene;
var
  LResultados: TArray<TResultadoBom>;
  LAntes, LDespues: TBytes;
begin
  TFile.WriteAllBytes(Ruta('x.pas'), TEncoding.UTF8.GetBytes('unit X; // 中文' + sLineBreak));
  LAntes := TFile.ReadAllBytes(Ruta('x.pas'));
  LResultados := TBomArchivos.Corregir(TArray<string>.Create(Ruta('x.pas')), mbAnsi, Ruta('copias'));
  Assert.IsFalse(LResultados[0].Corregido, 'no se toca');
  LDespues := TFile.ReadAllBytes(Ruta('x.pas'));
  Assert.AreEqual(Integer(Length(LAntes)), Integer(Length(LDespues)), 'el archivo queda igual');
  Assert.AreEqual(0, CopiasHechas, 'sin escribir no hay copia');
end;

procedure TTestsBom.LaCopiaDeUnArchivoHondoTieneNombreCortoYDiceDeDondeViene;
var
  LHonda, LArchivo, LCopias: string;
  LResultados: TArray<TResultadoBom>;
  LCopiasHechas: TArray<string>;
begin
  // Con la ruta entera aplanada como nombre, la copia pasaba de 260 caracteres y la corrección entera fallaba.
  LHonda := Ruta(StringOfChar('d', 70) + '\' + StringOfChar('e', 70));
  TDirectory.CreateDirectory(LHonda);
  LArchivo := TPath.Combine(LHonda, 'Calculo.pas');
  TFile.WriteAllBytes(LArchivo, TEncoding.UTF8.GetBytes('unit Calculo; // básica' + sLineBreak));
  LCopias := Ruta(StringOfChar('c', 60) + '\20261209-120000');
  LResultados := TBomArchivos.Corregir(TArray<string>.Create(LArchivo), mbUtf8Bom, LCopias);
  Assert.IsTrue(LResultados[0].Corregido, LResultados[0].Motivo);
  LCopiasHechas := TDirectory.GetFiles(LCopias, '*.pas');
  Assert.AreEqual(1, Integer(Length(LCopiasHechas)), 'una copia');
  Assert.IsTrue(ExtractFileName(LCopiasHechas[0]).StartsWith('Calculo.'), LCopiasHechas[0]);
  Assert.IsTrue(Length(ExtractFileName(LCopiasHechas[0])) < 30, 'nombre corto: ' + LCopiasHechas[0]);
  Assert.IsTrue(TFile.ReadAllText(TPath.Combine(LCopias, 'originales.txt'), TEncoding.UTF8).Contains(
    ExtractFileName(LCopiasHechas[0]) + #9 + LArchivo), 'originales.txt dice de dónde viene');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsBom);

end.
