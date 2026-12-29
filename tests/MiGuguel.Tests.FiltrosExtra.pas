// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.FiltrosExtra;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  /// <summary>Interpretación pura de los valores de desde:, hasta: y tam:, con la fecha de referencia fija.</summary>
  [TestFixture]
  TTestsFiltrosPuros = class
  public
    [Test] procedure FechaAbsolutaDeUnDia;
    [Test] procedure FechaAbsolutaDeUnMes;
    [Test] procedure FechaRelativaConAhoraFijo;
    [Test] procedure FechaRelativaAjustaElDiaDelMes;
    [Test] procedure FechaInvalidaSeRechaza;
    [Test] procedure TamanoConOperadores;
    [Test] procedure TamanoConUnidades;
    [Test] procedure TamanoInvalidoSeRechaza;
    [Test] procedure FormatoDeFechaEsOrdenable;
    [Test] procedure FiltroDeFechaSustituyeSoloLasExactas;
  end;

  [TestFixture]
  TTestsParserFiltrosExtra = class
  public
    [Test] procedure FechasYTamanosSeInterpretan;
    [Test] procedure FechaRelativaSeCalculaConLaFechaDelParser;
    [Test] procedure ValorInvalidoSeIgnoraYSeAvisa;
    [Test] procedure SoloFechaOTamanoAbreArchivos;
  end;

  /// <summary>Filtros de fecha y tamaño contra la base: archivos con fechas y tamaños fijados antes de indexar.</summary>
  [TestFixture]
  TTestsFiltrosBuscador = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string; AFecha: TDateTime);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
    /// <summary>viejo.pas (2019, ~20 bytes), medio.pas (2021-03-10 23:30, ~5 KB), nuevo.pas (2024, ~300 KB).</summary>
    procedure PrepararArchivos;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure DesdeYHastaFiltranPorFechaDeModificacion;
    [Test] procedure HastaIncluyeTodoElDia;
    [Test] procedure TamanoFiltraContenidoYArchivos;
    [Test] procedure FiltrosDeFechaYTamanoNoSeAplicanACarpetas;
    [Test] procedure ValorInvalidoNoCambiaLaBusqueda;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.FiltrosExtra,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  KiloByte = 1024;

/// <summary>Fecha de referencia fija para las relativas: 20 de octubre de 2026 a las 15:30.</summary>
function AhoraFijo: TDateTime;
begin
  Result := EncodeDate(2026, 10, 20) + EncodeTime(15, 30, 0, 0);
end;

{ TTestsFiltrosPuros }

procedure TTestsFiltrosPuros.FechaAbsolutaDeUnDia;
var
  LInicio, LFin: TDateTime;
begin
  Assert.IsTrue(InterpretarFecha('2020-01-15', AhoraFijo, LInicio, LFin));
  Assert.IsTrue(LInicio = EncodeDate(2020, 1, 15), 'primer instante del día');
  Assert.IsTrue(LFin = EncodeDate(2020, 1, 16), 'primer instante después del día');
end;

procedure TTestsFiltrosPuros.FechaAbsolutaDeUnMes;
var
  LInicio, LFin: TDateTime;
begin
  Assert.IsTrue(InterpretarFecha('2020-02', AhoraFijo, LInicio, LFin));
  Assert.IsTrue(LInicio = EncodeDate(2020, 2, 1));
  Assert.IsTrue(LFin = EncodeDate(2020, 3, 1), 'febrero de 2020 tiene 29 días');
end;

procedure TTestsFiltrosPuros.FechaRelativaConAhoraFijo;
var
  LInicio, LFin: TDateTime;
begin
  Assert.IsTrue(InterpretarFecha('7d', AhoraFijo, LInicio, LFin));
  Assert.IsTrue(LInicio = EncodeDate(2026, 10, 13), 'hace 7 días');
  Assert.IsTrue(LFin = EncodeDate(2026, 10, 14));

  Assert.IsTrue(InterpretarFecha('2w', AhoraFijo, LInicio, LFin));
  Assert.IsTrue(LInicio = EncodeDate(2026, 10, 6), 'hace 2 semanas');

  Assert.IsTrue(InterpretarFecha('3m', AhoraFijo, LInicio, LFin));
  Assert.IsTrue(LInicio = EncodeDate(2026, 7, 20), 'hace 3 meses');

  Assert.IsTrue(InterpretarFecha('1y', AhoraFijo, LInicio, LFin));
  Assert.IsTrue(LInicio = EncodeDate(2025, 10, 20), 'hace 1 año');

  Assert.IsTrue(InterpretarFecha('0d', AhoraFijo, LInicio, LFin));
  Assert.IsTrue(LInicio = EncodeDate(2026, 10, 20), 'hoy');
  Assert.IsTrue(InterpretarFecha('7D', AhoraFijo, LInicio, LFin), 'la unidad no distingue mayúsculas');
end;

procedure TTestsFiltrosPuros.FechaRelativaAjustaElDiaDelMes;
var
  LInicio, LFin: TDateTime;
begin
  // 31 de marzo menos un mes: no existe el 31 de febrero, se toma el último día.
  Assert.IsTrue(InterpretarFecha('1m', EncodeDate(2026, 3, 31), LInicio, LFin));
  Assert.IsTrue(LInicio = EncodeDate(2026, 2, 28));
  Assert.IsTrue(InterpretarFecha('1m', EncodeDate(2024, 3, 31), LInicio, LFin));
  Assert.IsTrue(LInicio = EncodeDate(2024, 2, 29), 'año bisiesto');
  Assert.IsTrue(InterpretarFecha('14m', EncodeDate(2026, 3, 15), LInicio, LFin));
  Assert.IsTrue(LInicio = EncodeDate(2025, 1, 15), 'más de un año de meses');
end;

procedure TTestsFiltrosPuros.FechaInvalidaSeRechaza;
const
  Invalidos: array[0..15] of string = ('', 'x', 'xyz', '7', '7x', 'd', '2020-13-01', '2020-02-30',
    '2020-1-01', '20200101', '2020/01/01', '-7d', '99999d', '9999w', '0000-01-01', '2020-00');
var
  LInicio, LFin: TDateTime;
  LValor: string;
begin
  for LValor in Invalidos do
    Assert.IsFalse(InterpretarFecha(LValor, AhoraFijo, LInicio, LFin), 'debería rechazarse: «' + LValor + '»');
end;

procedure TTestsFiltrosPuros.TamanoConOperadores;
var
  LRango: TRangoTamano;
begin
  Assert.IsTrue(InterpretarTamano('>100k', LRango));
  Assert.AreEqual(Int64(100 * KiloByte + 1), LRango.Minimo, '> es mínimo + 1 byte');
  Assert.AreEqual(Int64(0), LRango.MaximoExclusivo, 'sin límite superior');

  Assert.IsTrue(InterpretarTamano('>=500', LRango));
  Assert.AreEqual(Int64(500), LRango.Minimo);

  Assert.IsTrue(InterpretarTamano('<2m', LRango));
  Assert.AreEqual(Int64(0), LRango.Minimo, 'sin límite inferior');
  Assert.AreEqual(Int64(2 * MegaByte), LRango.MaximoExclusivo, '< es máximo excluido');

  Assert.IsTrue(InterpretarTamano('<=1g', LRango));
  Assert.AreEqual(Int64(1024 * 1024 * 1024 + 1), LRango.MaximoExclusivo, '<= incluye el valor');

  Assert.IsTrue(InterpretarTamano('=0', LRango));
  Assert.AreEqual(Int64(0), LRango.Minimo);
  Assert.AreEqual(Int64(1), LRango.MaximoExclusivo, 'exactamente 0 bytes');
end;

procedure TTestsFiltrosPuros.TamanoConUnidades;
var
  LRango: TRangoTamano;
begin
  Assert.IsTrue(InterpretarTamano('5k', LRango));
  Assert.AreEqual(Int64(5 * KiloByte), LRango.Minimo, 'igual: mínimo y máximo excluido');
  Assert.AreEqual(Int64(5 * KiloByte + 1), LRango.MaximoExclusivo);

  Assert.IsTrue(InterpretarTamano('300', LRango));
  Assert.AreEqual(Int64(300), LRango.Minimo, 'sin unidad son bytes');

  Assert.IsTrue(InterpretarTamano('10K', LRango));
  Assert.AreEqual(Int64(10 * KiloByte), LRango.Minimo, 'la unidad no distingue mayúsculas');
end;

procedure TTestsFiltrosPuros.TamanoInvalidoSeRechaza;
const
  Invalidos: array[0..10] of string = ('', 'xyz', '<0', '10x', '100kb', '>', '>=k', '1.5m', '-5', '==5',
    '1234567890k');
var
  LRango: TRangoTamano;
  LValor: string;
begin
  for LValor in Invalidos do
    Assert.IsFalse(InterpretarTamano(LValor, LRango), 'debería rechazarse: «' + LValor + '»');
end;

procedure TTestsFiltrosPuros.FormatoDeFechaEsOrdenable;
begin
  // Mismo formato que archivos.fecha_modificacion: 'AAAA-MM-DD hh:nn:ss.zzz'.
  Assert.AreEqual(23, Integer(Length(FechaComoTexto(EncodeDate(2020, 1, 1)))));
  Assert.AreEqual('2020-01-01', Copy(FechaComoTexto(EncodeDate(2020, 1, 1)), 1, 10));
  Assert.IsTrue(FechaComoTexto(EncodeDate(2020, 1, 1)) < FechaComoTexto(EncodeDate(2020, 1, 2)));
  Assert.IsTrue(FechaComoTexto(EncodeDate(2019, 12, 31)) < FechaComoTexto(EncodeDate(2020, 1, 1)));
end;

procedure TTestsFiltrosPuros.FiltroDeFechaSustituyeSoloLasExactas;
begin
  // Una fecha exacta se sustituye; una relativa se respeta; un valor no válido no cambia la consulta.
  Assert.AreEqual('cliente desde:2024-02-01', PonerFiltroFecha('cliente desde:2024-01-01', 'desde', '2024-02-01'));
  Assert.AreEqual('cliente desde:7d hasta:2024-03-31', PonerFiltroFecha('cliente desde:7d', 'hasta', '2024-03-31'));
  Assert.AreEqual('cliente', PonerFiltroFecha('cliente', 'desde', 'no-es-fecha'));
  Assert.AreEqual('cliente desde:7d', QuitarFiltroFecha('cliente desde:7d desde:2024-01-01', 'desde', True));
  Assert.AreEqual('cliente', QuitarFiltroFecha('cliente desde:7d', 'desde', False));
  Assert.AreEqual('2024-03-31', FechaExactaEnConsulta('x hasta:2024-03-31', 'hasta'));
  Assert.AreEqual('', FechaExactaEnConsulta('x hasta:7d', 'hasta'));
end;

{ TTestsParserFiltrosExtra }

procedure TTestsParserFiltrosExtra.FechasYTamanosSeInterpretan;
var
  LConsulta: TConsulta;
begin
  LConsulta := TParserConsulta.AnalizarEn('desde:2020-01-15 hasta:2020-02 tam:>=2m', AhoraFijo);
  Assert.AreEqual(FechaComoTexto(EncodeDate(2020, 1, 15)), LConsulta.FechaDesde);
  Assert.AreEqual(FechaComoTexto(EncodeDate(2020, 3, 1)), LConsulta.FechaHastaExclusiva, 'hasta: incluye febrero');
  Assert.AreEqual(Int64(2 * MegaByte), LConsulta.TamanoMinimo);
  Assert.AreEqual(Int64(0), LConsulta.TamanoMaximoExclusivo);
  Assert.AreEqual(0, Integer(Length(LConsulta.Positivos)), 'los filtros no son texto libre');
  Assert.AreEqual(0, Integer(Length(LConsulta.Avisos)));
end;

procedure TTestsParserFiltrosExtra.FechaRelativaSeCalculaConLaFechaDelParser;
var
  LConsulta: TConsulta;
begin
  LConsulta := TParserConsulta.AnalizarEn('desde:7d', AhoraFijo);
  Assert.AreEqual(FechaComoTexto(EncodeDate(2026, 10, 13)), LConsulta.FechaDesde);
end;

procedure TTestsParserFiltrosExtra.ValorInvalidoSeIgnoraYSeAvisa;
var
  LConsulta: TConsulta;
begin
  LConsulta := TParserConsulta.AnalizarEn('begin tam:xyz desde:2020-99-01 hasta:', AhoraFijo);
  // El filtro no válido no es texto libre: solo queda «begin».
  Assert.AreEqual(1, Integer(Length(LConsulta.Positivos)));
  Assert.AreEqual('begin', LConsulta.Positivos[0][0].Texto);
  Assert.AreEqual(3, Integer(Length(LConsulta.Avisos)), 'un aviso por filtro ignorado');
  Assert.IsTrue(Pos('tam:xyz', LConsulta.Avisos[0]) > 0, LConsulta.Avisos[0]);
  Assert.AreEqual(Int64(0), LConsulta.TamanoMinimo);
  Assert.AreEqual('', LConsulta.FechaDesde);
  Assert.AreEqual('', LConsulta.FechaHastaExclusiva);
  Assert.IsFalse(LConsulta.TieneFiltroArchivo);
end;

procedure TTestsParserFiltrosExtra.SoloFechaOTamanoAbreArchivos;
begin
  Assert.IsTrue(TParserConsulta.AnalizarEn('desde:7d', AhoraFijo).SoloNombre, 'solo desde: abre Archivos');
  Assert.IsTrue(TParserConsulta.AnalizarEn('tam:>1k', AhoraFijo).SoloNombre, 'solo tam: abre Archivos');
  Assert.IsFalse(TParserConsulta.AnalizarEn('begin desde:7d', AhoraFijo).SoloNombre, 'con texto libre no');
  Assert.IsTrue(TParserConsulta.AnalizarEn('carpeta:x desde:7d', AhoraFijo).TieneFiltroArchivo);
  Assert.IsFalse(TParserConsulta.AnalizarEn('ext:pas', AhoraFijo).TieneFiltroArchivo);
end;

{ TTestsFiltrosBuscador }

/// <summary>Relleno de espacios: no añade términos, solo tamaño.</summary>
function Relleno(ABytes: Integer): string;
begin
  Result := sLineBreak + StringOfChar(' ', ABytes);
end;

procedure TTestsFiltrosBuscador.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-fil-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsFiltrosBuscador.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsFiltrosBuscador.Escribir(const ARuta, AContenido: string; AFecha: TDateTime);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
  TFile.SetLastWriteTime(ARuta, AFecha);
end;

function TTestsFiltrosBuscador.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte);
end;

procedure TTestsFiltrosBuscador.Indexar(AId: Integer);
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

procedure TTestsFiltrosBuscador.PrepararArchivos;
var
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'fechas');
  Escribir(TPath.Combine(LRaiz, 'viejo.pas'), 'filtrofecha uno', EncodeDate(2019, 6, 15) + EncodeTime(12, 0, 0, 0));
  Escribir(TPath.Combine(LRaiz, 'medio.pas'), 'filtrofecha dos' + Relleno(5000),
    EncodeDate(2021, 3, 10) + EncodeTime(23, 30, 0, 0));
  Escribir(TPath.Combine(LRaiz, 'nuevo.pas'), 'filtrofecha tres' + Relleno(300 * KiloByte),
    EncodeDate(2024, 5, 20) + EncodeTime(10, 0, 0, 0));
  Escribir(TPath.Combine(LRaiz, 'subcarpeta\otro.pas'), 'filtrofecha cuatro' + Relleno(2000),
    EncodeDate(2024, 5, 20) + EncodeTime(10, 0, 0, 0));
  Indexar(Crear('fechas', LRaiz));
end;

procedure TTestsFiltrosBuscador.DesdeYHastaFiltranPorFechaDeModificacion;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
begin
  PrepararArchivos;

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('filtrofecha desde:2020-01-01'), 1, LTotal);
  Assert.AreEqual(3, LTotal, 'medio, nuevo y subcarpeta/otro; viejo es de 2019');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('filtrofecha hasta:2020-01-01'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'solo viejo.pas');
  Assert.AreEqual('viejo.pas', LResultados[0].Nombre);

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('filtrofecha desde:2021-03 hasta:2021-03'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'marzo de 2021: solo medio.pas');
  Assert.AreEqual('medio.pas', LResultados[0].Nombre);

  LTotal := 0;
  TBuscador.Archivos(TParserConsulta.Analizar('desde:2021-01-01'), 1, LTotal);
  Assert.AreEqual(3, LTotal, 'solo filtros de fecha: Archivos (medio, nuevo, otro)');

  TBuscador.Archivos(TParserConsulta.Analizar('hasta:2019-12-31'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'solo viejo.pas');
end;

procedure TTestsFiltrosBuscador.HastaIncluyeTodoElDia;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
begin
  PrepararArchivos;

  // medio.pas se modificó el 10 de marzo a las 23:30: hasta:2021-03-10 debe incluirlo.
  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('filtrofecha hasta:2021-03-10'), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'viejo y medio');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('filtrofecha desde:2021-03-10 hasta:2021-03-10'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'el día completo');
  Assert.AreEqual('medio.pas', LResultados[0].Nombre);

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('filtrofecha hasta:2021-03-09'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'el día anterior no incluye medio.pas');
end;

procedure TTestsFiltrosBuscador.TamanoFiltraContenidoYArchivos;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
begin
  PrepararArchivos;

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('filtrofecha tam:>1k'), 1, LTotal);
  Assert.AreEqual(3, LTotal, 'medio (5 KB), nuevo (300 KB) y otro (2 KB)');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('filtrofecha tam:<1k'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'solo viejo.pas tiene menos de 1 KB');
  Assert.AreEqual('viejo.pas', LResultados[0].Nombre);

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('filtrofecha tam:>1k tam:<100k'), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'medio y otro: el rango combina los dos filtros');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('filtrofecha tam:>=300k'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'nuevo.pas');
  Assert.AreEqual('nuevo.pas', LResultados[0].Nombre);

  TBuscador.Archivos(TParserConsulta.Analizar('tam:>=300k'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'Archivos aplica el tamaño');

  TBuscador.Archivos(TParserConsulta.Analizar('tam:1g'), 1, LTotal);
  Assert.AreEqual(0, LTotal, 'ningún archivo llega a 1 GB');
end;

procedure TTestsFiltrosBuscador.FiltrosDeFechaYTamanoNoSeAplicanACarpetas;
var
  LTotal: Integer;
  LCarpetas: TArray<TCarpetaEncontrada>;
begin
  PrepararArchivos;

  // «subcarpeta» es el nombre de la carpeta; el filtro de tamaño no se aplica a carpetas y no la oculta.
  LCarpetas := TBuscador.Carpetas(TParserConsulta.Analizar('subcarpeta tam:>1k'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'la carpeta sigue apareciendo con el filtro de tamaño');
  Assert.AreEqual('subcarpeta', LCarpetas[0].Nombre);
end;

procedure TTestsFiltrosBuscador.ValorInvalidoNoCambiaLaBusqueda;
var
  LTotal: Integer;
  LConsulta: TConsulta;
begin
  PrepararArchivos;

  LConsulta := TParserConsulta.Analizar('filtrofecha tam:xyz desde:2020-13-45');
  Assert.AreEqual(2, Integer(Length(LConsulta.Avisos)));
  TBuscador.Contenido(LConsulta, 1, LTotal);
  Assert.AreEqual(4, LTotal, 'la búsqueda sigue igual que sin filtros');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsFiltrosPuros);
  TDUnitX.RegisterTestFixture(TTestsParserFiltrosExtra);
  TDUnitX.RegisterTestFixture(TTestsFiltrosBuscador);

end.
