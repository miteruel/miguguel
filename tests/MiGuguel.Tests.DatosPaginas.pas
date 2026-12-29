// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.DatosPaginas;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Tests.BaseIndice;

type
  /// <summary>
  /// Las consultas que las páginas de riesgo, parcelas y lectura llevaban dentro del controlador y ahora viven en
  /// MiGuguel.Busqueda.DatosRiesgo, DatosParcelas y DatosLectura. Se ejecutan todas contra un índice real: una errata en la SQL
  /// movida saldría aquí y no en la página.
  /// </summary>
  [TestFixture]
  TTestsDatosPaginas = class(TBaseIndice)
  strict private
    FTrabajo: Integer;
    FCarpeta: Integer;
  protected
    procedure Montar; override;
  public
    [Test] procedure LasConsultasDeRiesgoSeEjecutanYDevuelvenLoEsperado;
    [Test] procedure LasConsultasDeParcelasSeEjecutan;
    [Test] procedure LosTamanosDeParcelasPasanDeLos2GB;
    [Test] procedure LasConsultasDeLecturaSeEjecutanYDevuelvenLoEsperado;
    [Test] procedure LasRutasDelTextoDeUnaHerramientaSeEnlazanAlVisor;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.DatosLectura,
  MiGuguel.Busqueda.DatosParcelas,
  MiGuguel.Busqueda.DatosRiesgo,
  MiGuguel.Datos.Conexion,
  MiGuguel.Web.Controladores.Paneles;

procedure TTestsDatosPaginas.Montar;
begin
  Escribir(TPath.Combine(Raiz, 'p\Base.pas'), 'unit Base;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(TPath.Combine(Raiz, 'p\Usa.pas'), 'unit Usa;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'uses Base;' + sLineBreak + 'end.');
  FTrabajo := CrearEIndexar('paginas', TPath.Combine(Raiz, 'p'), ['pas']);
  FCarpeta := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT id FROM carpetas WHERE trabajo_id = ? LIMIT 1', [FTrabajo]));
end;

procedure TTestsDatosPaginas.LasRutasDelTextoDeUnaHerramientaSeEnlazanAlVisor;
var
  LBase, LUsa, LHtml: string;
  LIdBase, LIdUsa: Integer;
begin
  LBase := TPath.Combine(Raiz, 'p\Base.pas');
  LUsa := TPath.Combine(Raiz, 'p\Usa.pas');
  LIdBase := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT id FROM archivos WHERE ruta_minusculas = ?',
    [LowerCase(LBase)]));
  LIdUsa := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT id FROM archivos WHERE ruta_minusculas = ?',
    [LowerCase(LUsa)]));
  LHtml := TControladorPaneles.TextoConEnlaces('- ' + LBase + ':3 (test)' + sLineBreak + 'y ' + LUsa + ', y ' +
    'C:\no\existe.pas:4 <b>');
  Assert.IsTrue(Pos('<a href="/archivo/ver?id=' + IntToStr(LIdBase) + '&amp;linea=3">' + LBase + ':3</a> (test)', LHtml) > 0,
    LHtml);
  Assert.IsTrue(Pos('<a href="/archivo/ver?id=' + IntToStr(LIdUsa) + '">' + LUsa + '</a>, y', LHtml) > 0, 'sin línea: ' + LHtml);
  Assert.IsTrue(Pos('C:\no\existe.pas:4 &lt;b&gt;', LHtml) > 0, 'lo que no está en el índice queda como texto escapado: ' + LHtml);
  Assert.AreEqual(0, Pos('<b>', LHtml), 'nada del texto pasa sin escapar');
end;

procedure TTestsDatosPaginas.LasConsultasDeRiesgoSeEjecutanYDevuelvenLoEsperado;
var
  LDependientes: TArray<TArray<string>>;
begin
  Assert.IsTrue(Length(TDatosRiesgo.Carpetas(FTrabajo)) >= 1, 'la carpeta del trabajo');
  LDependientes := TDatosRiesgo.DependientesPorCarpeta(FTrabajo);
  Assert.AreEqual(1, Integer(Length(LDependientes)), 'Base la usa Usa: una carpeta con un dependiente');
  Assert.AreEqual('1', LDependientes[0][1]);
  Assert.AreEqual(0, Integer(Length(TDatosRiesgo.CambiosDesde(FTrabajo, '2999-01-01'))), 'nada en el futuro');
  Assert.IsTrue(Length(TDatosRiesgo.CambiosDesde(FTrabajo, '2000-01-01')) >= 0);
  Assert.AreEqual(0, Integer(Length(TDatosRiesgo.DerivasDesde(FTrabajo, '2000-01-01'))), 'sin ultraresumen no hay derivas');
  Assert.AreEqual('paginas', TDatosRiesgo.NombreSiEsDeCodigo(FTrabajo));
  Assert.AreEqual('', TDatosRiesgo.NombreSiEsDeCodigo(FTrabajo + 99), 'un trabajo que no existe');
  Assert.IsTrue(Length(TDatosRiesgo.CambiadosEnLaUltima(FTrabajo)) >= 0, 'la consulta se ejecuta');
  Assert.AreEqual(1, Integer(Length(TDatosRiesgo.Dependencias(FTrabajo))), 'Usa usa Base');
  Assert.AreEqual(1, Integer(Length(TDatosRiesgo.Aristas(FTrabajo))), 'una arista');
end;

procedure TTestsDatosPaginas.LasConsultasDeParcelasSeEjecutan;
var
  LRaiz: string;
begin
  Assert.IsTrue(TDatosParcelas.RaizDelTrabajo(FTrabajo, LRaiz));
  Assert.IsTrue(LRaiz <> '', 'la raíz tiene valor');
  Assert.IsFalse(TDatosParcelas.RaizDelTrabajo(FTrabajo + 99, LRaiz));
  Assert.AreEqual(0, Integer(Length(TDatosParcelas.CarpetasConTamano(FTrabajo))), 'un trabajo de código no tiene parcelas');
  Assert.AreEqual('0', TDatosParcelas.TotalesDeArchivos(FTrabajo)[0]);
  Assert.AreEqual('0', TDatosParcelas.NumeroDeCarpetas(FTrabajo));
  Assert.AreEqual(0, Integer(Length(TDatosParcelas.CarpetasConFirma(FTrabajo))));
  Assert.AreEqual(0, Integer(Length(TDatosParcelas.CarpetaConSuTrabajo(FCarpeta))));
  Assert.AreEqual('0', TDatosParcelas.CopiasConFirma(FTrabajo, 'x'));
  Assert.AreEqual(0, Integer(Length(TDatosParcelas.CarpetasVacias(FTrabajo))));
  Assert.AreEqual(0, Integer(Length(TDatosParcelas.VaciaConSuTrabajo(FCarpeta))));
end;

procedure TTestsDatosPaginas.LosTamanosDeParcelasPasanDeLos2GB;
var
  LFilas: TArray<TArray<string>>;
  LConsulta: TFDQuery;
begin
  // Una carpeta de 3 GB no cabe en un entero de 32 bits: antes llegaba a la tarta como un número negativo y los
  // porcentajes salían por encima del 100 %.
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO parcelas_carpetas (trabajo_id, ruta, firma, archivos, tamano, corrida) ' +
    'VALUES (?, ?, ?, ?, ?, ?)', [FTrabajo, 'X:\grande', 'f1', 2, Int64(3000000000), 'c']);
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO parcelas_archivos (trabajo_id, carpeta, nombre, tamano, ' +
    'fecha_modificacion, hash, corrida) VALUES (?, ?, ?, ?, ?, ?, ?)', [FTrabajo, 'X:\grande', 'a.bin', Int64(3000000000),
    '2026-01-01', 'h1', 'c']);
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO parcelas_archivos (trabajo_id, carpeta, nombre, tamano, ' +
    'fecha_modificacion, hash, corrida) VALUES (?, ?, ?, ?, ?, ?, ?)', [FTrabajo, 'X:\grande', 'b.bin', Int64(2500000000),
    '2026-01-01', 'h2', 'c']);
  LFilas := TDatosParcelas.CarpetasConTamano(FTrabajo);
  Assert.AreEqual(1, Integer(Length(LFilas)));
  Assert.AreEqual('3000000000', LFilas[0][1]);
  LFilas := TDatosParcelas.CarpetasConFirma(FTrabajo);
  Assert.AreEqual('3000000000', LFilas[0][4]);
  Assert.AreEqual('5500000000', TDatosParcelas.TotalesDeArchivos(FTrabajo)[1]);
  // FireDAC trae una columna INTEGER de SQLite en 32 bits; la regla de TFabricaConexiones la pasa a 64. Sin ella, la
  // lectura directa daba -1294967296. Los CAST de las consultas de parcelas quedan como segunda protección.
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT tamano, CAST(tamano AS TEXT) AS texto FROM parcelas_archivos WHERE nombre = ''a.bin''');
    Assert.AreEqual(Int64(3000000000), LConsulta.FieldByName('tamano').AsLargeInt, 'la conexión lee los enteros en 64 bits');
    Assert.AreEqual('3000000000', LConsulta.FieldByName('tamano').AsString, 'también como texto');
    Assert.AreEqual(Int64(3000000000), StrToInt64(LConsulta.FieldByName('texto').AsString), 'con CAST llega entero');
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsDatosPaginas.LasConsultasDeLecturaSeEjecutanYDevuelvenLoEsperado;
var
  LUnidades: TArray<TArray<string>>;
begin
  Assert.IsTrue(Length(TDatosLectura.ArchivosDeCodigoConHash) >= 2, 'los dos archivos con hash');
  Assert.AreEqual(0, Integer(Length(TDatosLectura.CarpetasDeParcelasRepetidas)));
  LUnidades := TDatosLectura.Unidades(FTrabajo, 100);
  Assert.AreEqual(2, Integer(Length(LUnidades)), 'Base y Usa');
  Assert.AreEqual('base', LUnidades[0][0], 'por nombre en minúsculas');
  Assert.AreEqual(1, Integer(Length(TDatosLectura.AristasDeUnidades(FTrabajo))));
  Assert.AreEqual(1, Integer(Length(TDatosLectura.RutaDeCarpeta(FCarpeta))));
  Assert.AreEqual(0, Integer(Length(TDatosLectura.Suscriptores(FCarpeta))));
  Assert.AreEqual(0, Integer(Length(TDatosLectura.UltraresumenActual(FCarpeta))));
  Assert.AreEqual(0, Integer(Length(TDatosLectura.VersionesAnteriores(FCarpeta, 10))));
  Assert.AreEqual('paginas', TDatosLectura.NombreDelTrabajo(FTrabajo)[0][0]);
  Assert.AreEqual(0, Integer(Length(TDatosLectura.CambiosDelHistorial(FTrabajo, '2000-01-01', 10))));
  Assert.AreEqual(1, Integer(Length(TDatosLectura.ExisteCarpeta(FCarpeta))));
  Assert.AreEqual(0, Integer(Length(TDatosLectura.ExisteCarpeta(FCarpeta + 999))));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsDatosPaginas);

end.