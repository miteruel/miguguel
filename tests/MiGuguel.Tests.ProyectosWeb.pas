// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ProyectosWeb;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>«Buscar proyectos Pascal»: nombres, respuestas de GitHub y lo que sale del zip. Sin red.</summary>
  [TestFixture]
  TTestsProyectosWeb = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure SoloValenNombresDeGitHub;
    [Test] procedure LaBusquedaPidePascalYCodificaElTexto;
    [Test] procedure UnaBusquedaVaciaOLarguisimaNoSale;
    [Test] procedure LeeLaRespuestaConCamposNulos;
    [Test] procedure UnaRespuestaRaraEsUnError;
    [Test] procedure DelZipSoloSaleCodigoYNadaFueraDeSuCarpeta;
    [Test] procedure ExtraerSacaElCodigoYDejaLoDemas;
    [Test] procedure ExtraerSePuedeDejar;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  System.Zip,
  MiGuguel.Nucleo.ProyectosWeb;

procedure TTestsProyectosWeb.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-pw-' + Copy(TGUID.NewGuid.ToString, 2, 8));
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsProyectosWeb.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsProyectosWeb.SoloValenNombresDeGitHub;
var
  LMalo: string;
begin
  Assert.IsTrue(TProyectosWeb.NombreValido('HeidiSQL/HeidiSQL'));
  Assert.IsTrue(TProyectosWeb.NombreValido('uno-dos/mi.repo_2'));
  for LMalo in TArray<string>.Create('', 'solo', 'a/b/c', '../x', 'a/..', 'a/.', 'a/b.', 'a\b', 'a/b c', 'a/b?x=1',
    'a/b'#10, '.a/b', 'con/x', 'a/nul', 'a/com1.git', 'C:/x') do
    Assert.IsFalse(TProyectosWeb.NombreValido(LMalo), '«' + LMalo + '»');
  Assert.WillRaise(procedure begin TProyectosWeb.DireccionZip('a/../b') end, EProyectosWeb);
  Assert.WillRaise(procedure begin TProyectosWeb.Ruta('C:\x', '..\..\y') end, EProyectosWeb);
end;

procedure TTestsProyectosWeb.LaBusquedaPidePascalYCodificaElTexto;
var
  LUrl: string;
begin
  LUrl := TProyectosWeb.DireccionBusqueda('pdf & año', opEstrellas, 3);
  Assert.IsTrue(LUrl.StartsWith('https://api.github.com/search/repositories?q=pdf'), LUrl);
  Assert.IsTrue(LUrl.Contains('%26'), 'el & del texto no abre otro parámetro: ' + LUrl);
  Assert.IsTrue(LUrl.Contains('a%C3%B1o'), LUrl);
  Assert.IsTrue(LUrl.Contains('language') and LUrl.Contains('pascal'), LUrl);
  Assert.IsTrue(LUrl.EndsWith('&sort=stars&per_page=20&page=3'), LUrl);
end;

procedure TTestsProyectosWeb.UnaBusquedaVaciaOLarguisimaNoSale;
begin
  Assert.WillRaise(procedure begin TProyectosWeb.DireccionBusqueda('  ', opRelevancia, 1) end, EProyectosWeb);
  Assert.WillRaise(procedure begin TProyectosWeb.DireccionBusqueda(StringOfChar('a', 201), opRelevancia, 1) end, EProyectosWeb);
end;

procedure TTestsProyectosWeb.LeeLaRespuestaConCamposNulos;
var
  LProyectos: TArray<TProyectoWeb>;
  LTotal: Integer;
begin
  LProyectos := TProyectosWeb.LeerLista('{"total_count":242,"items":[' +
    '{"full_name":"a/uno","description":null,"license":null,"stargazers_count":5,"size":2048,"archived":true,' +
    '"pushed_at":"2026-01-25T17:18:25Z"},' +
    '{"full_name":"b/dos","description":"Año","license":{"spdx_id":"MIT"},"archived":false},' +
    '{"full_name":"c/tres","license":{"spdx_id":"NOASSERTION"}},' +
    '{"full_name":"../malo"}]}', LTotal);
  Assert.AreEqual(242, LTotal);
  Assert.AreEqual(3, Integer(Length(LProyectos)), 'el nombre imposible no entra');
  Assert.AreEqual('', LProyectos[0].Descripcion);
  Assert.AreEqual('', LProyectos[0].Licencia);
  Assert.AreEqual('2026-01-25', LProyectos[0].Cambio);
  Assert.AreEqual(5, LProyectos[0].Estrellas);
  Assert.AreEqual(Int64(2048), LProyectos[0].TamanoKB);
  Assert.IsTrue(LProyectos[0].Archivado);
  Assert.AreEqual('Año', LProyectos[1].Descripcion);
  Assert.AreEqual('MIT', LProyectos[1].Licencia);
  Assert.AreEqual('https://github.com/b/dos', LProyectos[1].Url);
  Assert.AreEqual('', LProyectos[2].Licencia, 'NOASSERTION es que no se sabe');
end;

procedure TTestsProyectosWeb.UnaRespuestaRaraEsUnError;
var
  LTexto: string;
begin
  for LTexto in TArray<string>.Create('', '<html>', '[]', '{}', '{"items":3}') do
    Assert.WillRaise(
      procedure
      var
        LTotal: Integer;
      begin
        TProyectosWeb.LeerLista(LTexto, LTotal);
      end, EProyectosWeb, LTexto);
  Assert.WillRaise(procedure begin TProyectosWeb.LeerProyecto('{"message":"x"}') end, EProyectosWeb);
end;

procedure TTestsProyectosWeb.DelZipSoloSaleCodigoYNadaFueraDeSuCarpeta;
var
  LMala: string;
begin
  Assert.AreEqual('src\Uno.pas', TProyectosWeb.Destino('repo-abc/src/Uno.pas'));
  Assert.AreEqual('LICENSE', TProyectosWeb.Destino('repo-abc/LICENSE'));
  Assert.AreEqual('Readme.md', TProyectosWeb.Destino('repo-abc/Readme.md'));
  for LMala in TArray<string>.Create('repo-abc/', 'Uno.pas', 'repo-abc/bin/x.exe', 'repo-abc/x.dll', 'repo-abc/hacer.bat',
    'repo-abc/pas', 'repo-abc/../Uno.pas', 'repo-abc/a/../../../Uno.pas', 'repo-abc\..\..\Uno.pas', '/etc/Uno.pas',
    'C:/x/Uno.pas', 'repo-abc/C:/Uno.pas', 'repo-abc/Uno.pas:oculto.pas', 'repo-abc/nul.pas', 'repo-abc/com1/Uno.pas',
    'repo-abc/a./Uno.pas') do
    Assert.AreEqual('', TProyectosWeb.Destino(LMala), LMala);
end;

procedure TTestsProyectosWeb.ExtraerSacaElCodigoYDejaLoDemas;
var
  LZip: TZipFile;
  LRuta, LDestino: string;
  LSaltados: Integer;

  procedure Meter(const ANombre, ATexto: string);
  begin
    LZip.Add(TEncoding.UTF8.GetBytes(ATexto), ANombre);
  end;

begin
  LRuta := TPath.Combine(FCarpeta, 'p.zip');
  LDestino := TPath.Combine(FCarpeta, 'dentro');
  LZip := TZipFile.Create;
  try
    LZip.Open(LRuta, zmWrite);
    Meter('r-1/src/Uno.pas', 'unit Uno;');
    Meter('r-1/src/UNO.pas', 'otro con el mismo nombre en Windows');
    Meter('r-1/LICENSE', 'MIT');
    Meter('r-1/virus.exe', 'MZ');
    Meter('r-1/../../fuera.pas', 'unit fuera;');
    Meter('r-1/' + StringOfChar('l', 230) + '.pas', 'ruta larguísima');
    LZip.Close;
  finally
    LZip.Free;
  end;
  Assert.AreEqual(1, TProyectosWeb.Extraer(LRuta, LDestino, nil, LSaltados), 'la licencia no cuenta como código');
  Assert.AreEqual(2, LSaltados, 'el repetido y el de la ruta larga');
  Assert.AreEqual('unit Uno;', TFile.ReadAllText(TPath.Combine(LDestino, 'src\Uno.pas')), 'gana el primero');
  Assert.IsTrue(TFile.Exists(TPath.Combine(LDestino, 'LICENSE')));
  Assert.AreEqual(2, Integer(Length(TDirectory.GetFiles(LDestino, '*', TSearchOption.soAllDirectories))));
  Assert.AreEqual(1, Integer(Length(TDirectory.GetFiles(FCarpeta))), 'fuera de su carpeta, solo el zip');
end;

procedure TTestsProyectosWeb.ExtraerSePuedeDejar;
var
  LZip: TZipFile;
  LRuta: string;
  LSaltados: Integer;
begin
  LRuta := TPath.Combine(FCarpeta, 'p.zip');
  LZip := TZipFile.Create;
  try
    LZip.Open(LRuta, zmWrite);
    LZip.Add(TEncoding.UTF8.GetBytes('unit Uno;'), 'r/Uno.pas');
    LZip.Close;
  finally
    LZip.Free;
  end;
  Assert.AreEqual(0, TProyectosWeb.Extraer(LRuta, TPath.Combine(FCarpeta, 'd'), function: Boolean begin Result := True; end,
    LSaltados));
  Assert.IsFalse(TDirectory.Exists(TPath.Combine(FCarpeta, 'd')));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsProyectosWeb);

end.
