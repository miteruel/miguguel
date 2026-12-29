// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Asistencia;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsAsistencia = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARelativa, AContenido: string);
    function Indexar(const ANombre, ASubcarpeta: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure InterruptoresDelTrabajoSeGuardan;
    [Test] procedure SuscripcionRecibeAvisoAlReindexar;
    [Test] procedure EsqueletoDeTestsNoRepiteLasRutinasDeclaradasEnLaInterface;
    [Test] procedure ReclamoVigenteYCaducado;
    [Test] procedure TendenciasDespuesDeIndexar;
    [Test] procedure RiesgoDeUnidadDesconocida;
    [Test] procedure ParticionarVeDosGrupos;
    [Test] procedure EsqueletoDeTestsParaUnaClase;
    [Test] procedure EsqueletoPythonSoloFuncionesPublicas;
    [Test] procedure EsqueletoPythonSinFuncionesPublicas;
    [Test] procedure CambiosPendientesVeUnArchivoEditado;
    [Test] procedure ReutilizableDevuelveTexto;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Busqueda.Asistencia,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Coordinacion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsAsistencia.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-asis-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsAsistencia.Limpiar;
begin
  FreeAndNil(FRegistro);
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsAsistencia.Escribir(const ARelativa, AContenido: string);
var
  LRuta: string;
begin
  LRuta := TPath.Combine(FRaiz, ARelativa);
  TDirectory.CreateDirectory(TPath.GetDirectoryName(LRuta));
  TFile.WriteAllText(LRuta, AContenido, TEncoding.UTF8);
end;

function TTestsAsistencia.Indexar(const ANombre, ASubcarpeta: string): Integer;
var
  LExtensiones: TArray<string>;
  LMotor: TMotorIndexador;
begin
  SetLength(LExtensiones, 1);
  LExtensiones[0] := 'pas';
  Result := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, ANombre, TPath.Combine(FRaiz, ASubcarpeta),
    LExtensiones, [], 1024 * 1024);
  LMotor := TMotorIndexador.Create(TFabricaConexiones.Conexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, Result));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsAsistencia.InterruptoresDelTrabajoSeGuardan;
var
  LId: Integer;
  LTrabajo: TTrabajo;
begin
  Escribir('interruptores\Uno.pas', 'unit Uno;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  LId := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'interruptores', TPath.Combine(FRaiz, 'interruptores'),
    ['pas'], [], 1024 * 1024, True, False, True, False, False);
  LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  Assert.IsFalse(LTrabajo.GenerarResumenes, 'se puede desactivar al crear');
  Assert.IsFalse(LTrabajo.ExtraerEntidades, 'se puede desactivar al crear');

  LTrabajo.GenerarResumenes := True;
  TRepositorioTrabajos.Actualizar(TFabricaConexiones.Conexion, LTrabajo);
  LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  Assert.IsTrue(LTrabajo.GenerarResumenes, 'se puede activar al editar');
  Assert.IsFalse(LTrabajo.ExtraerEntidades, 'lo que no se toca se conserva');
end;

procedure TTestsAsistencia.SuscripcionRecibeAvisoAlReindexar;
var
  LId: Integer;
  LMensajes: TArray<TMensajeBuzon>;
  LMotor: TMotorIndexador;
begin
  Escribir('avisos\Aviso.Uno.pas', 'unit Aviso.Uno;' + sLineBreak + 'interface' + sLineBreak + 'implementation' +
    sLineBreak + 'end.');
  LId := Indexar('avisos', 'avisos');
  TCoordinacion.Suscribir('vigia', 'Aviso.Uno');

  // La primera indexación crea la unidad: eso también es un cambio, y avisa.
  TCoordinacion.AvisarCambios(LId);
  Assert.AreEqual(1, Integer(Length(TBuzon.Leer('vigia', False))), 'una unidad nueva avisa al suscrito');

  // Una indexación posterior en la que la unidad se modifica vuelve a avisar.
  Escribir('avisos\Aviso.Uno.pas', 'unit Aviso.Uno;' + sLineBreak + 'interface' + sLineBreak + 'implementation' +
    sLineBreak + '// cambio' + sLineBreak + 'end.');
  LMotor := TMotorIndexador.Create(TFabricaConexiones.Conexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId));
  finally
    LMotor.Free;
  end;
  TCoordinacion.AvisarCambios(LId);

  LMensajes := TBuzon.Leer('vigia', False);
  Assert.AreEqual(1, Integer(Length(LMensajes)), 'solo el aviso nuevo: el anterior ya está leído');
  Assert.AreEqual('miguguel', LMensajes[0].Origen);
  Assert.IsTrue(Pos('aviso.uno', LMensajes[0].Cuerpo) > 0, LMensajes[0].Cuerpo);
end;

procedure TTestsAsistencia.ReclamoVigenteYCaducado;
var
  LSesion: string;
  LMinutos: Integer;
  LRuta: string;
begin
  LRuta := TPath.Combine(FRaiz, 'reclamo\Uno.pas');
  TCoordinacion.Reclamar('sesion-a', LRuta);
  Assert.IsTrue(TCoordinacion.QuienEdita(LRuta, LSesion, LMinutos));
  Assert.AreEqual('sesion-a', LSesion);

  // Un reclamo de hace dos días ya no cuenta.
  TFabricaConexiones.Conexion.ExecSQL('UPDATE reclamos SET fecha = fecha - 2 WHERE ruta_minusculas = ?',
    [LowerCase(LRuta)]);
  Assert.IsFalse(TCoordinacion.QuienEdita(LRuta, LSesion, LMinutos), 'caducado');
end;

procedure TTestsAsistencia.TendenciasDespuesDeIndexar;
var
  LId: Integer;
begin
  Escribir('tendencias\Uno.pas', 'unit Uno;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'end.');
  LId := Indexar('tendencias', 'tendencias');
  Assert.IsTrue(LId > 0);
  Assert.IsTrue(Pos('Fotografías de «tendencias»: 1', TAsistencia.Tendencias('tendencias')) > 0,
    TAsistencia.Tendencias('tendencias'));
  Assert.IsTrue(Pos('No hay un trabajo', TAsistencia.Tendencias('no-existe')) > 0);
end;

procedure TTestsAsistencia.RiesgoDeUnidadDesconocida;
begin
  Assert.IsTrue(Pos('desconocido', TAsistencia.RiesgoCambio('NoExisteEnElIndice')) > 0);
end;

procedure TTestsAsistencia.ParticionarVeDosGrupos;
var
  LId: Integer;
  LTexto: string;
begin
  Escribir('grupos\A.Uno.pas', 'unit A.Uno;' + sLineBreak + 'interface' + sLineBreak + 'uses' + sLineBreak +
    '  A.Dos;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir('grupos\A.Dos.pas', 'unit A.Dos;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'end.');
  Escribir('grupos\B.Uno.pas', 'unit B.Uno;' + sLineBreak + 'interface' + sLineBreak + 'uses' + sLineBreak +
    '  B.Dos;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir('grupos\B.Dos.pas', 'unit B.Dos;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'end.');
  LId := Indexar('grupos', 'grupos');
  LTexto := TAsistencia.Particionar('grupos');
  Assert.IsTrue(Pos('Grupos de unidades en «grupos» (2)', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('Dependencias que cruzan grupos: 0', LTexto) > 0, LTexto);
  Assert.IsTrue(LId > 0);
end;

procedure TTestsAsistencia.EsqueletoDeTestsParaUnaClase;
var
  LTexto: string;
begin
  Escribir('esqueleto\Foo.pas', 'unit Foo;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TFoo = class' + sLineBreak + '    procedure Bar;' + sLineBreak + '  end;' + sLineBreak + 'implementation' +
    sLineBreak + 'procedure TFoo.Bar;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Indexar('esqueleto', 'esqueleto');
  LTexto := TAsistencia.EsqueletoTests('Foo');
  Assert.IsTrue(Pos('Test_Bar', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('TTestsFoo = class', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('no está indexada', TAsistencia.EsqueletoTests('NoExiste')) > 0);
end;

procedure TTestsAsistencia.EsqueletoDeTestsNoRepiteLasRutinasDeclaradasEnLaInterface;
var
  LTexto: string;
begin
  // Una rutina suelta y un metodo, cada uno declarado y definido: salen dos simbolos de cada uno en el indice.
  Escribir('esqueleto2\Duo.pas', 'unit Duo;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TDuo = class' + sLineBreak + '    procedure Uno;' + sLineBreak + '  end;' + sLineBreak +
    'function Suelta: Integer;' + sLineBreak + 'implementation' + sLineBreak + 'procedure TDuo.Uno;' + sLineBreak +
    'begin' + sLineBreak + 'end;' + sLineBreak + 'function Suelta: Integer;' + sLineBreak + 'begin' + sLineBreak +
    '  Result := 1;' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Indexar('esqueleto2', 'esqueleto2');
  LTexto := TAsistencia.EsqueletoTests('Duo');
  Assert.AreEqual(2, Integer(Length(LTexto.Split(['Test_Uno']))), 'Test_Uno sale una sola vez: ' + LTexto);
  Assert.AreEqual(2, Integer(Length(LTexto.Split(['Test_Suelta']))), 'Test_Suelta sale una sola vez: ' + LTexto);
end;

/// <summary>Símbolo de prueba para el esqueleto de Python.</summary>
function SimboloDePrueba(const ATipo, ANombre, APadre: string): TSimboloEsqueleto;
begin
  Result.Tipo := ATipo;
  Result.Nombre := ANombre;
  Result.Padre := APadre;
end;

procedure TTestsAsistencia.EsqueletoPythonSoloFuncionesPublicas;
var
  LSimbolos: TArray<TSimboloEsqueleto>;
  LTexto: string;
begin
  SetLength(LSimbolos, 5);
  LSimbolos[0] := SimboloDePrueba('function', 'leer', '');
  LSimbolos[1] := SimboloDePrueba('function', '_interna', '');
  LSimbolos[2] := SimboloDePrueba('clase', 'Arbol', '');
  LSimbolos[3] := SimboloDePrueba('procedure', 'escribir', '');
  LSimbolos[4] := SimboloDePrueba('function', 'iniciar', 'Arbol');
  LTexto := TAsistencia.EsqueletoPython('harness2.core.tree', LSimbolos);
  Assert.IsTrue(Pos('from harness2.core.tree import leer, escribir', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('class TestHarness2CoreTree(unittest.TestCase):', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('def test_leer(self):', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('def test_escribir(self):', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('self.fail("pendiente")' + sLineBreak + sLineBreak + '    def test_escribir(self):', LTexto) > 0,
    'entre métodos debe haber una línea en blanco (PEP 8): ' + LTexto);
  Assert.IsFalse(Pos('interna', LTexto) > 0, 'una función privada no se genera: ' + LTexto);
  Assert.IsFalse(Pos('iniciar', LTexto) > 0, 'un método de clase no se genera: ' + LTexto);
  Assert.IsFalse(Pos('skipTest', LTexto) > 0, LTexto);
end;

procedure TTestsAsistencia.EsqueletoPythonSinFuncionesPublicas;
var
  LSimbolos: TArray<TSimboloEsqueleto>;
  LTexto: string;
begin
  SetLength(LSimbolos, 2);
  LSimbolos[0] := SimboloDePrueba('clase', 'Modelo', '');
  LSimbolos[1] := SimboloDePrueba('function', '_privada', '');
  LTexto := TAsistencia.EsqueletoPython('util', LSimbolos);
  Assert.IsTrue(Pos('class TestUtil(unittest.TestCase):', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('def test_modulo_importa(self):', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('self.skipTest("sin funciones públicas indexadas")', LTexto) > 0, LTexto);
  Assert.IsFalse(Pos('from util import', LTexto) > 0, LTexto);
end;

procedure TTestsAsistencia.CambiosPendientesVeUnArchivoEditado;
var
  LId: Integer;
  LTexto: string;
begin
  Escribir('pendientes\X.pas', 'unit X;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'end.');
  LId := Indexar('pendientes', 'pendientes');
  Assert.IsTrue(Pos('(de 1 revisados)', TAsistencia.CambiosPendientes('pendientes')) > 0,
    'sin cambios: ningún archivo pendiente');

  Escribir('pendientes\X.pas', 'unit X;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    '// editado' + sLineBreak + 'end.');
  LTexto := TAsistencia.CambiosPendientes('pendientes');
  Assert.IsTrue(Pos('X.pas', LTexto) > 0, LTexto);
  Assert.IsTrue(LId > 0);
end;

procedure TTestsAsistencia.ReutilizableDevuelveTexto;
begin
  Assert.IsTrue(Length(TAsistencia.Reutilizable) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAsistencia);

end.
