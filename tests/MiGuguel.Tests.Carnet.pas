// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Carnet;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsCarnet = class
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

    [Test] procedure CarnetDeTrabajoSinIndexarNoFalla;
    [Test] procedure CarnetDeTrabajoIndexadoTieneSusDatos;
    [Test] procedure GlosarioNoListaLaCopiaDeVendor;
    [Test] procedure CarnetNoCuentaLaCopiaDeVendor;
    // La exclusión de vendor\ también se prueba aquí porque este fixture ya prepara trabajos indexados.
    [Test] procedure RevisionDeBomNoListaLaCopiaDeVendor;
    [Test] procedure CarnetCuentaLosModulosPython;
    [Test] procedure CarnetDeSoloPythonNoMuestraUnidadesPascal;
    [Test] procedure GlosarioSeAcotaAUnTrabajo;
    [Test] procedure GlosarioCuentaLosUsosSoloDelTrabajoPedido;
    [Test] procedure GlosarioNoRepiteUnTipoDeclaradoDosVecesEnLaMismaUnidad;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Bom,
  MiGuguel.Busqueda.Carnet,
  MiGuguel.Busqueda.Glosario,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsCarnet.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-carnet-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsCarnet.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsCarnet.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsCarnet.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], 1024 * 1024);
end;

procedure TTestsCarnet.Indexar(AId: Integer);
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

procedure TTestsCarnet.CarnetDeTrabajoSinIndexarNoFalla;
var
  LId: Integer;
  LTexto: string;
begin
  // Trabajo recién creado, sin ninguna indexación: el carnet debe salir igual, con «ninguna» en lo que no hay.
  LId := Crear('vacio', FRaiz);
  LTexto := TCarnet.Construir(LId, 'vacio', FRaiz);
  Assert.IsTrue(LTexto.Contains('# Carnet: vacio'), 'el carnet tiene título');
end;

procedure TTestsCarnet.CarnetDeTrabajoIndexadoTieneSusDatos;
var
  LId: Integer;
  LTexto: string;
begin
  Escribir(TPath.Combine(FRaiz, 'src\Uno.pas'), 'unit Uno; interface implementation end.');
  LId := Crear('indexado', FRaiz);
  Indexar(LId);
  LTexto := TCarnet.Construir(LId, 'indexado', FRaiz);
  Assert.IsTrue(LTexto.Contains('Unidades Pascal: 1'), 'cuenta la unidad');
end;

procedure TTestsCarnet.GlosarioNoListaLaCopiaDeVendor;
var
  LId: Integer;
  LTerminos: TArray<TTerminoGlosario>;
  LTermino: TTerminoGlosario;
  LVendor: Boolean;
begin
  Escribir(TPath.Combine(FRaiz, 'src\Propio.pas'), 'unit Propio; interface type TPropio = class end; implementation end.');
  Escribir(TPath.Combine(FRaiz, 'vendor\MakerAi\Ajeno.pas'), 'unit Ajeno; interface type TAjeno = class end; implementation end.');
  LId := Crear('glosario', FRaiz);
  Indexar(LId);
  LTerminos := TGlosario.Terminos('');
  LVendor := False;
  for LTermino in LTerminos do
    if LTermino.Nombre = 'TAjeno' then
      LVendor := True;
  Assert.IsFalse(LVendor, 'TAjeno viene de vendor\ y no sale en el glosario');
  Assert.IsTrue(Length(LTerminos) >= 1, 'TPropio sí sale');
end;

procedure TTestsCarnet.RevisionDeBomNoListaLaCopiaDeVendor;
var
  LId: Integer;
  LRutas: TArray<string>;
  LRuta: string;
begin
  Escribir(TPath.Combine(FRaiz, 'src\Propio.pas'), 'unit Propio; interface implementation end.');
  Escribir(TPath.Combine(FRaiz, 'vendor\MakerAi\Ajeno.pas'), 'unit Ajeno; interface implementation end.');
  LId := Crear('bomvendor', FRaiz);
  Indexar(LId);
  LRutas := TBomArchivos.DelTrabajo(LId);
  Assert.AreEqual(1, Integer(Length(LRutas)), 'solo el archivo propio');
  for LRuta in LRutas do
    Assert.IsFalse(LRuta.ToLower.Contains('\vendor\'), 'nada de vendor\: ' + LRuta);
end;

procedure TTestsCarnet.CarnetCuentaLosModulosPython;
var
  LId: Integer;
  LTexto: string;
begin
  Escribir(TPath.Combine(FRaiz, 'py\modulo.py'), 'def f():' + sLineBreak + '    return 1');
  LId := TRepositorioTrabajos.Crear(FConexion, 'pycarnet', TPath.Combine(FRaiz, 'py'), ['py'], [], 1024 * 1024);
  Indexar(LId);
  LTexto := TCarnet.Construir(LId, 'pycarnet', TPath.Combine(FRaiz, 'py'));
  Assert.IsTrue(LTexto.Contains('Módulos Python: 1'), 'cuenta el módulo Python');
end;

procedure TTestsCarnet.CarnetDeSoloPythonNoMuestraUnidadesPascal;
var
  LId: Integer;
  LTexto: string;
begin
  // Trabajo solo con un .py: la línea «Unidades Pascal: 0» confundía, así que no debe salir.
  Escribir(TPath.Combine(FRaiz, 'solopy\modulo.py'), 'def f():' + sLineBreak + '    return 1');
  LId := TRepositorioTrabajos.Crear(FConexion, 'solopy', TPath.Combine(FRaiz, 'solopy'), ['py'], [], 1024 * 1024);
  Indexar(LId);
  LTexto := TCarnet.Construir(LId, 'solopy', TPath.Combine(FRaiz, 'solopy'));
  Assert.IsTrue(LTexto.Contains('Módulos Python: 1'), 'cuenta el módulo Python');
  Assert.IsFalse(LTexto.Contains('Unidades Pascal'), 'sin unidades Pascal no sale esa línea');
end;

procedure TTestsCarnet.GlosarioSeAcotaAUnTrabajo;
var
  LTerminos: TArray<TTerminoGlosario>;
  LTermino: TTerminoGlosario;
  LUno, LDos: Boolean;
begin
  Escribir(TPath.Combine(FRaiz, 'g1\a.pas'), 'unit a; interface type TUno = class end; implementation end.');
  Escribir(TPath.Combine(FRaiz, 'g2\b.pas'), 'unit b; interface type TDos = class end; implementation end.');
  Indexar(Crear('g1', TPath.Combine(FRaiz, 'g1')));
  Indexar(Crear('g2', TPath.Combine(FRaiz, 'g2')));
  LTerminos := TGlosario.Terminos('', 'g1');
  LUno := False;
  LDos := False;
  for LTermino in LTerminos do
  begin
    if LTermino.Nombre = 'TUno' then LUno := True;
    if LTermino.Nombre = 'TDos' then LDos := True;
  end;
  Assert.IsTrue(LUno, 'el término de g1 sale');
  Assert.IsFalse(LDos, 'el término de g2 no sale al acotar a g1');
end;

procedure TTestsCarnet.GlosarioCuentaLosUsosSoloDelTrabajoPedido;
var
  LAcotado, LTodos: TArray<TTerminoGlosario>;
  LTermino: TTerminoGlosario;
  LUsosAcotado, LUsosTodos: Integer;
begin
  Escribir(TPath.Combine(TPath.Combine(FRaiz, 'u1'), 'a.pas'), 'unit a; interface type TUno = class end; implementation' + sLineBreak +
    'procedure P; var X: TUno; begin end;' + sLineBreak + 'end.');
  Escribir(TPath.Combine(TPath.Combine(FRaiz, 'u2'), 'b.pas'), 'unit b; interface implementation' + sLineBreak +
    'procedure Q; var Y: TUno; begin end;' + sLineBreak + 'procedure R; var Z: TUno; begin end;' + sLineBreak + 'end.');
  Indexar(Crear('u1', TPath.Combine(FRaiz, 'u1')));
  Indexar(Crear('u2', TPath.Combine(FRaiz, 'u2')));
  LUsosAcotado := 0;
  LUsosTodos := 0;
  LAcotado := TGlosario.Terminos('TUno', 'u1');
  LTodos := TGlosario.Terminos('TUno');
  for LTermino in LAcotado do
    LUsosAcotado := LTermino.Usos;
  for LTermino in LTodos do
    LUsosTodos := LTermino.Usos;
  Assert.IsTrue(LUsosAcotado > 0, 'se usa dentro de su trabajo');
  Assert.IsTrue(LUsosAcotado < LUsosTodos, 'con root no suma los usos de otro trabajo: ' + IntToStr(LUsosAcotado) + ' contra ' +
    IntToStr(LUsosTodos));
end;

procedure TTestsCarnet.GlosarioNoRepiteUnTipoDeclaradoDosVecesEnLaMismaUnidad;
var
  LTermino: TTerminoGlosario;
  LCuantos: Integer;
begin
  Escribir(TPath.Combine(TPath.Combine(FRaiz, 'd1'), 'a.pas'), 'unit a; interface type TDup = class;' + sLineBreak +
    'TDup = class end; implementation end.');
  Indexar(Crear('d1', TPath.Combine(FRaiz, 'd1')));
  LCuantos := 0;
  for LTermino in TGlosario.Terminos('TDup', 'd1') do
    Inc(LCuantos);
  Assert.AreEqual(1, LCuantos);
end;

procedure TTestsCarnet.CarnetNoCuentaLaCopiaDeVendor;
var
  LId: Integer;
  LTexto: string;
begin
  Escribir(TPath.Combine(FRaiz, 'src\Propio.pas'), 'unit Propio; interface implementation end.');
  Escribir(TPath.Combine(FRaiz, 'vendor\MakerAi\Ajeno.pas'), 'unit Ajeno; interface implementation end.');
  Escribir(TPath.Combine(FRaiz, 'vendor\MakerAi\Otro.pas'), 'unit Otro; interface implementation end.');
  LId := Crear('carnetvendor', FRaiz);
  Indexar(LId);
  LTexto := TCarnet.Construir(LId, 'carnetvendor', FRaiz);
  Assert.IsTrue(LTexto.Contains('Unidades Pascal: 1'), 'solo cuenta la propia, no las 2 de vendor\');
  Assert.IsFalse(LTexto.Contains('Ajeno.pas'), 'vendor\ no sale en los más antiguos');
  Assert.IsTrue(LTexto.Contains('Propio.pas'), 'la propia sí');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCarnet);

end.
