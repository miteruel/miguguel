// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Orden;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  /// <summary>Funciones puras de orden: texto a orden y ordenación de ids con sus metadatos.</summary>
  [TestFixture]
  TTestsOrdenPuro = class
  public
    [Test] procedure OrdenDeTextoAceptaSoloLosValoresConocidos;
    [Test] procedure TextoDeOrdenEsElValorDeUrl;
    [Test] procedure NombreAlfabeticoSinMayusculas;
    [Test] procedure FechaMasRecientePrimero;
    [Test] procedure TamanoMasGrandePrimero;
    [Test] procedure EmpatesSeDesempatanPorId;
    [Test] procedure RelevanciaConservaElOrden;
    [Test] procedure IdsSinMetadatosVanAlFinal;
  end;

  /// <summary>Orden de Contenido y Archivos sobre una base real con archivos indexados.</summary>
  [TestFixture]
  TTestsOrdenBase = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
    /// <summary>Tres archivos de distinto nombre, tamaño y fecha; devuelve el id del trabajo.</summary>
    function PrepararTres(const ARaiz: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure ContenidoOrdenaPorNombreFechaYTamano;
    [Test] procedure ArchivosOrdenaPorNombreFechaYTamano;
    [Test] procedure PaginasConOrdenNoRepiteNiPierdeResultados;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Orden,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

/// <summary>Array de ids a partir de una lista de valores.</summary>
function Ids(const AValores: array of Integer): TArray<Integer>;
var
  I: Integer;
begin
  SetLength(Result, Length(AValores));
  for I := 0 to Integer(Length(AValores)) - 1 do
    Result[I] := AValores[I];
end;

/// <summary>Ids separados por comas, para comparar un orden de un vistazo.</summary>
function Cadena(const AIds: TArray<Integer>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(Length(AIds)) - 1 do
  begin
    if I > 0 then
      Result := Result + ',';
    Result := Result + IntToStr(AIds[I]);
  end;
end;

/// <summary>Nombres de los resultados separados por comas.</summary>
function Nombres(const ALista: TArray<TArchivoEncontrado>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(Length(ALista)) - 1 do
  begin
    if I > 0 then
      Result := Result + ',';
    Result := Result + ALista[I].Nombre;
  end;
end;

procedure Anadir(AMetadatos: TMetadatosOrden; AId: Integer; const ANombre, AFecha: string; ATamano: Int64);
var
  LMetadato: TMetadatoOrden;
begin
  LMetadato.Nombre := ANombre;
  LMetadato.FechaModificacion := AFecha;
  LMetadato.Tamano := ATamano;
  AMetadatos.AddOrSetValue(AId, LMetadato);
end;

{ TTestsOrdenPuro }

procedure TTestsOrdenPuro.OrdenDeTextoAceptaSoloLosValoresConocidos;
begin
  Assert.AreEqual(Ord(orNombre), Ord(OrdenDeTexto('nombre')));
  Assert.AreEqual(Ord(orFecha), Ord(OrdenDeTexto('fecha')));
  Assert.AreEqual(Ord(orTamano), Ord(OrdenDeTexto('tamano')));
  Assert.AreEqual(Ord(orRelevancia), Ord(OrdenDeTexto('relevancia')));
  Assert.AreEqual(Ord(orRelevancia), Ord(OrdenDeTexto('')), 'vacío: relevancia');
  Assert.AreEqual(Ord(orRelevancia), Ord(OrdenDeTexto('Nombre')), 'valor desconocido: relevancia');
  Assert.AreEqual(Ord(orRelevancia), Ord(OrdenDeTexto('fecha ')), 'espacios: valor desconocido');
  Assert.AreEqual(Ord(orRelevancia), Ord(OrdenDeTexto('nombre; DROP TABLE archivos')), 'entrada maliciosa');
  Assert.AreEqual(Ord(orRelevancia), Ord(OrdenDeTexto('<script>')), 'entrada maliciosa');
end;

procedure TTestsOrdenPuro.TextoDeOrdenEsElValorDeUrl;
begin
  Assert.AreEqual('relevancia', TextoDeOrden(orRelevancia));
  Assert.AreEqual('nombre', TextoDeOrden(orNombre));
  Assert.AreEqual('fecha', TextoDeOrden(orFecha));
  Assert.AreEqual('tamano', TextoDeOrden(orTamano));
  Assert.AreEqual(Ord(orTamano), Ord(OrdenDeTexto(TextoDeOrden(orTamano))), 'ida y vuelta');
end;

procedure TTestsOrdenPuro.NombreAlfabeticoSinMayusculas;
var
  LMetadatos: TMetadatosOrden;
begin
  LMetadatos := TMetadatosOrden.Create;
  try
    Anadir(LMetadatos, 1, 'Charlie.pas', '2024-01-01 00:00:00.000', 10);
    Anadir(LMetadatos, 2, 'alfa.pas', '2024-01-01 00:00:00.000', 10);
    Anadir(LMetadatos, 3, 'Bravo.pas', '2024-01-01 00:00:00.000', 10);
    Assert.AreEqual('2,3,1', Cadena(OrdenarIds(Ids([1, 2, 3]), LMetadatos, orNombre)));
  finally
    LMetadatos.Free;
  end;
end;

procedure TTestsOrdenPuro.FechaMasRecientePrimero;
var
  LMetadatos: TMetadatosOrden;
begin
  LMetadatos := TMetadatosOrden.Create;
  try
    Anadir(LMetadatos, 1, 'a.pas', '2020-01-01 10:00:00.000', 10);
    Anadir(LMetadatos, 2, 'b.pas', '2024-03-01 09:30:00.000', 10);
    Anadir(LMetadatos, 3, 'c.pas', '2022-06-01 18:15:00.000', 10);
    Assert.AreEqual('2,3,1', Cadena(OrdenarIds(Ids([1, 2, 3]), LMetadatos, orFecha)));
  finally
    LMetadatos.Free;
  end;
end;

procedure TTestsOrdenPuro.TamanoMasGrandePrimero;
var
  LMetadatos: TMetadatosOrden;
begin
  LMetadatos := TMetadatosOrden.Create;
  try
    Anadir(LMetadatos, 1, 'a.pas', '2020-01-01 10:00:00.000', 100);
    Anadir(LMetadatos, 2, 'b.pas', '2020-01-01 10:00:00.000', 5000);
    Anadir(LMetadatos, 3, 'c.pas', '2020-01-01 10:00:00.000', 700);
    Assert.AreEqual('2,3,1', Cadena(OrdenarIds(Ids([1, 2, 3]), LMetadatos, orTamano)));
  finally
    LMetadatos.Free;
  end;
end;

procedure TTestsOrdenPuro.EmpatesSeDesempatanPorId;
var
  LMetadatos: TMetadatosOrden;
begin
  LMetadatos := TMetadatosOrden.Create;
  try
    // Tamaño: 1 y 2 empatan; gana el id menor primero, aunque llegue después en la lista.
    Anadir(LMetadatos, 1, 'a.pas', '2020-01-01 10:00:00.000', 500);
    Anadir(LMetadatos, 2, 'b.pas', '2021-01-01 10:00:00.000', 500);
    Anadir(LMetadatos, 3, 'c.pas', '2022-01-01 10:00:00.000', 900);
    Assert.AreEqual('3,1,2', Cadena(OrdenarIds(Ids([2, 3, 1]), LMetadatos, orTamano)));
    // Nombre igual (sin distinguir mayúsculas): también por id.
    Anadir(LMetadatos, 4, 'Igual.pas', '2020-01-01 10:00:00.000', 1);
    Anadir(LMetadatos, 5, 'igual.PAS', '2020-01-01 10:00:00.000', 1);
    Assert.AreEqual('4,5', Cadena(OrdenarIds(Ids([5, 4]), LMetadatos, orNombre)));
    // Fecha igual: por id.
    Anadir(LMetadatos, 6, 'x.pas', '2030-01-01 00:00:00.000', 1);
    Anadir(LMetadatos, 7, 'y.pas', '2030-01-01 00:00:00.000', 1);
    Assert.AreEqual('6,7', Cadena(OrdenarIds(Ids([7, 6]), LMetadatos, orFecha)));
  finally
    LMetadatos.Free;
  end;
end;

procedure TTestsOrdenPuro.RelevanciaConservaElOrden;
var
  LMetadatos: TMetadatosOrden;
begin
  LMetadatos := TMetadatosOrden.Create;
  try
    Anadir(LMetadatos, 1, 'a.pas', '2020-01-01 10:00:00.000', 1);
    Anadir(LMetadatos, 2, 'b.pas', '2024-01-01 10:00:00.000', 9);
    Anadir(LMetadatos, 3, 'c.pas', '2022-01-01 10:00:00.000', 5);
    Assert.AreEqual('3,1,2', Cadena(OrdenarIds(Ids([3, 1, 2]), LMetadatos, orRelevancia)),
      'la relevancia no reordena: devuelve los ids tal como llegan');
  finally
    LMetadatos.Free;
  end;
end;

procedure TTestsOrdenPuro.IdsSinMetadatosVanAlFinal;
var
  LMetadatos: TMetadatosOrden;
begin
  LMetadatos := TMetadatosOrden.Create;
  try
    Anadir(LMetadatos, 2, 'b.pas', '2020-01-01 10:00:00.000', 1);
    Assert.AreEqual('2,1,5', Cadena(OrdenarIds(Ids([5, 1, 2]), LMetadatos, orNombre)));
  finally
    LMetadatos.Free;
  end;
end;

{ TTestsOrdenBase }

procedure TTestsOrdenBase.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-orden-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsOrdenBase.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsOrdenBase.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsOrdenBase.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte);
end;

procedure TTestsOrdenBase.Indexar(AId: Integer);
var
  LMotor: TMotorIndexador;
begin
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, AId));
  finally
    LMotor.Free;
  end;
end;

function TTestsOrdenBase.PrepararTres(const ARaiz: string): Integer;
begin
  // Tamaños: bravo > alfa > charlie. Fechas: charlie > bravo > alfa. Nombres: alfa < bravo < charlie.
  Escribir(TPath.Combine(ARaiz, 'ord-alfa.pas'), 'marcaorden ' + StringOfChar('a', 800));
  Escribir(TPath.Combine(ARaiz, 'ord-bravo.pas'), 'marcaorden ' + StringOfChar('b', 3000));
  Escribir(TPath.Combine(ARaiz, 'ord-charlie.pas'), 'marcaorden ' + StringOfChar('c', 50));
  TFile.SetLastWriteTime(TPath.Combine(ARaiz, 'ord-alfa.pas'), EncodeDate(2020, 1, 1) + EncodeTime(10, 0, 0, 0));
  TFile.SetLastWriteTime(TPath.Combine(ARaiz, 'ord-bravo.pas'), EncodeDate(2022, 6, 1) + EncodeTime(10, 0, 0, 0));
  TFile.SetLastWriteTime(TPath.Combine(ARaiz, 'ord-charlie.pas'), EncodeDate(2024, 3, 1) + EncodeTime(10, 0, 0, 0));
  Result := Crear('orden', ARaiz);
  Indexar(Result);
end;

procedure TTestsOrdenBase.ContenidoOrdenaPorNombreFechaYTamano;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
begin
  PrepararTres(TPath.Combine(FRaiz, 'contenido'));

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('marcaorden'), 1, LTotal, 0, orNombre);
  Assert.AreEqual(3, LTotal);
  Assert.AreEqual('ord-alfa.pas,ord-bravo.pas,ord-charlie.pas', Nombres(LResultados), 'nombre');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('marcaorden'), 1, LTotal, 0, orFecha);
  Assert.AreEqual('ord-charlie.pas,ord-bravo.pas,ord-alfa.pas', Nombres(LResultados), 'fecha, más reciente primero');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('marcaorden'), 1, LTotal, 0, orTamano);
  Assert.AreEqual('ord-bravo.pas,ord-alfa.pas,ord-charlie.pas', Nombres(LResultados), 'tamaño, más grande primero');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('marcaorden'), 1, LTotal);
  Assert.AreEqual(3, LTotal, 'sin orden explícito, relevancia: mismos resultados');
end;

procedure TTestsOrdenBase.ArchivosOrdenaPorNombreFechaYTamano;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
begin
  PrepararTres(TPath.Combine(FRaiz, 'archivos'));

  LResultados := TBuscador.Archivos(TParserConsulta.Analizar('archivo:ord*'), 1, LTotal, orNombre);
  Assert.AreEqual(3, LTotal);
  Assert.AreEqual('ord-alfa.pas,ord-bravo.pas,ord-charlie.pas', Nombres(LResultados), 'nombre');

  LResultados := TBuscador.Archivos(TParserConsulta.Analizar('archivo:ord*'), 1, LTotal, orFecha);
  Assert.AreEqual('ord-charlie.pas,ord-bravo.pas,ord-alfa.pas', Nombres(LResultados), 'fecha');

  LResultados := TBuscador.Archivos(TParserConsulta.Analizar('archivo:ord*'), 1, LTotal, orTamano);
  Assert.AreEqual('ord-bravo.pas,ord-alfa.pas,ord-charlie.pas', Nombres(LResultados), 'tamaño');

  LResultados := TBuscador.Archivos(TParserConsulta.Analizar('archivo:ord*'), 1, LTotal);
  Assert.AreEqual(3, LTotal, 'relevancia por defecto');
end;

procedure TTestsOrdenBase.PaginasConOrdenNoRepiteNiPierdeResultados;
var
  LRaiz: string;
  LTotal, I: Integer;
  LResultados: TArray<TArchivoEncontrado>;
begin
  // 503 archivos: el ranking pasa de un tramo de 500 ids a otro al cargar los metadatos.
  // Tamaño creciente con el número: el más grande es n502 y el más pequeño es n000.
  LRaiz := TPath.Combine(FRaiz, 'muchos');
  for I := 0 to 502 do
    Escribir(TPath.Combine(LRaiz, Format('n%.3d.pas', [I])), 'marcaorden ' + StringOfChar('x', I + 1));
  Indexar(Crear('muchos', LRaiz));

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('marcaorden'), 1, LTotal, 0, orTamano);
  Assert.AreEqual(503, LTotal);
  Assert.AreEqual(10, Integer(Length(LResultados)));
  Assert.AreEqual('n502.pas', LResultados[0].Nombre, 'primera página, el mayor');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('marcaorden'), 51, LTotal, 0, orTamano);
  Assert.AreEqual(503, LTotal, 'el total no cambia con la página');
  Assert.AreEqual('n002.pas,n001.pas,n000.pas', Nombres(LResultados), 'última página, los más pequeños');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('marcaorden'), 2, LTotal, 0, orTamano);
  Assert.AreEqual('n492.pas', LResultados[0].Nombre, 'segunda página empieza donde acaba la primera');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsOrdenPuro);
  TDUnitX.RegisterTestFixture(TTestsOrdenBase);
end.
