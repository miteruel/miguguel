// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Sugerencias;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  /// <summary>Distancia de Levenshtein y elección de sugerencias: funciones puras, sin base de datos.</summary>
  [TestFixture]
  TTestsSugerenciasPuras = class
  public
    [Test] procedure DistanciaCeroSiSonIguales;
    [Test] procedure DistanciaSinDistinguirMayusculas;
    [Test] procedure DistanciaDeClasicos;
    [Test] procedure DistanciaConVacios;
    [Test] procedure TransposicionCuestaDos;
    [Test] procedure SustitucionDeUnaLetraCuestaUno;
    [Test] procedure SugerenciasRespetanElLimiteDeDistancia;
    [Test] procedure SugerenciasOrdenadasPorDistanciaYLuegoAlfabeticamente;
    [Test] procedure SugerenciasSinRepetidosNiPropioTermino;
    [Test] procedure SugerenciasDescartanVaciosYRespetanElMaximo;
    [Test] procedure SinTerminoOSinMaximoNoHaySugerencias;
  end;

  /// <summary>Candidatos de la base de datos: símbolos y archivos con el mismo inicio que el término.</summary>
  [TestFixture]
  TTestsCandidatosSugerencia = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure SimboloCercanoEsCandidato;
    [Test] procedure NombreDeArchivoSinExtensionEsCandidato;
    [Test] procedure SinCoincidenciaDeDosLetrasNoHayCandidatos;
    [Test] procedure CaracteresDeLikeNoRompenLaConsulta;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Sugerencias,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

function Contiene(const ALista: TArray<string>; const ATexto: string): Boolean;
var
  LElemento: string;
begin
  Result := False;
  for LElemento in ALista do
    if SameText(LElemento, ATexto) then
      Exit(True);
end;

{ TTestsSugerenciasPuras }

procedure TTestsSugerenciasPuras.DistanciaCeroSiSonIguales;
begin
  Assert.AreEqual(0, DistanciaLevenshtein('CalcularImpuestoIVA', 'CalcularImpuestoIVA'));
end;

procedure TTestsSugerenciasPuras.DistanciaSinDistinguirMayusculas;
begin
  Assert.AreEqual(0, DistanciaLevenshtein('CLIENTE', 'cliente'), 'sin distinguir mayúsculas');
  Assert.AreEqual(1, DistanciaLevenshtein('Cliente', 'clientes'));
end;

procedure TTestsSugerenciasPuras.DistanciaDeClasicos;
begin
  Assert.AreEqual(3, DistanciaLevenshtein('kitten', 'sitting'));
  Assert.AreEqual(2, DistanciaLevenshtein('flaw', 'lawn'), 'borrar la f y añadir n al final');
end;

procedure TTestsSugerenciasPuras.DistanciaConVacios;
begin
  Assert.AreEqual(0, DistanciaLevenshtein('', ''));
  Assert.AreEqual(3, DistanciaLevenshtein('', 'abc'));
  Assert.AreEqual(3, DistanciaLevenshtein('abc', ''));
end;

procedure TTestsSugerenciasPuras.TransposicionCuestaDos;
begin
  // Levenshtein clásico: borrar y volver a insertar. No es Damerau.
  Assert.AreEqual(2, DistanciaLevenshtein('ab', 'ba'));
end;

procedure TTestsSugerenciasPuras.SustitucionDeUnaLetraCuestaUno;
begin
  // El caso de aceptación: CalcularImpuestoIBA sugiere CalcularImpuestoIVA.
  Assert.AreEqual(1, DistanciaLevenshtein('CalcularImpuestoIBA', 'CalcularImpuestoIVA'));
end;

procedure TTestsSugerenciasPuras.SugerenciasRespetanElLimiteDeDistancia;
var
  LSugerencias: TArray<string>;
begin
  LSugerencias := MejoresSugerencias('CalcularImpuestoIBA', ['CalcularImpuestoIVA', 'TotalConImpuestos'], 5);
  Assert.AreEqual(1, Integer(Length(LSugerencias)), 'TotalConImpuestos está demasiado lejos');
  Assert.AreEqual('CalcularImpuestoIVA', LSugerencias[0]);

  LSugerencias := MejoresSugerencias('casa', ['caso', 'cs', 'perro'], 5, 1);
  Assert.AreEqual(1, Integer(Length(LSugerencias)), 'con límite 1, «cs» (distancia 2) no entra');
  Assert.AreEqual('caso', LSugerencias[0]);
end;

procedure TTestsSugerenciasPuras.SugerenciasOrdenadasPorDistanciaYLuegoAlfabeticamente;
var
  LSugerencias: TArray<string>;
begin
  LSugerencias := MejoresSugerencias('casa', ['cs', 'pasa', 'cosa', 'casaa', 'caza', 'cas'], 10);
  Assert.AreEqual(6, Integer(Length(LSugerencias)));
  // Distancia 1: cas, casaa, caza, cosa, pasa (alfabético). Luego distancia 2: cs.
  Assert.AreEqual('cas', LSugerencias[0]);
  Assert.AreEqual('casaa', LSugerencias[1]);
  Assert.AreEqual('caza', LSugerencias[2]);
  Assert.AreEqual('cosa', LSugerencias[3]);
  Assert.AreEqual('pasa', LSugerencias[4]);
  Assert.AreEqual('cs', LSugerencias[5]);
end;

procedure TTestsSugerenciasPuras.SugerenciasSinRepetidosNiPropioTermino;
var
  LSugerencias: TArray<string>;
begin
  LSugerencias := MejoresSugerencias('casa', ['cas', 'CAS', 'cas', 'casa', 'CASA', 'caso'], 10);
  Assert.AreEqual(2, Integer(Length(LSugerencias)), 'un solo «cas» y «caso»; «casa» es el propio término');
  Assert.AreEqual('cas', LSugerencias[0]);
  Assert.AreEqual('caso', LSugerencias[1]);
end;

procedure TTestsSugerenciasPuras.SugerenciasDescartanVaciosYRespetanElMaximo;
var
  LSugerencias: TArray<string>;
begin
  LSugerencias := MejoresSugerencias('casa', ['', '   ', 'cas', 'caso', 'casaa', 'cosa'], 2);
  Assert.AreEqual(2, Integer(Length(LSugerencias)), 'máximo 2');
  // Distancia 1 y alfabético: cas, casaa, caso, cosa. Se quedan con las dos primeras.
  Assert.AreEqual('cas', LSugerencias[0]);
  Assert.AreEqual('casaa', LSugerencias[1]);
end;

procedure TTestsSugerenciasPuras.SinTerminoOSinMaximoNoHaySugerencias;
var
  LSugerencias: TArray<string>;
begin
  LSugerencias := MejoresSugerencias('', ['abc'], 3);
  Assert.AreEqual(0, Integer(Length(LSugerencias)), 'término vacío');
  LSugerencias := MejoresSugerencias('abc', ['abd'], 0);
  Assert.AreEqual(0, Integer(Length(LSugerencias)), 'máximo 0');
  LSugerencias := MejoresSugerencias('abc', nil, 3);
  Assert.AreEqual(0, Integer(Length(LSugerencias)), 'sin candidatos');
end;

{ TTestsCandidatosSugerencia }

procedure TTestsCandidatosSugerencia.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-sug-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  // El motor y el buscador usan la conexión compartida: la base de la prueba es esa.
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsCandidatosSugerencia.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsCandidatosSugerencia.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsCandidatosSugerencia.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte);
end;

procedure TTestsCandidatosSugerencia.Indexar(AId: Integer);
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

procedure TTestsCandidatosSugerencia.SimboloCercanoEsCandidato;
var
  LCandidatos, LSugerencias: TArray<string>;
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'facturas');
  Escribir(TPath.Combine(LRaiz, 'src\uFacturas.pas'),
    'unit uFacturas;' + sLineBreak + 'interface' + sLineBreak + 'type TFactura = class' + sLineBreak +
    '  function CalcularImpuestoIVA: Currency;' + sLineBreak + 'end;' + sLineBreak + 'implementation' + sLineBreak +
    'function TFactura.CalcularImpuestoIVA: Currency;' + sLineBreak + 'begin Result := 0; end;' + sLineBreak +
    'end.');
  Indexar(Crear('facturas', LRaiz));

  LCandidatos := TBuscador.CandidatosSugerencia('CalcularImpuestoIBA');
  Assert.IsTrue(Contiene(LCandidatos, 'CalcularImpuestoIVA'), 'el símbolo con el mismo prefijo es candidato');

  LSugerencias := MejoresSugerencias('CalcularImpuestoIBA', LCandidatos, 3);
  Assert.IsTrue(Length(LSugerencias) >= 1, 'hay al menos una sugerencia');
  Assert.AreEqual('CalcularImpuestoIVA', LSugerencias[0]);
end;

procedure TTestsCandidatosSugerencia.NombreDeArchivoSinExtensionEsCandidato;
var
  LCandidatos: TArray<string>;
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'archivos');
  Escribir(TPath.Combine(LRaiz, 'conexion.pas'), 'unit conexion; interface implementation end.');
  Indexar(Crear('archivos', LRaiz));

  LCandidatos := TBuscador.CandidatosSugerencia('conexon');
  Assert.IsTrue(Contiene(LCandidatos, 'conexion'), 'el nombre sin extensión');
  Assert.IsFalse(Contiene(LCandidatos, 'conexion.pas'), 'no con la extensión');
end;

procedure TTestsCandidatosSugerencia.SinCoincidenciaDeDosLetrasNoHayCandidatos;
var
  LCandidatos: TArray<string>;
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'vacio');
  Escribir(TPath.Combine(LRaiz, 'src\uFacturas.pas'), 'unit uFacturas; interface implementation end.');
  Indexar(Crear('vacio', LRaiz));

  LCandidatos := TBuscador.CandidatosSugerencia('zzqq');
  Assert.AreEqual(0, Integer(Length(LCandidatos)), 'ningún nombre empieza por «zz»');
  LCandidatos := TBuscador.CandidatosSugerencia('');
  Assert.AreEqual(0, Integer(Length(LCandidatos)), 'término vacío');
end;

procedure TTestsCandidatosSugerencia.CaracteresDeLikeNoRompenLaConsulta;
var
  LCandidatos: TArray<string>;
begin
  // % y _ son comodines de LIKE: deben tratarse como texto normal.
  LCandidatos := TBuscador.CandidatosSugerencia('%_');
  Assert.AreEqual(0, Integer(Length(LCandidatos)));
  LCandidatos := TBuscador.CandidatosSugerencia('''"');
  Assert.AreEqual(0, Integer(Length(LCandidatos)));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsSugerenciasPuras);
  TDUnitX.RegisterTestFixture(TTestsCandidatosSugerencia);

end.
