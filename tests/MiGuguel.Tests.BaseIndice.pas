// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.BaseIndice;

// Montaje común de las pruebas que necesitan un índice real: carpeta temporal, base de datos, y un trabajo indexado con
// los archivos que cada prueba escribe. Las fixtures heredan de TBaseIndice; esta clase no es una fixture.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  TBaseIndice = class
  strict private
    FCarpeta: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
  protected
    /// <summary>Las fixtures lo redefinen para escribir sus archivos y crear su trabajo; se llama con el índice ya listo.</summary>
    procedure Montar; virtual;
    /// <summary>Las fixtures lo redefinen para soltar lo suyo antes de que se limpie el índice (un [TearDown] propio anularía el de esta clase).</summary>
    procedure AntesDeLimpiar; virtual;
    /// <summary>Carpeta temporal donde se escriben los archivos de los trabajos.</summary>
    function Raiz: string;
    /// <summary>Escribe un archivo (con BOM) creando las carpetas que falten.</summary>
    procedure Escribir(const ARuta, AContenido: string);
    /// <summary>Crea el trabajo, lo indexa y devuelve su id.</summary>
    function CrearEIndexar(const ANombre, ARuta: string; const AExtensiones: TArray<string>): Integer;
  public
    [Setup] procedure PrepararIndice;
    [TearDown] procedure LimpiarIndice;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TBaseIndice.PrepararIndice;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-idx-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raices'));
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  Montar;
end;

procedure TBaseIndice.Montar;
begin
end;

procedure TBaseIndice.AntesDeLimpiar;
begin
end;

procedure TBaseIndice.LimpiarIndice;
begin
  AntesDeLimpiar;
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TBaseIndice.Raiz: string;
begin
  Result := TPath.Combine(FCarpeta, 'raices');
end;

procedure TBaseIndice.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TBaseIndice.CrearEIndexar(const ANombre, ARuta: string; const AExtensiones: TArray<string>): Integer;
var
  LMotor: TMotorIndexador;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, AExtensiones, [], 1024 * 1024);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, Result));
  finally
    LMotor.Free;
  end;
end;

end.