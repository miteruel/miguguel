// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Errores;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Registro de errores en la base: filtros por origen y trabajo, y entradas sin trabajo.</summary>
  [TestFixture]
  TTestsErrores = class
  strict private
    FCarpeta: string;
    FId: Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure RegistraYListaConFiltros;
    [Test] procedure SinTrabajoSeGuardaSinClaveExterna;
    [Test] procedure PaginaYCuentaConLosMismosFiltros;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Errores,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsErrores.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-err-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  // Crear exige que la raíz exista: primero la carpeta.
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz'));
  FId := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'erroneo', TPath.Combine(FCarpeta, 'raiz'), ['pas'], [], 1024);
end;

procedure TTestsErrores.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsErrores.RegistraYListaConFiltros;
var
  LTodos, LOllama, LTrabajo: TArray<TErrorRegistrado>;
begin
  TErrores.Registrar('ollama', FId, '', 'Resúmenes: tiempo de espera agotado');
  TErrores.Registrar('indexado', FId, 'C:\proy\a.pas', 'Lectura fallida');
  TErrores.Registrar('web', 0, '/trabajos', 'Error interno');

  LTodos := TErrores.Listar('', 0, 50);
  Assert.AreEqual(3, Integer(Length(LTodos)));
  Assert.AreEqual('Error interno', LTodos[0].Mensaje, 'el más reciente primero');

  LOllama := TErrores.Listar('ollama', 0, 50);
  Assert.AreEqual(1, Integer(Length(LOllama)));
  Assert.AreEqual('erroneo', LOllama[0].Trabajo, 'el nombre del trabajo sale del registro');

  LTrabajo := TErrores.Listar('', FId, 50);
  Assert.AreEqual(2, Integer(Length(LTrabajo)), 'solo los errores de ese trabajo');
end;

procedure TTestsErrores.PaginaYCuentaConLosMismosFiltros;
var
  LPagina1, LPagina2: TArray<TErrorRegistrado>;
begin
  TErrores.Registrar('web', 0, '/a', 'uno');
  TErrores.Registrar('web', 0, '/b', 'dos');
  TErrores.Registrar('web', 0, '/c', 'tres');
  Assert.AreEqual(3, TErrores.Contar('web', 0));
  Assert.AreEqual(0, TErrores.Contar('ollama', 0));
  LPagina1 := TErrores.ListarPagina('web', 0, 0, 2);
  LPagina2 := TErrores.ListarPagina('web', 0, 2, 2);
  Assert.AreEqual(2, Integer(Length(LPagina1)));
  Assert.AreEqual(1, Integer(Length(LPagina2)));
  Assert.AreEqual('tres', LPagina1[0].Mensaje, 'el mas reciente primero');
  Assert.AreEqual('uno', LPagina2[0].Mensaje, 'la siguiente pagina continua el orden');
end;
procedure TTestsErrores.SinTrabajoSeGuardaSinClaveExterna;
var
  LErrores: TArray<TErrorRegistrado>;
begin
  TErrores.Registrar('web', 0, '/parcelas', 'sin trabajo');
  LErrores := TErrores.Listar('web', 0, 10);
  Assert.AreEqual(1, Integer(Length(LErrores)));
  Assert.AreEqual('', LErrores[0].Trabajo, 'sin trabajo, el nombre queda vacío');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsErrores);

end.
