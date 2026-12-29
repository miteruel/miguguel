// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Perfil;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Perfil de ejecución: medidas en memoria y el historial de tareas largas en la base.</summary>
  [TestFixture]
  TTestsPerfil = class
  strict private
    FCarpeta: string;
    function LlamadasDe(const AClave: string; out AEncontrada: Boolean): Int64;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure MedirCuentaLlamadasYTiempos;
    [Test] procedure ReiniciarPoneACero;
    [Test] procedure TareaQuedaEnElHistorial;
    [Test] procedure VaciarBorraElHistorial;
    [Test] procedure LasHerramientasMcpDeTrazadoDevuelvenTexto;
    [Test] procedure ListarFiltraPorTrabajo;
    [Test] procedure GuardarYLeerLaSesion;
  end;

implementation

uses
  System.IOUtils,
  System.JSON,
  MiGuguel.Web.Mcp.Trazado,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.TareasPerfil,
  MiGuguel.Nucleo.Perfil;

const
  RutaDllRelativa = '..\sqlite3.dll';

function TTestsPerfil.LlamadasDe(const AClave: string; out AEncontrada: Boolean): Int64;
var
  LEstadistica: TEstadisticaPerfil;
begin
  AEncontrada := False;
  Result := 0;
  for LEstadistica in TPerfil.Estadisticas do
    if LEstadistica.Clave = AClave then
    begin
      AEncontrada := True;
      Result := LEstadistica.Llamadas;
    end;
end;

procedure TTestsPerfil.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-perf-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  TPerfil.Reiniciar;
  TTareasPerfil.Vaciar;
end;

procedure TTestsPerfil.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsPerfil.MedirCuentaLlamadasYTiempos;
var
  LMedida: IMedida;
  LEncontrada: Boolean;
  LEstadistica: TEstadisticaPerfil;
  I: Integer;
begin
  for I := 1 to 3 do
  begin
    LMedida := TPerfil.Medir('prueba.perfil');
    LMedida := nil;
  end;
  Assert.AreEqual(Int64(3), LlamadasDe('prueba.perfil', LEncontrada));
  Assert.IsTrue(LEncontrada, 'La clave medida debe aparecer en las estadísticas');
  for LEstadistica in TPerfil.Estadisticas do
    if LEstadistica.Clave = 'prueba.perfil' then
    begin
      Assert.IsTrue(LEstadistica.TotalMs >= LEstadistica.MaximoMs, 'El total no puede ser menor que el máximo');
      Assert.IsTrue(LEstadistica.MaximoMs >= 0, 'El máximo no puede ser negativo');
      Assert.AreEqual(LEstadistica.TotalMs / 3, LEstadistica.MediaMs, 0);
    end;
end;

procedure TTestsPerfil.ReiniciarPoneACero;
var
  LMedida: IMedida;
  LEncontrada: Boolean;
begin
  LMedida := TPerfil.Medir('prueba.reinicio');
  LMedida := nil;
  TPerfil.Reiniciar;
  LlamadasDe('prueba.reinicio', LEncontrada);
  Assert.IsFalse(LEncontrada, 'Tras Reiniciar no debe quedar ninguna clave');
end;

procedure TTestsPerfil.TareaQuedaEnElHistorial;
var
  LTarea: ITarea;
  LTareas: TArray<TTareaRegistrada>;
begin
  LTarea := TPerfil.Tarea('prueba.tarea', 0);
  LTarea := nil;
  LTareas := TTareasPerfil.Listar(10);
  Assert.AreEqual(1, Integer(Length(LTareas)));
  Assert.AreEqual('prueba.tarea', LTareas[0].Nombre);
  Assert.AreEqual('', LTareas[0].Trabajo, 'Sin trabajo no hay nombre de trabajo');
  Assert.IsTrue(LTareas[0].DuracionMs >= 0);
end;

procedure TTestsPerfil.VaciarBorraElHistorial;
var
  LTarea: ITarea;
begin
  LTarea := TPerfil.Tarea('prueba.vaciar', 0);
  LTarea := nil;
  TTareasPerfil.Vaciar;
  Assert.AreEqual(0, Integer(Length(TTareasPerfil.Listar(10))));
end;

procedure TTestsPerfil.LasHerramientasMcpDeTrazadoDevuelvenTexto;
var
  LArgumentos: TJSONObject;
  LResultado: TJSONObject;
begin
  LArgumentos := TJSONObject.Create;
  try
    LResultado := DespacharTrazado('perfil', LArgumentos);
    Assert.IsNotNull(LResultado, 'perfil debe ser una herramienta conocida');
    LResultado.Free;
    LResultado := DespacharTrazado('bloqueos', LArgumentos);
    Assert.IsNotNull(LResultado, 'bloqueos debe ser una herramienta conocida');
    LResultado.Free;
    Assert.IsNull(DespacharTrazado('no_existe', LArgumentos), 'Un nombre ajeno devuelve nil');
  finally
    LArgumentos.Free;
  end;
end;

procedure TTestsPerfil.ListarFiltraPorTrabajo;
var
  LTarea: ITarea;
begin
  LTarea := TPerfil.Tarea('prueba.filtro', 0);
  LTarea := nil;
  Assert.AreEqual(1, Integer(Length(TTareasPerfil.Listar(10))), 'Sin filtro salen todas');
  Assert.AreEqual(0, Integer(Length(TTareasPerfil.Listar(10, 999))), 'Un trabajo sin tareas no devuelve ninguna');
end;

procedure TTestsPerfil.GuardarYLeerLaSesion;
var
  LMedida: IMedida;
  LRuta: string;
  LSesion: TArray<TEstadisticaPerfil>;
begin
  TPerfil.Reiniciar;
  LMedida := TPerfil.Medir('prueba.sesion');
  LMedida := nil;
  LRuta := TPath.Combine(FCarpeta, 'perfil-sesion.json');
  TPerfil.Guardar(LRuta);
  LSesion := TPerfil.SesionGuardada(LRuta);
  Assert.AreEqual(1, Integer(Length(LSesion)));
  Assert.AreEqual('prueba.sesion', LSesion[0].Clave);
  Assert.AreEqual(Int64(1), LSesion[0].Llamadas);
  Assert.AreEqual(0, Integer(Length(TPerfil.SesionGuardada(TPath.Combine(FCarpeta, 'no-existe.json')))),
    'Sin fichero no hay sesión');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPerfil);

end.
