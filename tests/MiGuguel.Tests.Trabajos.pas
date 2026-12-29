// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Trabajos;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Indexador.Gestor,
  MiGuguel.Semantica.Interfaces;

type
  [TestFixture]
  TTestsPatronRuta = class
  public
    [Test] procedure ExtraeLosParametros;
    [Test] procedure LosLiteralesSonExactos;
  end;

  [TestFixture]
  TTestsRepositorioTrabajos = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    function Contar(const ASql: string): Int64;
    procedure Escribir(const ARuta: string; ACantidad: Integer);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure VaciarBorraElIndiceYConservaElTrabajo;
    [Test] procedure EliminarBorraTodoElIndice;
    [Test] procedure ActualizarRechazaRaizSolapadaYAceptaCambios;
    [Test] procedure ElMotorGuardaElProgreso;
    [Test] procedure ElArranqueMarcaComoInterrumpidosLosActivos;
  end;

  /// <summary>
  /// Proveedor de embeddings que falla a voluntad: desde la llamada AFallarDesde en adelante, mientras Falla sea True,
  /// lanza el mismo error que Ollama cuando no responde. Los vectores que da no importan.
  /// </summary>
  TProveedorQueFalla = class(TInterfacedObject, IProveedorEmbeddings)
  strict private
    FLlamadas: Integer;
    FFallarDesde: Integer;
    FFalla: Boolean;
  public
    constructor Create(AFallarDesde: Integer);
    function NombreModelo: string;
    function Dimension: Integer;
    function GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
    property Falla: Boolean read FFalla write FFalla;
    property Llamadas: Integer read FLlamadas;
  end;

  [TestFixture]
  TTestsGestor = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FGestor: TGestorTrabajos;
    function CrearTrabajo(const ANombre: string; AArchivos: Integer): Integer;
    function Estado(AId: Integer): string;
    function Procesados(AId: Integer): Integer;
    function EsperarEstado(AId: Integer; const AEstado: string; ATimeoutMs: Integer = 30000): Boolean;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure ElLimiteDeHilosSeRespeta;
    [Test] procedure PausarCongelaYReanudarContinua;
    [Test] procedure UnTrabajoPausadoNoCuentaComoOcupado;
    [Test] procedure CancelarUnTrabajoEnColaNoLoArranca;
    [Test] procedure NoSePuedeEncolarDosVeces;
    [Test] procedure UnErrorDelProveedorPausaElTrabajoYReanudarLoCompleta;
    [Test] procedure LoYaGuardadoSeConservaYElContadorSigueDondeIba;
    [Test] procedure CancelarUnTrabajoPausadoPorErrorLoDejaCancelado;
  end;

implementation

uses
  System.Classes,
  System.Diagnostics,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Parsers.Registro,
  MiGuguel.Semantica.Generador,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Web.Rutas;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

{ TTestsPatronRuta }

procedure TTestsPatronRuta.ExtraeLosParametros;
var
  LParametros: TArray<string>;
begin
  Assert.IsTrue(TPatronRuta.Coincide('/trabajos/{id}/pausar', '/trabajos/3/pausar', LParametros));
  Assert.AreEqual(1, Integer(Length(LParametros)));
  Assert.AreEqual('3', LParametros[0]);
end;

procedure TTestsPatronRuta.LosLiteralesSonExactos;
var
  LParametros: TArray<string>;
begin
  Assert.IsTrue(TPatronRuta.Coincide('/trabajos/lista', '/trabajos/lista', LParametros));
  Assert.IsFalse(TPatronRuta.Coincide('/trabajos/lista', '/trabajos', LParametros), 'número de segmentos');
  Assert.IsFalse(TPatronRuta.Coincide('/trabajos/{id}/pausar', '/trabajos/3/reanudar', LParametros));
  Assert.IsTrue(TPatronRuta.Coincide('/', '/', LParametros));
  Assert.IsFalse(TPatronRuta.Coincide('/', '/x', LParametros));
end;

{ TTestsRepositorioTrabajos }

procedure TTestsRepositorioTrabajos.Preparar;
begin
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), ':memory:');
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-rep-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  FConexion := TFabricaConexiones.CrearConexion(TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(FConexion);
end;

procedure TTestsRepositorioTrabajos.Limpiar;
begin
  FreeAndNil(FConexion);
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsRepositorioTrabajos.Contar(const ASql: string): Int64;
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

procedure TTestsRepositorioTrabajos.Escribir(const ARuta: string; ACantidad: Integer);
var
  I: Integer;
begin
  TDirectory.CreateDirectory(ARuta);
  for I := 1 to ACantidad do
    TFile.WriteAllText(TPath.Combine(ARuta, 'u' + IntToStr(I) + '.pas'),
      'unit u' + IntToStr(I) + '; interface implementation end.', TEncoding.UTF8);
end;

procedure TTestsRepositorioTrabajos.VaciarBorraElIndiceYConservaElTrabajo;
var
  LId: Integer;
  LMotor: TMotorIndexador;
  LRegistro: TRegistroAnalizadores;
begin
  Escribir(TPath.Combine(FRaiz, 'a'), 2);
  LId := TRepositorioTrabajos.Crear(FConexion, 'a', TPath.Combine(FRaiz, 'a'), ['pas'], [], MegaByte);
  LRegistro := CrearRegistroPorDefecto;
  LMotor := TMotorIndexador.Create(FConexion, LRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
    LRegistro.Free;
  end;
  Assert.AreEqual(Int64(2), Contar('SELECT COUNT(*) FROM archivos'));

  TRepositorioTrabajos.Vaciar(FConexion, LId);

  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM archivos'));
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM carpetas'));
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM lineas_fts'));
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM nombres_fts'));
  Assert.AreEqual(0, TRepositorioTrabajos.Obtener(FConexion, LId).Progreso);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM trabajos'), 'el trabajo sigue existiendo');
end;

procedure TTestsRepositorioTrabajos.EliminarBorraTodoElIndice;
var
  LId: Integer;
  LMotor: TMotorIndexador;
  LRegistro: TRegistroAnalizadores;
begin
  Escribir(TPath.Combine(FRaiz, 'b'), 2);
  LId := TRepositorioTrabajos.Crear(FConexion, 'b', TPath.Combine(FRaiz, 'b'), ['pas'], [], MegaByte);
  LRegistro := CrearRegistroPorDefecto;
  LMotor := TMotorIndexador.Create(FConexion, LRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
    LRegistro.Free;
  end;

  TRepositorioTrabajos.Eliminar(FConexion, LId);

  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM trabajos'));
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM archivos'));
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM lineas_fts'));
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM nombres_fts'));
end;

procedure TTestsRepositorioTrabajos.ActualizarRechazaRaizSolapadaYAceptaCambios;
var
  LIdA, LIdB: Integer;
  LTrabajo: TTrabajo;
  LRechazado: Boolean;
begin
  Escribir(TPath.Combine(FRaiz, 'x'), 1);
  Escribir(TPath.Combine(FRaiz, 'y'), 1);
  LIdA := TRepositorioTrabajos.Crear(FConexion, 'x', TPath.Combine(FRaiz, 'x'), ['pas'], [], MegaByte);
  LIdB := TRepositorioTrabajos.Crear(FConexion, 'y', TPath.Combine(FRaiz, 'y'), ['pas'], [], MegaByte);

  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, LIdB);
  LTrabajo.RutaRaiz := TPath.Combine(FRaiz, 'x');
  LRechazado := False;
  try
    TRepositorioTrabajos.Actualizar(FConexion, LTrabajo);
  except
    on ETrabajoInvalido do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'una raíz de otro trabajo no puede solaparse');

  // Mantener su propia raíz no es solapamiento: se ignora el propio trabajo.
  LTrabajo.RutaRaiz := TPath.Combine(FRaiz, 'y');
  LTrabajo.Nombre := 'nuevo';
  LTrabajo.Exclusiones := ['bin'];
  TRepositorioTrabajos.Actualizar(FConexion, LTrabajo);
  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, LIdB);
  Assert.AreEqual('nuevo', LTrabajo.Nombre);
  Assert.AreEqual(1, Integer(Length(LTrabajo.Exclusiones)));
  Assert.AreEqual(LIdA, TRepositorioTrabajos.Obtener(FConexion, LIdA).Id);
end;

procedure TTestsRepositorioTrabajos.ElMotorGuardaElProgreso;
var
  LId: Integer;
  LMotor: TMotorIndexador;
  LRegistro: TRegistroAnalizadores;
  LTrabajo: TTrabajo;
begin
  Escribir(TPath.Combine(FRaiz, 'p'), 3);
  LId := TRepositorioTrabajos.Crear(FConexion, 'p', TPath.Combine(FRaiz, 'p'), ['pas'], [], MegaByte);
  LRegistro := CrearRegistroPorDefecto;
  LMotor := TMotorIndexador.Create(FConexion, LRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
    LRegistro.Free;
  end;
  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, LId);
  Assert.AreEqual(3, LTrabajo.ArchivosTotales, 'recuento previo');
  Assert.AreEqual(3, LTrabajo.ArchivosProcesados);
  Assert.AreEqual(100, LTrabajo.Progreso);
end;

procedure TTestsRepositorioTrabajos.ElArranqueMarcaComoInterrumpidosLosActivos;
var
  LActivo, LTerminado: Integer;
  LCambiados: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'q'), 1);
  Escribir(TPath.Combine(FRaiz, 'r'), 1);
  LActivo := TRepositorioTrabajos.Crear(FConexion, 'q', TPath.Combine(FRaiz, 'q'), ['pas'], [], MegaByte);
  LTerminado := TRepositorioTrabajos.Crear(FConexion, 'r', TPath.Combine(FRaiz, 'r'), ['pas'], [], MegaByte);
  TRepositorioTrabajos.CambiarEstado(FConexion, LActivo, EstadoEjecutando);
  TRepositorioTrabajos.CambiarEstado(FConexion, LTerminado, EstadoTerminado);

  LCambiados := TRepositorioTrabajos.RecuperarInterrumpidos(FConexion);

  Assert.AreEqual(1, LCambiados);
  Assert.AreEqual(EstadoInterrumpido, TRepositorioTrabajos.Obtener(FConexion, LActivo).Estado);
  Assert.AreEqual(EstadoTerminado, TRepositorioTrabajos.Obtener(FConexion, LTerminado).Estado);
end;

{ TTestsGestor }

procedure TTestsGestor.Preparar;
var
  LBaseDatos: string;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-gestor-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  LBaseDatos := TPath.Combine(FCarpeta, 'indice.db');
  // Los hilos de trabajo abren su propia conexión a esta base: debe ser un archivo, no :memory:.
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), LBaseDatos);
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FGestor := TGestorTrabajos.Create(1);
end;

procedure TTestsGestor.Limpiar;
begin
  // Antes de borrar la carpeta: el gestor espera a sus hilos y las conexiones deben estar cerradas.
  FreeAndNil(FGestor);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsGestor.CrearTrabajo(const ANombre: string; AArchivos: Integer): Integer;
var
  LRaiz: string;
  I: Integer;
begin
  LRaiz := TPath.Combine(FRaiz, ANombre);
  TDirectory.CreateDirectory(TPath.Combine(LRaiz, 'src'));
  for I := 1 to AArchivos do
    TFile.WriteAllText(TPath.Combine(LRaiz, 'src\f' + IntToStr(I) + '.pas'),
      'unit f' + IntToStr(I) + '; interface implementation end.', TEncoding.UTF8);
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, LRaiz, ['pas'], [], MegaByte);
end;

function TTestsGestor.Estado(AId: Integer): string;
begin
  Result := TRepositorioTrabajos.Obtener(FConexion, AId).Estado;
end;

function TTestsGestor.Procesados(AId: Integer): Integer;
begin
  Result := TRepositorioTrabajos.Obtener(FConexion, AId).ArchivosProcesados;
end;

function TTestsGestor.EsperarEstado(AId: Integer; const AEstado: string; ATimeoutMs: Integer): Boolean;
var
  LReloj: TStopwatch;
begin
  LReloj := TStopwatch.StartNew;
  while LReloj.ElapsedMilliseconds < ATimeoutMs do
  begin
    if Estado(AId) = AEstado then
      Exit(True);
    TThread.Sleep(50);
  end;
  Result := Estado(AId) = AEstado;
end;

procedure TTestsGestor.ElLimiteDeHilosSeRespeta;
var
  LA, LB, I, LEjecutando: Integer;
begin
  LA := CrearTrabajo('grande', 800);
  LB := CrearTrabajo('pequeno', 5);
  FGestor.Encolar(LA);
  FGestor.Encolar(LB);

  // Muestreo mientras corren: nunca puede haber dos trabajos 'ejecutando' con límite 1.
  for I := 1 to 40 do
  begin
    LEjecutando := 0;
    if Estado(LA) = EstadoEjecutando then
      Inc(LEjecutando);
    if Estado(LB) = EstadoEjecutando then
      Inc(LEjecutando);
    Assert.IsTrue(LEjecutando <= 1, 'dos trabajos ejecutándose con límite 1');
    TThread.Sleep(50);
  end;

  Assert.IsTrue(EsperarEstado(LA, EstadoTerminado), 'A termina');
  Assert.IsTrue(EsperarEstado(LB, EstadoTerminado), 'B termina después');
end;

procedure TTestsGestor.PausarCongelaYReanudarContinua;
var
  LId: Integer;
  LAntes, LDespues: Integer;
begin
  LId := CrearTrabajo('pausa', 1500);
  FGestor.Encolar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoEjecutando));
  TThread.Sleep(200);


  FGestor.Pausar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoPausado, 2000), 'el estado pasa a pausado al instante');
  // El archivo en curso puede terminar; después el hilo espera y no avanza.
  TThread.Sleep(300);
  LAntes := Procesados(LId);
  TThread.Sleep(800);
  LDespues := Procesados(LId);
  Assert.AreEqual(LAntes, LDespues, 'pausado: no avanza');

  FGestor.Reanudar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoEjecutando, 2000));
  FGestor.Cancelar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoCancelado), 'cancelar también funciona desde reanudado');
end;

procedure TTestsGestor.UnTrabajoPausadoNoCuentaComoOcupado;
var
  LId: Integer;
  LPausados: TArray<Integer>;
begin
  // Un pausado (por ejemplo, esperando a que vuelva Ollama) no debe bloquear las comprobaciones sin plazo.
  LId := CrearTrabajo('pausa-ocupado', 1500);
  FGestor.Encolar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoEjecutando));
  Assert.AreEqual(1, Integer(Length(FGestor.Ocupados(LPausados))), 'ejecutando: ocupado');
  Assert.AreEqual(0, Integer(Length(LPausados)));

  FGestor.Pausar(LId);
  Assert.AreEqual(0, Integer(Length(FGestor.Ocupados(LPausados))), 'pausado: no ocupa');
  Assert.AreEqual(1, Integer(Length(LPausados)));
  Assert.AreEqual(LId, LPausados[0]);
  Assert.IsTrue(FGestor.HayActivos, 'sigue activo: para cambiar de base sí cuenta');

  FGestor.Cancelar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoCancelado));
end;

procedure TTestsGestor.CancelarUnTrabajoEnColaNoLoArranca;
var
  LA, LB: Integer;
begin
  LA := CrearTrabajo('ocupado', 1500);
  LB := CrearTrabajo('espera', 5);
  FGestor.Encolar(LA);
  FGestor.Encolar(LB);
  Assert.AreEqual(EstadoEnCola, Estado(LB));


  FGestor.Cancelar(LB);
  Assert.AreEqual(EstadoCancelado, Estado(LB), 'cancelado sin hilo');


  FGestor.Cancelar(LA);
  Assert.IsTrue(EsperarEstado(LA, EstadoCancelado));
  TThread.Sleep(300);
  Assert.AreEqual(EstadoCancelado, Estado(LB), 'B nunca llegó a ejecutarse');
end;

procedure TTestsGestor.NoSePuedeEncolarDosVeces;
var
  LId: Integer;
  LRechazado: Boolean;
begin
  LId := CrearTrabajo('dos', 1500);
  FGestor.Encolar(LId);
  LRechazado := False;
  try
    FGestor.Encolar(LId);
  except
    on ETrabajoInvalido do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'un trabajo activo no se encola otra vez');
  FGestor.Cancelar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoCancelado));
end;
{ TProveedorQueFalla }

constructor TProveedorQueFalla.Create(AFallarDesde: Integer);
begin
  inherited Create;
  FFallarDesde := AFallarDesde;
  FFalla := True;
end;

function TProveedorQueFalla.NombreModelo: string;
begin
  Result := 'modelo-que-falla';
end;

function TProveedorQueFalla.Dimension: Integer;
begin
  Result := 4;
end;

function TProveedorQueFalla.GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
var
  I, D: Integer;
begin
  Inc(FLlamadas);
  if FFalla and (FLlamadas >= FFallarDesde) then
    raise EProveedorOllama.Create('Ollama no respondió en 120 s (prueba).');
  SetLength(Result, Length(ATextos));
  for I := 0 to Integer(Length(ATextos)) - 1 do
  begin
    SetLength(Result[I], 4);
    for D := 0 to 3 do
      Result[I][D] := I + D + 1;
  end;
end;

procedure TTestsGestor.UnErrorDelProveedorPausaElTrabajoYReanudarLoCompleta;
var
  LId: Integer;
  LProveedor: TProveedorQueFalla;
  LFragmentos: Integer;
begin
  LProveedor := TProveedorQueFalla.Create(1);
  FGestor.Proveedor := LProveedor;
  LId := CrearTrabajo('falla', 3);
  FGestor.Encolar(LId);

  // El primer lote falla: el trabajo no termina ni se pierde, se queda pausado con el motivo.
  Assert.IsTrue(EsperarEstado(LId, EstadoPausado), 'se pausa al fallar Ollama: ' + Estado(LId));
  Assert.IsTrue(TRepositorioTrabajos.Obtener(FConexion, LId).UltimoError.Contains('Embeddings'),
    'el motivo queda a la vista: ' + TRepositorioTrabajos.Obtener(FConexion, LId).UltimoError);
  Assert.AreEqual(Integer(0), Integer(FConexion.ExecSQLScalar('SELECT COUNT(*) FROM embeddings')));

  // Se arregla Ollama y se reanuda: termina, sin error y con todos los vectores.
  LProveedor.Falla := False;
  FGestor.Reanudar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoTerminado), 'termina tras reanudar: ' + Estado(LId));
  Assert.AreEqual('', TRepositorioTrabajos.Obtener(FConexion, LId).UltimoError, 'el error ya no cuenta');
  LFragmentos := Integer(FConexion.ExecSQLScalar('SELECT COUNT(*) FROM fragmentos'));
  Assert.IsTrue(LFragmentos > 0, 'hay fragmentos');
  Assert.AreEqual(LFragmentos, Integer(FConexion.ExecSQLScalar('SELECT COUNT(DISTINCT fragmento_id) FROM embeddings')),
    'todos los fragmentos tienen vector');
end;

procedure TTestsGestor.LoYaGuardadoSeConservaYElContadorSigueDondeIba;
var
  LId, LFragmentos: Integer;
  LProveedor: TProveedorQueFalla;
  LTrabajo: TTrabajo;
begin
  // Mas de dos lotes: el primero sale bien y el segundo falla.
  LProveedor := TProveedorQueFalla.Create(2);
  FGestor.Proveedor := LProveedor;
  LId := CrearTrabajo('parcial', 40);
  FGestor.Encolar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoPausado), 'se pausa en el segundo lote: ' + Estado(LId));
  Assert.AreEqual(Integer(TamanoLoteEmbeddings),
    Integer(FConexion.ExecSQLScalar('SELECT COUNT(DISTINCT fragmento_id) FROM embeddings')),
    'el primer lote se conserva');

  LProveedor.Falla := False;
  FGestor.Reanudar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoTerminado), 'termina: ' + Estado(LId));
  LFragmentos := Integer(FConexion.ExecSQLScalar('SELECT COUNT(*) FROM fragmentos'));
  Assert.IsTrue(LFragmentos > TamanoLoteEmbeddings, 'hay mas de un lote');
  Assert.AreEqual(LFragmentos, Integer(FConexion.ExecSQLScalar('SELECT COUNT(DISTINCT fragmento_id) FROM embeddings')));
  // El contador suma lo hecho antes de la pausa: no vuelve a empezar de cero.
  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, LId);
  Assert.AreEqual(LFragmentos, LTrabajo.EmbeddingsTotales, 'total acumulado');
  Assert.AreEqual(LFragmentos, LTrabajo.EmbeddingsProcesados, 'procesados acumulados');
end;

procedure TTestsGestor.CancelarUnTrabajoPausadoPorErrorLoDejaCancelado;
var
  LId: Integer;
begin
  FGestor.Proveedor := TProveedorQueFalla.Create(1);
  LId := CrearTrabajo('cancela', 3);
  FGestor.Encolar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoPausado), 'se pausa: ' + Estado(LId));
  FGestor.Cancelar(LId);
  Assert.IsTrue(EsperarEstado(LId, EstadoCancelado), 'cancelar desde la pausa lo cancela: ' + Estado(LId));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPatronRuta);
  TDUnitX.RegisterTestFixture(TTestsRepositorioTrabajos);
  TDUnitX.RegisterTestFixture(TTestsGestor);

end.
