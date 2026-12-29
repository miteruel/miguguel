// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Llamadas;

// La página /llamadas: cada rutina sabe en qué unidad vive (TSecuencia.UnidadDe), para que el enlace de un nodo abra la rutina
// en su unidad. Contra dos unidades Pascal de verdad, indexadas.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsLlamadas = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure UnaRutinaConClaseSabeSuUnidad;
    [Test] procedure UnaRutinaSinClaseSabeSuUnidad;
    [Test] procedure UnaClaseQueNoEsLaDeLaRutinaNoEncuentraNada;
    [Test] procedure UnNombreQueNoExisteNoEncuentraNada;
    [Test] procedure LasRutinasDeLaUnidadSalenConSuClase;
  end;

  [TestFixture]
  TTestsArbolPlegado = class
  strict private
    FCarpeta: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SinPlegarSeVenTodasLasLlamadas;
    [Test] procedure PlegarUnaRamaQuitaSusLlamadasYLaMarcaParaExpandir;
    [Test] procedure PlegarLaRaizDejaSoloLaRaizYSeDibuja;
    [Test] procedure PlegarUnaRutinaSinLlamadasNoLaMarcaParaExpandir;
    [Test] procedure LasEtiquetasPlegadasNoDistinguenMayusculas;
    [Test] procedure LosLlamadoresVanHaciaAtras;
    [Test] procedure LaRaizSinLlamadoresNoTieneAristasALaIzquierda;
    [Test] procedure ElValorSumaLasLlamadasYUnaHojaVale1;
    [Test] procedure ElValorSoloCuentaHastaSuProfundidad;
    [Test] procedure LaRecursionNoSumaNada;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Secuencia,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Nl = sLineBreak;

procedure TTestsLlamadas.Preparar;
var
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-llamadas-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'codigo');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  // uZombis: la clase TZombis con el metodo Lista y una rutina sin clase. uConfig: otra rutina sin clase, Activo.
  TFile.WriteAllText(TPath.Combine(FRaiz, 'uZombis.pas'), 'unit uZombis;' + Nl + 'interface' + Nl + 'type' + Nl +
    '  TZombis = class' + Nl + '  public' + Nl + '    procedure Lista;' + Nl + '  end;' + Nl + 'implementation' + Nl +
    'procedure TZombis.Lista;' + Nl + 'begin' + Nl + 'end;' + Nl + 'end.' + Nl, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FRaiz, 'uConfig.pas'), 'unit uConfig;' + Nl + 'interface' + Nl +
    'function Activo: Boolean;' + Nl + 'implementation' + Nl + 'function Activo: Boolean;' + Nl + 'begin' + Nl +
    '  Result := True;' + Nl + 'end;' + Nl + 'end.' + Nl, TEncoding.UTF8);
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'llamadas', FRaiz, ['pas'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajo));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsLlamadas.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsLlamadas.UnaRutinaConClaseSabeSuUnidad;
begin
  Assert.AreEqual('uZombis', TSecuencia.UnidadDe(FTrabajo, 'TZombis.Lista'), 'la unidad que define la clase');
  Assert.AreEqual('uzombis', LowerCase(TSecuencia.UnidadDe(FTrabajo, 'tzombis.lista')), 'sin distinguir mayusculas');
end;

procedure TTestsLlamadas.UnaRutinaSinClaseSabeSuUnidad;
begin
  Assert.AreEqual('uConfig', TSecuencia.UnidadDe(FTrabajo, 'Activo'));
end;

procedure TTestsLlamadas.UnaClaseQueNoEsLaDeLaRutinaNoEncuentraNada;
begin
  // Activo existe, pero sin clase: TZombis.Activo no es una rutina de este trabajo.
  Assert.AreEqual('', TSecuencia.UnidadDe(FTrabajo, 'TZombis.Activo'));
end;

procedure TTestsLlamadas.UnNombreQueNoExisteNoEncuentraNada;
begin
  Assert.AreEqual('', TSecuencia.UnidadDe(FTrabajo, 'NoExiste'));
  Assert.AreEqual('', TSecuencia.UnidadDe(FTrabajo, ''));
end;

procedure TTestsLlamadas.LasRutinasDeLaUnidadSalenConSuClase;
var
  LRutinas: TArray<string>;
begin
  LRutinas := TSecuencia.Rutinas(FTrabajo, 'uZombis');
  Assert.AreEqual(1, Integer(Length(LRutinas)));
  Assert.AreEqual('TZombis.Lista', LRutinas[0]);
  LRutinas := TSecuencia.Rutinas(FTrabajo, 'uConfig');
  Assert.AreEqual('Activo', LRutinas[0], 'sin clase, sin punto');
end;

{ TTestsArbolPlegado }

procedure TTestsArbolPlegado.Preparar;
var
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-plegado-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  // TCadena.Raiz llama a Medio, y Medio llama a Hoja: una cadena de tres niveles.
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'uCadena.pas'), 'unit uCadena;' + Nl + 'interface' + Nl + 'type' + Nl +
    '  TCadena = class' + Nl + '  public' + Nl + '    procedure Raiz;' + Nl + '  end;' + Nl + 'procedure Medio;' + Nl +
    'procedure Hoja;' + Nl + 'implementation' + Nl + 'procedure TCadena.Raiz;' + Nl + 'begin' + Nl + '  Medio;' + Nl +
    'end;' + Nl + 'procedure Medio;' + Nl + 'begin' + Nl + '  Hoja;' + Nl + 'end;' + Nl + 'procedure Hoja;' + Nl + 'begin' +
    Nl + '  Result := 0;' + Nl + 'end;' + Nl + 'end.' + Nl, TEncoding.UTF8);
  // Ciclo1 y Ciclo2 se llaman entre sí: la recursión no debe sumar.
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'uCiclo.pas'), 'unit uCiclo;' + Nl + 'interface' + Nl + 'procedure Ciclo1;' + Nl +
    'procedure Ciclo2;' + Nl + 'implementation' + Nl + 'procedure Ciclo1;' + Nl + 'begin' + Nl + '  Ciclo2;' + Nl + 'end;' + Nl +
    'procedure Ciclo2;' + Nl + 'begin' + Nl + '  Ciclo1;' + Nl + 'end;' + Nl + 'end.' + Nl, TEncoding.UTF8);
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'cadena', FCarpeta, ['pas'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajo));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsArbolPlegado.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsArbolPlegado.SinPlegarSeVenTodasLasLlamadas;
var
  LExpandibles: TArray<string>;
  LAristas: TArray<TArista>;
begin
  LAristas := TSecuencia.ArbolPlegado(FTrabajo, 'TCadena.Raiz', 3, nil, LExpandibles);
  Assert.AreEqual(2, Integer(Length(LAristas)), 'Raiz -> Medio y Medio -> Hoja');
  Assert.AreEqual('TCadena.Raiz', LAristas[0].Desde);
  Assert.AreEqual('Medio', LAristas[0].Hacia);
  Assert.AreEqual(0, Integer(Length(LExpandibles)), 'nada plegado, nada que expandir');
end;

procedure TTestsArbolPlegado.PlegarUnaRamaQuitaSusLlamadasYLaMarcaParaExpandir;
var
  LExpandibles: TArray<string>;
  LAristas: TArray<TArista>;
begin
  LAristas := TSecuencia.ArbolPlegado(FTrabajo, 'TCadena.Raiz', 3, ['Medio'], LExpandibles);
  Assert.AreEqual(1, Integer(Length(LAristas)), 'Medio se ve, pero Hoja no');
  Assert.AreEqual('Medio', LAristas[0].Hacia);
  Assert.AreEqual(1, Integer(Length(LExpandibles)));
  Assert.AreEqual('Medio', LExpandibles[0], 'tiene llamadas, así que se ofrece expandirla');
end;

procedure TTestsArbolPlegado.PlegarLaRaizDejaSoloLaRaizYSeDibuja;
var
  LExpandibles: TArray<string>;
  LAristas: TArray<TArista>;
begin
  LAristas := TSecuencia.ArbolPlegado(FTrabajo, 'TCadena.Raiz', 3, ['TCadena.Raiz'], LExpandibles);
  Assert.AreEqual(0, Integer(Length(LAristas)), 'sin llamadas que dibujar');
  Assert.AreEqual(1, Integer(Length(LExpandibles)));
  Assert.AreEqual('TCadena.Raiz', LExpandibles[0], 'la raiz plegada se puede expandir');
end;

procedure TTestsArbolPlegado.PlegarUnaRutinaSinLlamadasNoLaMarcaParaExpandir;
var
  LExpandibles: TArray<string>;
  LAristas: TArray<TArista>;
begin
  LAristas := TSecuencia.ArbolPlegado(FTrabajo, 'TCadena.Raiz', 3, ['Hoja'], LExpandibles);
  Assert.AreEqual(2, Integer(Length(LAristas)), 'Hoja no tiene llamadas: plegarla no quita nada');
  Assert.AreEqual(0, Integer(Length(LExpandibles)), 'y no ofrece expandir');
end;

procedure TTestsArbolPlegado.LasEtiquetasPlegadasNoDistinguenMayusculas;
var
  LExpandibles: TArray<string>;
  LAristas: TArray<TArista>;
begin
  LAristas := TSecuencia.ArbolPlegado(FTrabajo, 'TCadena.Raiz', 3, ['mEdIo'], LExpandibles);
  Assert.AreEqual(1, Integer(Length(LAristas)));
end;

procedure TTestsArbolPlegado.LosLlamadoresVanHaciaAtras;
var
  LLlamadores: TArray<TArista>;
begin
  // Hoja la llama Medio, y a Medio la llama TCadena.Raiz. Cada arista va de quien llama a quien es llamado.
  LLlamadores := TSecuencia.Llamadores(FTrabajo, 'Hoja', 3);
  Assert.AreEqual(2, Integer(Length(LLlamadores)));
  Assert.AreEqual('Medio', LLlamadores[0].Desde);
  Assert.AreEqual('Hoja', LLlamadores[0].Hacia);
  Assert.AreEqual('TCadena.Raiz', LLlamadores[1].Desde);
  Assert.AreEqual('Medio', LLlamadores[1].Hacia);
end;

procedure TTestsArbolPlegado.LaRaizSinLlamadoresNoTieneAristasALaIzquierda;
begin
  Assert.AreEqual(0, Integer(Length(TSecuencia.Llamadores(FTrabajo, 'TCadena.Raiz', 3))), 'nadie llama a la raíz');
end;

procedure TTestsArbolPlegado.ElValorSumaLasLlamadasYUnaHojaVale1;
var
  LValores: TArray<Int64>;
begin
  // Hoja (nivel 2) no tiene llamadas: 1. Medio (nivel 1): 1 + Hoja = 2. TCadena.Raiz (nivel 0): 1 + Medio = 3.
  LValores := TSecuencia.Valores(FTrabajo, 'TCadena.Raiz', ['Hoja', 'Medio', 'TCadena.Raiz'], 3);
  Assert.AreEqual(Int64(1), LValores[0], 'hoja');
  Assert.AreEqual(Int64(2), LValores[1], 'medio');
  Assert.AreEqual(Int64(3), LValores[2], 'raiz');
end;

procedure TTestsArbolPlegado.ElValorSoloCuentaHastaSuProfundidad;
var
  LValores: TArray<Int64>;
begin
  // Con 1 nivel, la raíz cuenta a Medio pero no a Hoja: 1 + 1 = 2.
  LValores := TSecuencia.Valores(FTrabajo, 'TCadena.Raiz', ['TCadena.Raiz'], 1);
  Assert.AreEqual(Int64(2), LValores[0]);
end;

procedure TTestsArbolPlegado.LaRecursionNoSumaNada;
var
  LValores: TArray<Int64>;
begin
  // Ciclo1 llama a Ciclo2, que llama a Ciclo1: la vuelta se ignora. Ciclo1 = 1 + Ciclo2 (1) = 2.
  LValores := TSecuencia.Valores(FTrabajo, 'Ciclo1', ['Ciclo1'], 8);
  Assert.AreEqual(Int64(2), LValores[0]);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsLlamadas);
  TDUnitX.RegisterTestFixture(TTestsArbolPlegado);

end.
