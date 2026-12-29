// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Fases;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsFases = class
  strict private
    FCarpeta: string;
    FTrabajo: Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ReiniciarDejaLasCuatroFasesPendientes;
    [Test] procedure ProgresoYTerminadaSeVenEnLaLista;
    [Test] procedure OmitidaGuardaSuMotivo;
    [Test] procedure CerrarEnCursoNoDejaFasesColgadas;
    [Test] procedure YaHechosSoloCuentaLasFasesConResultados;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Fases,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsFases.Preparar;
var
  LExtensiones: TArray<string>;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-fases-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz'));
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  SetLength(LExtensiones, 1);
  LExtensiones[0] := 'pas';
  FTrabajo := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'fases', TPath.Combine(FCarpeta, 'raiz'),
    LExtensiones, [], 1024 * 1024);
end;

procedure TTestsFases.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsFases.ReiniciarDejaLasCuatroFasesPendientes;
var
  LFases: TArray<TFaseTrabajo>;
begin
  TFasesTrabajo.Reiniciar(TFabricaConexiones.Conexion, FTrabajo);
  LFases := TFasesTrabajo.Listar(TFabricaConexiones.Conexion, FTrabajo);
  Assert.AreEqual(4, Integer(Length(LFases)));
  Assert.AreEqual(TFasesTrabajo.Indexado, LFases[0].Fase, 'en el orden de la ejecución');
  Assert.AreEqual(TFasesTrabajo.Embeddings, LFases[3].Fase);
  Assert.AreEqual(TFasesTrabajo.EstadoPendiente, LFases[1].Estado);
end;

procedure TTestsFases.ProgresoYTerminadaSeVenEnLaLista;
var
  LFases: TArray<TFaseTrabajo>;
begin
  TFasesTrabajo.Iniciar(TFabricaConexiones.Conexion, FTrabajo, TFasesTrabajo.Entidades);
  TFasesTrabajo.Progreso(TFabricaConexiones.Conexion, FTrabajo, TFasesTrabajo.Entidades, 'raiz\notas.md', 3, 10);
  LFases := TFasesTrabajo.Listar(TFabricaConexiones.Conexion, FTrabajo);
  Assert.AreEqual(TFasesTrabajo.EstadoEnCurso, LFases[2].Estado);
  Assert.AreEqual('raiz\notas.md', LFases[2].Elemento);
  Assert.AreEqual(3, LFases[2].Procesados);
  Assert.AreEqual(10, LFases[2].Total);
  Assert.IsTrue(LFases[2].Inicio > 0, 'guarda cuándo empezó');

  TFasesTrabajo.Terminar(TFabricaConexiones.Conexion, FTrabajo, TFasesTrabajo.Entidades);
  LFases := TFasesTrabajo.Listar(TFabricaConexiones.Conexion, FTrabajo);
  Assert.AreEqual(TFasesTrabajo.EstadoTerminada, LFases[2].Estado);
  Assert.IsTrue(LFases[2].Fin >= LFases[2].Inicio, 'el fin no es anterior al inicio');
end;

procedure TTestsFases.OmitidaGuardaSuMotivo;
var
  LFases: TArray<TFaseTrabajo>;
begin
  TFasesTrabajo.Omitir(TFabricaConexiones.Conexion, FTrabajo, TFasesTrabajo.Resumenes, 'ResumenesActivos=0');
  LFases := TFasesTrabajo.Listar(TFabricaConexiones.Conexion, FTrabajo);
  Assert.AreEqual(TFasesTrabajo.EstadoOmitida, LFases[1].Estado);
  Assert.AreEqual('ResumenesActivos=0', LFases[1].Motivo, 'el detalle dice por qué no se ejecutó');
end;

procedure TTestsFases.CerrarEnCursoNoDejaFasesColgadas;
var
  LFases: TArray<TFaseTrabajo>;
begin
  TFasesTrabajo.Iniciar(TFabricaConexiones.Conexion, FTrabajo, TFasesTrabajo.Embeddings);
  TFasesTrabajo.CerrarEnCurso(TFabricaConexiones.Conexion, FTrabajo, 'interrumpida');
  LFases := TFasesTrabajo.Listar(TFabricaConexiones.Conexion, FTrabajo);
  Assert.AreEqual(TFasesTrabajo.EstadoOmitida, LFases[3].Estado, 'una fase en curso al cortarse no queda en curso');
  Assert.AreEqual('interrumpida', LFases[3].Motivo);
end;

procedure TTestsFases.YaHechosSoloCuentaLasFasesConResultados;
begin
  Assert.AreEqual(Int64(0), TFasesTrabajo.YaHechos(TFabricaConexiones.Conexion, FTrabajo, TFasesTrabajo.Resumenes, True),
    'un trabajo sin resúmenes cuenta 0');
  Assert.AreEqual(Int64(0), TFasesTrabajo.YaHechos(TFabricaConexiones.Conexion, FTrabajo, TFasesTrabajo.Entidades, True));
  Assert.AreEqual(Int64(0), TFasesTrabajo.YaHechos(TFabricaConexiones.Conexion, FTrabajo, TFasesTrabajo.Embeddings, True),
    'los vectores se cuentan si se pide');
  Assert.AreEqual(Int64(-1), TFasesTrabajo.YaHechos(TFabricaConexiones.Conexion, FTrabajo, TFasesTrabajo.Embeddings, False),
    'sin ACuentaVectores no se cuentan');
  Assert.AreEqual(Int64(-1), TFasesTrabajo.YaHechos(TFabricaConexiones.Conexion, FTrabajo, TFasesTrabajo.Indexado, True),
    'la fase de indexado no tiene resultados que contar');
end;
initialization
  TDUnitX.RegisterTestFixture(TTestsFases);

end.
