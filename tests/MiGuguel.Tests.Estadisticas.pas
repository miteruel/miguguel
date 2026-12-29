// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Estadisticas;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  /// <summary>Los recuentos de la base que enseña la página de estado, ahora en MiGuguel.Datos.Estadisticas.</summary>
  [TestFixture]
  TTestsEstadisticas = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ElEsquemaYLosTrabajosSeCuentan;
    [Test] procedure UnaBaseSinArchivosCuentaCero;
    [Test] procedure LosTrabajosSalenPorNombreYSePuedenFiltrarPorVisibles;
    [Test] procedure UnaCarpetaInexistenteNoTieneTrabajo;
    [Test] procedure LosErroresSeCuentanPorOrigen;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Errores,
  MiGuguel.Datos.Esquema,
  MiGuguel.Datos.Estadisticas,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsEstadisticas.Preparar;
var
  LExtensiones: TArray<string>;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-estadisticas-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz'));
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  SetLength(LExtensiones, 1);
  LExtensiones[0] := 'pas';
  TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'uno', TPath.Combine(FCarpeta, 'raiz'), LExtensiones, [], 1024 * 1024);
end;

procedure TTestsEstadisticas.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsEstadisticas.ElEsquemaYLosTrabajosSeCuentan;
var
  LRecuentos: TRecuentosBd;
  LTotal, I: Integer;
begin
  LRecuentos := TRepositorioEstadisticas.RecuentosBd;
  Assert.AreEqual(IntToStr(VersionEsquemaActual), LRecuentos.VersionEsquema, 'la versión del esquema migrado');
  Assert.IsTrue(LRecuentos.VersionSqlite <> '', 'versión de SQLite');
  LTotal := 0;
  for I := 0 to Integer(Length(LRecuentos.Trabajos)) - 1 do
  begin
    Assert.AreEqual(2, Integer(Length(LRecuentos.Trabajos[I])), 'estado y cuántos');
    Inc(LTotal, StrToInt(LRecuentos.Trabajos[I][1]));
  end;
  Assert.AreEqual(1, LTotal, 'el trabajo creado');
end;

procedure TTestsEstadisticas.UnaBaseSinArchivosCuentaCero;
var
  LRecuentos: TRecuentosBd;
begin
  LRecuentos := TRepositorioEstadisticas.RecuentosBd;
  Assert.AreEqual('0', LRecuentos.Archivos);
  Assert.AreEqual('0', LRecuentos.Fragmentos);
  Assert.AreEqual(0, Integer(Length(LRecuentos.Vectores)), 'sin vectores no hay filas');
end;

procedure TTestsEstadisticas.LosTrabajosSalenPorNombreYSePuedenFiltrarPorVisibles;
var
  LExtensiones: TArray<string>;
  LTodos, LVisibles: TArray<TTrabajo>;
  LId: Integer;
begin
  SetLength(LExtensiones, 1);
  LExtensiones[0] := 'pas';
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz-zeta'));
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz-alfa'));
  TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'Zeta', TPath.Combine(FCarpeta, 'raiz-zeta'), LExtensiones, [], 1024 * 1024);
  LId := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'alfa', TPath.Combine(FCarpeta, 'raiz-alfa'), LExtensiones, [], 1024 * 1024);
  TFabricaConexiones.Conexion.ExecSQL('UPDATE trabajos SET visible = 0 WHERE id = ?', [LId]);
  LTodos := TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, False);
  Assert.AreEqual(3, Integer(Length(LTodos)), 'uno, Zeta y alfa');
  Assert.AreEqual('alfa', LTodos[0].Nombre, 'por nombre, sin distinguir mayúsculas');
  Assert.AreEqual('uno', LTodos[1].Nombre);
  Assert.AreEqual('Zeta', LTodos[2].Nombre);
  LVisibles := TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, True);
  Assert.AreEqual(2, Integer(Length(LVisibles)), 'sin el oculto');
  Assert.AreEqual('uno', LVisibles[0].Nombre);
  Assert.AreEqual('Zeta', LVisibles[1].Nombre);
end;

procedure TTestsEstadisticas.UnaCarpetaInexistenteNoTieneTrabajo;
begin
  Assert.AreEqual(0, TRepositorioTrabajos.DeCarpeta(TFabricaConexiones.Conexion, 987654));
end;

procedure TTestsEstadisticas.LosErroresSeCuentanPorOrigen;
var
  LCuentas: TArray<TCuentaOrigen>;
begin
  Assert.AreEqual(0, Integer(Length(TErrores.ContarPorOrigen(0))), 'sin errores no hay filas');
  TErrores.Registrar('web', 0, 'a', 'primero');
  TErrores.Registrar('ollama', 0, 'b', 'segundo distinto');
  TErrores.Registrar('web', 0, 'c', 'tercero otro');
  LCuentas := TErrores.ContarPorOrigen(0);
  Assert.AreEqual(2, Integer(Length(LCuentas)));
  Assert.AreEqual('ollama', LCuentas[0].Origen, 'por orden de origen');
  Assert.AreEqual(1, LCuentas[0].Total);
  Assert.AreEqual('web', LCuentas[1].Origen);
  Assert.AreEqual(2, LCuentas[1].Total);
end;
initialization
  TDUnitX.RegisterTestFixture(TTestsEstadisticas);

end.