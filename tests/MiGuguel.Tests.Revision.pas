// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Revision;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsDiferencias = class
  public
    [Test] procedure CambiarUnaLineaSaleComoQuitadaYAnadida;
    [Test] procedure ArchivosIgualesNoTienenDiferencias;
    [Test] procedure MasDeMaximoLineasNoSeCompara;
  end;

  [TestFixture]
  TTestsReglasEImpacto = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure EscribirSinBom(const ARuta, AContenido: string);
    procedure EscribirConBom(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SinBomConAcentosSeMarca;
    [Test] procedure ConBomNoSeMarca;
    [Test] procedure SqlArmadoConMasSeAvisa;
    [Test] procedure ReglasYCapasSeAcotanAUnTrabajo;
    [Test] procedure ImpactoCuentaCodigoYTests;
    [Test] procedure ImpactoDiceQueProyectoCompilaLaUnidad;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Diferencias,
  MiGuguel.Busqueda.Impacto,
  MiGuguel.Busqueda.Capas,
  MiGuguel.Busqueda.Reglas,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

function TextoDe(const ALineas: array of string): TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(ALineas));
  for I := 0 to Integer(High(ALineas)) do
    Result[I] := ALineas[I];
end;

function HayInfraccion(const AInfracciones: TArray<TInfraccion>; const ACodigo, ARutaParte: string): Boolean;
var
  LInfraccion: TInfraccion;
begin
  Result := False;
  for LInfraccion in AInfracciones do
    if (LInfraccion.Codigo = ACodigo) and ContainsText(LInfraccion.Ruta, ARutaParte) then
      Exit(True);
end;

{ TTestsDiferencias }

procedure TTestsDiferencias.CambiarUnaLineaSaleComoQuitadaYAnadida;
var
  LDemasiado: Boolean;
  LLineas: TArray<TLineaDiff>;
  LIguales, LQuitadas, LAnadidas, I: Integer;
begin
  LLineas := TDiferencias.Comparar(TextoDe(['a', 'b', 'c']), TextoDe(['a', 'x', 'c']), LDemasiado);
  Assert.IsFalse(LDemasiado);
  LIguales := 0;
  LQuitadas := 0;
  LAnadidas := 0;
  for I := 0 to Integer(High(LLineas)) do
    case LLineas[I].Tipo of
      tlIgual: Inc(LIguales);
      tlQuitada: Inc(LQuitadas);
      tlAnadida: Inc(LAnadidas);
    end;
  Assert.AreEqual(2, LIguales, 'a y c');
  Assert.AreEqual(1, LQuitadas, 'b');
  Assert.AreEqual(1, LAnadidas, 'x');
end;

procedure TTestsDiferencias.ArchivosIgualesNoTienenDiferencias;
var
  LDemasiado: Boolean;
  LLineas: TArray<TLineaDiff>;
  I: Integer;
begin
  LLineas := TDiferencias.Comparar(TextoDe(['uno', 'dos']), TextoDe(['uno', 'dos']), LDemasiado);
  for I := 0 to Integer(High(LLineas)) do
    Assert.AreEqual(Ord(tlIgual), Ord(LLineas[I].Tipo));
  Assert.AreEqual(2, Integer(Length(LLineas)));
end;

procedure TTestsDiferencias.MasDeMaximoLineasNoSeCompara;
var
  LDemasiado: Boolean;
  LLineas: TArray<TLineaDiff>;
  LGrande: TArray<string>;
  I: Integer;
begin
  SetLength(LGrande, TDiferencias.MaxLineas + 1);
  for I := 0 to Integer(High(LGrande)) do
    LGrande[I] := 'linea ' + IntToStr(I);
  LLineas := TDiferencias.Comparar(LGrande, TextoDe(['x']), LDemasiado);
  Assert.IsTrue(LDemasiado);
  Assert.AreEqual(0, Integer(Length(LLineas)));
end;

{ TTestsReglasEImpacto }

procedure TTestsReglasEImpacto.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-reg-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsReglasEImpacto.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsReglasEImpacto.EscribirSinBom(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllBytes(ARuta, TEncoding.UTF8.GetBytes(AContenido));
end;

procedure TTestsReglasEImpacto.EscribirConBom(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsReglasEImpacto.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], 1024 * 1024);
end;

procedure TTestsReglasEImpacto.Indexar(AId: Integer);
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

procedure TTestsReglasEImpacto.SinBomConAcentosSeMarca;
var
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'proyecto');
  EscribirSinBom(TPath.Combine(LRaiz, 'sinbom.pas'), 'unit sinbom;' + sLineBreak + 'interface' + sLineBreak +
    '// Índice de clientes' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Indexar(Crear('proyecto', LRaiz));
  Assert.IsTrue(HayInfraccion(TReglas.Evaluar, 'R3', 'sinbom.pas'), 'sin BOM y con acentos');
end;

procedure TTestsReglasEImpacto.ConBomNoSeMarca;
var
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'proyecto');
  EscribirConBom(TPath.Combine(LRaiz, 'conbom.pas'), 'unit conbom;' + sLineBreak + 'interface' + sLineBreak +
    '// Índice de clientes' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Indexar(Crear('proyecto', LRaiz));
  Assert.IsFalse(HayInfraccion(TReglas.Evaluar, 'R3', 'conbom.pas'), 'con BOM no hay infracción');
end;

procedure TTestsReglasEImpacto.SqlArmadoConMasSeAvisa;
var
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'proyecto');
  EscribirConBom(TPath.Combine(LRaiz, 'sql.pas'), 'unit sql;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'procedure X;' + sLineBreak +
    'begin Q.SQL.Text := ''SELECT * FROM t WHERE id = '' + IntToStr(Id); end;' + sLineBreak + 'end.');
  Indexar(Crear('proyecto', LRaiz));
  Assert.IsTrue(HayInfraccion(TReglas.Evaluar, 'R2', 'sql.pas'), 'SQL con + en vez de ?');
end;

procedure TTestsReglasEImpacto.ReglasYCapasSeAcotanAUnTrabajo;
var
  LA, LB: Integer;
  LResumen: TResumenCapas;
begin
  EscribirSinBom(TPath.Combine(FRaiz, 'a\sinbom_a.pas'), 'unit sinbom_a;' + sLineBreak + 'interface' + sLineBreak +
    '// Índice' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  EscribirSinBom(TPath.Combine(FRaiz, 'b\sinbom_b.pas'), 'unit sinbom_b;' + sLineBreak + 'interface' + sLineBreak +
    '// Índice' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  LA := Crear('a', TPath.Combine(FRaiz, 'a'));
  LB := Crear('b', TPath.Combine(FRaiz, 'b'));
  Indexar(LA);
  Indexar(LB);
  Assert.IsTrue(HayInfraccion(TReglas.Evaluar, 'R3', 'sinbom_a.pas') and HayInfraccion(TReglas.Evaluar, 'R3', 'sinbom_b.pas'),
    'sin acotar salen los dos trabajos');
  Assert.IsTrue(HayInfraccion(TReglas.Evaluar(LA), 'R3', 'sinbom_a.pas'), 'el trabajo a tiene la suya');
  Assert.IsFalse(HayInfraccion(TReglas.Evaluar(LA), 'R3', 'sinbom_b.pas'), 'y no la del trabajo b');
  Assert.IsFalse(HayInfraccion(TReglas.Evaluar(LB), 'R3', 'sinbom_a.pas'), 'ni al revés');
  // Sin dependencias entre capas el resumen acotado sale vacío, pero no falla.
  LResumen := TCapas.Analizar(LA);
  Assert.AreEqual(0, Integer(Length(LResumen.Arcos)));
  Assert.AreEqual(7, Integer(Length(LResumen.Orden)));
end;

procedure TTestsReglasEImpacto.ImpactoCuentaCodigoYTests;
var
  LRaiz: string;
  LImpacto: TImpacto;
begin
  LRaiz := TPath.Combine(FRaiz, 'proyecto');
  EscribirConBom(TPath.Combine(LRaiz, 'uno.pas'), 'unit uno;' + sLineBreak + 'interface' + sLineBreak +
    'procedure CalcularTotal;' + sLineBreak + 'implementation' + sLineBreak + 'procedure CalcularTotal;' + sLineBreak +
    'begin end;' + sLineBreak + 'end.');
  EscribirConBom(TPath.Combine(LRaiz, 'dos.pas'), 'unit dos;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Usa;' + sLineBreak + 'begin CalcularTotal; end;' + sLineBreak +
    'end.');
  EscribirConBom(TPath.Combine(LRaiz, 'tests\t.pas'), 'unit t;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Prueba;' + sLineBreak + 'begin CalcularTotal; end;' + sLineBreak +
    'end.');
  Indexar(Crear('proyecto', LRaiz));

  LImpacto := TAnalisisImpacto.Calcular('TFactura.CalcularTotal');
  Assert.AreEqual('calculartotal', LImpacto.Nombre, 'nombre calificado: se usa la parte final');
  Assert.IsTrue(LImpacto.Definiciones >= 1, 'se define en uno.pas');
  Assert.IsTrue(LImpacto.UsosCodigo >= 1, 'lo usa dos.pas');
  // La ruta tal como está en disco, con sus mayúsculas (antes salía en minúsculas).
  Assert.AreEqual(TPath.Combine(LRaiz, 'dos.pas'), LImpacto.EjemplosCodigo[0], 'ruta con sus mayúsculas');
  Assert.IsTrue(LImpacto.UsosTests >= 1, 'lo usa el test');
  Assert.AreEqual(0, Integer(Length(LImpacto.Proyectos)), 'sin .dpr no hay proyectos que la compilen');
end;

procedure TTestsReglasEImpacto.ImpactoDiceQueProyectoCompilaLaUnidad;
var
  LRaiz: string;
  LId: Integer;
  LImpacto: TImpacto;
begin
  LRaiz := TPath.Combine(FRaiz, 'proyecto2');
  EscribirConBom(TPath.Combine(LRaiz, 'uno.pas'), 'unit uno;' + sLineBreak + 'interface' + sLineBreak +
    'procedure CalcularTotal;' + sLineBreak + 'implementation' + sLineBreak + 'procedure CalcularTotal;' + sLineBreak +
    'begin end;' + sLineBreak + 'end.');
  EscribirConBom(TPath.Combine(LRaiz, 'app.dpr'), 'program app;' + sLineBreak + 'uses' + sLineBreak +
    '  uno in ''uno.pas'';' + sLineBreak + 'begin end.');
  // Con .dpr en las extensiones: así el proyecto registra sus unidades.
  LId := TRepositorioTrabajos.Crear(FConexion, 'proyecto2', LRaiz, ['pas', 'dpr'], [], 1024 * 1024);
  Indexar(LId);

  LImpacto := TAnalisisImpacto.Calcular('CalcularTotal');
  Assert.AreEqual(1, Integer(Length(LImpacto.Proyectos)), 'el .dpr compila uno.pas');
  Assert.AreEqual('app.dpr', ExtractFileName(LImpacto.Proyectos[0]));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsDiferencias);
  TDUnitX.RegisterTestFixture(TTestsReglasEImpacto);

end.
