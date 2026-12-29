// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Red;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsRed = class
  strict private
    FCarpeta: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    function Indexar(const ANombre, AContenido: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure MismaInterfazMismoHash;
    [Test] procedure InterfazDistintaOtroHash;
    [Test] procedure CopiaIdenticaTieneElMismoHashDeArchivo;
    [Test] procedure PruebasGuardanYDevuelvenFallos;
    [Test] procedure UnTrabajoInexistenteNoGuardaFallos;
    [Test] procedure EventosSoloDeTrabajosVisiblesYConCursor;
    [Test] procedure ReclamosRecientesConSesionYMinutos;
    [Test] procedure AvisosSinDuplicarYSeMarcanLeidos;
    [Test] procedure CompactarDejaSinEspacioLibre;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  MiGuguel.Datos.Mantenimiento,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Red,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.Coordinacion,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

function HashInterfaz(AResultado: TJSONArray; const AUnidad: string): string;
var
  LValor: TJSONValue;
begin
  Result := '';
  for LValor in AResultado do
    if SameText((LValor as TJSONObject).GetValue('unidad').Value, AUnidad) then
      Exit((LValor as TJSONObject).GetValue('hash_interfaz').Value);
end;

function HashArchivo(AResultado: TJSONArray; const AUnidad: string): string;
var
  LValor: TJSONValue;
begin
  Result := '';
  for LValor in AResultado do
    if SameText((LValor as TJSONObject).GetValue('unidad').Value, AUnidad) then
      Exit((LValor as TJSONObject).GetValue('hash_archivo').Value);
end;

procedure TTestsRed.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-red-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsRed.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsRed.Indexar(const ANombre, AContenido: string): Integer;
var
  LRaiz: string;
  LMotor: TMotorIndexador;
begin
  LRaiz := TPath.Combine(FCarpeta, ANombre);
  TDirectory.CreateDirectory(LRaiz);
  TFile.WriteAllText(TPath.Combine(LRaiz, 'pieza.pas'), AContenido, TEncoding.UTF8);
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, LRaiz, ['pas'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, Result));
  finally
    LMotor.Free;
  end;
end;

const
  FuenteA = 'unit pieza;' + sLineBreak + 'interface' + sLineBreak + 'function Hola: string;' + sLineBreak +
    'implementation' + sLineBreak + 'function Hola: string;' + sLineBreak + 'begin' + sLineBreak +
    '  Result := ''a'';' + sLineBreak + 'end;' + sLineBreak + 'end.';

  // Misma interfaz que FuenteA, con código distinto en la implementación.
  FuenteB = 'unit pieza;' + sLineBreak + 'interface' + sLineBreak + 'function Hola: string;' + sLineBreak +
    'implementation' + sLineBreak + 'function Hola: string;' + sLineBreak + 'begin' + sLineBreak +
    '  Result := ''b'';' + sLineBreak + 'end;' + sLineBreak + 'end.';

  // Interfaz distinta: un parámetro más.
  FuenteC = 'unit pieza;' + sLineBreak + 'interface' + sLineBreak + 'function Hola(A: Integer): string;' + sLineBreak +
    'implementation' + sLineBreak + 'function Hola(A: Integer): string;' + sLineBreak + 'begin' + sLineBreak +
    '  Result := ''c'';' + sLineBreak + 'end;' + sLineBreak + 'end.';

procedure TTestsRed.MismaInterfazMismoHash;
var
  LUno, LDos: TJSONArray;
begin
  Indexar('uno', FuenteA);
  Indexar('dos', FuenteB);
  LUno := TRedUnidades.Lista('uno');
  LDos := TRedUnidades.Lista('dos');
  try
    Assert.AreEqual(1, LUno.Count);
    Assert.IsTrue(HashInterfaz(LUno, 'pieza') <> '', 'la interfaz tiene hash');
    Assert.AreEqual(HashInterfaz(LUno, 'pieza'), HashInterfaz(LDos, 'pieza'), 'misma interfaz, mismo hash');
  finally
    LUno.Free;
    LDos.Free;
  end;
end;

procedure TTestsRed.InterfazDistintaOtroHash;
var
  LUno, LTres: TJSONArray;
begin
  Indexar('uno', FuenteA);
  Indexar('tres', FuenteC);
  LUno := TRedUnidades.Lista('uno');
  LTres := TRedUnidades.Lista('tres');
  try
    Assert.AreNotEqual(HashInterfaz(LUno, 'pieza'), HashInterfaz(LTres, 'pieza'), 'interfaz distinta, hash distinto');
  finally
    LUno.Free;
    LTres.Free;
  end;
end;

procedure TTestsRed.CopiaIdenticaTieneElMismoHashDeArchivo;
var
  LUno, LDos: TJSONArray;
begin
  Indexar('uno', FuenteA);
  Indexar('dos', FuenteA);
  LUno := TRedUnidades.Lista('uno');
  LDos := TRedUnidades.Lista('dos');
  try
    Assert.IsTrue(HashArchivo(LUno, 'pieza') <> '', 'el archivo tiene hash');
    Assert.AreEqual(HashArchivo(LUno, 'pieza'), HashArchivo(LDos, 'pieza'));
  finally
    LUno.Free;
    LDos.Free;
  end;
end;

procedure TTestsRed.PruebasGuardanYDevuelvenFallos;
var
  LFallos: TArray<string>;
begin
  Indexar('uno', FuenteA);
  Assert.AreEqual(2, TRedPruebas.Reemplazar('uno', ['TTests.B', 'TTests.A']));
  LFallos := TRedPruebas.Fallos('uno');
  Assert.AreEqual(2, Integer(Length(LFallos)));
  Assert.AreEqual('TTests.A', LFallos[0], 'ordenados');
  // Reemplazar sustituye: lo anterior se borra.
  Assert.AreEqual(1, TRedPruebas.Reemplazar('uno', ['TTests.C']));
  Assert.AreEqual(1, Integer(Length(TRedPruebas.Fallos('uno'))));
end;

procedure TTestsRed.UnTrabajoInexistenteNoGuardaFallos;
begin
  Assert.AreEqual(-1, TRedPruebas.Reemplazar('no-existe', ['TTests.A']));
  Assert.AreEqual(0, Integer(Length(TRedPruebas.Fallos('no-existe'))));
end;

procedure TTestsRed.EventosSoloDeTrabajosVisiblesYConCursor;
var
  LId: Integer;
  LEventos: TJSONArray;
begin
  LId := Indexar('uno', FuenteA);
  TRedEventos.RegistrarTrabajo(LId);
  LEventos := TRedEventos.Desde(0);
  try
    Assert.AreEqual(1, LEventos.Count, 'un trabajo visible termina: un aviso');
    Assert.AreEqual('uno', (LEventos.Items[0] as TJSONObject).GetValue('trabajo').Value);
  finally
    LEventos.Free;
  end;
  LEventos := TRedEventos.Desde(0);
  try
    TRedEventos.GuardarCursor('casa-a', (LEventos.Items[0] as TJSONObject).GetValue('id').Value.ToInteger);
  finally
    LEventos.Free;
  end;
  LEventos := TRedEventos.Desde(TRedEventos.Cursor('casa-a'));
  try
    Assert.AreEqual(0, LEventos.Count, 'el cursor ya no devuelve el aviso');
  finally
    LEventos.Free;
  end;
  Assert.AreEqual(0, TRedEventos.Cursor('nadie'), 'una pareja sin cursor empieza en 0');
end;

procedure TTestsRed.AvisosSinDuplicarYSeMarcanLeidos;
var
  LAvisos: TJSONArray;
begin
  TRedAvisos.Recibir('casa-b', 'uno', 'terminado', '2026-10-22 10:00:00');
  TRedAvisos.Recibir('casa-b', 'uno', 'terminado', '2026-10-22 10:00:00');
  TRedAvisos.Recibir('casa-b', 'dos', 'interrumpido', '2026-10-22 10:05:00');
  LAvisos := TRedAvisos.Pendientes;
  try
    Assert.AreEqual(2, LAvisos.Count, 'el mismo aviso llegado dos veces cuenta una vez');
    Assert.AreEqual('dos', (LAvisos.Items[1] as TJSONObject).GetValue('trabajo').Value);
  finally
    LAvisos.Free;
  end;
  LAvisos := TRedAvisos.Pendientes;
  try
    Assert.AreEqual(0, LAvisos.Count, 'al mostrarse quedan leídos');
  finally
    LAvisos.Free;
  end;
end;

procedure TTestsRed.CompactarDejaSinEspacioLibre;
begin
  Assert.IsTrue(TMantenimientoBase.EspacioRecuperable >= 0, 'nunca negativo');
  TMantenimientoBase.Compactar;
  Assert.AreEqual(Int64(0), TMantenimientoBase.EspacioRecuperable, 'VACUUM reconstruye la base sin páginas libres');
end;

procedure TTestsRed.ReclamosRecientesConSesionYMinutos;
var
  LReclamos: TJSONArray;
begin
  TCoordinacion.Reclamar('sesion-prueba', 'E:\proyecto\src\Unidad.pas');
  LReclamos := TRedReclamos.Lista;
  try
    Assert.IsTrue(LReclamos.Count >= 1);
    Assert.AreEqual('sesion-prueba', (LReclamos.Items[0] as TJSONObject).GetValue('sesion').Value);
  finally
    LReclamos.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRed);

end.
