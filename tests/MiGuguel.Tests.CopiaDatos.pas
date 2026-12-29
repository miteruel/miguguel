// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CopiaDatos;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client;

type
  [TestFixture]
  TTestsCopiaDatos = class
  strict private
    FCarpeta: string;
    FDb: string;
    FSalida: string;
    FConexion: TFDConnection;
    function Cuenta(const ARuta, ASql: string): Int64;
    procedure Datos;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure CadaTablaDelEsquemaSeCopiaOSeExcluyeAProposito;
    [Test] procedure LoCopiadoNoDependeDeLoExcluido;
    [Test] procedure ElNombreDiceLaBaseYLaFecha;
    [Test] procedure NoSeAceptanNombresAjenos;
    [Test] procedure SeConservanLosUltimosDiasYUnaPorMes;
    [Test] procedure LasDeHoySeQuedanTodas;
    [Test] procedure CopiarYRecuperarDevuelveLosDatosSinElIndice;
    [Test] procedure CopiaMientrasSeEscribeSinEsperar;
    [Test] procedure NoBorraArchivosAjenos;
    [Test] procedure UnZipDanadoNoSeRecupera;
    [Test] procedure NoPisaUnaBaseQueYaExiste;
    [Test] procedure SiFallaNoDejaNadaAMedias;
    [Test] procedure RecuperaUnaCopiaDeUnEsquemaAnterior;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  System.Zip,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.CopiaDatos,
  MiGuguel.Datos.Copias,
  MiGuguel.Datos.Esquema,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos;

procedure TTestsCopiaDatos.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-cd-' + TGUID.NewGuid.ToString);
  FDb := TPath.Combine(TPath.Combine(FCarpeta, 'datos'), 'mi base.db');
  FSalida := TPath.Combine(FCarpeta, 'salida');
  TFabricaConexiones.Inicializar(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\sqlite3.dll')), FDb);
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
end;

procedure TTestsCopiaDatos.Limpiar;
begin
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsCopiaDatos.Datos;
var
  LTrabajo: Integer;
begin
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz'));
  LTrabajo := TRepositorioTrabajos.Crear(FConexion, 'uno', TPath.Combine(FCarpeta, 'raiz'), ['pas'], [], 1024 * 1024);
  FConexion.ExecSQL('UPDATE trabajos SET estado = ''terminado'', archivos_totales = 1');
  FConexion.ExecSQL('INSERT INTO carpetas (id, trabajo_id, ruta, ruta_minusculas, nombre) VALUES (1, ?, ''c'', ''c'', ''c'')', [LTrabajo]);
  FConexion.ExecSQL('INSERT INTO archivos (trabajo_id, carpeta_id, ruta, ruta_minusculas, nombre, extension, tamano, ' +
    'fecha_modificacion) VALUES (?, 1, ''c\a.pas'', ''c\a.pas'', ''a.pas'', ''pas'', 1, '''')', [LTrabajo]);
  FConexion.ExecSQL('INSERT INTO encargos (id, sesion, peticion_id, cliente, carpeta, inicio, fin, estado, peticion, respuesta, ' +
    'trabajos, avisos) VALUES (7, ''s'', ''p'', ''c'', '''', '''', '''', ''cerrado'', ''Añade una opción'', '''', ''uno'', '''')');
  FConexion.ExecSQL('INSERT INTO encargo_tokens VALUES (7, ''p'', ''m'', 1, 2, 3, 4, 5)');
  FConexion.ExecSQL('INSERT INTO decisiones (ruta, ruta_minusculas, texto, creada, encargo) VALUES (''r'', ''r'', ''así'', '''', 7)');
end;

function TTestsCopiaDatos.Cuenta(const ARuta, ASql: string): Int64;
var
  LConexion: TFDConnection;
begin
  LConexion := TFabricaConexiones.CrearConexion(ARuta);
  try
    Result := LConexion.ExecSQLScalar(ASql);
    LConexion.Close;
  finally
    LConexion.Free;
  end;
end;

procedure TTestsCopiaDatos.CadaTablaDelEsquemaSeCopiaOSeExcluyeAProposito;
var
  LConsulta: TFDQuery;
  LTabla: string;
  LTablas: Integer;
begin
  LTablas := 0;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT name FROM sqlite_master WHERE type = ''table'' AND name NOT LIKE ''%\_fts%'' ESCAPE ''\'' ' +
      'AND name NOT LIKE ''sqlite\_%'' ESCAPE ''\'' AND name NOT LIKE ''vec\_%'' ESCAPE ''\''');
    while not LConsulta.Eof do
    begin
      LTabla := LConsulta.Fields[0].AsString;
      Inc(LTablas);
      Assert.IsTrue(MatchText(LTabla, TCopiaDeDatos.Copiadas) xor MatchText(LTabla, TCopiaDeDatos.Excluidas),
        LTabla + ': decide si va en la copia diaria (TCopiaDeDatos.Copiadas) o no (Excluidas)');
      LConsulta.Next;
    end;
  finally
    LConsulta.Free;
  end;
  Assert.AreEqual(Integer(Length(TCopiaDeDatos.Copiadas) + Length(TCopiaDeDatos.Excluidas)), LTablas,
    'hay nombres en las listas que ya no son tablas');
end;

procedure TTestsCopiaDatos.LoCopiadoNoDependeDeLoExcluido;
var
  LConsulta: TFDQuery;
  LTabla: string;
begin
  for LTabla in TCopiaDeDatos.Copiadas do
  begin
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := FConexion;
      LConsulta.Open('SELECT "table" FROM pragma_foreign_key_list(''' + LTabla + ''')');
      while not LConsulta.Eof do
      begin
        Assert.IsTrue(MatchText(LConsulta.Fields[0].AsString, TCopiaDeDatos.Copiadas),
          LTabla + ' apunta a ' + LConsulta.Fields[0].AsString + ', que no se copia');
        LConsulta.Next;
      end;
    finally
      LConsulta.Free;
    end;
  end;
end;

procedure TTestsCopiaDatos.ElNombreDiceLaBaseYLaFecha;
var
  LBase: string;
  LFecha: TDateTime;
begin
  Assert.AreEqual('mi_base', TCopiaDeDatos.NombreBase(FDb));
  Assert.IsTrue(TCopiaDeDatos.LeerNombre('datos-base-2-20261227-181500.zip', LBase, LFecha));
  Assert.AreEqual('base-2', LBase);
  Assert.IsTrue(SameDateTime(EncodeDateTime(2026, 12, 27, 18, 15, 0, 0), LFecha));
end;

procedure TTestsCopiaDatos.NoSeAceptanNombresAjenos;
var
  LNombre, LBase: string;
  LFecha: TDateTime;
begin
  for LNombre in TArray<string>.Create('', 'fotos.zip', 'datos-20261227-181500.zip', 'datos--20261227-181500.zip',
    'datos-b-20261327-181500.zip', 'datos-b-20261227-181500.zip.parcial', 'datos-..\b-20261227-181500.zip',
    'datos-b-2026122a-181500.zip', 'datos-b-20261227x181500.zip', 'datos-b.zip') do
    Assert.IsFalse(TCopiaDeDatos.LeerNombre(LNombre, LBase, LFecha), LNombre);
end;

/// <summary>Una copia por cada día, de AHoy hacia atrás.</summary>
function UnaPorDia(AHoy: TDateTime; ACuantas: Integer): TArray<TCopiaDatos>;
var
  I: Integer;
begin
  SetLength(Result, ACuantas);
  for I := 0 to ACuantas - 1 do
  begin
    Result[I] := Default(TCopiaDatos);
    Result[I].Fecha := IncDay(AHoy, -I);
    Result[I].Nombre := FormatDateTime('yyyymmdd', Result[I].Fecha);
  end;
end;

procedure TTestsCopiaDatos.SeConservanLosUltimosDiasYUnaPorMes;
var
  LHoy: TDateTime;
  LCopias, LSobran: TArray<TCopiaDatos>;
  LCopia: TCopiaDatos;
  LBorradas: string;
begin
  LHoy := EncodeDateTime(2026, 12, 27, 10, 0, 0, 0);
  LCopias := UnaPorDia(LHoy, 600);
  LSobran := TCopiaDeDatos.Sobrantes(LCopias, LHoy, 14);
  LBorradas := ' ';
  for LCopia in LSobran do
    LBorradas := LBorradas + LCopia.Nombre + ' ';
  // 14 días de diciembre y el último día de los 11 meses anteriores.
  Assert.AreEqual(600 - 14 - 11, Integer(Length(LSobran)));
  Assert.IsFalse(LBorradas.Contains(' 20261214 '), 'el día 14 hacia atrás se queda');
  Assert.IsTrue(LBorradas.Contains(' 20261213 '));
  Assert.IsFalse(LBorradas.Contains(' 20261130 '), 'el último de noviembre se queda');
  Assert.IsFalse(LBorradas.Contains(' 20260131 '));
  Assert.IsTrue(LBorradas.Contains(' 20251231 '), 'hace más de 12 meses');
end;

procedure TTestsCopiaDatos.LasDeHoySeQuedanTodas;
var
  LHoy: TDateTime;
  LCopias: TArray<TCopiaDatos>;
  I: Integer;
begin
  LHoy := EncodeDateTime(2026, 12, 27, 10, 0, 0, 0);
  SetLength(LCopias, 4);
  for I := 0 to 3 do
    LCopias[I] := Default(TCopiaDatos);
  LCopias[0].Fecha := LHoy;
  LCopias[1].Fecha := IncHour(LHoy, -1);
  LCopias[2].Fecha := IncDay(LHoy, -1);
  LCopias[3].Fecha := IncHour(LCopias[2].Fecha, -1);
  LCopias := TCopiaDeDatos.Sobrantes(LCopias, LHoy, 14);
  Assert.AreEqual(1, Integer(Length(LCopias)), 'de ayer solo se queda la última');
  Assert.IsTrue(SameDateTime(IncHour(LHoy, -25), LCopias[0].Fecha));
end;

procedure TTestsCopiaDatos.CopiarYRecuperarDevuelveLosDatosSinElIndice;
var
  LCopia: TCopiaDatos;
  LNueva: string;
  LFilas: TFilasTabla;
  LEsquema, LEncargos: Integer;
begin
  Datos;
  LCopia := TCopiaDeDatos.Crear(FDb, FSalida, 14);
  Assert.AreEqual(1, Integer(Length(TCopiaDeDatos.Listar(FSalida, 'mi_base'))));
  Assert.AreEqual(1, Integer(Length(TDirectory.GetFiles(FSalida))), 'no queda ningún .parcial');
  Assert.IsFalse(TDirectory.Exists(TPath.Combine(ExtractFilePath(FDb), 'copia-en-curso')), 'no queda nada sin comprimir');

  LEncargos := -1;
  for LFilas in TCopiaDeDatos.Contenido(LCopia.Ruta, LEsquema) do
    if LFilas.Tabla = 'encargos' then
      LEncargos := Integer(LFilas.Filas);
  Assert.AreEqual(1, LEncargos);
  Assert.AreEqual(VersionEsquemaActual, LEsquema);

  LNueva := TPath.Combine(FCarpeta, 'bases\nueva.db');
  TCopiaDeDatos.Recuperar(LCopia.Ruta, LNueva);
  Assert.AreEqual(Int64(1), Cuenta(LNueva, 'SELECT COUNT(*) FROM decisiones d JOIN encargos e ON e.id = d.encargo ' +
    'WHERE e.id = 7 AND e.peticion = ''Añade una opción'''), 'con sus ids, relaciones y tildes');
  Assert.AreEqual(Int64(1), Cuenta(LNueva, 'SELECT COUNT(*) FROM trabajos WHERE nombre = ''uno'' AND estado = ''inactivo'' ' +
    'AND archivos_totales = 0'));
  Assert.AreEqual(Int64(0), Cuenta(LNueva, 'SELECT COUNT(*) FROM archivos'));
  Assert.AreEqual(Int64(0), Cuenta(LNueva, 'SELECT COUNT(*) FROM pragma_foreign_key_check'));
  Assert.AreEqual(Int64(1), Cuenta(FDb, 'SELECT COUNT(*) FROM archivos'), 'la base en uso no se toca');
  Assert.AreEqual(Int64(1), Cuenta(FDb, 'SELECT COUNT(*) FROM trabajos WHERE estado = ''terminado'''));
end;

procedure TTestsCopiaDatos.CopiaMientrasSeEscribeSinEsperar;
var
  LCopia: TCopiaDatos;
  LNueva: string;
begin
  Datos;
  FConexion.StartTransaction;
  try
    FConexion.ExecSQL('DELETE FROM decisiones');
    LCopia := TCopiaDeDatos.Crear(FDb, FSalida, 14);
  finally
    FConexion.Rollback;
  end;
  LNueva := TPath.Combine(FCarpeta, 'bases\nueva.db');
  TCopiaDeDatos.Recuperar(LCopia.Ruta, LNueva);
  Assert.AreEqual(Int64(1), Cuenta(LNueva, 'SELECT COUNT(*) FROM decisiones'), 'lo que no se ha confirmado no cuenta');
end;

procedure TTestsCopiaDatos.NoBorraArchivosAjenos;
var
  LNombre: string;
begin
  TDirectory.CreateDirectory(FSalida);
  for LNombre in TArray<string>.Create('datos-otra-20200101-000000.zip', 'datos-mi_base-20200101-000000.txt',
    'datos-mi_base-20200101.zip', 'fotos.zip', 'datos-mi_base-20200115-000000.zip', 'datos-mi_base-20200114-000000.zip') do
    TFile.WriteAllText(TPath.Combine(FSalida, LNombre), 'x');
  TCopiaDeDatos.Crear(FDb, FSalida, 1);
  // La nueva y las cinco que se quedan: solo sobra la del 14, que no es la última de su mes.
  Assert.AreEqual(6, Integer(Length(TDirectory.GetFiles(FSalida))));
  Assert.IsFalse(TFile.Exists(TPath.Combine(FSalida, 'datos-mi_base-20200114-000000.zip')));
end;

procedure TTestsCopiaDatos.UnZipDanadoNoSeRecupera;
var
  LCopia: TCopiaDatos;
  LBytes: TBytes;
  LNueva: string;
begin
  LCopia := TCopiaDeDatos.Crear(FDb, FSalida, 14);
  LBytes := TFile.ReadAllBytes(LCopia.Ruta);
  TFile.WriteAllBytes(LCopia.Ruta, Copy(LBytes, 0, Length(LBytes) div 2));
  LNueva := TPath.Combine(FCarpeta, 'bases\nueva.db');
  Assert.WillRaiseAny(
    procedure
    begin
      TCopiaDeDatos.Recuperar(LCopia.Ruta, LNueva);
    end);
  Assert.IsFalse(TFile.Exists(LNueva));
end;

procedure TTestsCopiaDatos.NoPisaUnaBaseQueYaExiste;
var
  LCopia: TCopiaDatos;
  LNueva: string;
begin
  LCopia := TCopiaDeDatos.Crear(FDb, FSalida, 14);
  LNueva := TPath.Combine(FCarpeta, 'existe.db');
  TFile.WriteAllText(LNueva, 'mía');
  Assert.WillRaise(
    procedure
    begin
      TCopiaDeDatos.Recuperar(LCopia.Ruta, LNueva);
    end, ECopiaError);
  Assert.AreEqual('mía', TFile.ReadAllText(LNueva));
end;

procedure TTestsCopiaDatos.SiFallaNoDejaNadaAMedias;
begin
  // Una carpeta que no se puede crear: su nombre ya es un archivo.
  TFile.WriteAllText(FSalida, 'x');
  Assert.WillRaiseAny(
    procedure
    begin
      TCopiaDeDatos.Crear(FDb, FSalida, 14);
    end);
  Assert.IsFalse(TDirectory.Exists(TPath.Combine(ExtractFilePath(FDb), 'copia-en-curso')));
  Assert.AreEqual('x', TFile.ReadAllText(FSalida));
end;

procedure TTestsCopiaDatos.RecuperaUnaCopiaDeUnEsquemaAnterior;
var
  LVieja, LZipViejo, LNueva, LSentencia: string;
  LConexion: TFDConnection;
  LZip: TZipFile;
begin
  LVieja := TPath.Combine(FCarpeta, 'vieja.db');
  LConexion := TFabricaConexiones.CrearConexion(LVieja);
  try
    for LSentencia in SentenciasEsquemaV1 do
      LConexion.ExecSQL(LSentencia);
    LConexion.ExecSQL('PRAGMA user_version = 1');
    LConexion.ExecSQL('INSERT INTO trabajos (nombre, ruta_raiz) VALUES (''antiguo'', ''c:\x'')');
    LConexion.ExecSQL('PRAGMA journal_mode = DELETE');
    LConexion.Close;
  finally
    LConexion.Free;
  end;
  LZipViejo := TPath.Combine(FCarpeta, 'viejo.zip');
  LZip := TZipFile.Create;
  try
    LZip.Open(LZipViejo, zmWrite);
    LZip.Add(LVieja, 'miguguel.db');
    LZip.Close;
  finally
    LZip.Free;
  end;
  LNueva := TPath.Combine(FCarpeta, 'bases\nueva.db');
  TCopiaDeDatos.Recuperar(LZipViejo, LNueva);
  Assert.AreEqual(Int64(VersionEsquemaActual), Cuenta(LNueva, 'PRAGMA user_version'));
  Assert.AreEqual(Int64(1), Cuenta(LNueva, 'SELECT COUNT(*) FROM trabajos WHERE nombre = ''antiguo'''));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCopiaDatos);

end.
