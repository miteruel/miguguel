// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Datos;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client;

type
  [TestFixture]
  TTestsDatos = class
  strict private
    FCarpeta: string;
    FConexion: TFDConnection;
    function Contar(const ASQL: string): Int64;
    function Texto(const ASQL: string): string;
    procedure AbrirBaseTemporal;
    procedure CargarTrabajoConUnArchivo;
  public
    [Setup]
    procedure Preparar;
    [TearDown]
    procedure Limpiar;

    [Test]
    procedure SqliteTieneFTS5YTrigram;
    [Test]
    procedure MigracionCreaTodasLasTablasYSubeLaVersion;
    [Test]
    procedure MigracionEsIdempotente;
    [Test]
    procedure MigracionCreaIndiceDeSimbolosEnFragmentos;
    [Test]
    procedure MigracionCreaLosIndicesDeCorridaDeParcelas;
    [Test]
    procedure MigracionQuitaLasDependenciasRepetidas;
    [Test]
    procedure MigracionAnadeElTipoDeLasReferencias;
    [Test]
    procedure MigracionCreaElUsoDeOtrosOrigenes;
    [Test]
    procedure MigracionCreaLosCamposDeClase;
    [Test]
    procedure MigracionCreaLaBitacora;
    [Test] procedure MigracionCreaLosTokensDeLosEncargos;
    [Test]
    procedure MigracionCreaLosEncargos;
    [Test]
    procedure LasSeccionesDeLecturaNoUsanLaConexionRecibida;
    [Test]
    procedure MigracionCreaLaColumnaVisibleConValorPorDefecto;
    [Test]
    procedure BorrarUnTrabajoLimpiaLasTablasFTS;
    [Test]
    procedure LaConexionActivaWalYClavesForaneas;
    [Test]
    procedure ElCentinelaAnotaUnaSentenciaLentaSinSusValores;
  end;


implementation

uses
  System.Classes,
  System.IOUtils,
  System.RegularExpressions,
  System.SysUtils,
  MiGuguel.Datos.CentinelaSql,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Esquema;

const
  // Ruta de la DLL relativa a tests\ (la sqlite3.dll de la raíz del proyecto).
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsDatos.Preparar;
begin
  TFabricaConexiones.Inicializar(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)),
    ':memory:');
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-datos-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  FConexion := nil;
end;

procedure TTestsDatos.Limpiar;
begin
  FreeAndNil(FConexion);
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsDatos.AbrirBaseTemporal;
begin
  FConexion := TFabricaConexiones.CrearConexion(TPath.Combine(FCarpeta, 'prueba.db'));
end;

function TTestsDatos.Contar(const ASQL: string): Int64;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.SQL.Text := ASQL;
    LConsulta.Open;
    Result := LConsulta.Fields[0].AsLargeInt;
  finally
    LConsulta.Close;
    LConsulta.Free;
  end;
end;

function TTestsDatos.Texto(const ASQL: string): string;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.SQL.Text := ASQL;
    LConsulta.Open;
    Result := LConsulta.Fields[0].AsString;
  finally
    LConsulta.Close;
    LConsulta.Free;
  end;
end;

procedure TTestsDatos.CargarTrabajoConUnArchivo;
begin
  FConexion.ExecSQL('INSERT INTO trabajos (id, nombre, ruta_raiz) VALUES (1, ''tienda'', ''C:\tienda'')');
  FConexion.ExecSQL('INSERT INTO carpetas (id, trabajo_id, ruta, ruta_minusculas, nombre) ' +
    'VALUES (1, 1, ''C:\tienda\src'', ''c:\tienda\src'', ''src'')');
  FConexion.ExecSQL('INSERT INTO archivos (id, trabajo_id, carpeta_id, ruta, ruta_minusculas, nombre, extension, tamano, fecha_modificacion) ' +
    'VALUES (1, 1, 1, ''C:\tienda\src\uClienteVIP.pas'', ''c:\tienda\src\uclientevip.pas'', ''uClienteVIP.pas'', ''pas'', 10, ''2026-10-20T00:00:00'')');
  // Línea 7 del archivo 1: rowid = archivo_id * 4194304 + num_linea.
  FConexion.ExecSQL('INSERT INTO lineas_fts (rowid, texto, subpalabras, archivo_id, num_linea) ' +
    'VALUES (4194311, ''TMiClaseCliente = class'', ''t mi clase cliente class'', 1, 7)');
  // Nombres: archivo = id * 2, carpeta = id * 2 + 1.
  FConexion.ExecSQL('INSERT INTO nombres_fts (rowid, nombre, subpalabras, tipo, ref_id) ' +
    'VALUES (2, ''uClienteVIP.pas'', ''u cliente vip pas'', ''archivo'', 1)');
  FConexion.ExecSQL('INSERT INTO nombres_fts (rowid, nombre, subpalabras, tipo, ref_id) ' +
    'VALUES (3, ''src'', ''src'', ''carpeta'', 1)');
end;

procedure TTestsDatos.SqliteTieneFTS5YTrigram;
var
  LMensaje: string;
begin
  Assert.IsTrue(TFabricaConexiones.ComprobarFTS5ConTrigram(LMensaje), LMensaje);
end;

procedure TTestsDatos.MigracionCreaTodasLasTablasYSubeLaVersion;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(VersionEsquemaActual), Contar('PRAGMA user_version'));
  Assert.AreEqual(Int64(8), Contar(
    'SELECT COUNT(*) FROM sqlite_master WHERE name IN (' +
    '''trabajos'',''carpetas'',''archivos'',''lineas_fts'',''nombres_fts'',' +
    '''simbolos'',''fragmentos'',''embeddings'')'));
end;

procedure TTestsDatos.MigracionEsIdempotente;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(VersionEsquemaActual), Contar('PRAGMA user_version'));
end;

procedure TTestsDatos.MigracionCreaLosIndicesDeCorridaDeParcelas;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(2), Contar(
    'SELECT COUNT(*) FROM sqlite_master WHERE type = ''index'' AND name IN ' +
    '(''ix_parcelas_archivos_corrida'', ''ix_parcelas_carpetas_corrida'')'),
    'sin estos índices, la limpieza final de las parcelas recorre todo el trabajo');
end;

procedure TTestsDatos.LasSeccionesDeLecturaNoUsanLaConexionRecibida;
var
  LSrc, LArchivo: string;
  LLineas: TArray<string>;
  I: Integer;
  LDentro: Boolean;
  LMal: TStringList;
begin
  // Entre BloquearLectura y DesbloquearLectura no se tiene el cerrojo compartido: una consulta sobre la conexión recibida
  // (la compartida, casi siempre) corre a la vez que el indexador y rompe la lista de consultas de FireDAC. Va
  // TFabricaConexiones.ParaLeer(AConexion), o TFabricaConexiones.Conexion dentro de la sección.
  LSrc := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\src'));
  Assert.IsTrue(TDirectory.Exists(LSrc), 'no encuentro src junto a las pruebas: ' + LSrc);
  LMal := TStringList.Create;
  try
    for LArchivo in TDirectory.GetFiles(LSrc, '*.pas', TSearchOption.soAllDirectories) do
    begin
      LLineas := TFile.ReadAllLines(LArchivo, TEncoding.UTF8);
      LDentro := False;
      for I := 0 to Integer(High(LLineas)) do
      begin
        if Pos('DesbloquearLectura', LLineas[I]) > 0 then
          LDentro := False
        else if Pos('TFabricaConexiones.BloquearLectura', LLineas[I]) > 0 then
          LDentro := True
        else if LDentro and TRegEx.IsMatch(LLineas[I], '\.Connection\s*:=\s*[AFL]Conexion\s*;') then
          LMal.Add(ExtractFileName(LArchivo) + ':' + IntToStr(I + 1));
      end;
    end;
    Assert.AreEqual('', LMal.CommaText, 'secciones de lectura con la conexión recibida en vez de ParaLeer');
  finally
    LMal.Free;
  end;
end;

procedure TTestsDatos.MigracionQuitaLasDependenciasRepetidas;
var
  I: Integer;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  CargarTrabajoConUnArchivo;
  // Lo que dejaba el indexador: cada pasada volvía a guardar las mismas dependencias de un .dpr.
  for I := 1 to 3 do
  begin
    FConexion.ExecSQL('INSERT INTO dependencias (archivo_id, unidad, nombre, seccion) VALUES (1, ''sysutils'', ''SysUtils'', ''program'')');
    FConexion.ExecSQL('INSERT INTO dependencias (archivo_id, unidad, nombre, seccion) VALUES (1, ''classes'', ''Classes'', ''program'')');
  end;
  // La misma unidad en otra sección es otra dependencia: no se toca.
  FConexion.ExecSQL('INSERT INTO dependencias (archivo_id, unidad, nombre, seccion) VALUES (1, ''sysutils'', ''SysUtils'', ''implementation'')');
  FConexion.ExecSQL('PRAGMA user_version = 51');
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(3), Contar('SELECT COUNT(*) FROM dependencias'), 'una fila por unidad y sección');
  Assert.AreEqual(Int64(2), Contar('SELECT COUNT(*) FROM dependencias WHERE unidad = ''sysutils'''));
end;

procedure TTestsDatos.MigracionAnadeElTipoDeLasReferencias;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  CargarTrabajoConUnArchivo;
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM pragma_table_info(''referencias'') WHERE name = ''tipo'''));
  // Una fila escrita sin tipo (como las de antes de la v53) queda con ''.
  FConexion.ExecSQL('INSERT INTO referencias (archivo_id, nombre, linea) VALUES (1, ''leer'', 3)');
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM referencias WHERE tipo = '''''));
  // Desde la v52 sin la columna: se añade, y aplicarla otra vez no falla.
  FConexion.ExecSQL('PRAGMA user_version = 52');
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM pragma_table_info(''referencias'') WHERE name = ''tipo'''));
end;

procedure TTestsDatos.MigracionCreaLosTokensDeLosEncargos;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  FConexion.ExecSQL('DROP TABLE encargo_tokens');
  FConexion.ExecSQL('PRAGMA user_version = 61');
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM sqlite_master WHERE type = ''table'' AND name = ''encargo_tokens'''));
end;

procedure TTestsDatos.MigracionCreaLaBitacora;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  // Desde la v55, sin la tabla: se crea con sus índices.
  FConexion.ExecSQL('DROP TABLE acciones_agente');
  FConexion.ExecSQL('PRAGMA user_version = 55');
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM sqlite_master WHERE type = ''table'' AND name = ''acciones_agente'''));
  Assert.AreEqual(Int64(2), Contar('SELECT COUNT(*) FROM sqlite_master WHERE type = ''index'' AND tbl_name = ''acciones_agente'''));
  // El origen solo admite declarado u observado.
  Assert.WillRaiseAny(
    procedure
    begin
      FConexion.ExecSQL('INSERT INTO acciones_agente (fecha, origen, sesion, cliente, trabajo, tipo, resultado, resumen, ' +
        'detalle, archivos, commit_git) VALUES (''x'', ''inventado'', '''', '''', '''', ''nota'', ''ok'', ''x'', '''', '''', '''')');
    end);
end;

procedure TTestsDatos.MigracionCreaLosEncargos;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  // Desde la v56, sin las tablas: se crean, y lo del encargo se borra con él.
  FConexion.ExecSQL('DROP TABLE encargo_fotos');
  FConexion.ExecSQL('DROP TABLE encargo_archivos');
  FConexion.ExecSQL('DROP TABLE encargo_commits');
  FConexion.ExecSQL('DROP TABLE encargo_tokens');
  FConexion.ExecSQL('DROP TABLE encargos');
  FConexion.ExecSQL('PRAGMA user_version = 56');
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(5), Contar('SELECT COUNT(*) FROM sqlite_master WHERE type = ''table'' AND name LIKE ''encargo%'''));
  FConexion.ExecSQL('INSERT INTO encargos (id, sesion, peticion_id, cliente, carpeta, inicio, fin, estado, peticion, respuesta, ' +
    'trabajos, avisos) VALUES (1, ''s'', '''', '''', '''', ''x'', '''', ''abierto'', '''', '''', '''', '''')');
  FConexion.ExecSQL('INSERT INTO encargo_archivos (encargo_id, trabajo, ruta, cambio) VALUES (1, ''t'', ''C:\a'', ''nuevo'')');
  FConexion.ExecSQL('DELETE FROM encargos');
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM encargo_archivos'));

  // Desde la v57: gana la columna sin_confirmar, y lo que ya había queda con 1.
  FConexion.ExecSQL('ALTER TABLE encargo_archivos DROP COLUMN sin_confirmar');
  FConexion.ExecSQL('DROP TABLE gugu_capturados');
  FConexion.ExecSQL('INSERT INTO encargos (id, sesion, peticion_id, cliente, carpeta, inicio, fin, estado, peticion, respuesta, ' +
    'trabajos, avisos) VALUES (2, ''s'', '''', '''', '''', ''x'', '''', ''abierto'', '''', '''', '''', '''')');
  FConexion.ExecSQL('INSERT INTO encargo_archivos (encargo_id, trabajo, ruta, cambio) VALUES (2, ''t'', ''C:\a'', ''nuevo'')');
  FConexion.ExecSQL('PRAGMA user_version = 57');
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM encargo_archivos WHERE sin_confirmar = 1'));
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM sqlite_master WHERE name = ''gugu_capturados'''));

  // Desde la v58: gana la columna revisado, y lo que ya había queda sin revisar.
  FConexion.ExecSQL('ALTER TABLE encargos DROP COLUMN revisado');
  FConexion.ExecSQL('PRAGMA user_version = 58');
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM encargos WHERE id = 2 AND revisado = '''''));
end;

procedure TTestsDatos.MigracionCreaLosCamposDeClase;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM sqlite_master WHERE name = ''campos_clase'''));
  // Desde la v54, sin la tabla: se crea, y se borra con su archivo.
  FConexion.ExecSQL('DROP TABLE campos_clase');
  FConexion.ExecSQL('PRAGMA user_version = 54');
  TMigraciones.Aplicar(FConexion);
  CargarTrabajoConUnArchivo;
  FConexion.ExecSQL('INSERT INTO campos_clase (archivo_id, clase, clase_minusculas, campo, tipo, forma, linea) ' +
    'VALUES (1, ''TA'', ''ta'', ''FB'', ''tb'', ''directo'', 3)');
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM campos_clase'));
  FConexion.ExecSQL('DELETE FROM archivos WHERE id = 1');
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM campos_clase'), 'se borra con su archivo');
end;

procedure TTestsDatos.MigracionCreaElUsoDeOtrosOrigenes;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM sqlite_master WHERE name = ''uso_otros_origenes'''));
  // Desde la v53, sin la tabla: se crea, y la misma herramienta puede contarse una vez por origen.
  FConexion.ExecSQL('DROP TABLE uso_otros_origenes');
  FConexion.ExecSQL('PRAGMA user_version = 53');
  TMigraciones.Aplicar(FConexion);
  FConexion.ExecSQL('INSERT INTO uso_otros_origenes (nombre, origen, llamadas, ultimo) VALUES (''x'', ''web'', 1, '''')');
  FConexion.ExecSQL('INSERT INTO uso_otros_origenes (nombre, origen, llamadas, ultimo) VALUES (''x'', ''a2a'', 1, '''')');
  Assert.AreEqual(Int64(2), Contar('SELECT COUNT(*) FROM uso_otros_origenes'));
end;

procedure TTestsDatos.MigracionCreaIndiceDeSimbolosEnFragmentos;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(1), Contar(
    'SELECT COUNT(*) FROM sqlite_master WHERE type = ''index'' AND name = ''ix_fragmentos_simbolo'''),
    'sin este índice, borrar un símbolo recorre toda la tabla fragmentos');
end;

procedure TTestsDatos.MigracionCreaLaColumnaVisibleConValorPorDefecto;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Int64(1), Contar(
    'SELECT COUNT(*) FROM pragma_table_info(''trabajos'') WHERE name = ''visible'''));
  FConexion.ExecSQL('INSERT INTO trabajos (nombre, ruta_raiz) VALUES (''x'', ''C:\x'')');
  Assert.AreEqual(Int64(1), Contar('SELECT visible FROM trabajos WHERE nombre = ''x'''),
    'un trabajo nuevo sale visible salvo que se diga lo contrario');
end;

procedure TTestsDatos.BorrarUnTrabajoLimpiaLasTablasFTS;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  CargarTrabajoConUnArchivo;
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM lineas_fts'));
  Assert.AreEqual(Int64(2), Contar('SELECT COUNT(*) FROM nombres_fts'));

  FConexion.ExecSQL('DELETE FROM trabajos WHERE id = 1');

  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM archivos'));
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM carpetas'));
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM lineas_fts'), 'lineas_fts debe limpiarse en cascada');
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM nombres_fts'), 'nombres_fts debe limpiarse en cascada');
end;

procedure TTestsDatos.LaConexionActivaWalYClavesForaneas;
begin
  AbrirBaseTemporal;
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual('wal', LowerCase(Texto('PRAGMA journal_mode')));
  Assert.AreEqual(Int64(1), Contar('PRAGMA foreign_keys'));
  Assert.AreEqual(Int64(30000), Contar('PRAGMA busy_timeout'));
end;


procedure TTestsDatos.ElCentinelaAnotaUnaSentenciaLentaSinSusValores;
var
  LCarpeta: string;
  LConexion: TFDConnection;
  LUmbral: Integer;
  LUltimas: TArray<TConsultaLenta>;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'mg-centinela-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(LCarpeta);
  LUmbral := TCentinelaSql.UmbralMs;
  TCentinelaSql.Reiniciar;
  TCentinelaSql.UmbralMs := 1;
  try
    LConexion := TFabricaConexiones.CrearConexion(TPath.Combine(LCarpeta, 'c.db'));
    try
      // Una sentencia que tarda (una cuenta recursiva larga), con un parámetro que no debe aparecer en el texto.
      LConexion.ExecSQLScalar('WITH RECURSIVE n(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM n WHERE x < 400000) ' +
        'SELECT count(*) FROM n WHERE ? <> ''''', ['secreto-del-usuario']);
    finally
      LConexion.Free;
    end;
    LUltimas := TCentinelaSql.Ultimas;
    Assert.IsTrue(Length(LUltimas) > 0, 'debe anotar la sentencia lenta');
    Assert.Contains(LUltimas[0].Sql, 'WITH RECURSIVE');
    Assert.DoesNotContain(LUltimas[0].Sql, 'secreto-del-usuario', 'sin los valores de los parámetros');
    Assert.IsTrue(LUltimas[0].Ms >= 1);
  finally
    TCentinelaSql.UmbralMs := LUmbral;
    TCentinelaSql.Reiniciar;
    TDirectory.Delete(LCarpeta, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsDatos);

end.