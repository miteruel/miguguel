// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Relaciones;

// Relaciones entre clases por referencia: el cuerpo de una clase cuenta lo que nombra; su cabecera con el padre no (eso es
// herencia); una clase no se cuenta a sí misma. Se indexa una unidad de verdad con una base temporal.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Relaciones,
  MiGuguel.Busqueda.ExplicarRutina,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsRelaciones = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: Integer;
    FClases: TArray<TRelacionesPorReferencia>;
    function Hallar(const ANombre: string): TRelacionesPorReferencia;
    function Contiene(const AVinculos: TArray<TVinculoClase>; const ANombre: string): Boolean;
    function VecesQueNombra(const AVinculos: TArray<TVinculoClase>; const ANombre: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LaClaseUsaLoQueNombraSuCuerpo;
    [Test] procedure LaCabeceraConElPadreNoCuentaComoUso;
    [Test] procedure UnaClaseNoSeCuentaConsigo;
    [Test] procedure LasLineasDelCuerpoSonLasMenciones;
    [Test] procedure ExplicarRutinaSacaElCodigoDeLaRutina;
    [Test] procedure LoCalculadoSeGuardaHastaQueElTrabajoSeReindexa;
    [Test] procedure UnCampoDeOtraClaseEsComposicion;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

procedure TTestsRelaciones.Preparar;
var
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-relaciones-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(FRaiz);
  // TBase no tiene nada; TOtra es un campo de TUsa; TUsa hereda de TBase y su cuerpo nombra a TOtra.
  TFile.WriteAllText(TPath.Combine(FRaiz, 'ua.pas'),
    'unit ua;' + sLineBreak +
    'interface' + sLineBreak +
    'type' + sLineBreak +
    '  TBase = class' + sLineBreak +
    '  end;' + sLineBreak +
    '  TOtra = class' + sLineBreak +
    '  end;' + sLineBreak +
    '  TUsa = class(TBase)' + sLineBreak +
    '    FOtra: TOtra;' + sLineBreak +
    '    procedure Hacer;' + sLineBreak +
    '  end;' + sLineBreak +
    // TGrupo guarda TOtra en campos (directos y un array); su TList<TOtra> es referencia. TSoloNombra solo la nombra.
    '  TGrupo = class' + sLineBreak +
    '  private' + sLineBreak +
    '    FHijos: array of TOtra;' + sLineBreak +
    '    FLista: TList<TOtra>;' + sLineBreak +
    '    FPrimera, FSegunda: TOtra;' + sLineBreak +
    '  end;' + sLineBreak +
    '  TSoloNombra = class' + sLineBreak +
    '    procedure Mirar;' + sLineBreak +
    '  end;' + sLineBreak +
    'implementation' + sLineBreak +
    'procedure TSoloNombra.Mirar;' + sLineBreak +
    'var' + sLineBreak +
    '  L: TOtra;' + sLineBreak +
    'begin' + sLineBreak +
    '  L := nil;' + sLineBreak +
    'end;' + sLineBreak +
    'procedure TUsa.Hacer;' + sLineBreak +
    'var' + sLineBreak +
    '  X: TOtra;' + sLineBreak +
    'begin' + sLineBreak +
    '  X := TOtra.Create;' + sLineBreak +
    'end;' + sLineBreak +
    'end.', TEncoding.UTF8);

  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;

  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'r', FRaiz, ['pas'], [], 8 * MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajo));
  finally
    LMotor.Free;
  end;
  FClases := TReferenciasClases.Todas(FTrabajo);
end;

procedure TTestsRelaciones.Limpiar;
begin
  FClases := nil;
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsRelaciones.Hallar(const ANombre: string): TRelacionesPorReferencia;
begin
  if not TReferenciasClases.Buscar(FClases, ANombre, Result) then
    Assert.Fail('No aparece la clase ' + ANombre + ' en las relaciones.');
end;

function TTestsRelaciones.Contiene(const AVinculos: TArray<TVinculoClase>; const ANombre: string): Boolean;
var
  LVinculo: TVinculoClase;
begin
  Result := False;
  for LVinculo in AVinculos do
    if SameText(LVinculo.Otra.Nombre, ANombre) then
      Exit(True);
end;

/// <summary>Los campos del vínculo con ANombre, o «-» si no hay vínculo.</summary>
function CamposCon(const AVinculos: TArray<TVinculoClase>; const ANombre: string): string;
var
  LVinculo: TVinculoClase;
begin
  Result := '-';
  for LVinculo in AVinculos do
    if SameText(LVinculo.Otra.Nombre, ANombre) then
      Exit(LVinculo.Campos);
end;

function TTestsRelaciones.VecesQueNombra(const AVinculos: TArray<TVinculoClase>; const ANombre: string): Integer;
var
  LVinculo: TVinculoClase;
begin
  Result := 0;
  for LVinculo in AVinculos do
    if SameText(LVinculo.Otra.Nombre, ANombre) then
      Inc(Result, LVinculo.Veces);
end;

procedure TTestsRelaciones.LaClaseUsaLoQueNombraSuCuerpo;
var
  LUsa: TRelacionesPorReferencia;
begin
  LUsa := Hallar('TUsa');
  // El campo FOtra (declaración), la variable X del método y la llamada TOtra.Create (implementación): tres menciones.
  Assert.AreEqual(3, VecesQueNombra(LUsa.Usa, 'TOtra'), 'el cuerpo de los métodos implementados cuenta');
  Assert.IsTrue(Contiene(Hallar('TOtra').UsadaPor, 'TUsa'), 'TOtra aparece en TUsa, así que TUsa la nombra');
end;

procedure TTestsRelaciones.LaCabeceraConElPadreNoCuentaComoUso;
begin
  // «TUsa = class(TBase)» es herencia: el padre no aparece como relación.
  Assert.IsFalse(Contiene(Hallar('TUsa').Usa, 'TBase'), 'el padre de la cabecera no es un «usa»');
  Assert.IsFalse(Contiene(Hallar('TBase').UsadaPor, 'TUsa'), 'la herencia no cuenta en el grafo de referencias');
end;

procedure TTestsRelaciones.UnaClaseNoSeCuentaConsigo;
begin
  Assert.IsFalse(Contiene(Hallar('TOtra').Usa, 'TOtra'), 'una clase no es relación de sí misma');
end;

procedure TTestsRelaciones.LasLineasDelCuerpoSonLasMenciones;
var
  LLineas: TArray<Integer>;
begin
  // En el cuerpo de TUsa: el campo FOtra, la variable X y la llamada TOtra.Create. La cabecera no cuenta.
  LLineas := TReferenciasClases.LineasQueNombran(FTrabajo, Hallar('TUsa').Clase, 'TOtra');
  Assert.AreEqual(3, Integer(Length(LLineas)), 'tres menciones en el cuerpo');
  Assert.IsTrue((LLineas[0] < LLineas[1]) and (LLineas[1] < LLineas[2]), 'en orden de línea');
  Assert.AreEqual(0, Integer(Length(TReferenciasClases.LineasQueNombran(FTrabajo, Hallar('TBase').Clase, 'TOtra'))),
    'TBase no nombra a TOtra');
end;

procedure TTestsRelaciones.UnCampoDeOtraClaseEsComposicion;
begin
  Assert.AreEqual('FOtra', CamposCon(Hallar('TUsa').Usa, 'TOtra'), 'el campo FOtra hace de TUsa →TOtra una composición');
  Assert.AreEqual('FHijos[], FPrimera, FSegunda', CamposCon(Hallar('TGrupo').Usa, 'TOtra'),
    'los campos de ese tipo, por orden de línea; el array con []; el TList<TOtra> no');
  Assert.AreEqual('', CamposCon(Hallar('TSoloNombra').Usa, 'TOtra'), 'una variable local es solo referencia');
  Assert.AreEqual('FHijos[], FPrimera, FSegunda', CamposCon(Hallar('TOtra').UsadaPor, 'TGrupo'),
    'desde la contenida se ve quién la guarda y en qué campos');
  Assert.AreEqual('', CamposCon(Hallar('TOtra').UsadaPor, 'TSoloNombra'));
end;

procedure TTestsRelaciones.LoCalculadoSeGuardaHastaQueElTrabajoSeReindexa;
var
  LMotor: TMotorIndexador;
  LOtraVez, LReindexado: TArray<TRelacionesPorReferencia>;
  LNueva: TRelacionesPorReferencia;
begin
  // Preparar ya pidió Todas una vez con el trabajo creado y sin indexar por el gestor: hay sello, así que se guardó.
  LOtraVez := TReferenciasClases.Todas(FTrabajo);
  Assert.IsTrue(Pointer(LOtraVez) = Pointer(FClases), 'sin reindexar, la segunda llamada da lo guardado');

  // Una clase nueva que nombra a TOtra, y una pasada como la del gestor: inicio (en ejecución, no se guarda) y fin.
  TFile.WriteAllText(TPath.Combine(FRaiz, 'ub.pas'),
    'unit ub;' + sLineBreak + 'interface' + sLineBreak + 'uses ua;' + sLineBreak + 'type' + sLineBreak +
    '  TNueva = class' + sLineBreak + '    FOtra: TOtra;' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'end.', TEncoding.UTF8);
  TRepositorioTrabajos.MarcarInicio(FConexion, FTrabajo);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajo));
  finally
    LMotor.Free;
  end;
  Assert.IsTrue(TReferenciasClases.Buscar(TReferenciasClases.Todas(FTrabajo), 'TNueva', LNueva),
    'mientras se indexa se calcula cada vez');
  TRepositorioTrabajos.MarcarFin(FConexion, FTrabajo, EstadoTerminado, '');

  LReindexado := TReferenciasClases.Todas(FTrabajo);
  Assert.IsFalse(Pointer(LReindexado) = Pointer(FClases), 'tras reindexar se vuelve a calcular');
  Assert.IsTrue(TReferenciasClases.Buscar(LReindexado, 'TNueva', LNueva), 'y sale la clase nueva');
  Assert.IsTrue(Contiene(LNueva.Usa, 'TOtra'), 'con lo que nombra');
  Assert.IsTrue(Pointer(TReferenciasClases.Todas(FTrabajo)) = Pointer(LReindexado), 'y lo nuevo queda guardado');
end;

procedure TTestsRelaciones.ExplicarRutinaSacaElCodigoDeLaRutina;
var
  LFuente, LError: string;
begin
  Assert.IsTrue(TExplicarRutina.Fuente(FTrabajo, 'Hacer', LFuente, LError), LError);
  Assert.IsTrue(Pos('X := TOtra.Create', LFuente) > 0, StringReplace(LFuente, sLineBreak, ' | ', [rfReplaceAll]));
  Assert.IsFalse(TExplicarRutina.Fuente(FTrabajo, 'NoExiste', LFuente, LError));
  Assert.IsTrue(Pos('No hay ninguna rutina', LError) > 0, LError);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRelaciones);

end.
