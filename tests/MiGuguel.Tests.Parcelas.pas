// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Parcelas;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Indexador.Parcelas;

type
  /// <summary>Trabajos de parcelas: firmas de carpeta, hashes reutilizados y limpieza de lo borrado.</summary>
  [TestFixture]
  TTestsParcelas = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FId: Integer;
    FConexion: TFDConnection;
    procedure Escribir(const ARuta, AContenido: string);
    function RutaDe(const ASubcarpeta: string): string;
    function FirmaDe(const ASubcarpeta: string): string;
    function Indexar: TEstadisticasParcelas;
    function Contar(const ASql: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure CopiasTienenLaMismaFirma;
    [Test] procedure LaFechaNoCambiaLaFirma;
    [Test] procedure SinCambiosSeReutilizanLosHashes;
    [Test] procedure LoBorradoSaleDelIndice;
    [Test] procedure ElOrdenDeLasEntradasNoCambiaLaFirma;
    [Test] procedure ElProgresoLlegaAlTotalDeArchivos;
    [Test] procedure DosNombresQueSeGuardanIgualNoAbortanElIndice;
    [Test] procedure UnFalloAlGuardarUnaCarpetaDiceCual;
    [Test] procedure LosPreviosSeLeenPorPaginas;
    [Test] procedure CancelarAntesDeEmpezarNoDejaElConteoVivo;
    [Test] procedure ElTotalSeFijaEnLoRecorridoAunqueSeAnadanArchivos;
    [Test] procedure LaLimpiezaBorraPorLotesLaCarpetaQueYaNoExiste;
    [Test] procedure LaLimpiezaBorraCorridasMenoresYMayoresQueLaActual;
    [Test] procedure CancelarEnMitadDeLaLimpiezaDejaElRestoParaLaSiguientePasada;
    [Test] procedure ElFiltroDeArchivosPorCarpetaIncluyeLosLimitesYAdmiteLimitesAbiertos;
    [Test] procedure UnaCarpetaConCopiasRepartidasEstaCubierta;
    [Test] procedure QuitarCubiertasNoDejaSinCopiaNiPierdeLoQueNoEstaEnElIndice;
  private
    procedure InsertarObsoleta(const ANombre, ACorrida: string);
    procedure PrepararCubiertas;
    function IdCarpeta(const ASubcarpeta: string): Integer;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.CarpetasCubiertas,
  MiGuguel.Web.Controladores.Parcelas;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsParcelas.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-parc-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FId := TRepositorioTrabajos.Crear(FConexion, 'parcelas', FRaiz, ['pas'], [], 1024 * 1024);
  TRepositorioTrabajos.FijarTipo(FConexion, FId, TipoTrabajoParcelas);
  // Tres carpetas: dos con el mismo contenido (con distinto nombre) y una distinta.
  Escribir(TPath.Combine(FRaiz, 'uno\x.txt'), 'hola');
  Escribir(TPath.Combine(FRaiz, 'uno\y.txt'), 'adios');
  Escribir(TPath.Combine(FRaiz, 'dos\x.txt'), 'hola');
  Escribir(TPath.Combine(FRaiz, 'dos\y.txt'), 'adios');
  Escribir(TPath.Combine(FRaiz, 'tres\x.txt'), 'otra cosa');
end;

procedure TTestsParcelas.Limpiar;
begin
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsParcelas.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsParcelas.RutaDe(const ASubcarpeta: string): string;
begin
  Result := TPath.Combine(TRepositorioTrabajos.Obtener(FConexion, FId).RutaRaiz, ASubcarpeta);
end;

function TTestsParcelas.FirmaDe(const ASubcarpeta: string): string;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT firma FROM parcelas_carpetas WHERE trabajo_id = ? AND ruta = ?', [FId, RutaDe(ASubcarpeta)]);
    Result := LConsulta.Fields[0].AsString;
  finally
    LConsulta.Free;
  end;
end;

function TTestsParcelas.Indexar: TEstadisticasParcelas;
var
  LMotor: TMotorParcelas;
begin
  LMotor := TMotorParcelas.Create(FConexion);
  try
    Result := LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FId), nil);
  finally
    LMotor.Free;
  end;
end;

function TTestsParcelas.Contar(const ASql: string): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open(ASql, [FId]);
    Result := LConsulta.Fields[0].AsInteger;
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsParcelas.CopiasTienenLaMismaFirma;
begin
  Indexar;
  Assert.AreNotEqual('', FirmaDe('uno'), 'una carpeta con archivos tiene firma');
  Assert.AreEqual(FirmaDe('uno'), FirmaDe('dos'), 'mismo contenido, otro nombre de carpeta');
  Assert.AreNotEqual(FirmaDe('uno'), FirmaDe('tres'), 'contenido distinto');
end;

procedure TTestsParcelas.LaFechaNoCambiaLaFirma;
begin
  TFile.SetLastWriteTime(TPath.Combine(RutaDe('dos'), 'x.txt'), EncodeDate(2000, 1, 1));
  TFile.SetLastWriteTime(TPath.Combine(RutaDe('dos'), 'y.txt'), EncodeDate(2001, 6, 1));
  Indexar;
  Assert.AreEqual(FirmaDe('uno'), FirmaDe('dos'), 'una copia con otra fecha sigue siendo igual');
end;

procedure TTestsParcelas.SinCambiosSeReutilizanLosHashes;
var
  LPrimera, LSegunda: TEstadisticasParcelas;
begin
  // Cinco archivos en total: uno/x, uno/y, dos/x, dos/y y tres/x.
  LPrimera := Indexar;
  LSegunda := Indexar;
  Assert.AreEqual(5, LPrimera.HashesCalculados, 'la primera vez se calcula cada hash');
  Assert.AreEqual(0, LSegunda.HashesCalculados, 'sin cambios no se vuelve a leer ningún archivo');
  Assert.AreEqual(5, LSegunda.HashesReutilizados);
end;

procedure TTestsParcelas.LoBorradoSaleDelIndice;
begin
  Indexar;
  TFile.Delete(TPath.Combine(RutaDe('tres'), 'x.txt'));
  Indexar;
  Assert.AreEqual(4, Contar('SELECT COUNT(*) FROM parcelas_archivos WHERE trabajo_id = ?'),
    'el archivo borrado ya no está en el índice');
end;

procedure TTestsParcelas.ElOrdenDeLasEntradasNoCambiaLaFirma;
begin
  Assert.AreEqual(TMotorParcelas.FirmaDeEntradas(['f|a|1|h1', 'f|b|2|h2']),
    TMotorParcelas.FirmaDeEntradas(['f|b|2|h2', 'f|a|1|h1']));
  Assert.AreNotEqual(TMotorParcelas.FirmaDeEntradas(['f|a|1|h1']), TMotorParcelas.FirmaDeEntradas(['f|a|1|h9']));
  Assert.AreEqual('', TMotorParcelas.FirmaDeEntradas([]), 'una carpeta sin entradas no tiene firma');
end;

procedure TTestsParcelas.DosNombresQueSeGuardanIgualNoAbortanElIndice;
var
  LCarpeta: string;
begin
  // Dos nombres con un carácter UTF-16 suelto distinto: en disco son distintos, pero al pasar a UTF-8 pueden coincidir.
  LCarpeta := RutaDe('raro');
  Escribir(TPath.Combine(LCarpeta, 'a' + #$D800 + '.txt'), 'uno');
  Escribir(TPath.Combine(LCarpeta, 'a' + #$D801 + '.txt'), 'dos');
  Assert.WillNotRaise(procedure begin Indexar; end, nil, 'un nombre repetido al guardarlo no aborta el indexado');
  Assert.IsTrue(Contar('SELECT COUNT(*) FROM parcelas_archivos WHERE trabajo_id = ?') >= 6,
    'el resto de archivos quedó indexado');
end;

procedure TTestsParcelas.UnFalloAlGuardarUnaCarpetaDiceCual;
var
  LMensaje: string;
begin
  // Un error de la base al guardar una carpeta (como el «UNIQUE constraint failed» de equipo2) subía hasta el trabajo
  // sin decir qué carpeta era. Un disparador hace fallar solo la carpeta «tres».
  FConexion.ExecSQL('CREATE TRIGGER fallo_prueba BEFORE INSERT ON parcelas_carpetas WHEN NEW.ruta LIKE ''%tres'' ' +
    'BEGIN SELECT RAISE(ABORT, ''fallo de prueba''); END');
  LMensaje := '';
  try
    Indexar;
  except
    on E: Exception do
      LMensaje := E.Message;
  end;
  Assert.Contains(LMensaje, 'fallo de prueba', 'el error original sigue en el mensaje');
  Assert.Contains(LMensaje, RutaDe('tres'), 'y la carpeta que fallaba');
end;

procedure TTestsParcelas.ElProgresoLlegaAlTotalDeArchivos;
var
  LConsulta: TFDQuery;
begin
  Indexar;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT archivos_totales, archivos_procesados FROM trabajos WHERE id = ?', [FId]);
    // Cinco archivos: el total se calcula antes de recorrer y el procesado llega al mismo número.
    Assert.AreEqual(5, LConsulta.FieldByName('archivos_totales').AsInteger);
    Assert.AreEqual(5, LConsulta.FieldByName('archivos_procesados').AsInteger);
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsParcelas.LosPreviosSeLeenPorPaginas;
var
  LPagina: Integer;
  LSegunda: TEstadisticasParcelas;
begin
  Indexar;
  LPagina := TMotorParcelas.PaginaPrevios;
  // Páginas de dos filas para cinco archivos: tres páginas, la última incompleta.
  TMotorParcelas.PaginaPrevios := 2;
  try
    LSegunda := Indexar;
  finally
    TMotorParcelas.PaginaPrevios := LPagina;
  end;
  Assert.AreEqual(5, LSegunda.HashesReutilizados, 'el estado anterior se leyó entero a pesar de las páginas');
  Assert.AreEqual(0, LSegunda.HashesCalculados);
end;

procedure TTestsParcelas.CancelarAntesDeEmpezarNoDejaElConteoVivo;
var
  LMotor: TMotorParcelas;
begin
  Indexar;
  LMotor := TMotorParcelas.Create(FConexion);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FId), function: Boolean begin Result := False; end);
  finally
    LMotor.Free;
  end;
  Assert.AreEqual(5, Contar('SELECT COUNT(*) FROM parcelas_archivos WHERE trabajo_id = ?'),
    'un recorrido cancelado no borra lo anterior');
  Assert.AreEqual(5, Indexar.Archivos, 'después de cancelar, una pasada normal sigue funcionando');
end;

procedure TTestsParcelas.ElTotalSeFijaEnLoRecorridoAunqueSeAnadanArchivos;
var
  LConsulta: TFDQuery;
begin
  Indexar;
  Escribir(TPath.Combine(FRaiz, 'tres\z.txt'), 'nuevo');
  Indexar;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT archivos_totales, archivos_procesados FROM trabajos WHERE id = ?', [FId]);
    Assert.AreEqual(6, LConsulta.FieldByName('archivos_totales').AsInteger);
    Assert.AreEqual(6, LConsulta.FieldByName('archivos_procesados').AsInteger);
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsParcelas.InsertarObsoleta(const ANombre, ACorrida: string);
begin
  // Una fila de una carpeta que ya no se recorre y que queda con la corrida de una pasada anterior.
  FConexion.ExecSQL('INSERT INTO parcelas_archivos (trabajo_id, carpeta, nombre, tamano, fecha_modificacion, hash, corrida) ' +
    'VALUES (?, ''C:\vieja'', ?, 1, '''', ''h'', ?)', [FId, ANombre, ACorrida]);
end;

procedure TTestsParcelas.LaLimpiezaBorraPorLotesLaCarpetaQueYaNoExiste;
var
  LLote: Integer;
begin
  Indexar;
  TDirectory.Delete(RutaDe('dos'), True);
  LLote := TMotorParcelas.LoteLimpieza;
  // Lotes de una fila: dos archivos y una carpeta obsoletos son tres lotes.
  TMotorParcelas.LoteLimpieza := 1;
  try
    Indexar;
  finally
    TMotorParcelas.LoteLimpieza := LLote;
  end;
  Assert.AreEqual(3, Contar('SELECT COUNT(*) FROM parcelas_archivos WHERE trabajo_id = ?'),
    'quedan uno\x, uno\y y tres\x');
  Assert.AreEqual(3, Contar('SELECT COUNT(*) FROM parcelas_carpetas WHERE trabajo_id = ?'),
    'la carpeta borrada (dos) ya no está; quedan la raíz, uno y tres');
end;

procedure TTestsParcelas.LaLimpiezaBorraCorridasMenoresYMayoresQueLaActual;
var
  LLote: Integer;
begin
  // Dos corridas viejas, una por debajo y otra por encima de cualquier GUID: las dos búsquedas por rango.
  InsertarObsoleta('a', '0');
  InsertarObsoleta('b', '~');
  InsertarObsoleta('c', '0');
  LLote := TMotorParcelas.LoteLimpieza;
  TMotorParcelas.LoteLimpieza := 1;
  try
    Indexar;
  finally
    TMotorParcelas.LoteLimpieza := LLote;
  end;
  Assert.AreEqual(0, Contar('SELECT COUNT(*) FROM parcelas_archivos WHERE trabajo_id = ? AND carpeta = ''C:\vieja'''),
    'se borran las filas de una corrida menor y de una mayor que la actual');
  Assert.AreEqual(5, Contar('SELECT COUNT(*) FROM parcelas_archivos WHERE trabajo_id = ?'),
    'lo que sigue en disco se conserva');
end;

procedure TTestsParcelas.CancelarEnMitadDeLaLimpiezaDejaElRestoParaLaSiguientePasada;
var
  LMotor: TMotorParcelas;
  LLamadas, LRecorrido, LLote: Integer;
begin
  // Calibrado: con el árbol intacto y nada obsoleto, una pasada consulta «continuar» en el recorrido y una vez por
  // tabla al limpiar.
  LLamadas := 0;
  LMotor := TMotorParcelas.Create(FConexion);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FId), function: Boolean begin Inc(LLamadas); Result := True; end);
  finally
    LMotor.Free;
  end;
  LRecorrido := LLamadas - 2;
  InsertarObsoleta('a', '0');
  InsertarObsoleta('b', '0');
  InsertarObsoleta('c', '0');
  LLamadas := 0;
  LLote := TMotorParcelas.LoteLimpieza;
  TMotorParcelas.LoteLimpieza := 1;
  try
    LMotor := TMotorParcelas.Create(FConexion);
    try
      // Se deja pasar el recorrido y un solo lote: la consulta siguiente ya dice que no.
      LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FId),
        function: Boolean begin Inc(LLamadas); Result := LLamadas <= LRecorrido + 1; end);
    finally
      LMotor.Free;
    end;
    Assert.AreEqual(7, Contar('SELECT COUNT(*) FROM parcelas_archivos WHERE trabajo_id = ?'),
      'cinco vivas y dos obsoletas: se borró un lote de una fila y se paró');
    Indexar;
  finally
    TMotorParcelas.LoteLimpieza := LLote;
  end;
  Assert.AreEqual(5, Contar('SELECT COUNT(*) FROM parcelas_archivos WHERE trabajo_id = ?'),
    'la pasada siguiente termina la limpieza que quedó a medias');
end;

procedure TTestsParcelas.ElFiltroDeArchivosPorCarpetaIncluyeLosLimitesYAdmiteLimitesAbiertos;
begin
  // Grupos anidados: dos copias de «fotos» dentro de dos copias de «viaje» se explican por el padre y se ocultan.
  Assert.IsTrue(TControladorParcelas.DentroDeCopiasDelPadre(['C:\a\viaje\fotos', 'C:\b\viaje\fotos'], ['P', 'P'], 2),
    'padres copia uno del otro: el grupo va dentro del de los padres');
  Assert.IsFalse(TControladorParcelas.DentroDeCopiasDelPadre(['C:\a\viaje\fotos', 'C:\b\otro\fotos'], ['P', 'Q'], 2),
    'padres distintos: el grupo es suyo');
  Assert.IsFalse(TControladorParcelas.DentroDeCopiasDelPadre(['C:\a\fotos', 'C:\a\fotos2'], ['P', 'P'], 2),
    'las dos en el mismo padre: copia de verdad dentro de él');
  Assert.IsFalse(TControladorParcelas.DentroDeCopiasDelPadre(['C:\a\viaje\fotos', 'C:\b\viaje\fotos'], ['P', 'P'], 1),
    'la firma del padre sin copias');
  Assert.IsFalse(TControladorParcelas.DentroDeCopiasDelPadre(['C:\a\viaje\fotos', 'C:\b\viaje\fotos'], ['', ''], 0),
    'padre no indexado');
  Assert.IsTrue(TControladorParcelas.EnRango(5, 0, 0), 'sin límites entra todo');
  Assert.IsTrue(TControladorParcelas.EnRango(10, 10, 500), 'el mínimo entra');
  Assert.IsTrue(TControladorParcelas.EnRango(500, 10, 500), 'el máximo entra');
  Assert.IsFalse(TControladorParcelas.EnRango(9, 10, 500));
  Assert.IsFalse(TControladorParcelas.EnRango(501, 10, 500));
  Assert.IsTrue(TControladorParcelas.EnRango(100000, 10, 0), 'sin máximo');
  Assert.IsFalse(TControladorParcelas.EnRango(3, 10, 0));
  Assert.IsTrue(TControladorParcelas.EnRango(1, 0, 500), 'sin mínimo');
  Assert.IsFalse(TControladorParcelas.EnRango(501, 0, 500));
  Assert.IsTrue(TControladorParcelas.EnRango(7, -3, -1), 'un límite negativo no limita');
end;

/// <summary>
/// «origen» tiene tres archivos cuyas copias están repartidas: a.txt en «copia1» y b.txt y sub\c.txt en «copia2\x». Nada
/// la copia entera, pero todo lo suyo existe en otro sitio. «unico» tiene un archivo sin copia.
/// </summary>
procedure TTestsParcelas.PrepararCubiertas;
begin
  Escribir(TPath.Combine(FRaiz, 'origen\a.txt'), 'contenido a');
  Escribir(TPath.Combine(FRaiz, 'origen\b.txt'), 'contenido b');
  Escribir(TPath.Combine(FRaiz, 'origen\sub\c.txt'), 'contenido c');
  Escribir(TPath.Combine(FRaiz, 'copia1\a.txt'), 'contenido a');
  Escribir(TPath.Combine(FRaiz, 'copia2\x\b.txt'), 'contenido b');
  Escribir(TPath.Combine(FRaiz, 'copia2\x\c.txt'), 'contenido c');
  Escribir(TPath.Combine(FRaiz, 'unico\z.txt'), 'solo aquí');
  Indexar;
end;

function TTestsParcelas.IdCarpeta(const ASubcarpeta: string): Integer;
begin
  Result := Contar('SELECT id FROM parcelas_carpetas WHERE trabajo_id = ? AND ruta = ''' + RutaDe(ASubcarpeta) + '''');
end;

procedure TTestsParcelas.UnaCarpetaConCopiasRepartidasEstaCubierta;
var
  LCubiertas: TArray<TCarpetaCubierta>;
  LCubierta: TCarpetaCubierta;
  LRutas: string;
begin
  PrepararCubiertas;
  LCubiertas := TCarpetasCubiertas.Listar(FId);
  LRutas := '';
  for LCubierta in LCubiertas do
    LRutas := LRutas + ExtractRelativePath(IncludeTrailingPathDelimiter(FRaiz), LCubierta.Ruta) + ';';
  Assert.IsTrue(LRutas.Contains('origen;'), 'sus copias están repartidas en dos carpetas: ' + LRutas);
  Assert.IsFalse(LRutas.Contains('origen\sub;'), 'va dentro de «origen», que ya sale: ' + LRutas);
  Assert.IsFalse(LRutas.Contains('unico;'), 'z.txt no tiene copia: ' + LRutas);
  Assert.IsFalse(LRutas.Contains('tres;'), 'x.txt de «tres» no tiene copia: ' + LRutas);
  for LCubierta in LCubiertas do
    if SameText(LCubierta.Ruta, RutaDe('origen')) then
    begin
      Assert.AreEqual(3, LCubierta.Archivos, 'toda la rama');
      Assert.AreEqual(2, Integer(Length(LCubierta.CopiasEn)), 'copias en copia1 y en copia2\x');
    end;
  Assert.IsTrue(TCarpetasCubiertas.Cubierta(FId, RutaDe('origen'), nil));
  Assert.IsFalse(TCarpetasCubiertas.Cubierta(FId, RutaDe('origen'), [RutaDe('copia1')]),
    'sin copia1, a.txt se queda sin copia');
end;

procedure TTestsParcelas.QuitarCubiertasNoDejaSinCopiaNiPierdeLoQueNoEstaEnElIndice;
var
  LDecisiones: TArray<TDecisionCubierta>;
begin
  PrepararCubiertas;
  // Dos que se cubren una a la otra: la primera se aprueba y la segunda ya no tiene copia de a.txt.
  LDecisiones := TCarpetasCubiertas.Valorar([IdCarpeta('origen'), IdCarpeta('copia1')]);
  Assert.AreEqual('', LDecisiones[0].Motivo, 'origen se puede quitar');
  Assert.IsTrue(LDecisiones[1].Motivo <> '', 'copia1 ya no: su única copia es la de origen');
  // Una dentro de otra marcada: se quita la de arriba.
  LDecisiones := TCarpetasCubiertas.Valorar([IdCarpeta('origen'), IdCarpeta('origen\sub')]);
  Assert.IsTrue(LDecisiones[1].Motivo.Contains('dentro de otra'), LDecisiones[1].Motivo);
  // Un archivo que no está en el índice se perdería.
  Escribir(TPath.Combine(FRaiz, 'origen\nuevo.txt'), 'recién llegado');
  LDecisiones := TCarpetasCubiertas.Valorar([IdCarpeta('origen')]);
  Assert.IsTrue(LDecisiones[0].Motivo.Contains('no están en el índice'), LDecisiones[0].Motivo);
  TFile.Delete(TPath.Combine(FRaiz, 'origen\nuevo.txt'));
  // La copia que dice el índice ya no está en el disco.
  TFile.Delete(TPath.Combine(FRaiz, 'copia2\x\b.txt'));
  LDecisiones := TCarpetasCubiertas.Valorar([IdCarpeta('origen')]);
  Assert.IsTrue(LDecisiones[0].Motivo.Contains('ya no está en el disco'), LDecisiones[0].Motivo);
  // La raíz del trabajo nunca.
  Assert.IsTrue(TCarpetasCubiertas.Valorar([IdCarpeta('')])[0].Motivo <> '', 'la raíz no se quita');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsParcelas);

end.
