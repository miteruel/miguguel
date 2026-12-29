// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.MapaBD;

// Mapa de la base (/esquema): registros, campos y claves foráneas en las dos direcciones, sobre una base temporal.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Datos.MapaBD;

type
  [TestFixture]
  TTestsMapaBD = class
  strict private
    FCarpeta: string;
    FConexion: TFDConnection;
    function Buscar(const ATablas: TArray<TTablaBD>; const ANombre: string): TTablaBD;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure CuentaRegistrosYCamposYRelaciones;
    [Test] procedure LasRelacionesSeVenPorLosDosLados;
    [Test] procedure LasTablasInternasSeReconocen;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion;

procedure TTestsMapaBD.Preparar;
begin
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\sqlite3.dll')), ':memory:');
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-mapa-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  FConexion := TFabricaConexiones.CrearConexion(TPath.Combine(FCarpeta, 'mapa.db'));
  FConexion.ExecSQL('CREATE TABLE padres (id INTEGER PRIMARY KEY, nombre TEXT NOT NULL)');
  FConexion.ExecSQL('CREATE TABLE hijos (id INTEGER PRIMARY KEY, padre_id INTEGER REFERENCES padres(id))');
  FConexion.ExecSQL('INSERT INTO padres (id, nombre) VALUES (1, ''uno'')');
  FConexion.ExecSQL('INSERT INTO hijos (id, padre_id) VALUES (1, 1), (2, 1)');
end;

procedure TTestsMapaBD.Limpiar;
begin
  FreeAndNil(FConexion);
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsMapaBD.Buscar(const ATablas: TArray<TTablaBD>; const ANombre: string): TTablaBD;
var
  LTabla: TTablaBD;
begin
  for LTabla in ATablas do
    if LTabla.Nombre = ANombre then
      Exit(LTabla);
  Assert.Fail('no aparece la tabla ' + ANombre);
  Result := Default(TTablaBD);
end;

procedure TTestsMapaBD.CuentaRegistrosYCamposYRelaciones;
var
  LTablas: TArray<TTablaBD>;
  LPadres, LHijos: TTablaBD;
begin
  LTablas := TMapaBD.Leer(FConexion);
  LPadres := Buscar(LTablas, 'padres');
  LHijos := Buscar(LTablas, 'hijos');

  Assert.AreEqual(Int64(1), LPadres.Registros, 'registros de padres');
  Assert.AreEqual(Int64(2), LHijos.Registros, 'registros de hijos');
  Assert.AreEqual(2, Integer(Length(LPadres.Columnas)), 'campos de padres');
  Assert.IsTrue(LPadres.Columnas[0].EsClavePrimaria, 'id es la clave primaria');
  Assert.AreEqual(1, Integer(Length(LHijos.Salientes)), 'hijos tiene una clave foránea');
  Assert.AreEqual('padre_id', LHijos.Salientes[0].ColumnaOrigen);
  Assert.AreEqual('padres', LHijos.Salientes[0].TablaDestino);
  Assert.AreEqual('id', LHijos.Salientes[0].ColumnaDestino);
  Assert.IsFalse(LTablas[0].Interna, 'una tabla normal no es interna');
end;

procedure TTestsMapaBD.LasRelacionesSeVenPorLosDosLados;
var
  LTablas: TArray<TTablaBD>;
  LPadres: TTablaBD;
begin
  LTablas := TMapaBD.Leer(FConexion);
  LPadres := Buscar(LTablas, 'padres');
  Assert.AreEqual(0, Integer(Length(LPadres.Salientes)), 'padres no apunta a nadie');
  Assert.AreEqual(1, Integer(Length(LPadres.Entrantes)), 'padres recibe una referencia');
  Assert.AreEqual('hijos', LPadres.Entrantes[0].TablaDestino, 'la tabla que contiene la clave');
  Assert.AreEqual('padre_id', LPadres.Entrantes[0].ColumnaDestino, 'la columna que contiene la clave');
  Assert.AreEqual('id', LPadres.Entrantes[0].ColumnaOrigen, 'la columna de padres a la que apunta');
end;

procedure TTestsMapaBD.LasTablasInternasSeReconocen;
begin
  Assert.IsTrue(TMapaBD.EsInterna('lineas_fts_data'), 'sufijo de FTS5');
  Assert.IsTrue(TMapaBD.EsInterna('nombres_fts'), 'tabla FTS5');
  Assert.IsTrue(TMapaBD.EsInterna('vec_nomicembedtext_768'), 'sqlite-vec');
  Assert.IsFalse(TMapaBD.EsInterna('archivos'), 'tabla de datos');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMapaBD);

end.
