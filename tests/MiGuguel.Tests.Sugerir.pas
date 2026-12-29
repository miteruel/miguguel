// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Sugerir;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsLimiteSuperiorSugerir = class
  public
    [Test] procedure SumaUnoAlUltimoCaracter;
    [Test] procedure CaracteresDeLikeSonLiteralesEnRango;
    [Test] procedure AcentosSeIncrementanComoCodigos;
    [Test] procedure CaracteresFFFFSeSaltanYSeIncrementaElAnterior;
    [Test] procedure SoloFFFFNoTieneLimiteSuperior;
  end;

  [TestFixture]
  TTestsSugerirSimbolos = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
    function PrimerArchivo: Integer;
    procedure InsertarSimbolo(AArchivoId: Integer; const ANombre, ATipo: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure SugiereUnSimboloDeUnArchivoIndexado;
    [Test] procedure NombreRepetidoEnDosArchivosSaleUnaVez;
    [Test] procedure SinMasDeDiezSugerencias;
    [Test] procedure PrefijoDeMenosDeDosCaracteresNoSugiere;
    [Test] procedure FiltroPorRaizLimitaLasSugerencias;
    [Test] procedure CaracteresDeLikeSonLiteralesEnElPrefijo;
    [Test] procedure AcentosYMayusculasSeComparanSinDistinguir;
    [Test] procedure SinUsosOrdenaAlfabeticamente;
    [Test] procedure LosUsosAdelantanAUnNombreAlfabeticamentePosterior;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Sugerir,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

{ TTestsLimiteSuperiorSugerir }

procedure TTestsLimiteSuperiorSugerir.SumaUnoAlUltimoCaracter;
begin
  Assert.AreEqual('cb', TSugerirSimbolos.LimiteSuperior('ca'));
  Assert.AreEqual('tfacturb', TSugerirSimbolos.LimiteSuperior('tfactura'));
end;

procedure TTestsLimiteSuperiorSugerir.CaracteresDeLikeSonLiteralesEnRango;
begin
  // '_' y '%' no son comodines en el rango: solo cuentan como su código.
  Assert.AreEqual('c`', TSugerirSimbolos.LimiteSuperior('c_'));
  Assert.AreEqual('&', TSugerirSimbolos.LimiteSuperior('%'));
end;

procedure TTestsLimiteSuperiorSugerir.AcentosSeIncrementanComoCodigos;
begin
  // ñ (U+00F1) pasa a ò (U+00F2); é (U+00E9) pasa a ê (U+00EA).
  Assert.AreEqual('a' + #$00F2, TSugerirSimbolos.LimiteSuperior('a' + #$00F1));
  Assert.AreEqual(#$00EA, TSugerirSimbolos.LimiteSuperior(#$00E9));
end;

procedure TTestsLimiteSuperiorSugerir.CaracteresFFFFSeSaltanYSeIncrementaElAnterior;
begin
  Assert.AreEqual('b', TSugerirSimbolos.LimiteSuperior('a' + #$FFFF));
  Assert.AreEqual('c', TSugerirSimbolos.LimiteSuperior('b' + #$FFFF + #$FFFF));
end;

procedure TTestsLimiteSuperiorSugerir.SoloFFFFNoTieneLimiteSuperior;
begin
  Assert.AreEqual('', TSugerirSimbolos.LimiteSuperior(#$FFFF + #$FFFF));
end;

{ TTestsSugerirSimbolos }

procedure TTestsSugerirSimbolos.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-sug-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsSugerirSimbolos.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsSugerirSimbolos.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsSugerirSimbolos.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte);
end;

procedure TTestsSugerirSimbolos.Indexar(AId: Integer);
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

function TTestsSugerirSimbolos.PrimerArchivo: Integer;
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := FConexion;
      LConsulta.Open('SELECT id FROM archivos ORDER BY id LIMIT 1');
      Result := LConsulta.Fields[0].AsInteger;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

procedure TTestsSugerirSimbolos.InsertarSimbolo(AArchivoId: Integer; const ANombre, ATipo: string);
begin
  TFabricaConexiones.Bloquear;
  try
    FConexion.ExecSQL(
      'INSERT INTO simbolos (archivo_id, nombre, nombre_minusculas, tipo, linea_inicio, linea_fin) VALUES (?, ?, ?, ?, 1, 1)',
      [AArchivoId, ANombre, LowerCase(ANombre), ATipo]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

const
  FuenteFacturas =
    'unit facturas;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TFactura = class' + sLineBreak + '    function CalcularImpuestoIVA: Currency;' + sLineBreak +
    '  end;' + sLineBreak + 'implementation' + sLineBreak +
    'function TFactura.CalcularImpuestoIVA: Currency;' + sLineBreak + 'begin' + sLineBreak +
    '  Result := 0;' + sLineBreak + 'end;' + sLineBreak + 'end.';

procedure TTestsSugerirSimbolos.SugiereUnSimboloDeUnArchivoIndexado;
var
  LSugerencias: TArray<TSugerenciaSimbolo>;
begin
  Escribir(TPath.Combine(FRaiz, 'fac\facturas.pas'), FuenteFacturas);
  Indexar(Crear('fac', TPath.Combine(FRaiz, 'fac')));

  LSugerencias := TSugerirSimbolos.Sugerir('Calc', '');
  Assert.AreEqual(1, Integer(Length(LSugerencias)), 'una sola sugerencia');
  Assert.AreEqual('CalcularImpuestoIVA', LSugerencias[0].Nombre);
  Assert.AreEqual('function', LSugerencias[0].Tipo, 'el tipo sale tal cual de simbolos');
end;

procedure TTestsSugerirSimbolos.NombreRepetidoEnDosArchivosSaleUnaVez;
var
  LSugerencias: TArray<TSugerenciaSimbolo>;
begin
  Escribir(TPath.Combine(FRaiz, 'rep\uno.pas'), 'unit uno;' + sLineBreak + 'interface' + sLineBreak +
    'type TRepetida = class end;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'rep\dos.pas'), 'unit dos;' + sLineBreak + 'interface' + sLineBreak +
    'type TRepetida = class end;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Indexar(Crear('rep', TPath.Combine(FRaiz, 'rep'))); // Un solo trabajo, dos archivos con el mismo nombre.

  LSugerencias := TSugerirSimbolos.Sugerir('TRepe', '');
  Assert.AreEqual(1, Integer(Length(LSugerencias)), 'sin repetidos');
  Assert.AreEqual('TRepetida', LSugerencias[0].Nombre);
end;

procedure TTestsSugerirSimbolos.SinMasDeDiezSugerencias;
var
  LId, I: Integer;
  LSugerencias: TArray<TSugerenciaSimbolo>;
begin
  Escribir(TPath.Combine(FRaiz, 'muchos\base.pas'), 'unit base;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  LId := Crear('muchos', TPath.Combine(FRaiz, 'muchos'));
  Indexar(LId);
  for I := 0 to 14 do
    InsertarSimbolo(PrimerArchivo, Format('Dato%.2d', [I]), 'function');

  LSugerencias := TSugerirSimbolos.Sugerir('da', '');
  Assert.AreEqual(TSugerirSimbolos.MaxSugerencias, Integer(Length(LSugerencias)), 'como máximo diez');
end;

procedure TTestsSugerirSimbolos.PrefijoDeMenosDeDosCaracteresNoSugiere;
begin
  Escribir(TPath.Combine(FRaiz, 'corto\facturas.pas'), FuenteFacturas);
  Indexar(Crear('corto', TPath.Combine(FRaiz, 'corto')));

  Assert.AreEqual(0, Integer(Length(TSugerirSimbolos.Sugerir('C', ''))), 'una letra');
  Assert.AreEqual(0, Integer(Length(TSugerirSimbolos.Sugerir('', ''))), 'vacío');
  Assert.AreEqual(0, Integer(Length(TSugerirSimbolos.Sugerir('  ', ''))), 'solo espacios');
end;

procedure TTestsSugerirSimbolos.FiltroPorRaizLimitaLasSugerencias;
var
  LSugerencias: TArray<TSugerenciaSimbolo>;
begin
  Escribir(TPath.Combine(FRaiz, 'ra\uno.pas'), 'unit uno;' + sLineBreak + 'interface' + sLineBreak +
    'type TRaizUno = class end;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'rb\dos.pas'), 'unit dos;' + sLineBreak + 'interface' + sLineBreak +
    'type TRaizDos = class end;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Indexar(Crear('ra', TPath.Combine(FRaiz, 'ra')));
  Indexar(Crear('rb', TPath.Combine(FRaiz, 'rb')));

  Assert.AreEqual(2, Integer(Length(TSugerirSimbolos.Sugerir('TRaiz', ''))), 'sin raíz, las dos');

  LSugerencias := TSugerirSimbolos.Sugerir('TRaiz', 'rb');
  Assert.AreEqual(1, Integer(Length(LSugerencias)), 'solo la raíz pedida');
  Assert.AreEqual('TRaizDos', LSugerencias[0].Nombre);

  // El nombre de la raíz no distingue mayúsculas.
  Assert.AreEqual(1, Integer(Length(TSugerirSimbolos.Sugerir('TRaiz', 'RA'))));
end;

procedure TTestsSugerirSimbolos.CaracteresDeLikeSonLiteralesEnElPrefijo;
var
  LSugerencias: TArray<TSugerenciaSimbolo>;
begin
  Escribir(TPath.Combine(FRaiz, 'like\facturas.pas'), FuenteFacturas);
  Indexar(Crear('like', TPath.Combine(FRaiz, 'like')));
  InsertarSimbolo(PrimerArchivo, 'c_total', 'function');
  InsertarSimbolo(PrimerArchivo, 'cxtotal', 'function');
  InsertarSimbolo(PrimerArchivo, 'a%b', 'const');
  InsertarSimbolo(PrimerArchivo, 'azb', 'const');

  // Con LIKE, '_' sería cualquier carácter y saldrían cxtotal y c_total; con rango solo c_total.
  LSugerencias := TSugerirSimbolos.Sugerir('c_', '');
  Assert.AreEqual(1, Integer(Length(LSugerencias)), 'el guion bajo es literal');
  Assert.AreEqual('c_total', LSugerencias[0].Nombre);

  // Con LIKE, '%' serviría de comodín; aquí solo empieza por «a%».
  LSugerencias := TSugerirSimbolos.Sugerir('a%', '');
  Assert.AreEqual(1, Integer(Length(LSugerencias)), 'el porcentaje es literal');
  Assert.AreEqual('a%b', LSugerencias[0].Nombre);
end;

procedure TTestsSugerirSimbolos.AcentosYMayusculasSeComparanSinDistinguir;
var
  LSugerencias: TArray<TSugerenciaSimbolo>;
begin
  Escribir(TPath.Combine(FRaiz, 'acento\facturas.pas'), FuenteFacturas);
  Indexar(Crear('acento', TPath.Combine(FRaiz, 'acento')));
  // La clave nombre_minusculas se calcula con LowerCase, como en el indexador: los acentos en minúscula
  // se comparan tal cual. Las mayúsculas ASCII del prefijo se pliegan igual que en la clave.
  InsertarSimbolo(PrimerArchivo, #$00F1 + 'andu', 'clase'); // ñandu
  InsertarSimbolo(PrimerArchivo, 'Nandu', 'clase');

  LSugerencias := TSugerirSimbolos.Sugerir(#$00F1 + 'an', '');
  Assert.AreEqual(1, Integer(Length(LSugerencias)), 'ñ encuentra ñandu y no Nandu');
  Assert.AreEqual(#$00F1 + 'andu', LSugerencias[0].Nombre);

  // Las mayúsculas del prefijo también valen. Se busca «TFAC» para el nombre TFactura.
  LSugerencias := TSugerirSimbolos.Sugerir('TFAC', '');
  Assert.AreEqual('TFactura', LSugerencias[0].Nombre);
end;

procedure TTestsSugerirSimbolos.SinUsosOrdenaAlfabeticamente;
var
  LSugerencias: TArray<TSugerenciaSimbolo>;
begin
  Escribir(TPath.Combine(FRaiz, 'orden\base.pas'), 'unit base;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  Indexar(Crear('orden', TPath.Combine(FRaiz, 'orden')));
  InsertarSimbolo(PrimerArchivo, 'Bravo3', 'function');
  InsertarSimbolo(PrimerArchivo, 'Bravo1', 'function');
  InsertarSimbolo(PrimerArchivo, 'Bravo2', 'function');

  LSugerencias := TSugerirSimbolos.Sugerir('Bra', '');
  Assert.AreEqual(3, Integer(Length(LSugerencias)));
  Assert.AreEqual('Bravo1', LSugerencias[0].Nombre);
  Assert.AreEqual('Bravo2', LSugerencias[1].Nombre);
  Assert.AreEqual('Bravo3', LSugerencias[2].Nombre);
end;

procedure TTestsSugerirSimbolos.LosUsosAdelantanAUnNombreAlfabeticamentePosterior;
var
  LSugerencias: TArray<TSugerenciaSimbolo>;
begin
  // TAlfaB va después alfabéticamente, pero se usa en varias líneas de otro archivo.
  Escribir(TPath.Combine(FRaiz, 'usos\uno.pas'), 'unit uno;' + sLineBreak + 'interface' + sLineBreak +
    'type' + sLineBreak + '  TAlfaA = class end;' + sLineBreak + '  TAlfaB = class end;' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'usos\dos.pas'), 'unit dos;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'procedure P;' + sLineBreak + 'var X, Y, Z: TAlfaB;' + sLineBreak +
    'begin' + sLineBreak + '  X := TAlfaB.Create;' + sLineBreak + '  Y := TAlfaB.Create;' + sLineBreak +
    '  Z := TAlfaB.Create;' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Indexar(Crear('usos', TPath.Combine(FRaiz, 'usos')));

  LSugerencias := TSugerirSimbolos.Sugerir('TAlfa', '');
  Assert.AreEqual(2, Integer(Length(LSugerencias)));
  Assert.AreEqual('TAlfaB', LSugerencias[0].Nombre, 'el más usado primero');
  Assert.AreEqual('TAlfaA', LSugerencias[1].Nombre);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsLimiteSuperiorSugerir);
  TDUnitX.RegisterTestFixture(TTestsSugerirSimbolos);

end.
