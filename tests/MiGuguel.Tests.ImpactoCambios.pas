// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ImpactoCambios;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsImpactoCambios = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure EscribirTexto(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LasRutinasEditadasSeCruzanConElIndice;
    [Test] procedure UnaRutinaNuevaSeMarcaComoTal;
    [Test] procedure UnArchivoSinRutinasDevuelveVacio;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.ImpactoCambios,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

  ContenidoIndexado =
    'unit Negocio;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TFactura = class' + sLineBreak + '    procedure Calcular;' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure TFactura.Calcular;' + sLineBreak + 'begin' + sLineBreak +
    'end;' + sLineBreak + 'end.';

  ContenidoEditado =
    'unit Negocio;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TFactura = class' + sLineBreak + '    procedure Calcular;' + sLineBreak +
    '    procedure NuevaRutina;' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure TFactura.Calcular;' + sLineBreak + 'begin' + sLineBreak +
    'end;' + sLineBreak + 'procedure TFactura.NuevaRutina;' + sLineBreak + 'begin' + sLineBreak +
    'end;' + sLineBreak + 'end.';

  ContenidoTest =
    'unit PruebaFactura;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'procedure Probar;' + sLineBreak + 'var F: TFactura;' + sLineBreak + 'begin' + sLineBreak +
    '  F.Calcular;' + sLineBreak + 'end;' + sLineBreak + 'end.';

{ TTestsImpactoCambios }

procedure TTestsImpactoCambios.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-imp-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsImpactoCambios.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsImpactoCambios.EscribirTexto(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsImpactoCambios.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], 1024 * 1024);
end;

procedure TTestsImpactoCambios.Indexar(AId: Integer);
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

procedure TTestsImpactoCambios.LasRutinasEditadasSeCruzanConElIndice;
var
  LId: Integer;
  LRutinas: TArray<TRutinaCambiada>;
  LRutina: TRutinaCambiada;
  LCalcular: Boolean;
  Veces: Integer;
  LRuta: string;
begin
  // Se indexa la versión buena, y después se edita en disco sin reindexar: así el índice va por detrás, como en la vida real.
  EscribirTexto(TPath.Combine(FRaiz, 'src\Negocio.pas'), ContenidoIndexado);
  EscribirTexto(TPath.Combine(FRaiz, 'tests\PruebaFactura.pas'), ContenidoTest);
  LId := Crear('negocio', FRaiz);
  Indexar(LId);
  EscribirTexto(TPath.Combine(FRaiz, 'src\Negocio.pas'), ContenidoEditado);

  LRuta := TPath.Combine(FRaiz, 'src\Negocio.pas');
  LRutinas := TImpactoCambios.Calcular(TArray<string>.Create(LRuta));

  LCalcular := False;
  Veces := 0;
  for LRutina in LRutinas do
    if SameText(LRutina.Nombre, 'TFactura.Calcular') then
    begin
      LCalcular := True;
      Inc(Veces);
      Assert.IsTrue(LRutina.Impacto.Definiciones >= 1, 'Calcular está en el índice');
      Assert.IsTrue(LRutina.Impacto.UsosTests >= 1, 'el test la llama');
      Assert.AreEqual(1, Integer(Length(LRutina.Tests)), 'un solo archivo de test la nombra');
      Assert.IsTrue(EndsText('PruebaFactura.pas', LRutina.Tests[0]), 'el archivo de test es PruebaFactura.pas');
    end;
  Assert.IsTrue(LCalcular, 'la rutina editada aparece en el resultado');
  Assert.AreEqual(1, Veces, 'declaración e implementación cuentan como una sola rutina');
end;

procedure TTestsImpactoCambios.UnaRutinaNuevaSeMarcaComoTal;
var
  LId: Integer;
  LRutinas: TArray<TRutinaCambiada>;
  LRutina: TRutinaCambiada;
  LNueva: Boolean;
  LRuta: string;
begin
  EscribirTexto(TPath.Combine(FRaiz, 'src\Negocio.pas'), ContenidoIndexado);
  LId := Crear('negocio2', FRaiz);
  Indexar(LId);
  // La rutina nueva existe solo en disco: el índice no la conoce.
  EscribirTexto(TPath.Combine(FRaiz, 'src\Negocio.pas'), ContenidoEditado);

  LRuta := TPath.Combine(FRaiz, 'src\Negocio.pas');
  LRutinas := TImpactoCambios.Calcular(TArray<string>.Create(LRuta));

  LNueva := False;
  for LRutina in LRutinas do
    if SameText(LRutina.Nombre, 'TFactura.NuevaRutina') then
    begin
      LNueva := True;
      Assert.AreEqual(0, LRutina.Impacto.Definiciones, 'no está en el índice: nueva');
    end;
  Assert.IsTrue(LNueva, 'la rutina nueva aparece aunque el índice no la tenga');
end;

procedure TTestsImpactoCambios.UnArchivoSinRutinasDevuelveVacio;
var
  LRuta: string;
begin
  LRuta := TPath.Combine(FRaiz, 'src\Vacio.pas');
  EscribirTexto(LRuta, 'unit Vacio; interface implementation end.');
  Assert.AreEqual(0, Integer(Length(TImpactoCambios.Calcular(TArray<string>.Create(LRuta)))));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsImpactoCambios);

end.
