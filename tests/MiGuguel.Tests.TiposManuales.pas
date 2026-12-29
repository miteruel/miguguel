// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.TiposManuales;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsTiposManuales = class
  strict private
    FCarpeta: string;
    procedure Iniciar;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ListaYValidacion;
    [Test] procedure ObtenerIgnoraMayusculasYBarraFinal;
    [Test] procedure FijarCambiaYQuitaLaAsignacion;
    [Test] procedure FijarUnTipoInvalidoLanza;
  end;

implementation

uses
  System.IOUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.TiposManuales;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsTiposManuales.Iniciar;
begin
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

procedure TTestsTiposManuales.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-tipos-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  Iniciar;
end;

procedure TTestsTiposManuales.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsTiposManuales.ListaYValidacion;
begin
  Assert.AreEqual(13, Integer(Length(TTiposManuales.Lista)), 'los tipos del catálogo de programas');
  Assert.IsTrue(TTiposManuales.EsValido('Juego'));
  Assert.IsFalse(TTiposManuales.EsValido('juego'), 'los tipos se comparan tal cual');
  Assert.IsFalse(TTiposManuales.EsValido('Inventado'));
end;

procedure TTestsTiposManuales.ObtenerIgnoraMayusculasYBarraFinal;
begin
  TTiposManuales.Fijar('E:\Comun\Juegos\', 'Juego');
  Assert.AreEqual('Juego', TTiposManuales.Obtener('e:\comun\juegos'));
  Assert.AreEqual('', TTiposManuales.Obtener('E:\Comun\Otra'), 'una carpeta sin tipo');
end;

procedure TTestsTiposManuales.FijarCambiaYQuitaLaAsignacion;
begin
  TTiposManuales.Fijar('E:\proyectos\x', 'Juego');
  TTiposManuales.Fijar('E:\proyectos\x', 'Librería');
  Assert.AreEqual('Librería', TTiposManuales.Obtener('E:\proyectos\x'), 'sustituye el tipo anterior');
  TTiposManuales.Fijar('E:\proyectos\x', '');
  Assert.AreEqual('', TTiposManuales.Obtener('E:\proyectos\x'), 'con vacío se quita');
end;

procedure TTestsTiposManuales.FijarUnTipoInvalidoLanza;
begin
  Assert.WillRaise(
    procedure
    begin
      TTiposManuales.Fijar('E:\proyectos\y', 'Inventado');
    end,
    EArgumentException);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsTiposManuales);

end.
