// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Cambio;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsCambio = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARelativa: string; const ABytes: TBytes);
    function Indexar(const ANombre, ASubcarpeta: string): Integer;
    function Hallazgos(const ARelativa: string; const ACodigo: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ArchivoFueraDelIndiceNoSeComprueba;
    [Test] procedure FrescuraDetectaUnCambioEnDisco;
    [Test] procedure ComprobarDetectaAcentosSinBom;
    [Test] procedure ComprobarDetectaSqlConcatenado;
    [Test] procedure ComprobarDetectaInfraccionDeCapa;
    [Test] procedure ComprobarDetectaDependenciaCircular;
    [Test] procedure ArchivoLimpioSinHallazgos;
    [Test] procedure VendorEsCodigoExterno;
  end;

implementation

uses
  System.IOUtils,
  System.Generics.Collections,
  MiGuguel.Busqueda.Cambio,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsCambio.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-cambio-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsCambio.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsCambio.Escribir(const ARelativa: string; const ABytes: TBytes);
var
  LRuta: string;
begin
  LRuta := TPath.Combine(FRaiz, ARelativa);
  TDirectory.CreateDirectory(TPath.GetDirectoryName(LRuta));
  TFile.WriteAllBytes(LRuta, ABytes);
end;

/// <summary>Crea un trabajo sobre una subcarpeta de la raíz de la prueba y lo indexa. Devuelve su id.</summary>
function TTestsCambio.Indexar(const ANombre, ASubcarpeta: string): Integer;
var
  LExtensiones: TArray<string>;
  LMotor: TMotorIndexador;
begin
  SetLength(LExtensiones, 1);
  LExtensiones[0] := 'pas';
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, TPath.Combine(FRaiz, ASubcarpeta), LExtensiones, [],
    1024 * 1024);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, Result));
  finally
    LMotor.Free;
  end;
end;

/// <summary>Número de hallazgos con ese código en el archivo indexado (comprobado contra el disco ahora).</summary>
function TTestsCambio.Hallazgos(const ARelativa: string; const ACodigo: string): Integer;
var
  LFrescura: TFrescura;
  LLista: TArray<THallazgoCambio>;
  LHallazgo: THallazgoCambio;
begin
  LLista := TComprobacionCambio.Comprobar(TPath.Combine(FRaiz, ARelativa), LFrescura);
  Result := 0;
  for LHallazgo in LLista do
    if LHallazgo.Codigo = ACodigo then
      Inc(Result);
end;

procedure TTestsCambio.ArchivoFueraDelIndiceNoSeComprueba;
var
  LFrescura: TFrescura;
  LLista: TArray<THallazgoCambio>;
begin
  LLista := TComprobacionCambio.Comprobar(TPath.Combine(FRaiz, 'no-indexado.pas'), LFrescura);
  Assert.IsFalse(LFrescura.Indexado);
  Assert.AreEqual(0, Integer(Length(LLista)));
end;

procedure TTestsCambio.FrescuraDetectaUnCambioEnDisco;
var
  LFrescura: TFrescura;
begin
  Escribir('fresco\Fresco.pas', TEncoding.UTF8.GetBytes('unit Fresco;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.' + sLineBreak));
  Indexar('fresco', 'fresco');

  LFrescura := TComprobacionCambio.Frescura(TPath.Combine(FRaiz, 'fresco\Fresco.pas'));
  Assert.IsTrue(LFrescura.Indexado);
  Assert.IsFalse(LFrescura.Cambiado, 'recién indexado: el hash coincide');

  Escribir('fresco\Fresco.pas', TEncoding.UTF8.GetBytes('unit Fresco;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + '// cambio' + sLineBreak + 'end.' + sLineBreak));
  LFrescura := TComprobacionCambio.Frescura(TPath.Combine(FRaiz, 'fresco\Fresco.pas'));
  Assert.IsTrue(LFrescura.Cambiado, 'el archivo cambió en disco después de indexarlo');
  Assert.IsTrue(LFrescura.HashDisco <> LFrescura.HashIndexado);
end;

procedure TTestsCambio.ComprobarDetectaAcentosSinBom;
begin
  // Se indexa sin acentos y después se edita con acentos y sin BOM: la regla R3 debe verlo.
  Escribir('bom\Bom.pas', TEncoding.UTF8.GetBytes('unit Bom;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.' + sLineBreak));
  Indexar('bom', 'bom');
  Escribir('bom\Bom.pas', TEncoding.UTF8.GetBytes('unit Bom;' + sLineBreak + 'interface' + sLineBreak +
    '// Descripción con acentos: canción' + sLineBreak + 'implementation' + sLineBreak + 'end.' + sLineBreak));
  Assert.AreEqual(1, Hallazgos('bom\Bom.pas', 'R3'));
end;

procedure TTestsCambio.ComprobarDetectaSqlConcatenado;
begin
  Escribir('sql\Consulta.pas', TEncoding.UTF8.GetBytes('unit Consulta;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Buscar(const ANombre: string);' + sLineBreak + 'begin' + sLineBreak +
    '  Consulta.SQL.Text := ''select * from clientes where nombre = ''''''+ ANombre;' + sLineBreak +
    'end;' + sLineBreak + 'end.' + sLineBreak));
  Indexar('sql', 'sql');
  Assert.AreEqual(1, Hallazgos('sql\Consulta.pas', 'R2'));
end;

procedure TTestsCambio.ComprobarDetectaInfraccionDeCapa;
begin
  // MiGuguel.Datos (capa inferior) no puede usar MiGuguel.Web (capa superior).
  Escribir('capa\MiGuguel.Datos.Malo.pas', TEncoding.UTF8.GetBytes('unit MiGuguel.Datos.Malo;' + sLineBreak +
    'interface' + sLineBreak + 'uses' + sLineBreak + '  MiGuguel.Web.Enrutador;' + sLineBreak + 'implementation' +
    sLineBreak + 'end.' + sLineBreak));
  Indexar('capa', 'capa');
  Assert.AreEqual(1, Hallazgos('capa\MiGuguel.Datos.Malo.pas', 'CAPA'));
end;

procedure TTestsCambio.ComprobarDetectaDependenciaCircular;
begin
  Escribir('ciclo\Uno.Ciclo.pas', TEncoding.UTF8.GetBytes('unit Uno.Ciclo;' + sLineBreak + 'interface' + sLineBreak +
    'uses' + sLineBreak + '  Dos.Ciclo;' + sLineBreak + 'implementation' + sLineBreak + 'end.' + sLineBreak));
  Escribir('ciclo\Dos.Ciclo.pas', TEncoding.UTF8.GetBytes('unit Dos.Ciclo;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.' + sLineBreak));
  Indexar('ciclo', 'ciclo');
  // Dos.Ciclo todavía no usa a Uno.Ciclo: no hay ciclo. Al añadirlo, Uno.Ciclo lo avisa.
  Assert.AreEqual(0, Hallazgos('ciclo\Uno.Ciclo.pas', 'CICLO'));
  Escribir('ciclo\Dos.Ciclo.pas', TEncoding.UTF8.GetBytes('unit Dos.Ciclo;' + sLineBreak + 'interface' + sLineBreak +
    'uses' + sLineBreak + '  Uno.Ciclo;' + sLineBreak + 'implementation' + sLineBreak + 'end.' + sLineBreak));
  // Dos.Ciclo ahora usa a Uno.Ciclo, y el índice dice que Uno.Ciclo ya usa a Dos.Ciclo: ciclo directo.
  Assert.AreEqual(1, Hallazgos('ciclo\Dos.Ciclo.pas', 'CICLO'));
end;

procedure TTestsCambio.VendorEsCodigoExterno;
begin
  Assert.IsTrue(TComprobacionCambio.EsCodigoExterno('E:\proyecto\vendor\MakerAi-13\Source\uX.pas'));
  Assert.IsTrue(TComprobacionCambio.EsCodigoExterno('E:\proyecto\VENDOR\x.pas'), 'sin distinguir mayúsculas');
  Assert.IsFalse(TComprobacionCambio.EsCodigoExterno('E:\proyecto\src\vendor_utils.pas'), 'no es una carpeta vendor');
end;

procedure TTestsCambio.ArchivoLimpioSinHallazgos;
begin
  Escribir('limpio\Limpio.pas', TEncoding.UTF8.GetBytes('unit Limpio;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.' + sLineBreak));
  Indexar('limpio', 'limpio');
  Assert.AreEqual(0, Hallazgos('limpio\Limpio.pas', 'R2'));
  Assert.AreEqual(0, Hallazgos('limpio\Limpio.pas', 'R3'));
  Assert.AreEqual(0, Hallazgos('limpio\Limpio.pas', 'CAPA'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCambio);

end.
