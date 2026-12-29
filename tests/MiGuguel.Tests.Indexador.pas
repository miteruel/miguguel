// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Indexador;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsIndexador = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: TTrabajo;
    function Contar(const ASql: string): Int64;
    function Indexar(const ATrabajo: TTrabajo): TEstadisticasIndexado;
    procedure Escribir(const ARelativa, AContenido: string);
    procedure CrearTrabajo(ATamanoMax: Int64; const AExclusiones: TArray<string>);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure ProcesoIncrementalCompleto;
    [Test] procedure ExclusionesTamanoYExtensionSeRespetan;
    [Test] procedure LaFechaGuardadaEsLaDelDiscoYElTamanoTambien;
    [Test] procedure UnSubmoduloVacioSeAnotaComoIgnorado;
    [Test] procedure NoPermiteUnaRaizDentroDeOtra;
    [Test] procedure ElTextoIndexadoSeBuscaPorSubpalabras;
    [Test] procedure UnaRutaDeOtroTrabajoNoSeReubica;
    [Test] procedure UnaCarpetaQueFallaNoSeBorraDelIndice;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones;

const
  CodigoV1 =
    'unit uCliente;' + #13#10 +
    'interface' + #13#10 +
    'type' + #13#10 +
    '  TClienteVIP = class' + #13#10 +
    '    procedure Guardar;' + #13#10 +
    '  end;' + #13#10 +
    'implementation' + #13#10 +
    'procedure TClienteVIP.Guardar;' + #13#10 +
    'begin' + #13#10 +
    'end;' + #13#10 +
    'end.' + #13#10;

  CodigoV2 =
    'unit uCliente;' + #13#10 +
    'interface' + #13#10 +
    'type' + #13#10 +
    '  TClienteVIP = class' + #13#10 +
    '    function GetCliente: string;' + #13#10 +
    '  end;' + #13#10 +
    'implementation' + #13#10 +
    'function TClienteVIP.GetCliente: string;' + #13#10 +
    'begin' + #13#10 +
    '  Result := ''cliente con nombre mas largo'';' + #13#10 +
    'end;' + #13#10 +
    'end.' + #13#10;

procedure TTestsIndexador.Preparar;
begin
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\sqlite3.dll')), ':memory:');
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-idx-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'proyecto');
  TDirectory.CreateDirectory(FRaiz);
  FConexion := TFabricaConexiones.CrearConexion(TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsIndexador.Limpiar;
begin
  FreeAndNil(FRegistro);
  FreeAndNil(FConexion);
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsIndexador.Contar(const ASql: string): Int64;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open(ASql);
    Result := LConsulta.Fields[0].AsLargeInt;
  finally
    LConsulta.Close;
    LConsulta.Free;
  end;
end;

procedure TTestsIndexador.Escribir(const ARelativa, AContenido: string);
var
  LRuta: string;
begin
  LRuta := TPath.Combine(FRaiz, ARelativa);
  TDirectory.CreateDirectory(TPath.GetDirectoryName(LRuta));
  TFile.WriteAllText(LRuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsIndexador.CrearTrabajo(ATamanoMax: Int64; const AExclusiones: TArray<string>);
var
  LId: Integer;
begin
  LId := TRepositorioTrabajos.Crear(FConexion, 'proyecto', FRaiz, ['pas'], AExclusiones, ATamanoMax);
  FTrabajo := TRepositorioTrabajos.Obtener(FConexion, LId);
end;

function TTestsIndexador.Indexar(const ATrabajo: TTrabajo): TEstadisticasIndexado;
var
  LMotor: TMotorIndexador;
begin
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    Result := LMotor.Indexar(ATrabajo);
  finally
    LMotor.Free;
  end;
end;

procedure TTestsIndexador.UnaCarpetaQueFallaNoSeBorraDelIndice;
var
  LResultado: TEstadisticasIndexado;
begin
  Escribir('uno\a.pas', CodigoV1);
  Escribir('dos\b.pas', CodigoV1);
  Escribir('dos\sub\c.pas', CodigoV1);
  CrearTrabajo(MaxInt, []);
  Indexar(FTrabajo);
  Assert.AreEqual<Int64>(3, Contar('SELECT COUNT(*) FROM archivos'));
  // Un fallo al guardar la carpeta «dos» en la segunda pasada, como el «database is locked» que daba la auditoría del
  // MCP al escribir con otra conexión. Antes, lo que quedaba por ver de «dos» contaba como desaparecido y se borraba.
  FConexion.ExecSQL('CREATE TRIGGER fallo_dos BEFORE UPDATE OF carpeta_padre_id ON carpetas WHEN NEW.nombre = ''dos'' ' +
    'BEGIN SELECT RAISE(ABORT, ''fallo de prueba''); END');
  LResultado := Indexar(FTrabajo);
  Assert.IsTrue(string.Join(' | ', LResultado.Errores).Contains('fallo de prueba'), 'el fallo se anota');
  Assert.AreEqual<Int64>(3, Contar('SELECT COUNT(*) FROM archivos'), 'los archivos de «dos» siguen en el índice');
  Assert.AreEqual<Int64>(1, Contar('SELECT COUNT(*) FROM carpetas WHERE nombre = ''sub'''), 'y su subcarpeta');
  Assert.AreEqual<Int64>(0, LResultado.ArchivosBorrados);
  // Sin el fallo, lo que de verdad desaparece se sigue borrando.
  FConexion.ExecSQL('DROP TRIGGER fallo_dos');
  TFile.Delete(TPath.Combine(FRaiz, 'dos\sub\c.pas'));
  LResultado := Indexar(FTrabajo);
  Assert.AreEqual<Int64>(2, Contar('SELECT COUNT(*) FROM archivos'));
end;

procedure TTestsIndexador.ProcesoIncrementalCompleto;
var
  LResultado: TEstadisticasIndexado;
begin
  CrearTrabajo(2 * 1024 * 1024, ['node_modules']);
  Escribir('src\uCliente.pas', CodigoV1);
  Escribir('src\modelos\uPedido.pas', 'unit uPedido; interface implementation end.');

  // 1. Primera vez: todo es nuevo. Carpetas: proyecto, src y modelos.
  LResultado := Indexar(FTrabajo);
  Assert.AreEqual('', string.Join(' | ', LResultado.Errores), 'errores del motor');
  Assert.AreEqual(2, LResultado.ArchivosNuevos, 'nuevos');
  Assert.AreEqual(0, LResultado.ArchivosModificados);
  Assert.AreEqual(3, LResultado.CarpetasRecorridas, 'carpetas');
  Assert.AreEqual(0, Integer(Length(LResultado.Errores)));
  Assert.AreEqual(Int64(2), Contar('SELECT COUNT(*) FROM archivos'));
  Assert.AreEqual(Int64(3), Contar('SELECT COUNT(*) FROM carpetas'));
  Assert.AreEqual(Int64(5), Contar('SELECT COUNT(*) FROM nombres_fts'), 'nombres de 2 archivos y 3 carpetas');
  Assert.IsTrue(Contar('SELECT COUNT(*) FROM simbolos WHERE nombre = ''Guardar''') > 0, 'símbolos');

  // 2. Sin cambios: no se reanaliza nada.
  LResultado := Indexar(FTrabajo);
  Assert.AreEqual(0, LResultado.ArchivosNuevos);
  Assert.AreEqual(0, LResultado.ArchivosModificados);
  Assert.AreEqual(2, LResultado.ArchivosSinCambios);

  // 3. Cambia la fecha pero no el contenido: el hash evita reanalizarlo.
  TFile.SetLastWriteTime(TPath.Combine(FRaiz, 'src\modelos\uPedido.pas'), Now + 1);
  LResultado := Indexar(FTrabajo);
  Assert.AreEqual(0, LResultado.ArchivosModificados, 'cambio de fecha sin cambio de contenido');
  Assert.AreEqual(2, LResultado.ArchivosSinCambios);

  // 4. Modificado: cambia el contenido y las líneas nuevas se indexan, las viejas se van.
  Escribir('src\uCliente.pas', CodigoV2);
  LResultado := Indexar(FTrabajo);
  Assert.AreEqual(1, LResultado.ArchivosModificados);
  Assert.AreEqual(1, LResultado.ArchivosSinCambios);
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM simbolos WHERE nombre = ''Guardar'''),
    'el método antiguo desaparece');
  Assert.IsTrue(Contar('SELECT COUNT(*) FROM simbolos WHERE nombre = ''GetCliente''') > 0, 'el nuevo existe');

  // 5. Borrado de archivo: sale del índice y de las tablas FTS.
  TFile.Delete(TPath.Combine(FRaiz, 'src\modelos\uPedido.pas'));
  LResultado := Indexar(FTrabajo);
  Assert.AreEqual(1, LResultado.ArchivosBorrados);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM archivos'));
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM nombres_fts WHERE tipo = ''archivo'' AND ref_id NOT IN (SELECT id FROM archivos)'));

  // 6. Carpeta borrada con su contenido: archivos, subcarpetas y sus filas FTS desaparecen.
  TDirectory.Delete(TPath.Combine(FRaiz, 'src'), True);
  LResultado := Indexar(FTrabajo);
  Assert.AreEqual(1, LResultado.ArchivosBorrados);
  Assert.AreEqual(2, LResultado.CarpetasBorradas, 'src y modelos');
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM archivos'));
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM lineas_fts'), 'lineas FTS limpias en cascada');
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM carpetas'), 'solo queda la raíz');
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM nombres_fts'), 'solo queda el nombre de la raíz');
end;

procedure TTestsIndexador.UnSubmoduloVacioSeAnotaComoIgnorado;
begin
  CrearTrabajo(2 * 1024 * 1024, []);
  Escribir('src\uCliente.pas', CodigoV1);
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'lib\vacio'));
  Escribir('lib\lleno\uOtra.pas', 'unit uOtra; interface implementation end.');
  TFile.WriteAllText(TPath.Combine(FRaiz, '.gitmodules'),
    '[submodule "vacio"]' + sLineBreak + #9'path = lib/vacio' + sLineBreak + #9'url = https://example.invalid/x.git' + sLineBreak +
    '[submodule "lleno"]' + sLineBreak + #9'path = lib/lleno' + sLineBreak +
    '[submodule "fuera"]' + sLineBreak + #9'path = ../fuera' + sLineBreak);
  Indexar(FTrabajo);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM ignorados WHERE motivo = ''submodulo_vacio'''),
    'solo el submódulo vacío');
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM ignorados WHERE motivo = ''submodulo_vacio'' AND ruta LIKE ''%vacio'''));
  // Una segunda indexación no acumula avisos: se parte de cero cada vez.
  Indexar(FTrabajo);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM ignorados WHERE motivo = ''submodulo_vacio'''));
end;

procedure TTestsIndexador.LaFechaGuardadaEsLaDelDiscoYElTamanoTambien;
var
  LResultado: TEstadisticasIndexado;
  LRuta: string;
  LConsulta: TFDQuery;
begin
  // El motor lee tamaño y fecha al enumerar la carpeta (sin abrir cada archivo). Deben coincidir con lo que
  // daría el disco, o cada reindexación leería y calcularía el hash de todo.
  CrearTrabajo(2 * 1024 * 1024, []);
  Escribir('src\uCliente.pas', CodigoV1);
  LRuta := TPath.Combine(FRaiz, 'src\uCliente.pas');
  LResultado := Indexar(FTrabajo);
  Assert.AreEqual(1, LResultado.ArchivosNuevos);
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT tamano, fecha_modificacion FROM archivos');
    Assert.AreEqual(Int64(TFile.GetSize(LRuta)), LConsulta.Fields[0].AsLargeInt, 'tamaño');
    Assert.AreEqual(FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', TFile.GetLastWriteTime(LRuta)),
      LConsulta.Fields[1].AsString, 'fecha');
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsIndexador.ExclusionesTamanoYExtensionSeRespetan;
var
  LResultado: TEstadisticasIndexado;
begin
  CrearTrabajo(1024, ['node_modules']);
  Escribir('a.pas', 'unit a; interface implementation end.');
  Escribir('grande.pas', StringOfChar('x', 2048));          // supera el tamaño máximo
  Escribir('leeme.txt', 'no es pascal');                    // extensión no indexable
  Escribir('node_modules\pkg\x.pas', 'unit x; interface implementation end.'); // excluida

  LResultado := Indexar(FTrabajo);
  Assert.AreEqual(1, LResultado.ArchivosNuevos);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM archivos'));
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM carpetas'), 'node_modules no se registra');
end;

procedure TTestsIndexador.NoPermiteUnaRaizDentroDeOtra;
var
  LRechazado: Boolean;
begin
  CrearTrabajo(1024, []);
  LRechazado := False;
  try
    TRepositorioTrabajos.Crear(FConexion, 'subcarpeta', TPath.Combine(FRaiz, 'src'), ['pas'], [], 1024);
  except
    on ETrabajoInvalido do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'una raíz dentro de otra debe rechazarse');
end;

procedure TTestsIndexador.ElTextoIndexadoSeBuscaPorSubpalabras;
begin
  CrearTrabajo(2 * 1024 * 1024, []);
  Escribir('uCliente.pas', CodigoV1);
  Indexar(FTrabajo);
  // 'Cliente' no aparece tal cual en la línea 'TClienteVIP = class', pero sí como subpalabra.
  Assert.IsTrue(Contar('SELECT COUNT(*) FROM lineas_fts WHERE subpalabras LIKE ''%cliente%''') > 0);
  // Coinciden 3 líneas: 'unit uCliente;', 'TClienteVIP = class' y 'procedure TClienteVIP.Guardar;'.
  Assert.AreEqual(Int64(3), Contar('SELECT COUNT(*) FROM lineas_fts WHERE lineas_fts MATCH ''cliente'''));
end;

procedure TTestsIndexador.UnaRutaDeOtroTrabajoNoSeReubica;
var
  LIdB: Integer;
  LResultado: TEstadisticasIndexado;
  LRutaSrc, LRutaArchivo: string;
begin
  // Trabajo A (FTrabajo) sobre FRaiz y trabajo B sobre otra carpeta. Simulamos un solapamiento antiguo: B ya tiene la
  // carpeta src de A y el archivo uRaiz.pas de A. La ruta es única en toda la base: ninguno de los dos se reubica.
  CrearTrabajo(2 * 1024 * 1024, []);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'otro'));
  LIdB := TRepositorioTrabajos.Crear(FConexion, 'otro', TPath.Combine(FCarpeta, 'otro'), ['pas'], [], 2 * 1024 * 1024);
  Escribir('uRaiz.pas', CodigoV1);
  Escribir('src\uCliente.pas', CodigoV1);
  LRutaSrc := TPath.Combine(FRaiz, 'src');
  LRutaArchivo := TPath.Combine(FRaiz, 'uRaiz.pas');
  FConexion.ExecSQL('INSERT INTO carpetas (trabajo_id, carpeta_padre_id, ruta, ruta_minusculas, nombre, num_archivos) VALUES (?, NULL, ?, ?, ?, 0)',
    [LIdB, LRutaSrc, LowerCase(LRutaSrc), 'src']);
  FConexion.ExecSQL('INSERT INTO archivos (trabajo_id, carpeta_id, ruta, ruta_minusculas, nombre, extension, tamano, fecha_modificacion) VALUES (?, (SELECT id FROM carpetas WHERE ruta_minusculas = ?), ?, ?, ?, ?, ?, ?)',
    [LIdB, LowerCase(LRutaSrc), LRutaArchivo, LowerCase(LRutaArchivo), 'uRaiz.pas', 'pas', 10, '2026-01-01 00:00:00']);

  LResultado := Indexar(FTrabajo);

  Assert.AreEqual(Int64(1), Contar(Format('SELECT COUNT(*) FROM archivos WHERE trabajo_id = %d AND ruta_minusculas = ''%s''', [LIdB, LowerCase(LRutaArchivo)])), 'el archivo sigue siendo de B');
  Assert.AreEqual(Int64(0), Contar(Format('SELECT COUNT(*) FROM archivos WHERE trabajo_id = %d', [FTrabajo.Id])), 'A no se queda con el archivo');
  Assert.AreEqual(Int64(1), Contar(Format('SELECT COUNT(*) FROM carpetas WHERE trabajo_id = %d AND carpeta_padre_id IS NULL AND ruta_minusculas = ''%s''', [LIdB, LowerCase(LRutaSrc)])), 'la carpeta de B no se reubica');
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM archivos WHERE nombre = ''uCliente.pas'''), 'lo de dentro de la carpeta ajena se omite');
  Assert.AreEqual(1, Integer(Length(LResultado.Errores)), 'la carpeta ajena se anota');
  Assert.IsTrue(Pos('otro trabajo', LResultado.Errores[0]) > 0, 'el aviso dice por qué');
  // El total del progreso no cuenta lo que está dentro de la carpeta ajena: uRaiz.pas sí (se procesa y se salta).
  Assert.AreEqual(Int64(1), Contar(Format('SELECT archivos_totales FROM trabajos WHERE id = %d', [FTrabajo.Id])),
    'el total solo cuenta lo que el recorrido visita');
  Assert.AreEqual(Int64(1), Contar(Format('SELECT archivos_procesados FROM trabajos WHERE id = %d', [FTrabajo.Id])));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsIndexador);

end.
