// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.TareasGugu;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsTareasGugu = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure UnaTareaNuevaEstaPendiente;
    [Test] procedure RechazarLaResuelveYListarFiltraPorEstado;
    [Test] procedure TerminarGuardaCodigoYElFinalDelLog;
    [Test] procedure CopiaDeLaTareaPedidaSeActualizaConElAviso;
    [Test] procedure AlArrancarLasEnCursoSeMarcanFallidas;
    [Test] procedure CancelarUnaPendienteLaRechazaYNoMataNada;
    [Test] procedure CancelarUnaQueTerminoNoHaceNada;
    [Test] procedure CancelarUnaQuePedimosSeLoPideALaPareja;
    [Test] procedure BorrarAntiguasSoloBorraLasTerminadasViejas;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.TareasGugu,
  MiGuguel.Nucleo.Tareas;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsTareasGugu.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-tareas-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

procedure TTestsTareasGugu.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsTareasGugu.UnaTareaNuevaEstaPendiente;
var
  LId: Integer;
  LTarea: TTareaGugu;
begin
  LId := TTareasGugu.Crear('equipo2', 'docker-build', 'miproy');
  Assert.IsTrue(LId > 0);
  Assert.IsTrue(TTareasGugu.Obtener(LId, LTarea));
  Assert.AreEqual('equipo2', LTarea.Pareja);
  Assert.AreEqual('docker-build', LTarea.Tarea);
  Assert.AreEqual('miproy', LTarea.Repo);
  Assert.AreEqual(TTareasGugu.EstadoPendiente, LTarea.Estado);
  Assert.AreEqual('', LTarea.Resuelta, 'sin resolver');
end;

procedure TTestsTareasGugu.RechazarLaResuelveYListarFiltraPorEstado;
var
  LUna, LOtra: Integer;
  LTarea: TTareaGugu;
begin
  LUna := TTareasGugu.Crear('equipo2', 'docker-version', '');
  LOtra := TTareasGugu.Crear('equipo2', 'wine-prueba', '');
  TTareasGugu.Cambiar(LUna, TTareasGugu.EstadoRechazada);
  Assert.IsTrue(TTareasGugu.Obtener(LUna, LTarea));
  Assert.AreNotEqual('', LTarea.Resuelta, 'un estado final guarda la hora');
  Assert.AreEqual(1, Integer(Length(TTareasGugu.Listar(TTareasGugu.EstadoPendiente, '', 50))), 'solo la pendiente');
  Assert.AreEqual(LOtra, TTareasGugu.Listar(TTareasGugu.EstadoPendiente, '', 50)[0].Id);
  Assert.AreEqual(2, Integer(Length(TTareasGugu.Listar('', '', 50))), 'sin filtro salen todas');
end;

procedure TTestsTareasGugu.TerminarGuardaCodigoYElFinalDelLog;
var
  LId: Integer;
  LTarea: TTareaGugu;
  LLog: string;
begin
  LId := TTareasGugu.Crear('equipo2', 'docker-build', 'miproy');
  // El log largo se recorta por el principio: el error suele estar al final.
  LLog := StringOfChar('a', TTareasGugu.MaxLog) + 'ERROR-FINAL';
  TTareasGugu.Terminar(LId, 1, TTareasGugu.EstadoFallida, LLog);
  Assert.IsTrue(TTareasGugu.Obtener(LId, LTarea));
  Assert.AreEqual(TTareasGugu.EstadoFallida, LTarea.Estado);
  Assert.AreEqual(1, LTarea.Codigo);
  Assert.AreEqual(TTareasGugu.MaxLog, Integer(Length(LTarea.Log)));
  Assert.IsTrue(Pos('ERROR-FINAL', LTarea.Log) > 0, 'se conserva el final');
end;

procedure TTestsTareasGugu.CopiaDeLaTareaPedidaSeActualizaConElAviso;
var
  LId: Integer;
  LTarea: TTareaGugu;
begin
  LId := TTareasGugu.CrearEnviada('equipo2', 'docker-version', 'miproy', 7);
  Assert.IsTrue(TTareasGugu.Obtener(LId, LTarea));
  Assert.AreEqual(TTareasGugu.SentidoEnviada, LTarea.Sentido);
  Assert.AreEqual(7, LTarea.RemotoId);
  Assert.AreEqual(1, Integer(Length(TTareasGugu.Listar('', TTareasGugu.SentidoEnviada, 50))));
  Assert.AreEqual(0, Integer(Length(TTareasGugu.Listar('', TTareasGugu.SentidoRecibida, 50))), 'no es una recibida');

  // El aviso llega con el id de la pareja, no con el nuestro.
  TTareasGugu.ActualizarEnviada('equipo2', 7, TTareasGugu.EstadoTerminada, 0, 'Docker version 29');
  Assert.IsTrue(TTareasGugu.Obtener(LId, LTarea));
  Assert.AreEqual(TTareasGugu.EstadoTerminada, LTarea.Estado);
  Assert.AreEqual(0, LTarea.Codigo);
  Assert.AreEqual('Docker version 29', LTarea.Log);
end;

procedure TTestsTareasGugu.AlArrancarLasEnCursoSeMarcanFallidas;
var
  LRecibida, LEnviada: Integer;
  LTarea: TTareaGugu;
begin
  LRecibida := TTareasGugu.Crear('alfa', 'docker-build', 'alfa-miproy');
  TTareasGugu.Cambiar(LRecibida, TTareasGugu.EstadoEnCurso);
  LEnviada := TTareasGugu.CrearEnviada('equipo2', 'docker-build', 'miproy', 3);
  TTareasGugu.Cambiar(LEnviada, TTareasGugu.EstadoEnCurso);

  TTareasGugu.RecuperarInterrumpidas;

  Assert.IsTrue(TTareasGugu.Obtener(LRecibida, LTarea));
  Assert.AreEqual(TTareasGugu.EstadoFallida, LTarea.Estado, 'su proceso ya no existe');
  Assert.IsTrue(Pos('reinició', LTarea.Log) > 0, 'queda explicado en el log');
  Assert.IsTrue(TTareasGugu.Obtener(LEnviada, LTarea));
  Assert.AreEqual(TTareasGugu.EstadoEnCurso, LTarea.Estado, 'las copias de las que pedimos las actualiza el aviso');
end;

procedure TTestsTareasGugu.CancelarUnaPendienteLaRechazaYNoMataNada;
var
  LId: Integer;
  LTarea: TTareaGugu;
begin
  LId := TTareasGugu.Crear('alfa', 'docker-version', 'alfa-miproy');
  // Una que espera aprobación no tiene procesos: cancelarla es rechazarla.
  Assert.AreEqual('', TColaTareas.Cancelar(LId));
  Assert.IsTrue(TTareasGugu.Obtener(LId, LTarea));
  Assert.AreEqual(TTareasGugu.EstadoRechazada, LTarea.Estado);
  Assert.IsTrue(TColaTareas.Cancelar(LId) <> '', 'ya rechazada: no hay nada que cancelar');
end;

procedure TTestsTareasGugu.CancelarUnaQueTerminoNoHaceNada;
var
  LId: Integer;
begin
  LId := TTareasGugu.Crear('alfa', 'docker-version', 'alfa-miproy');
  TTareasGugu.Terminar(LId, 0, TTareasGugu.EstadoTerminada, 'hecho');
  Assert.IsTrue(Pos('terminada', TColaTareas.Cancelar(LId)) > 0);
end;

procedure TTestsTareasGugu.CancelarUnaQuePedimosSeLoPideALaPareja;
var
  LId: Integer;
  LTarea: TTareaGugu;
  LMotivo: string;
begin
  // Sin esa pareja en la base no se puede pedir nada: lo dice, y la copia local no cambia.
  LId := TTareasGugu.CrearEnviada('noexiste', 'docker-build', 'miproy', 7);
  LMotivo := TColaTareas.Cancelar(LId);
  Assert.IsTrue(Pos('noexiste', LMotivo) > 0, LMotivo);
  Assert.IsTrue(TTareasGugu.Obtener(LId, LTarea));
  Assert.AreEqual(TTareasGugu.EstadoPendiente, LTarea.Estado);
  // Una que la pareja ya terminó tampoco se cancela.
  TTareasGugu.ActualizarEnviada('noexiste', 7, TTareasGugu.EstadoTerminada, 0, 'ok');
  Assert.IsTrue(Pos('terminada', TColaTareas.Cancelar(LId)) > 0);
end;

procedure TTestsTareasGugu.BorrarAntiguasSoloBorraLasTerminadasViejas;
var
  LVieja, LReciente, LPendiente: Integer;
  LTarea: TTareaGugu;
  LAntiguas: TArray<Integer>;
begin
  LVieja := TTareasGugu.Crear('alfa', 'docker-version', 'alfa-miproy');
  TTareasGugu.Terminar(LVieja, 0, TTareasGugu.EstadoTerminada, 'ok');
  LReciente := TTareasGugu.Crear('alfa', 'docker-version', 'alfa-miproy');
  TTareasGugu.Terminar(LReciente, 0, TTareasGugu.EstadoTerminada, 'ok');
  // Pendiente y antigua: aunque tenga fecha vieja, no debe borrarse.
  LPendiente := TTareasGugu.Crear('alfa', 'docker-build', 'alfa-miproy');
  TFabricaConexiones.Conexion.ExecSQL('UPDATE tareas_gugu SET creada = ? WHERE id IN (?, ?)',
    ['2020-01-01 00:00:00', LVieja, LPendiente]);

  LAntiguas := TTareasGugu.Antiguas(24);
  Assert.AreEqual(1, Integer(Length(LAntiguas)), 'solo la terminada y vieja');
  Assert.AreEqual(LVieja, LAntiguas[0]);

  TTareasGugu.Borrar(LVieja);
  Assert.IsFalse(TTareasGugu.Obtener(LVieja, LTarea), 'la vieja se borra');
  Assert.IsTrue(TTareasGugu.Obtener(LReciente, LTarea), 'la reciente se queda');
  Assert.IsTrue(TTareasGugu.Obtener(LPendiente, LTarea), 'la pendiente se queda aunque sea vieja');
  TTareasGugu.Borrar(LPendiente);
  Assert.IsTrue(TTareasGugu.Obtener(LPendiente, LTarea), 'Borrar nunca toca una pendiente');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsTareasGugu);

end.
