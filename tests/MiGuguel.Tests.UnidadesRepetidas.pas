// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.UnidadesRepetidas;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsUnidadesRepetidas = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure MismoNombreEnDosRutasDelMismoTrabajoSale;
    [Test] procedure MismoNombreEnTrabajosDistintosNoSale;
    [Test] procedure NoDistingueMayusculas;
    [Test] procedure LaRaizLimitaLaBusqueda;
    [Test] procedure UnTrabajoOcultoNoSale;
    [Test] procedure SinRepetidosDevuelveVacio;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.UnidadesRepetidas,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

{ TTestsUnidadesRepetidas }

procedure TTestsUnidadesRepetidas.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-unid-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  // Igual que las pruebas del buscador: la base de la prueba es la conexión compartida.
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsUnidadesRepetidas.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsUnidadesRepetidas.Escribir(const ARuta: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, 'unit ' + TPath.GetFileNameWithoutExtension(ARuta) + '; interface implementation end.',
    TEncoding.UTF8);
end;

function TTestsUnidadesRepetidas.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], 1024 * 1024);
end;

procedure TTestsUnidadesRepetidas.Indexar(AId: Integer);
var
  LMotor: TMotorIndexador;
begin
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, AId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsUnidadesRepetidas.MismoNombreEnDosRutasDelMismoTrabajoSale;
var
  LUnidades: TArray<TUnidadRepetida>;
begin
  Escribir(TPath.Combine(FRaiz, 'uno\src\Util.pas'));
  Escribir(TPath.Combine(FRaiz, 'uno\copia\Util.pas'));
  Escribir(TPath.Combine(FRaiz, 'uno\src\Otra.pas'));
  Indexar(Crear('uno', TPath.Combine(FRaiz, 'uno')));

  LUnidades := TUnidadesRepetidas.Buscar('');
  Assert.AreEqual(1, Integer(Length(LUnidades)), 'solo Util aparece dos veces');
  Assert.AreEqual('uno', LUnidades[0].Trabajo);
  Assert.AreEqual('Util', LUnidades[0].Nombre, 'nombre sin extensión');
  Assert.AreEqual(2, Integer(Length(LUnidades[0].Rutas)), 'dos rutas');
  Assert.IsTrue(CompareText(LUnidades[0].Rutas[0], LUnidades[0].Rutas[1]) < 0, 'rutas ordenadas');
end;

procedure TTestsUnidadesRepetidas.MismoNombreEnTrabajosDistintosNoSale;
begin
  Escribir(TPath.Combine(FRaiz, 'uno\a\Util.pas'));
  Escribir(TPath.Combine(FRaiz, 'dos\b\Util.pas'));
  Indexar(Crear('uno', TPath.Combine(FRaiz, 'uno')));
  Indexar(Crear('dos', TPath.Combine(FRaiz, 'dos')));

  Assert.AreEqual(0, Integer(Length(TUnidadesRepetidas.Buscar(''))), 'son trabajos distintos, no rutas del mismo');
end;

procedure TTestsUnidadesRepetidas.NoDistingueMayusculas;
var
  LUnidades: TArray<TUnidadRepetida>;
begin
  Escribir(TPath.Combine(FRaiz, 'uno\a\util.pas'));
  Escribir(TPath.Combine(FRaiz, 'uno\b\UTIL.PAS'));
  Indexar(Crear('uno', TPath.Combine(FRaiz, 'uno')));

  LUnidades := TUnidadesRepetidas.Buscar('');
  Assert.AreEqual(1, Integer(Length(LUnidades)), 'util y UTIL son la misma unidad');
  Assert.AreEqual(2, Integer(Length(LUnidades[0].Rutas)));
end;

procedure TTestsUnidadesRepetidas.LaRaizLimitaLaBusqueda;
begin
  Escribir(TPath.Combine(FRaiz, 'uno\a\Util.pas'));
  Escribir(TPath.Combine(FRaiz, 'uno\b\Util.pas'));
  Escribir(TPath.Combine(FRaiz, 'dos\a\Lista.pas'));
  Escribir(TPath.Combine(FRaiz, 'dos\b\Lista.pas'));
  Indexar(Crear('uno', TPath.Combine(FRaiz, 'uno')));
  Indexar(Crear('dos', TPath.Combine(FRaiz, 'dos')));

  Assert.AreEqual(2, Integer(Length(TUnidadesRepetidas.Buscar(''))), 'los dos trabajos sin raíz');
  Assert.AreEqual(1, Integer(Length(TUnidadesRepetidas.Buscar('uno'))), 'solo el trabajo uno');
  Assert.AreEqual('Util', TUnidadesRepetidas.Buscar('uno')[0].Nombre);
  Assert.AreEqual('Lista', TUnidadesRepetidas.Buscar('DOS')[0].Nombre, 'el nombre del trabajo no distingue mayúsculas');
end;

procedure TTestsUnidadesRepetidas.UnTrabajoOcultoNoSale;
var
  LId: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'oculto\a\Util.pas'));
  Escribir(TPath.Combine(FRaiz, 'oculto\b\Util.pas'));
  LId := Crear('oculto', TPath.Combine(FRaiz, 'oculto'));
  Indexar(LId);
  FConexion.ExecSQL('UPDATE trabajos SET visible = 0 WHERE id = ?', [LId]);

  Assert.AreEqual(0, Integer(Length(TUnidadesRepetidas.Buscar(''))), 'el trabajo oculto no sale');
  Assert.AreEqual(0, Integer(Length(TUnidadesRepetidas.Buscar('oculto'))), 'ni al pedirlo por nombre');
end;

procedure TTestsUnidadesRepetidas.SinRepetidosDevuelveVacio;
begin
  Escribir(TPath.Combine(FRaiz, 'uno\a\Util.pas'));
  Escribir(TPath.Combine(FRaiz, 'uno\a\Lista.pas'));
  Indexar(Crear('uno', TPath.Combine(FRaiz, 'uno')));

  Assert.AreEqual(0, Integer(Length(TUnidadesRepetidas.Buscar(''))));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsUnidadesRepetidas);

end.
