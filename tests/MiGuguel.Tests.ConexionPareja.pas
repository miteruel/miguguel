// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ConexionPareja;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Qué programa y con qué argumentos se conecta con una pareja, y sus ajustes guardados. No abre nada.</summary>
  [TestFixture]
  TTestsConexionPareja = class
  public
    [Test] procedure ElAnfitrionSaleDeLaDireccion;
    [Test] procedure UnaDireccionRaraNoVale;
    [Test] procedure UsuariosQueValenYQueNo;
    [Test] procedure ElPuertoVacioEsElHabitual;
    [Test] procedure LaVentanaEsElEscritorioRemoto;
    [Test] procedure LaConsolaEsSsh;
    [Test] procedure LaListaLlevaLasDosFormasDeEntrarYNingunaClave;
    [Test] procedure LaListaCambiadaPorLaPersonaNoSePisa;
    [Test] procedure SoloSeAbreRdcManagerX;
    [Test] procedure LosAjustesSeGuardanYSeVanConLaPareja;
  end;

implementation

uses
  System.IOUtils,
  System.JSON,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.ListaRdc,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Parejas,
  MiGuguel.Nucleo.ConexionPareja;

const
  Url = 'http://192.168.1.20:8081';

procedure TTestsConexionPareja.ElAnfitrionSaleDeLaDireccion;
begin
  Assert.AreEqual('192.168.1.20', TConexionPareja.Anfitrion(Url));
  Assert.AreEqual('casa-pc', TConexionPareja.Anfitrion('http://casa-pc:8081/'));
  Assert.AreEqual('fe80::1', TConexionPareja.Anfitrion('http://[fe80::1]:8081'));
end;

procedure TTestsConexionPareja.UnaDireccionRaraNoVale;
var
  LUrl: string;
begin
  for LUrl in ['', 'http://', 'http://a&calc:8081', 'http://-oProxyCommand=calc:8081', 'http://a b:8081', 'http://%PATH%:8081'] do
    Assert.WillRaise(
      procedure
      begin
        TConexionPareja.Anfitrion(LUrl);
      end, EConexionPareja, LUrl);
end;

procedure TTestsConexionPareja.UsuariosQueValenYQueNo;
var
  LUsuario: string;
begin
  for LUsuario in ['', 'ana', 'CASA\ana', 'ana@casa.es', 'José Pérez'] do
    Assert.IsTrue(TConexionPareja.UsuarioValido(LUsuario), LUsuario);
  for LUsuario in ['-oProxyCommand=calc', 'a"b', 'a&calc', 'a|b', 'a%b', 'a^b', 'a>b', 'a'#13'b', 'ana\', StringOfChar('a', 65)] do
    Assert.IsFalse(TConexionPareja.UsuarioValido(LUsuario), LUsuario);
end;

procedure TTestsConexionPareja.ElPuertoVacioEsElHabitual;
var
  LTexto: string;
begin
  Assert.AreEqual(3389, TConexionPareja.LeerPuerto('', mcVentana));
  Assert.AreEqual(22, TConexionPareja.LeerPuerto(' ', mcConsola));
  Assert.AreEqual(2222, TConexionPareja.LeerPuerto('2222', mcConsola));
  for LTexto in ['0', '65536', '-1', '22x'] do
    Assert.WillRaise(
      procedure
      begin
        TConexionPareja.LeerPuerto(LTexto, mcConsola);
      end, EConexionPareja, LTexto);
end;

procedure TTestsConexionPareja.LaVentanaEsElEscritorioRemoto;
var
  LPrograma, LArgumentos: string;
begin
  TConexionPareja.Orden(mcVentana, Url, 'ana', 3390, LPrograma, LArgumentos);
  Assert.EndsWith('\System32\mstsc.exe', LPrograma);
  Assert.AreEqual('/v:192.168.1.20:3390', LArgumentos);
  TConexionPareja.Orden(mcVentana, 'http://[fe80::1]:8081', '', 3389, LPrograma, LArgumentos);
  Assert.AreEqual('/v:[fe80::1]:3389', LArgumentos);
end;

procedure TTestsConexionPareja.LaConsolaEsSsh;
var
  LPrograma, LArgumentos: string;
begin
  TConexionPareja.Orden(mcConsola, Url, 'CASA\ana', 22, LPrograma, LArgumentos);
  Assert.EndsWith('\System32\cmd.exe', LPrograma);
  Assert.EndsWith('\OpenSSH\ssh.exe" -p 22 -l "CASA\ana" 192.168.1.20 & echo. & pause"', LArgumentos);
  TConexionPareja.Orden(mcConsola, Url, '', 22, LPrograma, LArgumentos);
  Assert.EndsWith('\OpenSSH\ssh.exe" -p 22 192.168.1.20 & echo. & pause"', LArgumentos);
  Assert.WillRaise(
    procedure
    begin
      TConexionPareja.Orden(mcConsola, Url, 'a" & calc', 22, LPrograma, LArgumentos);
    end, EConexionPareja);
end;

function ParejaDePrueba(const ANombre: string): TParejaDeLista;
begin
  Result.Nombre := ANombre;
  Result.Anfitrion := '192.168.1.20';
  Result.Ajustes.Usuario := 'CASA\ana';
  Result.Ajustes.PuertoVentana := 3390;
  Result.Ajustes.PuertoConsola := 2222;
end;

procedure TTestsConexionPareja.LaListaLlevaLasDosFormasDeEntrarYNingunaClave;
const
  Grupo = 'root.children[0].';
var
  LJson: TJSONValue;
begin
  LJson := TJSONObject.ParseJSONValue(TListaRdc.Contenido([ParejaDePrueba('casa "1"')]));
  try
    Assert.IsNotNull(LJson);
    Assert.AreEqual(1, LJson.GetValue<Integer>('formatVersion'));
    Assert.AreEqual('file', LJson.GetValue<string>('root.type'));
    Assert.AreEqual('casa "1"', LJson.GetValue<string>(Grupo + 'properties.name'));
    Assert.AreEqual('192.168.1.20', LJson.GetValue<string>(Grupo + 'children[0].properties.name'));
    Assert.AreEqual('3390', LJson.GetValue<string>(Grupo + 'children[0].settings.connectionSettings.port'));
    Assert.IsFalse(LJson.GetValue<Boolean>(Grupo + 'children[0].settings.connectionSettings.inherit'));
    Assert.AreEqual('SSH', LJson.GetValue<string>(Grupo + 'children[1].settings.rdcmxProtocol.protocol'));
    Assert.AreEqual('2222', LJson.GetValue<string>(Grupo + 'children[1].settings.rdcmxSsh.port'));
    Assert.AreEqual('CASA\ana', LJson.GetValue<string>(Grupo + 'children[1].settings.rdcmxSsh.userName'));
  finally
    LJson.Free;
  end;
end;

procedure TTestsConexionPareja.LaListaCambiadaPorLaPersonaNoSePisa;
var
  LCarpeta, LRuta: string;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-lista-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(LCarpeta);
  try
    LRuta := TListaRdc.Ruta(TPath.Combine(LCarpeta, 'indice.db'));
    Assert.AreEqual(TPath.Combine(LCarpeta, 'parejas-indice.rdcx'), LRuta);
    Assert.IsTrue(TListaRdc.Preparar(LRuta, [ParejaDePrueba('una')], False));
    Assert.IsTrue(TListaRdc.Preparar(LRuta, [ParejaDePrueba('dos')], False), 'sin tocar, se pone al día');
    Assert.Contains(TFile.ReadAllText(LRuta), '"dos"');
    TFile.WriteAllText(LRuta, 'lo de la persona');
    Assert.IsFalse(TListaRdc.Preparar(LRuta, [ParejaDePrueba('tres')], False));
    Assert.AreEqual('lo de la persona', TFile.ReadAllText(LRuta));
    Assert.IsTrue(TListaRdc.Preparar(LRuta, [ParejaDePrueba('tres')], True));
    Assert.Contains(TFile.ReadAllText(LRuta), '"tres"');
    Assert.AreEqual(2, Integer(Length(TDirectory.GetFiles(LCarpeta, '*.rdcx'))), 'la suya queda al lado');
  finally
    TDirectory.Delete(LCarpeta, True);
  end;
end;

procedure TTestsConexionPareja.SoloSeAbreRdcManagerX;
begin
  Assert.WillRaise(
    procedure
    begin
      TConexionPareja.AbrirLista(ParamStr(0), 'lista.rdcx');
    end, EConexionPareja, 'otro programa');
  Assert.WillRaise(
    procedure
    begin
      TConexionPareja.AbrirLista('C:\no-existe\RDCManagerX.exe', 'lista.rdcx');
    end, EConexionPareja, 'no está');
end;

procedure TTestsConexionPareja.LosAjustesSeGuardanYSeVanConLaPareja;
var
  LCarpeta: string;
  LPareja: TPareja;
  LAjustes: TAjustesConexion;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-conexion-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(LCarpeta);
  try
    TFabricaConexiones.Inicializar(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\sqlite3.dll')),
      TPath.Combine(LCarpeta, 'indice.db'));
    TMigraciones.Aplicar(TFabricaConexiones.Conexion);
    TParejas.Guardar('casa', Url, 'secreto');
    Assert.IsTrue(TParejas.BuscarPorNombre('casa', LPareja));
    LAjustes := TParejas.Ajustes(LPareja.Id);
    Assert.AreEqual('', LAjustes.Usuario);
    Assert.AreEqual(3389, LAjustes.PuertoVentana, 'sin guardar nada, los puertos habituales');
    Assert.AreEqual(22, LAjustes.PuertoConsola);
    LAjustes.Usuario := 'ana';
    LAjustes.PuertoConsola := 2222;
    TParejas.GuardarAjustes(LPareja.Id, LAjustes);
    LAjustes.PuertoVentana := 3390;
    TParejas.GuardarAjustes(LPareja.Id, LAjustes);
    LAjustes := TParejas.Ajustes(LPareja.Id);
    Assert.AreEqual('ana', LAjustes.Usuario);
    Assert.AreEqual(3390, LAjustes.PuertoVentana);
    Assert.AreEqual(2222, LAjustes.PuertoConsola);
    TParejas.Borrar(LPareja.Id);
    Assert.AreEqual(0, Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM parejas_conexion')),
      'se van con la pareja');
  finally
    TFabricaConexiones.Liberar;
    TDirectory.Delete(LCarpeta, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsConexionPareja);

end.
