// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CarpetasVectores;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client;

type
  /// <summary>Vectores de los ultraresúmenes: generación incremental y búsqueda por similitud.</summary>
  [TestFixture]
  TTestsCarpetasVectores = class
  strict private
    FCarpeta: string;
    FId: Integer;
    FConexion: TFDConnection;
    function CarpetaId(const ANombre: string): Integer;
    procedure PonerResumen(const ANombre, ATexto: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure GeneraUnVectorPorUltraresumenYNoRepiteLosQueNoCambian;
    [Test] procedure LaCarpetaMasParecidaVaPrimero;
    [Test] procedure UnCambioSoloRevectorizaLaCarpetaCambiada;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Semantica.CarpetasVectores,
  MiGuguel.Semantica.Falso,
  MiGuguel.Semantica.Interfaces;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsCarpetasVectores.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-vec-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz'));
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FId := TRepositorioTrabajos.Crear(FConexion, 'vectores', TPath.Combine(FCarpeta, 'raiz'), ['pas'], [], 1024 * 1024);
  FConexion.ExecSQL('INSERT INTO carpetas (trabajo_id, carpeta_padre_id, ruta, ruta_minusculas, nombre) VALUES (?, NULL, ?, ?, ?)',
    [FId, TPath.Combine(FCarpeta, 'raiz'), LowerCase(TPath.Combine(FCarpeta, 'raiz')), 'raiz']);
  FConexion.ExecSQL('INSERT INTO carpetas (trabajo_id, carpeta_padre_id, ruta, ruta_minusculas, nombre) VALUES (?, NULL, ?, ?, ?)',
    [FId, TPath.Combine(FCarpeta, 'raiz\pagos'), LowerCase(TPath.Combine(FCarpeta, 'raiz\pagos')), 'pagos']);
  FConexion.ExecSQL('INSERT INTO carpetas (trabajo_id, carpeta_padre_id, ruta, ruta_minusculas, nombre) VALUES (?, NULL, ?, ?, ?)',
    [FId, TPath.Combine(FCarpeta, 'raiz\informes'), LowerCase(TPath.Combine(FCarpeta, 'raiz\informes')), 'informes']);
  PonerResumen('pagos', 'Gestiona los pagos y las facturas de los clientes.');
  PonerResumen('informes', 'Genera informes en PDF con los datos del año.');
end;

procedure TTestsCarpetasVectores.Limpiar;
begin
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsCarpetasVectores.CarpetaId(const ANombre: string): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT id FROM carpetas WHERE trabajo_id = ? AND nombre = ?', [FId, ANombre]);
    Result := LConsulta.Fields[0].AsInteger;
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsCarpetasVectores.PonerResumen(const ANombre, ATexto: string);
begin
  FConexion.ExecSQL('INSERT OR REPLACE INTO resumenes_carpetas (carpeta_id, trabajo_id, modelo, texto, entradas_hash, fecha) ' +
    'VALUES (?, ?, ?, ?, ?, ?)', [CarpetaId(ANombre), FId, 'modelo', ATexto, 'h-' + ANombre, '2026-10-23T10:00:00']);
end;

procedure TTestsCarpetasVectores.GeneraUnVectorPorUltraresumenYNoRepiteLosQueNoCambian;
var
  LProveedor: IProveedorEmbeddings;
begin
  LProveedor := TProveedorEmbeddingsFalso.Create;
  Assert.AreEqual(2, TVectoresCarpetas.Generar(FConexion, LProveedor, FId, nil), 'un vector por carpeta con resumen');
  Assert.AreEqual(0, TVectoresCarpetas.Generar(FConexion, LProveedor, FId, nil), 'segunda pasada sin cambios');
end;

procedure TTestsCarpetasVectores.LaCarpetaMasParecidaVaPrimero;
var
  LProveedor: IProveedorEmbeddings;
  LResultados: TArray<TCarpetaSemejante>;
begin
  LProveedor := TProveedorEmbeddingsFalso.Create;
  TVectoresCarpetas.Generar(FConexion, LProveedor, FId, nil);
  // La consulta idéntica al resumen de «pagos» da la similitud máxima: va la primera.
  LResultados := TVectoresCarpetas.Buscar(FConexion, LProveedor, 'Gestiona los pagos y las facturas de los clientes.', 5);
  Assert.AreEqual(2, Integer(Length(LResultados)));
  Assert.AreEqual(CarpetaId('pagos'), LResultados[0].CarpetaId);
  Assert.IsTrue(LResultados[0].Similitud > 0.99, 'la misma frase da casi 1');
end;

procedure TTestsCarpetasVectores.UnCambioSoloRevectorizaLaCarpetaCambiada;
var
  LProveedor: IProveedorEmbeddings;
begin
  LProveedor := TProveedorEmbeddingsFalso.Create;
  TVectoresCarpetas.Generar(FConexion, LProveedor, FId, nil);
  PonerResumen('informes', 'Genera informes en HTML.');
  Assert.AreEqual(1, TVectoresCarpetas.Generar(FConexion, LProveedor, FId, nil), 'solo la carpeta cambiada');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCarpetasVectores);

end.
