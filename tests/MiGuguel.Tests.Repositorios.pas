// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Repositorios;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsRepositorios = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    procedure Escribir(const ARuta, ATexto: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ComprimeSinCarpetasDeControlNiDatos;
    [Test] procedure DescomprimeConElMismoContenido;
    [Test] procedure BuscaElRepositorioPorNombre;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.Repositorios;

procedure TTestsRepositorios.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-repos-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'proyecto');
  TDirectory.CreateDirectory(FRaiz);
end;

procedure TTestsRepositorios.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsRepositorios.Escribir(const ARuta, ATexto: string);
begin
  ForceDirectories(ExtractFilePath(ARuta));
  TFile.WriteAllText(ARuta, ATexto, TEncoding.UTF8);
end;

procedure TTestsRepositorios.ComprimeSinCarpetasDeControlNiDatos;
var
  LZip: string;
begin
  Escribir(TPath.Combine(FRaiz, 'src\a.pas'), 'unit a;');
  Escribir(TPath.Combine(FRaiz, 'readme.md'), 'texto');
  Escribir(TPath.Combine(FRaiz, 'MiGuguel.ini'), '[General]');
  Escribir(TPath.Combine(FRaiz, 'paquete\MiGuguel.exe'), 'binario');
  Escribir(TPath.Combine(FRaiz, '.git\HEAD'), 'ref');
  Escribir(TPath.Combine(FRaiz, 'dcu\x.dcu'), 'compilado');
  Escribir(TPath.Combine(FRaiz, 'datos\miguguel.db'), 'base');
  LZip := TPath.Combine(FCarpeta, 'envio.zip');
  Assert.AreEqual(3, TRepositorios.Comprimir(FRaiz, LZip), 'a.pas, readme y el paquete; nada de .git, dcu ni datos');
  Assert.IsTrue(TFile.Exists(LZip));
end;

procedure TTestsRepositorios.DescomprimeConElMismoContenido;
var
  LZip, LDestino: string;
begin
  Escribir(TPath.Combine(FRaiz, 'src\a.pas'), 'unit a; interface implementation end.');
  LZip := TPath.Combine(FCarpeta, 'envio.zip');
  TRepositorios.Comprimir(FRaiz, LZip);
  LDestino := TPath.Combine(FCarpeta, 'recibido');
  Assert.AreEqual(1, TRepositorios.Descomprimir(LZip, LDestino));
  Assert.AreEqual('unit a; interface implementation end.',
    TFile.ReadAllText(TPath.Combine(LDestino, 'src\a.pas'), TEncoding.UTF8), 'el contenido llega intacto');
end;

procedure TTestsRepositorios.BuscaElRepositorioPorNombre;
var
  LRepos: TArray<TRepoGugu>;
  LRuta: string;
begin
  SetLength(LRepos, 2);
  LRepos[0].Nombre := 'miguguel';
  LRepos[0].Ruta := 'E:\proy\miguguel';
  LRepos[1].Nombre := 'otro';
  LRepos[1].Ruta := 'E:\proy\otro';
  Assert.IsTrue(TRepositorios.Buscar(LRepos, 'OTRO', LRuta), 'sin distinguir mayúsculas');
  Assert.AreEqual('E:\proy\otro', LRuta);
  Assert.IsFalse(TRepositorios.Buscar(LRepos, 'no-existe', LRuta));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRepositorios);

end.
