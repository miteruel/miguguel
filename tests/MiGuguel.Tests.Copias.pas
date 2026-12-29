// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Copias;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Copias;

type
  [TestFixture]
  TTestsCopias = class
  strict private
    FCarpeta: string;
    FDb: string;
    FConexion: TFDConnection;
    function CrearArchivo(const ARuta: string; AFecha: TDateTime): string;
    function Trabajos(AConexion: TFDConnection): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure NombresValidosSeAceptan;
    [Test] procedure NombresMaliciososSeRechazan;
    [Test] procedure NombresConCaracteresRaros;
    [Test] procedure EspacioSuficienteExigeUnVeintePorCiento;
    [Test] procedure NombreDisponibleAnadeSufijoSiYaExiste;
    [Test] procedure ListarOrdenaDeLaMasRecienteALaMasAntigua;
    [Test] procedure ListarIgnoraLoQueNoEsUnaCopia;
    [Test] procedure CrearHaceUnaCopiaQueConservaLosDatos;
    [Test] procedure DosCopiasSeguidasTienenNombresDistintos;
    [Test] procedure ComprobarDetectaUnArchivoQueNoEsUnaBase;
    [Test] procedure EliminarBorraLaCopiaListada;
    [Test] procedure EliminarNoAceptaNombresQueNoEstanEnElListado;
    [Test] procedure RutaDeCopiaSoloDaLasCopiasDeLaCarpeta;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

{ TTestsCopias }

procedure TTestsCopias.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-cop-' + TGUID.NewGuid.ToString);
  FDb := TPath.Combine(TPath.Combine(FCarpeta, 'datos'), 'miguguel.db');
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), FDb);
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  // Datos de prueba: dos trabajos, para comprobar que la copia los conserva.
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz1'));
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz2'));
  TRepositorioTrabajos.Crear(FConexion, 'uno', TPath.Combine(FCarpeta, 'raiz1'), ['pas'], [], MegaByte);
  TRepositorioTrabajos.Crear(FConexion, 'dos', TPath.Combine(FCarpeta, 'raiz2'), ['pas'], [], MegaByte);
end;

procedure TTestsCopias.Limpiar;
begin
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsCopias.CrearArchivo(const ARuta: string; AFecha: TDateTime): string;
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, 'contenido de prueba');
  TFile.SetLastWriteTime(ARuta, AFecha);
  Result := ARuta;
end;

function TTestsCopias.Trabajos(AConexion: TFDConnection): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT COUNT(*) FROM trabajos');
    Result := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsCopias.NombresValidosSeAceptan;
begin
  Assert.IsTrue(TGestorCopias.NombreCopiaValido('miguguel-20260101-000000.db'));
  Assert.IsTrue(TGestorCopias.NombreCopiaValido('miguguel-20260101-000000-2.db'), 'sufijo de un dígito');
  Assert.IsTrue(TGestorCopias.NombreCopiaValido('miguguel-20261231-235959-9999.db'), 'sufijo de cuatro dígitos');
end;

procedure TTestsCopias.NombresMaliciososSeRechazan;
var
  Maliciosos: TArray<string>;
  LNombre: string;
begin
  Maliciosos := [
    '', 'x', '.db', 'miguguel.db', 'miguguel-.db',
    'miguguel-20260101-000000', 'miguguel-20260101-000000.DB', 'MIGUGUEL-20260101-000000.db',
    'Miguguel-20260101-000000.db', 'miguguel-20260101-000000.db.exe', 'miguguel-20260101-000000.db.',
    'miguguel-20260101-000000.dbx', 'miguguel-20260101-000000.txt', 'miguguel-20260101-000000.db ',
    ' miguguel-20260101-000000.db', 'miguguel-20260101-000000.db' + #10, 'miguguel-20260101-000000.db' + #0 + 'x',
    '..\x.db', '../x.db', 'miguguel-20260101-000000.db\..\..\x',
    'miguguel-20260101-000000.db/../x', '..\miguguel-20260101-000000.db',
    'C:\Windows\miguguel-20260101-000000.db', 'C:miguguel-20260101-000000.db', '\\servidor\c$\x.db',
    'datos\miguguel.db', 'miguguel-20260101-000000-.db', 'miguguel-20260101-000000-12345.db',
    'miguguel-20260101-000000-a.db', 'miguguel-2026010a-000000.db', 'miguguel-20260101_000000.db',
    'miguguel-20260101-000000--2.db', 'miguguel 20260101-000000.db'];
  for LNombre in Maliciosos do
    Assert.IsFalse(TGestorCopias.NombreCopiaValido(LNombre), 'debe rechazarse: [' + LNombre + ']');
end;

procedure TTestsCopias.NombresConCaracteresRaros;
begin
  Assert.IsFalse(TGestorCopias.NombreCopiaValido('miguguel-20260101-0000ñ0.db'), 'unicode en la fecha');
  Assert.IsFalse(TGestorCopias.NombreCopiaValido('miguguel-２０２６０１０１-000000.db'), 'dígitos de ancho completo');
  Assert.IsFalse(TGestorCopias.NombreCopiaValido('miguguel-20260101-000000-٣.db'), 'dígito arábigo');
  Assert.IsFalse(TGestorCopias.NombreCopiaValido('miguguel-20260101-000000-' + StringOfChar('1', 500) + '.db'),
    'nombre muy largo');
  Assert.IsFalse(TGestorCopias.NombreCopiaValido(StringOfChar('a', 100000)), 'cadena enorme');
end;

procedure TTestsCopias.EspacioSuficienteExigeUnVeintePorCiento;
begin
  Assert.IsTrue(TGestorCopias.EspacioSuficiente(1200, 1000), 'justo el 120 %');
  Assert.IsFalse(TGestorCopias.EspacioSuficiente(1199, 1000), 'un byte menos');
  Assert.IsTrue(TGestorCopias.EspacioSuficiente(0, 0), 'base vacía');
  Assert.IsFalse(TGestorCopias.EspacioSuficiente(0, 1), 'disco lleno');
end;

procedure TTestsCopias.NombreDisponibleAnadeSufijoSiYaExiste;
var
  LCarpeta: string;
  LMomento: TDateTime;
begin
  LCarpeta := TGestorCopias.CarpetaCopias(FDb);
  LMomento := EncodeDateTime(2026, 1, 1, 10, 10, 10, 0);
  Assert.AreEqual('miguguel-20260101-101010.db', TGestorCopias.NombreDisponible(LCarpeta, LMomento));
  CrearArchivo(TPath.Combine(LCarpeta, 'miguguel-20260101-101010.db'), LMomento);
  Assert.AreEqual('miguguel-20260101-101010-2.db', TGestorCopias.NombreDisponible(LCarpeta, LMomento));
  CrearArchivo(TPath.Combine(LCarpeta, 'miguguel-20260101-101010-2.db'), LMomento);
  Assert.AreEqual('miguguel-20260101-101010-3.db', TGestorCopias.NombreDisponible(LCarpeta, LMomento));
end;

procedure TTestsCopias.ListarOrdenaDeLaMasRecienteALaMasAntigua;
var
  LCarpeta: string;
  LLista: TArray<TCopiaBD>;
begin
  LCarpeta := TGestorCopias.CarpetaCopias(FDb);
  CrearArchivo(TPath.Combine(LCarpeta, 'miguguel-20250101-120000.db'), EncodeDateTime(2025, 1, 1, 12, 0, 0, 0));
  CrearArchivo(TPath.Combine(LCarpeta, 'miguguel-20260302-080000.db'), EncodeDateTime(2026, 3, 2, 8, 0, 0, 0));
  CrearArchivo(TPath.Combine(LCarpeta, 'miguguel-20251210-101010-2.db'), EncodeDateTime(2025, 12, 10, 10, 10, 10, 0));

  LLista := TGestorCopias.Listar(FDb);
  Assert.AreEqual(3, Integer(Length(LLista)));
  Assert.AreEqual('miguguel-20260302-080000.db', LLista[0].Nombre);
  Assert.AreEqual('miguguel-20251210-101010-2.db', LLista[1].Nombre);
  Assert.AreEqual('miguguel-20250101-120000.db', LLista[2].Nombre);
  Assert.AreEqual(Int64(Length('contenido de prueba')), LLista[0].Tamano);
end;

procedure TTestsCopias.ListarIgnoraLoQueNoEsUnaCopia;
var
  LCarpeta: string;
  LLista: TArray<TCopiaBD>;
  LFecha: TDateTime;
begin
  LCarpeta := TGestorCopias.CarpetaCopias(FDb);
  LFecha := EncodeDateTime(2026, 1, 1, 0, 0, 0, 0);
  CrearArchivo(TPath.Combine(LCarpeta, 'notas.db'), LFecha);
  CrearArchivo(TPath.Combine(LCarpeta, 'miguguel-20260101-000000.txt'), LFecha);
  CrearArchivo(TPath.Combine(LCarpeta, 'otra-20260101-000000.db'), LFecha);
  CrearArchivo(TPath.Combine(LCarpeta, 'miguguel-20260101-000000.db.bak'), LFecha);
  CrearArchivo(TPath.Combine(LCarpeta, 'miguguel-20260101-000000.db-wal'), LFecha);
  CrearArchivo(TPath.Combine(LCarpeta, 'miguguel-20260101-000000.db'), LFecha);
  TDirectory.CreateDirectory(TPath.Combine(LCarpeta, 'miguguel-20260101-000001.db'));

  LLista := TGestorCopias.Listar(FDb);
  Assert.AreEqual(1, Integer(Length(LLista)), 'solo la copia válida');
  Assert.AreEqual('miguguel-20260101-000000.db', LLista[0].Nombre);
end;

procedure TTestsCopias.CrearHaceUnaCopiaQueConservaLosDatos;
var
  LCopia: TCopiaBD;
  LConexionCopia: TFDConnection;
  LOrigen: Integer;
begin
  Assert.AreEqual(2, Trabajos(FConexion), 'precondición: dos trabajos en la base');
  LCopia := TGestorCopias.Crear(FDb);

  Assert.IsTrue(TGestorCopias.NombreCopiaValido(LCopia.Nombre));
  Assert.AreEqual(TGestorCopias.CarpetaCopias(FDb), ExtractFilePath(LCopia.Ruta).TrimRight(['\']));
  Assert.IsTrue(TFile.Exists(LCopia.Ruta), 'el archivo de la copia existe');
  Assert.IsTrue(LCopia.Tamano > 0);
  Assert.AreEqual('', TGestorCopias.Comprobar(LCopia.Ruta), 'la copia pasa integrity_check');

  TFabricaConexiones.Bloquear;
  try
    LOrigen := Trabajos(FConexion);
  finally
    TFabricaConexiones.Desbloquear;
  end;
  LConexionCopia := TFabricaConexiones.CrearConexion(LCopia.Ruta);
  try
    Assert.AreEqual(LOrigen, Trabajos(LConexionCopia), 'la copia tiene los mismos trabajos');
  finally
    LConexionCopia.Free;
  end;
  Assert.AreEqual(1, Integer(Length(TGestorCopias.Listar(FDb))));
end;

procedure TTestsCopias.DosCopiasSeguidasTienenNombresDistintos;
var
  LPrimera: TCopiaBD;
  LSegunda: TCopiaBD;
begin
  // Puede que las dos caigan en el mismo segundo: el nombre debe ser distinto en cualquier caso.
  LPrimera := TGestorCopias.Crear(FDb);
  LSegunda := TGestorCopias.Crear(FDb);
  Assert.AreNotEqual(LPrimera.Nombre, LSegunda.Nombre);
  Assert.IsTrue(TFile.Exists(LPrimera.Ruta));
  Assert.IsTrue(TFile.Exists(LSegunda.Ruta));
  Assert.AreEqual(2, Integer(Length(TGestorCopias.Listar(FDb))));
end;

procedure TTestsCopias.ComprobarDetectaUnArchivoQueNoEsUnaBase;
var
  LRuta: string;
begin
  LRuta := TPath.Combine(TGestorCopias.CarpetaCopias(FDb), 'miguguel-20260101-000000.db');
  CrearArchivo(LRuta, EncodeDateTime(2026, 1, 1, 0, 0, 0, 0));
  Assert.AreNotEqual('', TGestorCopias.Comprobar(LRuta), 'un texto no es una base SQLite');
end;

procedure TTestsCopias.EliminarBorraLaCopiaListada;
var
  LCopia: TCopiaBD;
begin
  LCopia := TGestorCopias.Crear(FDb);
  TGestorCopias.Eliminar(FDb, LCopia.Nombre);
  Assert.IsFalse(TFile.Exists(LCopia.Ruta));
  Assert.AreEqual(0, Integer(Length(TGestorCopias.Listar(FDb))));
end;

procedure TTestsCopias.EliminarNoAceptaNombresQueNoEstanEnElListado;
var
  LFecha: TDateTime;
  LEnDatos: string;
begin
  LFecha := EncodeDateTime(2026, 1, 1, 0, 0, 0, 0);
  // Un archivo con nombre válido, pero fuera de copias\: no está en el listado y no se puede borrar.
  LEnDatos := TPath.Combine(ExtractFilePath(FDb), 'miguguel-20260101-000000.db');
  CrearArchivo(LEnDatos, LFecha);

  Assert.WillRaise(procedure begin TGestorCopias.Eliminar(FDb, 'miguguel-20260101-000000.db') end,
    ECopiaError, 'fuera de copias\ no hay nada que borrar');
  Assert.WillRaise(procedure begin TGestorCopias.Eliminar(FDb, 'miguguel-20990101-000000.db') end,
    ECopiaError, 'una copia que no existe');
  Assert.WillRaise(procedure begin TGestorCopias.Eliminar(FDb, '..\miguguel-20260101-000000.db') end,
    ECopiaError, 'nombre con ruta');
  Assert.WillRaise(procedure begin TGestorCopias.Eliminar(FDb, 'miguguel.db') end,
    ECopiaError, 'la propia base de datos');
  Assert.IsTrue(TFile.Exists(LEnDatos), 'el archivo de fuera no se ha tocado');
  Assert.IsTrue(TFile.Exists(FDb), 'la base de datos no se ha tocado');
end;

procedure TTestsCopias.RutaDeCopiaSoloDaLasCopiasDeLaCarpeta;
var
  LCopia: TCopiaBD;
  LRuta: string;
begin
  LCopia := TGestorCopias.Crear(FDb);
  Assert.IsTrue(TGestorCopias.RutaDeCopia(FDb, LCopia.Nombre, LRuta));
  Assert.AreEqual(LCopia.Ruta, LRuta);
  Assert.IsFalse(TGestorCopias.RutaDeCopia(FDb, '..\miguguel.db', LRuta));
  Assert.IsFalse(TGestorCopias.RutaDeCopia(FDb, 'C:\Windows\win.ini', LRuta));
  Assert.IsFalse(TGestorCopias.RutaDeCopia(FDb, 'miguguel.db', LRuta));
  Assert.AreEqual('', LRuta);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCopias);

end.
