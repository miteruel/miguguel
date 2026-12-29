// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ArchivarUnidades;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsArchivarUnidades = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajoId: Integer;
    procedure Escribir(const ARuta, AContenido: string);
    function Ruta(const ARelativa: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure RechazaLoUsadoLoDeVendorYLoNoIndexado;
    [Test] procedure ArchivaConSuFormularioYLoAnotaEnElRegistro;
    [Test] procedure RestauraSegunElRegistroYNoDosVeces;
    [Test] procedure DeshacerDevuelveSoloLaUltimaOperacionEntera;
    [Test] procedure DeshacerAgrupaTodoLoDeUnaMismaLlamada;
    [Test] procedure UnProyectoNoDejaSusUnidadesSinProyecto;
    [Test] procedure UnGrupoQueNombraAlProyectoLoImpide;
    [Test] procedure ElBloqueoNoDependeDelIdioma;
    [Test] procedure LosGruposSeBuscanEnLasCarpetasSuperioresSinRecorrerTodo;
    [Test] procedure ElProyectoDiceQueUnidadesNombraSinIndexar;
    [Test] procedure ElHistorialDistingueLoVigenteDeLoRestaurado;
    [Test] procedure LosArchivosSueltosDelIdeVanConElProyectoYVuelven;
    [Test] procedure ElProyectoSeArchivaConSuGrupoSiSePide;
    [Test] procedure LaWebArchivaUnProyectoPorIdsConSusUnidades;
    [Test] procedure ElGrupoSeArchivaConSusProyectosYSeRevierteIgual;
    [Test] procedure UnaUnidadRechazadaRetieneLasQueEllaUsa;
    [Test] procedure GruposYPaquetesEnAnsiNoRompenElPlan;
    [Test] procedure UnCompiladoRecienteImpideArchivarElProyecto;
    [Test] procedure NoSobrescribeUnDestinoExistente;
    [Test] procedure UnaCopiaDelMismoNombreDejaArchivarLaOtra;
    [Test] procedure ElForzadoArchivaLoUsadoPeroNoLoSeguro;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Busqueda.PlanArchivado,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Rutas;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsArchivarUnidades.Preparar;
var
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-archivado-' + TGUID.NewGuid.ToString);
  FRaiz := TRutas.Normalizar(TPath.Combine(FCarpeta, 'raiz'));
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;

  // Uno usa a Dos; Tres no la usa nadie y tiene formulario; Ajena es de vendor\.
  Escribir(Ruta('src\Uno.pas'), 'unit Uno;' + sLineBreak + 'interface' + sLineBreak + 'uses Dos;' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\Dos.pas'), 'unit Dos;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\Tres.pas'), 'unit Tres;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\Tres.dfm'), 'object Tres: TTres' + sLineBreak + 'end');
  Escribir(Ruta('vendor\Ajena.pas'), 'unit Ajena;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\Suelta.pas'), 'unit Suelta;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');

  // Proyecto con dos unidades propias y complementos; otro nombrado por un grupo; otro con compilado.
  Escribir(Ruta('proy\P1.pas'), 'unit P1;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('proy\P2.pas'), 'unit P2;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('proy\Proy.dpr'), 'program Proy;' + sLineBreak + 'uses' + sLineBreak + '  P1 in ''P1.pas'',' + sLineBreak +
    '  P2 in ''P2.pas'';' + sLineBreak + 'begin' + sLineBreak + 'end.');
  Escribir(Ruta('proy\Proy.dproj'), '<Project/>');
  Escribir(Ruta('proy\Proy.res'), 'res');
  Escribir(Ruta('otro\Otro.dpr'), 'program Otro;' + sLineBreak + 'begin' + sLineBreak + 'end.');
  Escribir(Ruta('otro\Otro.dproj'), '<Project/>');
  Escribir(Ruta('grupos\Todo.groupproj'), '<Project><Projects Include="..\otro\Otro.dproj"/></Project>');
  // Un proyecto con todos los archivos sueltos que el IDE deja junto a él.
  Escribir(Ruta('comp\Comp.dpr'), 'program Comp;' + sLineBreak + 'begin' + sLineBreak + 'end.');
  Escribir(Ruta('comp\Comp.dproj'), '<Project/>');
  Escribir(Ruta('comp\Comp.dproj.local'), 'local');
  Escribir(Ruta('comp\Comp.bdsproj'), 'bds');
  Escribir(Ruta('comp\Comp.bdsproj.local'), 'bds local');
  Escribir(Ruta('comp\Comp.res'), 'res');
  Escribir(Ruta('comp\Comp.dsk'), 'dsk');
  Escribir(Ruta('comp\Comp.cfg'), 'cfg');
  Escribir(Ruta('comp\Comp.identcache'), 'cache');
  // Un proyecto que nombra una unidad que no existe (un submódulo de git sin descargar, por ejemplo).
  Escribir(Ruta('fant\Fant.dpr'), 'program Fant;' + sLineBreak + 'uses' + sLineBreak + '  Fantasma in ''Fantasma.pas'';' +
    sLineBreak + 'begin' + sLineBreak + 'end.');
  // Una cadena Ext -> Xa -> Za: Ext usa a Xa, y Xa usa a Za. Nadie más las usa.
  Escribir(Ruta('cad\Ext.pas'), 'unit Ext;' + sLineBreak + 'interface' + sLineBreak + 'uses Xa;' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('cad\Xa.pas'), 'unit Xa;' + sLineBreak + 'interface' + sLineBreak + 'uses Za;' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('cad\Za.pas'), 'unit Za;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  // Un grupo y un paquete antiguos en ANSI (la é suelta no es UTF-8 válido): no deben romper el plan.
  Escribir(Ruta('ansi\Libre.dpr'), 'program Libre;' + sLineBreak + 'begin' + sLineBreak + 'end.');
  TDirectory.CreateDirectory(Ruta('ansi'));
  TFile.WriteAllBytes(Ruta('ansi\Antiguo.groupproj'), TBytes.Create(Ord('<'), Ord('P'), Ord('>'), $E9, Ord('x')));
  TFile.WriteAllBytes(Ruta('ansi\Antiguo.dpk'), TBytes.Create(Ord('p'), Ord('a'), Ord('c'), $F1, Ord('k')));
  Escribir(Ruta('viejo\Viejo.dpr'), 'program Viejo;' + sLineBreak + 'begin' + sLineBreak + 'end.');
  Escribir(Ruta('viejo\Viejo.exe'), 'MZ');

  FTrabajoId := TRepositorioTrabajos.Crear(FConexion, 'archivado', FRaiz, ['pas', 'dpr', 'dpk', 'groupproj'], [], 1024 * 1024);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajoId));
  finally
    LMotor.Free;
  end;
  // Una unidad creada después de indexar: el índice no la conoce.
  Escribir(Ruta('src\Nueva.pas'), 'unit Nueva;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
end;

procedure TTestsArchivarUnidades.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsArchivarUnidades.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsArchivarUnidades.Ruta(const ARelativa: string): string;
begin
  Result := TPath.Combine(FRaiz, ARelativa);
end;

procedure TTestsArchivarUnidades.UnaCopiaDelMismoNombreDejaArchivarLaOtra;
var
  LPlan: TArray<TMovimientoArchivo>;
  LMotor: TMotorIndexador;
  IdDos: Integer;
begin
  // Dos sigue usada por Uno. Con una copia de Dos en otra carpeta, Dos se puede archivar: Uno se resuelve contra la copia.
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Dos.pas')));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'la usan'), 'sin copia, sigue bloqueada: ' + LPlan[0].Motivo);
  Escribir(Ruta('src\copia\Dos.pas'), 'unit Dos;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'end.');
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajoId));
  finally
    LMotor.Free;
  end;
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Dos.pas')));
  Assert.AreEqual('', LPlan[0].Motivo, 'con otra copia del mismo nombre, se puede archivar: ' + LPlan[0].Motivo);
  // La copia que se reporta es la nueva, no el propio Dos.
  IdDos := Integer(FConexion.ExecSQLScalar('SELECT id FROM archivos WHERE trabajo_id = ' + IntToStr(FTrabajoId) +
    ' AND ruta_minusculas = ''' + LowerCase(Ruta('src\Dos.pas')) + ''''));
  Assert.IsTrue(ContainsText(TPlanArchivado.CopiaDelMismoNombre(IdDos), 'copia\dos.pas'), 'la copia que queda es la nueva');
end;

procedure TTestsArchivarUnidades.RechazaLoUsadoLoDeVendorYLoNoIndexado;
var
  LPlan: TArray<TMovimientoArchivo>;
begin
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Dos.pas'), Ruta('vendor\Ajena.pas'),
    Ruta('src\Nueva.pas')));
  Assert.AreEqual(3, Integer(Length(LPlan)));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'la usan'), 'Dos la usa Uno: ' + LPlan[0].Motivo);
  Assert.IsTrue(ContainsText(LPlan[1].Motivo, 'vendor'), 'vendor\: ' + LPlan[1].Motivo);
  Assert.IsTrue(ContainsText(LPlan[2].Motivo, 'no está en el índice'), 'no indexada: ' + LPlan[2].Motivo);
end;

procedure TTestsArchivarUnidades.ArchivaConSuFormularioYLoAnotaEnElRegistro;
var
  LPlan: TArray<TMovimientoArchivo>;
  LRegistro: string;
begin
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Tres.pas')));
  Assert.AreEqual(2, Integer(Length(LPlan)), 'el .pas y su .dfm');
  Assert.AreEqual('', LPlan[0].Motivo);
  Assert.AreEqual(2, TPlanArchivado.Aplicar(FRaiz, 'archivado', LPlan));

  Assert.IsFalse(TFile.Exists(Ruta('src\Tres.pas')), 'el original ya no está');
  Assert.IsFalse(TFile.Exists(Ruta('src\Tres.dfm')));
  Assert.IsTrue(TFile.Exists(Ruta('_Archivados\src\Tres.pas')), 'está en _archivado con su estructura');
  Assert.IsTrue(TFile.Exists(Ruta('_Archivados\src\Tres.dfm')));
  LRegistro := TFile.ReadAllText(Ruta('_Archivados\movimientos.txt'), TEncoding.UTF8);
  Assert.IsTrue(ContainsText(LRegistro, 'archivado|') and ContainsText(LRegistro, Ruta('src\Tres.pas')),
    'el registro anota el origen');
end;

procedure TTestsArchivarUnidades.RestauraSegunElRegistroYNoDosVeces;
var
  LRutas: TArray<string>;
  LPlan: TArray<TMovimientoArchivo>;
begin
  TPlanArchivado.Aplicar(FRaiz, 'archivado', TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Tres.pas'))));
  LRutas := TArray<string>.Create(Ruta('src\Tres.pas'));

  LPlan := TPlanArchivado.PlanificarRestauracion(FRaiz, LRutas);
  Assert.AreEqual(2, Integer(Length(LPlan)), 'el .pas y su .dfm');
  Assert.AreEqual(2, TPlanArchivado.Aplicar(FRaiz, 'restaurado', LPlan));
  Assert.IsTrue(TFile.Exists(Ruta('src\Tres.pas')), 'vuelve a su sitio');
  Assert.IsTrue(TFile.Exists(Ruta('src\Tres.dfm')));
  Assert.IsFalse(TFile.Exists(Ruta('_Archivados\src\Tres.pas')));

  // Ya restaurada: el registro no la tiene archivada.
  LPlan := TPlanArchivado.PlanificarRestauracion(FRaiz, LRutas);
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'no la tiene archivada'), LPlan[0].Motivo);
  // Y un archivo que nunca se archivó, igual.
  LPlan := TPlanArchivado.PlanificarRestauracion(FRaiz, TArray<string>.Create(Ruta('src\Dos.pas')));
  Assert.IsTrue(LPlan[0].Motivo <> '');
end;

procedure TTestsArchivarUnidades.UnProyectoNoDejaSusUnidadesSinProyecto;
var
  LPlan: TArray<TMovimientoArchivo>;
  LMovimiento: TMovimientoArchivo;
  LMover: Integer;
begin
  // Solo el .dpr: sus dos unidades solo las registra él, así que se quedarían sin proyecto.
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('proy\Proy.dpr')));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'sin proyecto'), LPlan[0].Motivo);
  Assert.IsTrue(LPlan[0].Bloqueo = baDejaSinProyecto, 'la clase del rechazo');

  // Con sus unidades en la misma llamada, todo va junto, con el .dproj y el .res.
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz,
    TArray<string>.Create(Ruta('proy\Proy.dpr'), Ruta('proy\P1.pas'), Ruta('proy\P2.pas')));
  LMover := 0;
  for LMovimiento in LPlan do
  begin
    Assert.AreEqual('', LMovimiento.Motivo, LMovimiento.Desde);
    Inc(LMover);
  end;
  Assert.AreEqual(5, LMover, '.dpr, 2 .pas, .dproj y .res');
  Assert.AreEqual(5, TPlanArchivado.Aplicar(FRaiz, 'archivado', LPlan));
  Assert.IsTrue(TFile.Exists(Ruta('_Archivados\proy\Proy.dproj')), 'el .dproj va con el proyecto');
  Assert.IsTrue(TFile.Exists(Ruta('_Archivados\proy\Proy.res')));
  Assert.IsFalse(TFile.Exists(Ruta('proy\Proy.dpr')));

  // Restaurar solo el .dpr trae también sus complementos.
  LPlan := TPlanArchivado.PlanificarRestauracion(FRaiz, TArray<string>.Create(Ruta('proy\Proy.dpr')));
  Assert.AreEqual(3, Integer(Length(LPlan)), '.dpr, .dproj y .res');
  Assert.AreEqual(3, TPlanArchivado.Aplicar(FRaiz, 'restaurado', LPlan));
  Assert.IsTrue(TFile.Exists(Ruta('proy\Proy.dproj')));
end;

procedure TTestsArchivarUnidades.UnGrupoQueNombraAlProyectoLoImpide;
var
  LPlan: TArray<TMovimientoArchivo>;
begin
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('otro\Otro.dpr')));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'lo nombra'), LPlan[0].Motivo);
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'todo.groupproj'), 'dice qué grupo: ' + LPlan[0].Motivo);
  Assert.IsTrue(LPlan[0].Bloqueo = baLoNombran, 'la clase del rechazo');
end;

procedure TTestsArchivarUnidades.ElBloqueoNoDependeDelIdioma;
var
  LPlan: TArray<TMovimientoArchivo>;
begin
  // /dependencias ofrece archivar con el grupo o forzar según la clase del rechazo: en inglés el motivo ya no dice
  // «lo nombra» ni «sin proyecto», y la salida tiene que seguir ofreciéndose.
  TIdioma.FijarCarpeta(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\idioma')));
  TIdioma.FijarHilo('en');
  try
    LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('otro\Otro.dpr')));
    Assert.IsFalse(ContainsText(LPlan[0].Motivo, 'lo nombra'), 'en inglés: ' + LPlan[0].Motivo);
    Assert.IsTrue(LPlan[0].Bloqueo = baLoNombran, LPlan[0].Motivo);
    LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('proy\Proy.dpr')));
    Assert.IsFalse(ContainsText(LPlan[0].Motivo, 'sin proyecto'), 'en inglés: ' + LPlan[0].Motivo);
    Assert.IsTrue(LPlan[0].Bloqueo = baDejaSinProyecto, LPlan[0].Motivo);
  finally
    TIdioma.FijarHilo('');
    TIdioma.FijarCarpeta('');
  end;
end;

procedure TTestsArchivarUnidades.LosGruposSeBuscanEnLasCarpetasSuperioresSinRecorrerTodo;
var
  LMotor: TMotorIndexador;
  LId: Integer;
  LPlan: TArray<TMovimientoArchivo>;
  LRaizSola: string;
begin
  // Un trabajo que NO indexa los .groupproj: se buscan en la carpeta del proyecto y en las de arriba, no en todo el árbol
  // (en un recurso de red recorrerlo entero tardaba de 45 a 80 s por petición).
  LRaizSola := TRutas.Normalizar(TPath.Combine(FCarpeta, 'sola'));
  Escribir(TPath.Combine(LRaizSola, 'app\App.dpr'), 'program App;' + sLineBreak + 'begin' + sLineBreak + 'end.');
  Escribir(TPath.Combine(LRaizSola, 'app\App.dproj'), '<Project/>');
  Escribir(TPath.Combine(LRaizSola, 'Grupo.groupproj'), '<Project><Projects Include="app\App.dproj"/></Project>');
  Escribir(TPath.Combine(LRaizSola, 'b\Bis.dpr'), 'program Bis;' + sLineBreak + 'begin' + sLineBreak + 'end.');
  Escribir(TPath.Combine(LRaizSola, 'b\Bis.dproj'), '<Project/>');
  Escribir(TPath.Combine(LRaizSola, 'otros\Lejano.groupproj'), '<Project><Projects Include="..\b\Bis.dproj"/></Project>');
  LId := TRepositorioTrabajos.Crear(FConexion, 'sola', LRaizSola, ['pas', 'dpr'], [], 1024 * 1024);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;

  // El grupo está en una carpeta superior al proyecto: se encuentra aunque no esté indexado.
  LPlan := TPlanArchivado.Planificar(LId, LRaizSola, TArray<string>.Create(TPath.Combine(LRaizSola, 'app\App.dpr')));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'Grupo.groupproj'), 'carpeta superior: ' + LPlan[0].Motivo);
  Assert.AreEqual(1, Integer(Length(TPlanArchivado.GruposDe(LId, LRaizSola, TPath.Combine(LRaizSola, 'app\App.dpr')))));

  // Un grupo en una carpeta hermana, sin indexar, no se ve: es el límite de no recorrerlo todo. Añadir «groupproj» a las
  // extensiones del trabajo lo cubre.
  LPlan := TPlanArchivado.Planificar(LId, LRaizSola, TArray<string>.Create(TPath.Combine(LRaizSola, 'b\Bis.dpr')));
  Assert.AreEqual('', LPlan[0].Motivo, 'el grupo lejano no se encuentra sin indexar: ' + LPlan[0].Motivo);
end;

procedure TTestsArchivarUnidades.ElProyectoDiceQueUnidadesNombraSinIndexar;
var
  LFantasma, LProy: TArray<TRelacionUnidad>;
  LFaltan: TArray<string>;
begin
  LFantasma := TDependencias.Proyectos('Fant', '');
  Assert.AreEqual(1, Integer(Length(LFantasma)));
  LFaltan := TDependencias.MiembrosNoIndexados(LFantasma[0].ArchivoId);
  Assert.AreEqual(1, Integer(Length(LFaltan)), 'una unidad que no está en el índice');
  Assert.IsTrue(EndsText('fantasma.pas', LFaltan[0]), LFaltan[0]);
  Assert.IsFalse(TFile.Exists(LFaltan[0]), 'y tampoco existe en el disco');
  // Un proyecto cuyas unidades están todas indexadas no tiene nada que avisar.
  LProy := TDependencias.Proyectos('Proy', '');
  Assert.AreEqual(0, Integer(Length(TDependencias.MiembrosNoIndexados(LProy[0].ArchivoId))));
end;

procedure TTestsArchivarUnidades.DeshacerDevuelveSoloLaUltimaOperacionEntera;
var
  LPlan: TArray<TMovimientoArchivo>;
begin
  Assert.AreEqual(0, Integer(Length(TPlanArchivado.UltimaOperacion(FRaiz))), 'sin registro, nada que deshacer');
  // Dos operaciones: primero Tres (con su .dfm), después Suelta.
  TPlanArchivado.Aplicar(FRaiz, 'archivado', TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Tres.pas'))));
  Sleep(5);
  TPlanArchivado.Aplicar(FRaiz, 'archivado', TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Suelta.pas'))));

  Assert.AreEqual(1, Integer(Length(TPlanArchivado.UltimaOperacion(FRaiz))), 'solo Suelta');
  LPlan := TPlanArchivado.PlanificarDeshacer(FRaiz);
  Assert.AreEqual(1, Integer(Length(LPlan)));
  Assert.AreEqual(1, TPlanArchivado.Aplicar(FRaiz, 'restaurado', LPlan));
  Assert.IsTrue(TFile.Exists(Ruta('src\Suelta.pas')), 'Suelta vuelve');
  Assert.IsFalse(TFile.Exists(Ruta('src\Tres.pas')), 'Tres sigue archivada: era otra operación');

  // La última línea es ahora una restauración: ya no hay nada que deshacer (no se encadena hacia atrás sin darse cuenta).
  Assert.AreEqual(0, Integer(Length(TPlanArchivado.UltimaOperacion(FRaiz))));
  Assert.AreEqual(0, Integer(Length(TPlanArchivado.PlanificarDeshacer(FRaiz))));
end;

procedure TTestsArchivarUnidades.DeshacerAgrupaTodoLoDeUnaMismaLlamada;
var
  LPlan: TArray<TMovimientoArchivo>;
begin
  TPlanArchivado.Aplicar(FRaiz, 'archivado', TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Tres.pas'))));
  Assert.AreEqual(2, Integer(Length(TPlanArchivado.UltimaOperacion(FRaiz))), 'el .pas y su .dfm');
  LPlan := TPlanArchivado.PlanificarDeshacer(FRaiz);
  Assert.AreEqual(2, TPlanArchivado.Aplicar(FRaiz, 'restaurado', LPlan));
  Assert.IsTrue(TFile.Exists(Ruta('src\Tres.pas')));
  Assert.IsTrue(TFile.Exists(Ruta('src\Tres.dfm')));
end;

procedure TTestsArchivarUnidades.ElHistorialDistingueLoVigenteDeLoRestaurado;
var
  LHistorial: TArray<TEntradaArchivado>;
  LEntrada: TEntradaArchivado;
  LVigentes: Integer;
  LTres: TArray<string>;
begin
  LTres := TArray<string>.Create(Ruta('src\Tres.pas'));
  Assert.AreEqual(0, Integer(Length(TPlanArchivado.Historial(FRaiz))), 'sin registro, sin historial');

  TPlanArchivado.Aplicar(FRaiz, 'archivado', TPlanArchivado.Planificar(FTrabajoId, FRaiz, LTres));
  LHistorial := TPlanArchivado.Historial(FRaiz);
  Assert.AreEqual(2, Integer(Length(LHistorial)), 'el .pas y su .dfm');
  Assert.AreEqual(1, LHistorial[0].Linea);
  for LEntrada in LHistorial do
  begin
    Assert.IsTrue(LEntrada.Vigente, 'archivado y sin restaurar: ' + LEntrada.Origen);
    Assert.IsTrue(LEntrada.Presente, 'sigue en su destino');
  end;

  // Restaurado: las entradas de archivar ya no son vigentes y las de restaurar tampoco (no hay nada que restaurar).
  TPlanArchivado.Aplicar(FRaiz, 'restaurado', TPlanArchivado.PlanificarRestauracion(FRaiz, LTres));
  LHistorial := TPlanArchivado.Historial(FRaiz);
  Assert.AreEqual(4, Integer(Length(LHistorial)));
  for LEntrada in LHistorial do
    Assert.IsFalse(LEntrada.Vigente, LEntrada.Accion + ' ' + LEntrada.Origen);

  // Y al archivar otra vez, solo las dos nuevas son vigentes.
  TPlanArchivado.Aplicar(FRaiz, 'archivado', TPlanArchivado.Planificar(FTrabajoId, FRaiz, LTres));
  LHistorial := TPlanArchivado.Historial(FRaiz);
  LVigentes := 0;
  for LEntrada in LHistorial do
    if LEntrada.Vigente then
      Inc(LVigentes);
  Assert.AreEqual(2, LVigentes);
  Assert.IsTrue(LHistorial[High(LHistorial)].Vigente, 'la última es la vigente');

  // Si alguien mueve a mano lo archivado, se ve: sigue «vigente» en el registro pero ya no está presente.
  TFile.Delete(Ruta('_Archivados\src\Tres.dfm'));
  LHistorial := TPlanArchivado.Historial(FRaiz);
  Assert.IsFalse(LHistorial[High(LHistorial)].Presente, 'el .dfm ya no está en su destino');
end;

procedure TTestsArchivarUnidades.LosArchivosSueltosDelIdeVanConElProyectoYVuelven;
const
  Sueltos: array[0..7] of string = ('Comp.dproj', 'Comp.dproj.local', 'Comp.bdsproj', 'Comp.bdsproj.local', 'Comp.res',
    'Comp.dsk', 'Comp.cfg', 'Comp.identcache');
var
  LPlan: TArray<TMovimientoArchivo>;
  LSuelto: string;
begin
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('comp\Comp.dpr')));
  Assert.AreEqual(9, Integer(Length(LPlan)), 'el .dpr y sus 8 archivos sueltos');
  Assert.AreEqual(9, TPlanArchivado.Aplicar(FRaiz, 'archivado', LPlan));
  for LSuelto in Sueltos do
  begin
    Assert.IsFalse(TFile.Exists(Ruta('comp\' + LSuelto)), 'ya no está en su sitio: ' + LSuelto);
    Assert.IsTrue(TFile.Exists(Ruta('_Archivados\comp\' + LSuelto)), 'está en _Archivados: ' + LSuelto);
  end;

  // Y vuelven todos con restaurar el proyecto.
  LPlan := TPlanArchivado.PlanificarRestauracion(FRaiz, TArray<string>.Create(Ruta('comp\Comp.dpr')));
  Assert.AreEqual(9, Integer(Length(LPlan)));
  Assert.AreEqual(9, TPlanArchivado.Aplicar(FRaiz, 'restaurado', LPlan));
  for LSuelto in Sueltos do
    Assert.IsTrue(TFile.Exists(Ruta('comp\' + LSuelto)), 'vuelve: ' + LSuelto);
  Assert.AreEqual('local', TFile.ReadAllText(Ruta('comp\Comp.dproj.local')), 'con su contenido');
end;

procedure TTestsArchivarUnidades.ElProyectoSeArchivaConSuGrupoSiSePide;
var
  LPlan: TArray<TMovimientoArchivo>;
  LPlanes: TArray<TPlanDeTrabajo>;
  LProyectos: TArray<TRelacionUnidad>;
  LMovimiento: TMovimientoArchivo;
  LHayGrupo: Boolean;
begin
  // Sin pedirlo, el grupo bloquea el proyecto (y dice cuál es, con sus mayúsculas).
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('otro\Otro.dpr')));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'Todo.groupproj'), LPlan[0].Motivo);

  // Pidiéndolo, el grupo que lo nombra va con él: .dpr, .dproj y .groupproj.
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('otro\Otro.dpr')), True);
  LHayGrupo := False;
  for LMovimiento in LPlan do
  begin
    Assert.AreEqual('', LMovimiento.Motivo, LMovimiento.Desde);
    if EndsText('Todo.groupproj', LMovimiento.Desde) then
      LHayGrupo := True;
  end;
  Assert.AreEqual(3, Integer(Length(LPlan)));
  Assert.IsTrue(LHayGrupo, 'el grupo está en el plan');
  Assert.AreEqual(1, Integer(Length(TPlanArchivado.GruposDe(FTrabajoId, FRaiz, Ruta('otro\Otro.dpr')))));
  Assert.AreEqual('Otro.dproj', TPlanArchivado.ProyectosDelGrupo(Ruta('grupos\Todo.groupproj'))[0], 'con sus mayúsculas');

  // Lo mismo desde la web: por ids, sin mandar ninguna ruta.
  LProyectos := TDependencias.Proyectos('Otro', '');
  LPlanes := TPlanArchivado.PlanificarIds(TArray<Integer>.Create(LProyectos[0].ArchivoId), True);
  Assert.AreEqual(3, Integer(Length(LPlanes[0].Movimientos)));
  Assert.AreEqual('', LPlanes[0].Movimientos[0].Motivo);
  Assert.IsTrue(ContainsText(TPlanArchivado.PlanificarIds(TArray<Integer>.Create(LProyectos[0].ArchivoId))[0].Movimientos[0].Motivo,
    'lo nombra'), 'sin el interruptor, sigue bloqueado');
end;

procedure TTestsArchivarUnidades.LaWebArchivaUnProyectoPorIdsConSusUnidades;
var
  LProyectos, LMiembros: TArray<TRelacionUnidad>;
  LIds: TArray<Integer>;
  LPlanes: TArray<TPlanDeTrabajo>;
  LMovimiento: TMovimientoArchivo;
  I, LAceptados: Integer;
begin
  // Un proyecto se encuentra por su nombre, con o sin extensión, aunque no tenga símbolo de unidad.
  LProyectos := TDependencias.Proyectos('Proy', '');
  Assert.AreEqual(1, Integer(Length(LProyectos)), 'sin extensión');
  Assert.AreEqual(1, Integer(Length(TDependencias.Proyectos('proy.DPR', ''))), 'con extensión y en minúsculas');
  Assert.AreEqual(0, Integer(Length(TDependencias.Proyectos('P1', ''))), 'una unidad no es un proyecto');
  LMiembros := TDependencias.MiembrosDe(LProyectos[0].ArchivoId);
  Assert.AreEqual(2, Integer(Length(LMiembros)), 'P1 y P2');

  // Lo que manda la web son ids: el proyecto y sus unidades.
  SetLength(LIds, Length(LMiembros) + 1);
  LIds[0] := LProyectos[0].ArchivoId;
  for I := 0 to Integer(Length(LMiembros)) - 1 do
    LIds[I + 1] := LMiembros[I].ArchivoId;
  LPlanes := TPlanArchivado.PlanificarIds(LIds);
  Assert.AreEqual(1, Integer(Length(LPlanes)), 'un solo trabajo');
  LAceptados := 0;
  for LMovimiento in LPlanes[0].Movimientos do
  begin
    Assert.AreEqual('', LMovimiento.Motivo, LMovimiento.Desde);
    Inc(LAceptados);
  end;
  Assert.AreEqual(5, LAceptados, '.dpr, 2 .pas, .dproj y .res');
  Assert.AreEqual(5, TPlanArchivado.AplicarPlan(LPlanes[0]));
  Assert.IsTrue(TFile.Exists(Ruta('_Archivados\proy\Proy.dpr')));
  Assert.IsFalse(TFile.Exists(Ruta('proy\P1.pas')));

  // Un id que no existe sale rechazado, sin tirar abajo el resto.
  LPlanes := TPlanArchivado.PlanificarIds(TArray<Integer>.Create(999999));
  Assert.AreEqual('', LPlanes[0].Raiz, 'plan sin raíz');
  Assert.IsTrue(ContainsText(LPlanes[0].Movimientos[0].Motivo, 'ya no está en el índice'));
  Assert.AreEqual(0, TPlanArchivado.AplicarPlan(LPlanes[0]), 'un plan sin raíz no mueve nada');
end;

procedure TTestsArchivarUnidades.ElGrupoSeArchivaConSusProyectosYSeRevierteIgual;
var
  LPlan: TArray<TMovimientoArchivo>;
  LMovimiento: TMovimientoArchivo;
  LGrupo, LProyecto, LDproj: string;
begin
  LGrupo := TFile.ReadAllText(Ruta('grupos\Todo.groupproj'));
  LProyecto := TFile.ReadAllText(Ruta('otro\Otro.dpr'));
  LDproj := TFile.ReadAllText(Ruta('otro\Otro.dproj'));

  // Solo el proyecto: lo nombra el grupo. Con el grupo en la misma llamada, el grupo ya no es obstáculo.
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('otro\Otro.dpr')));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'lo nombra'), 'solo: ' + LPlan[0].Motivo);
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz,
    TArray<string>.Create(Ruta('otro\Otro.dpr'), Ruta('grupos\Todo.groupproj')));
  for LMovimiento in LPlan do
    Assert.AreEqual('', LMovimiento.Motivo, LMovimiento.Desde);
  Assert.AreEqual(3, Integer(Length(LPlan)), '.dpr, su .dproj y el .groupproj');
  Assert.AreEqual(3, TPlanArchivado.Aplicar(FRaiz, 'archivado', LPlan));
  Assert.IsFalse(TFile.Exists(Ruta('grupos\Todo.groupproj')));
  Assert.IsTrue(TFile.Exists(Ruta('_Archivados\grupos\Todo.groupproj')), 'el grupo está en _Archivados con su estructura');
  Assert.IsTrue(TFile.Exists(Ruta('_Archivados\otro\Otro.dproj')));

  // Revertir: con las rutas originales vuelve todo a su sitio, con el mismo contenido.
  LPlan := TPlanArchivado.PlanificarRestauracion(FRaiz,
    TArray<string>.Create(Ruta('otro\Otro.dpr'), Ruta('grupos\Todo.groupproj')));
  Assert.AreEqual(3, Integer(Length(LPlan)));
  Assert.AreEqual(3, TPlanArchivado.Aplicar(FRaiz, 'restaurado', LPlan));
  Assert.AreEqual(LGrupo, TFile.ReadAllText(Ruta('grupos\Todo.groupproj')), 'el grupo vuelve igual');
  Assert.AreEqual(LProyecto, TFile.ReadAllText(Ruta('otro\Otro.dpr')), 'el .dpr vuelve igual');
  Assert.AreEqual(LDproj, TFile.ReadAllText(Ruta('otro\Otro.dproj')), 'el .dproj vuelve igual');
  Assert.IsFalse(TFile.Exists(Ruta('_Archivados\otro\Otro.dproj')), 'en _Archivados ya no queda');
  // Lo que quedó escrito: archivar y restaurar, para tener el historial completo.
  Assert.IsTrue(ContainsText(TFile.ReadAllText(Ruta('_Archivados\movimientos.txt')), 'restaurado|'), 'el registro anota la restauración');
end;

procedure TTestsArchivarUnidades.UnaUnidadRechazadaRetieneLasQueEllaUsa;
var
  LPlan: TArray<TMovimientoArchivo>;
  LMovimiento: TMovimientoArchivo;
begin
  // Xa se queda (la usa Ext, que no va en la llamada) y Xa usa a Za: mover Za la rompería, así que Za se queda también.
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('cad\Xa.pas'), Ruta('cad\Za.pas')));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'la usan'), 'Xa: ' + LPlan[0].Motivo);
  Assert.IsTrue(ContainsText(LPlan[1].Motivo, 'la usan'), 'Za se queda porque Xa se queda: ' + LPlan[1].Motivo);

  // Con toda la cadena en la llamada, las tres pueden irse juntas.
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz,
    TArray<string>.Create(Ruta('cad\Ext.pas'), Ruta('cad\Xa.pas'), Ruta('cad\Za.pas')));
  Assert.AreEqual(3, Integer(Length(LPlan)));
  for LMovimiento in LPlan do
    Assert.AreEqual('', LMovimiento.Motivo, LMovimiento.Desde);
end;

procedure TTestsArchivarUnidades.GruposYPaquetesEnAnsiNoRompenElPlan;
var
  LPlan: TArray<TMovimientoArchivo>;
begin
  // Antes lanzaba «No mapping for the Unicode character...» al leer un .groupproj o .dpk que no era UTF-8.
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('ansi\Libre.dpr')));
  Assert.AreEqual('', LPlan[0].Motivo, 'nadie lo nombra: se puede archivar');
end;

procedure TTestsArchivarUnidades.UnCompiladoRecienteImpideArchivarElProyecto;
var
  LPlan: TArray<TMovimientoArchivo>;
begin
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('viejo\Viejo.dpr')));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'compilado'), LPlan[0].Motivo);

  // El mismo compilado, pero de hace más de 90 días: ya no hace pensar que el proyecto vive.
  TFile.SetLastWriteTime(Ruta('viejo\Viejo.exe'), IncDay(Now, -(TPlanArchivado.DiasCompiladoVivo + 10)));
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('viejo\Viejo.dpr')));
  Assert.AreEqual('', LPlan[0].Motivo);
end;

procedure TTestsArchivarUnidades.NoSobrescribeUnDestinoExistente;
var
  LPlan: TArray<TMovimientoArchivo>;
begin
  Escribir(Ruta('_Archivados\src\Suelta.pas'), 'unit Otra;');
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Suelta.pas')));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'ya existe el destino'), LPlan[0].Motivo);
  Assert.AreEqual(0, TPlanArchivado.Aplicar(FRaiz, 'archivado', LPlan), 'no mueve nada');
  Assert.IsTrue(TFile.Exists(Ruta('src\Suelta.pas')), 'el original sigue donde estaba');
  Assert.AreEqual('unit Otra;', TFile.ReadAllText(Ruta('_Archivados\src\Suelta.pas'), TEncoding.UTF8).Trim,
    'el destino no se ha tocado');
end;

procedure TTestsArchivarUnidades.ElForzadoArchivaLoUsadoPeroNoLoSeguro;
var
  LPlan: TArray<TMovimientoArchivo>;
begin
  // Dos la usa Uno, que se queda: sin forzar no se va; forzado, sí, y se anota como cualquier archivado.
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Dos.pas')));
  Assert.IsTrue(ContainsText(LPlan[0].Motivo, 'la usan'), LPlan[0].Motivo);
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('src\Dos.pas')), False, True);
  Assert.AreEqual('', LPlan[0].Motivo, 'forzado: la unidad usada por otra se archiva');
  Assert.AreEqual(1, TPlanArchivado.Aplicar(FRaiz, 'archivado', LPlan));
  Assert.IsTrue(TFile.Exists(Ruta('_Archivados\src\Dos.pas')));
  // Lo de seguridad no se salta: vendor\ sigue bloqueado aunque se fuerce.
  LPlan := TPlanArchivado.Planificar(FTrabajoId, FRaiz, TArray<string>.Create(Ruta('vendor\Ajena.pas')), False, True);
  Assert.IsTrue(LPlan[0].Motivo <> '', 'forzado no salta la seguridad');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsArchivarUnidades);

end.
