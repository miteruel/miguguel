// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.TiposArchivo;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  MiGuguel.Busqueda.TiposArchivo;

type
  [TestFixture]
  TTestsTiposArchivo = class
  strict private
    FCarpeta: string;
    function Crear(const ARelativa: string; const AContenido: TBytes): string;
    function Buscar(const ATipos: TArray<TTipoArchivo>; const AExtension: string): TTipoArchivo;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure PascalTieneAnalisisCompleto;
    [Test] procedure CsvEsFormatoConAdaptador;
    [Test] procedure TextoSinAnalizadorSeIndexaComoTexto;
    [Test] procedure BinarioConBytesNulosNoEsInterpretable;
    [Test] procedure RecuentoCuentaPorExtensionYRespetaExclusiones;
    [Test] procedure CarpetaInexistenteDevuelveVacio;
  end;

implementation

uses
  System.IOUtils;

procedure TTestsTiposArchivo.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-tipos-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsTiposArchivo.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsTiposArchivo.Crear(const ARelativa: string; const AContenido: TBytes): string;
begin
  Result := TPath.Combine(FCarpeta, ARelativa);
  TDirectory.CreateDirectory(ExtractFilePath(Result));
  TFile.WriteAllBytes(Result, AContenido);
end;

function TTestsTiposArchivo.Buscar(const ATipos: TArray<TTipoArchivo>; const AExtension: string): TTipoArchivo;
var
  LTipo: TTipoArchivo;
begin
  Result := Default(TTipoArchivo);
  for LTipo in ATipos do
    if LTipo.Extension = AExtension then
      Exit(LTipo);
  Assert.Fail('No aparece la extensión ' + AExtension);
end;

procedure TTestsTiposArchivo.PascalTieneAnalisisCompleto;
begin
  Assert.IsTrue(TTiposArchivo.Nivel('pas', '') = ntAnalisisCompleto, 'pas tiene analizador propio');
end;

procedure TTestsTiposArchivo.CsvEsFormatoConAdaptador;
begin
  Assert.IsTrue(TTiposArchivo.Nivel('csv', '') = ntFormato, 'csv se lee con su adaptador');
end;

procedure TTestsTiposArchivo.TextoSinAnalizadorSeIndexaComoTexto;
var
  LRuta: string;
begin
  LRuta := Crear('notas.xyz', TEncoding.UTF8.GetBytes('linea uno' + #10 + 'linea dos'));
  Assert.IsTrue(TTiposArchivo.Nivel('xyz', LRuta) = ntSoloTexto, 'sin analizador ni adaptador y sin bytes nulos');
end;

procedure TTestsTiposArchivo.BinarioConBytesNulosNoEsInterpretable;
var
  LRuta: string;
begin
  LRuta := Crear('datos.bin', TBytes.Create($50, $4B, $00, $03, $14));
  Assert.IsTrue(TTiposArchivo.Nivel('bin', LRuta) = ntNoInterpretable, 'un byte nulo en la muestra marca binario');
end;

procedure TTestsTiposArchivo.RecuentoCuentaPorExtensionYRespetaExclusiones;
var
  LTipos: TArray<TTipoArchivo>;
  LPas, LDcu: TTipoArchivo;
begin
  Crear('a.pas', TEncoding.UTF8.GetBytes('unit A;'));
  Crear('b.pas', TEncoding.UTF8.GetBytes('unit B;'));
  Crear('c.txt', TEncoding.UTF8.GetBytes('texto'));
  Crear('oculta\d.pas', TEncoding.UTF8.GetBytes('unit D;'));
  Crear('build\e.dcu', TBytes.Create($00, $01));

  LTipos := TTiposArchivo.Recuento(FCarpeta, ['oculta']);
  LPas := Buscar(LTipos, 'pas');
  LDcu := Buscar(LTipos, 'dcu');
  Assert.AreEqual(2, LPas.Archivos, 'la carpeta excluida no cuenta');
  Assert.AreEqual(1, LDcu.Archivos);
  Assert.IsTrue(LDcu.Nivel = ntNoInterpretable, 'el .dcu tiene bytes nulos');
  Assert.IsTrue(LPas.Bytes > 0, 'suma el tamaño de los archivos');
  Assert.IsTrue(LPas.Archivos >= Buscar(LTipos, 'txt').Archivos, 'ordenado por frecuencia');
end;

procedure TTestsTiposArchivo.CarpetaInexistenteDevuelveVacio;
var
  LTipos: TArray<TTipoArchivo>;
begin
  LTipos := TTiposArchivo.Recuento(TPath.Combine(FCarpeta, 'no-existe'), []);
  Assert.AreEqual(0, Integer(Length(LTipos)));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsTiposArchivo);

end.
