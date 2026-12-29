// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Vision;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsVision = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    procedure Escribir(const ARelativa, AContenido: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure EstadoIndiceNombraElTrabajo;
    [Test] procedure CapasDetectaLaInfraccion;
    [Test] procedure ReglasSinInfraccionesLoDicen;
    [Test] procedure ProyectoResumenDeCarpetaIndexada;
    [Test] procedure ProyectoResumenRechazaCarpetaFueraDelIndice;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Busqueda.Vision,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Parsers.Registro;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsVision.Preparar;
var
  LExtensiones: TArray<string>;
  LRegistro: TRegistroAnalizadores;
  LMotor: TMotorIndexador;
  LTrabajo: Integer;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-vision-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);

  Escribir('proyecto\package.json', '{"name":"web","scripts":{"start":"node server.js"}}');
  Escribir('proyecto\App.pas', 'unit App;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'end.' + sLineBreak);
  Escribir('capa\MiGuguel.Datos.Malo.pas', 'unit MiGuguel.Datos.Malo;' + sLineBreak + 'interface' + sLineBreak +
    'uses' + sLineBreak + '  MiGuguel.Web.Enrutador;' + sLineBreak + 'implementation' + sLineBreak + 'end.' + sLineBreak);

  SetLength(LExtensiones, 1);
  LExtensiones[0] := 'pas';
  LTrabajo := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'vision', FRaiz, LExtensiones, [], 1024 * 1024);
  LRegistro := CrearRegistroPorDefecto;
  LMotor := TMotorIndexador.Create(TFabricaConexiones.Conexion, LRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LTrabajo));
  finally
    LMotor.Free;
    LRegistro.Free;
  end;
end;

procedure TTestsVision.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsVision.Escribir(const ARelativa, AContenido: string);
var
  LRuta: string;
begin
  LRuta := TPath.Combine(FRaiz, ARelativa);
  TDirectory.CreateDirectory(TPath.GetDirectoryName(LRuta));
  TFile.WriteAllText(LRuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsVision.EstadoIndiceNombraElTrabajo;
var
  LTexto: string;
begin
  LTexto := TVision.EstadoIndice;
  Assert.IsTrue(Pos('vision', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('archivos', LTexto) > 0, LTexto);
end;

procedure TTestsVision.CapasDetectaLaInfraccion;
var
  LTexto: string;
begin
  LTexto := TVision.Capas;
  Assert.IsTrue(Pos('Infracciones: 1.', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('MiGuguel.Datos.Malo', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('Web > Busqueda', LTexto) > 0, 'el orden de capas va de la superior a la inferior');
end;

procedure TTestsVision.ReglasSinInfraccionesLoDicen;
begin
  Assert.IsTrue(Pos('Ninguna infracción', TVision.Reglas) > 0, 'ningún SQL con +, ni acentos sin BOM, ni proyectos');
end;

procedure TTestsVision.ProyectoResumenDeCarpetaIndexada;
var
  LEncontrado: Boolean;
  LTexto: string;
begin
  LTexto := TVision.ProyectoResumen(TPath.Combine(FRaiz, 'proyecto'), LEncontrado);
  Assert.IsTrue(LEncontrado);
  Assert.IsTrue(Pos('Aplicación Node.js', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('npm run start', LTexto) > 0, 'el comando se muestra, no se ejecuta');
  Assert.IsTrue(Pos('Unidades más acopladas', LTexto) > 0, LTexto);
end;

procedure TTestsVision.ProyectoResumenRechazaCarpetaFueraDelIndice;
var
  LEncontrado: Boolean;
  LTexto: string;
begin
  LTexto := TVision.ProyectoResumen(TPath.Combine(FCarpeta, 'no-indexada'), LEncontrado);
  Assert.IsFalse(LEncontrado);
  Assert.IsTrue(Pos('no está en el índice', LTexto) > 0, LTexto);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsVision);

end.
