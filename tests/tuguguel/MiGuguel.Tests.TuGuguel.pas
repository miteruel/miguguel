// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.TuGuguel;

// Nivel 1 de TuGuguel: planificación, cierre de dependencias, copia y generación de archivos. Sin base de datos,
// sin red y sin compilador: todo ocurre en un árbol temporal de .pas que la propia prueba crea.

interface

uses
  DUnitX.TestFramework,
  Winapi.Windows,
  MiGuguel.Nucleo.TuGuguel;

type
  [TestFixture]
  TTestsTuGuguel = class
  strict private
    FTemporal: string;
    FRaiz: string;
    function Fijar(const ANombre: string; const AGrupos: TArray<string>; out APlan: TPlanTuGuguel): Boolean;
    procedure Escribir(const ARuta, ATexto: string);
    function Hash(const ARuta: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure NombreInvalidoSeRechaza;
    [Test] procedure NombreValidoSeAcepta;
    [Test] procedure DestinoExistenteSeRechaza;
    [Test] procedure GrupoInexistenteSeRechaza;
    [Test] procedure CierreBaseIncluyeTransitivas;
    [Test] procedure UsesEnComentariosNoCuentan;
    [Test] procedure GrupoAnadeSuCierre;
    [Test] procedure GruposSeLeenDelDpr;
    [Test] procedure RaizDeProyectoAceptaLaRaizYSrc;
    [Test] procedure RaizDeProyectoSinDprDaFalso;
    [Test] procedure MakerAiSoloSeOfreceSiElOrigenTraeLaUnidadYLaBiblioteca;
    [Test] procedure CrearCopiaArchivosIdenticos;
    [Test] procedure CrearEscribeDprConRutasIn;
    [Test] procedure CrearEscribeCompilarCmdConCdYRutasU;
    [Test] procedure CrearNoSobrescribeUnProyecto;
    [Test] procedure ProyectosListaLosCreados;
    [Test] procedure CrearEnlazaSinCopiarArchivos;
    [Test] procedure PlanWebIncluyeSuCierre;
    [Test] procedure PlanWebRechazaGrupos;
    [Test] procedure CrearWebEscribeArranqueDelServidor;
    [Test] procedure CrearWebCopiaElDfmDelServidor;
  end;

  /// <summary>
  /// Nivel 2 de TuGuguel: compila de verdad un proyecto generado con su compilar.cmd (dcc64 con RAD Studio). Usa la
  /// raíz real de MiGuguel solo para leer sus fuentes; el proyecto se escribe en una carpeta temporal.
  /// </summary>
  [TestFixture]
  TTestsTuGuguelCompilacion = class
  strict private
    FTemporal: string;
    function Raiz: string;
    function Ejecutar(const AComando, ADirectorio: string): Cardinal;
    function Leer(const ARuta: string): string;
    function Planificar(const ANombre: string; out APlan: TPlanTuGuguel): Boolean;
    function Pedir(const AUrl: string; out ACodigo: Integer; out ACuerpo: string): Boolean;
    function Lanzar(const AExe, ADirectorio: string; out AProceso: TProcessInformation): Boolean;
    function Enviar(const AUrl, ACuerpo: string; out ACodigo: Integer): Boolean;
    /// <summary>
    /// POST de un mensaje JSON (MCP). AOrigen vacío: sin cabecera Origin, como un cliente que no es navegador.
    /// AAutorizacion: la cabecera Authorization («Bearer ...»), o vacío para no mandarla.
    /// </summary>
    function EnviarJson(const AUrl, ACuerpo, AOrigen: string; out ACodigo: Integer; out ARespuesta: string;
      const AAutorizacion: string = ''): Boolean;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure CompilarProyectoGeneradoDaOkYEjecuta;
    [Test] procedure SinRadStudioEnBdsLoDice;
    [Test] procedure UnidadRotaDaFalloYLoRegistra;
    [Test] procedure CompilarEnlazadoConGrupoIaDaOk;
    [Test] procedure CompilarEnlazadoConGrupoMakerAiDaOk;
    [Test] procedure ProyectoWebRespondeEn6969;
    [Test] procedure ProyectoCustomBuscaEn6969;
  end;
implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.SysUtils,
  System.Hash,
  System.Classes,
  System.NetEncoding,
  System.JSON,
  System.RegularExpressions,
  IdHTTP,
  IdException;

const
  // Carpeta de proyectos por defecto: la prueba la sustituye y la restaura al terminar.
  CarpetaPorDefecto = 'E:\proyectos-tuguguel';

function Cuantos(const AValores: TArray<string>): Integer;
begin
  Result := Integer(Length(AValores));
end;

function CuantosGrupos(const AValores: TArray<TGrupoTuGuguel>): Integer;
begin
  Result := Integer(Length(AValores));
end;

procedure TTestsTuGuguel.Preparar;
begin
  FTemporal := TPath.Combine(TPath.GetTempPath, 'miguguel-tuguguel-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FTemporal, 'MiGuguel');
  TDirectory.CreateDirectory(FTemporal);
  TTuGuguel.FijarCarpeta(TPath.Combine(FTemporal, 'proyectos'));

  // Árbol mínimo de MiGuguel. Base: Configuracion -> Listas; Conexion -> Bloqueos (transitiva); Registro.
  // Otra y Otro2 solo entran con el grupo «calidad».
  Escribir(TPath.Combine(FRaiz, 'MiGuguel.dpr'),
    'program MiGuguel;' + sLineBreak + sLineBreak + 'uses' + sLineBreak +
    '{$IFNDEF SIN_CALIDAD}' + sLineBreak +
    '  MiGuguel.Nucleo.Otra in ''src\Nucleo\MiGuguel.Nucleo.Otra.pas'',' + sLineBreak +
    '{$ENDIF}' + sLineBreak +
    '  MiGuguel.Nucleo.Registro in ''src\Nucleo\MiGuguel.Nucleo.Registro.pas'';' + sLineBreak + sLineBreak +
    'begin' + sLineBreak + 'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Nucleo\MiGuguel.Nucleo.Configuracion.pas'),
    'unit MiGuguel.Nucleo.Configuracion;' + sLineBreak + 'interface' + sLineBreak + 'uses' + sLineBreak +
    '  MiGuguel.Nucleo.Listas;' + sLineBreak + 'implementation' + sLineBreak + 'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Nucleo\MiGuguel.Nucleo.Listas.pas'),
    'unit MiGuguel.Nucleo.Listas;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Datos\MiGuguel.Datos.Conexion.pas'),
    'unit MiGuguel.Datos.Conexion;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'uses' + sLineBreak + '  MiGuguel.Datos.Bloqueos;' + sLineBreak + 'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Datos\MiGuguel.Datos.Bloqueos.pas'),
    'unit MiGuguel.Datos.Bloqueos;' + sLineBreak + 'interface' + sLineBreak + 'uses' + sLineBreak +
    '  System.SysUtils;' + sLineBreak + 'implementation' + sLineBreak + 'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Nucleo\MiGuguel.Nucleo.Registro.pas'),
    'unit MiGuguel.Nucleo.Registro;' + sLineBreak + 'interface' + sLineBreak + 'uses' + sLineBreak +
    '  System.SysUtils; // uses MiGuguel.Nucleo.Otro2;' + sLineBreak +
    '{ uses MiGuguel.Nucleo.Otro2; }' + sLineBreak + 'implementation' + sLineBreak + 'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Nucleo\MiGuguel.Nucleo.Otra.pas'),
    'unit MiGuguel.Nucleo.Otra;' + sLineBreak + 'interface' + sLineBreak + 'uses' + sLineBreak +
    '  MiGuguel.Nucleo.Otro2;' + sLineBreak + 'implementation' + sLineBreak + 'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Nucleo\MiGuguel.Nucleo.Otro2.pas'),
    'unit MiGuguel.Nucleo.Otro2;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Web\MiGuguel.Web.Minimo.Servidor.pas'),
    'unit MiGuguel.Web.Minimo.Servidor;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'uses' + sLineBreak + '  MiGuguel.Web.Minimo.Enrutador;' + sLineBreak + 'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Web\MiGuguel.Web.Minimo.Enrutador.pas'),
    'unit MiGuguel.Web.Minimo.Enrutador;' + sLineBreak + 'interface' + sLineBreak + 'uses' + sLineBreak +
    '  MiGuguel.Web.Rutas;' + sLineBreak + 'implementation' + sLineBreak + 'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Web\MiGuguel.Web.Rutas.pas'),
    'unit MiGuguel.Web.Rutas;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'end.' + sLineBreak);
  Escribir(TPath.Combine(FRaiz, 'src\Web\MiGuguel.Web.Minimo.Servidor.dfm'), 'object ModuloMinimo: TModuloMinimo' + sLineBreak + 'end' + sLineBreak);
end;

procedure TTestsTuGuguel.Limpiar;
begin
  TTuGuguel.FijarCarpeta(CarpetaPorDefecto);
  if TDirectory.Exists(FTemporal) then
    TDirectory.Delete(FTemporal, True);
end;

function TTestsTuGuguel.Fijar(const ANombre: string; const AGrupos: TArray<string>; out APlan: TPlanTuGuguel): Boolean;
var
  LMotivo: string;
begin
  Result := TTuGuguel.Planificar(FRaiz, ANombre, AGrupos, APlan, LMotivo);
end;

procedure TTestsTuGuguel.Escribir(const ARuta, ATexto: string);
begin
  TDirectory.CreateDirectory(ExtractFilePath(ARuta));
  TFile.WriteAllText(ARuta, ATexto, TEncoding.UTF8);
end;

function TTestsTuGuguel.Hash(const ARuta: string): string;
begin
  Result := THashSHA2.GetHashString(TFile.ReadAllText(ARuta, TEncoding.ANSI));
end;

procedure TTestsTuGuguel.NombreInvalidoSeRechaza;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
  LNombre: string;
begin
  for LNombre in ['', '1abc', 'mi-proyecto', 'mi proyecto', 'año', StringOfChar('a', 41)] do
  begin
    Assert.IsFalse(TTuGuguel.Planificar(FRaiz, LNombre, [], LPlan, LMotivo), 'debía rechazar «' + LNombre + '»');
    Assert.IsTrue(LMotivo <> '', 'sin motivo para «' + LNombre + '»');
  end;
end;

procedure TTestsTuGuguel.NombreValidoSeAcepta;
var
  LPlan: TPlanTuGuguel;
begin
  Assert.IsTrue(Fijar('mi_proyecto1', [], LPlan));
  Assert.AreEqual(TPath.Combine(TTuGuguel.Carpeta, 'mi_proyecto1'), LPlan.Destino);
end;

procedure TTestsTuGuguel.DestinoExistenteSeRechaza;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
begin
  TDirectory.CreateDirectory(TPath.Combine(TTuGuguel.Carpeta, 'ya_existe'));
  Assert.IsFalse(TTuGuguel.Planificar(FRaiz, 'ya_existe', [], LPlan, LMotivo));
  Assert.IsTrue(Pos('Ya existe', LMotivo) > 0, LMotivo);
end;

procedure TTestsTuGuguel.GrupoInexistenteSeRechaza;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
begin
  Assert.IsFalse(TTuGuguel.Planificar(FRaiz, 'proy', ['nada'], LPlan, LMotivo));
  Assert.IsTrue(Pos('nada', LMotivo) > 0, LMotivo);
end;

procedure TTestsTuGuguel.CierreBaseIncluyeTransitivas;
var
  LPlan: TPlanTuGuguel;
  LEsperadas: TArray<string>;
  I: Integer;
begin
  Assert.IsTrue(Fijar('base', [], LPlan));
  LEsperadas := ['MiGuguel.Datos.Bloqueos', 'MiGuguel.Datos.Conexion', 'MiGuguel.Nucleo.Configuracion',
    'MiGuguel.Nucleo.Listas', 'MiGuguel.Nucleo.Registro'];
  Assert.AreEqual(Cuantos(LEsperadas), Cuantos(LPlan.Unidades), 'número de unidades');
  for I := 0 to Integer(High(LEsperadas)) do
    Assert.AreEqual(LEsperadas[I], LPlan.Unidades[I]);
  Assert.AreEqual(TPath.Combine('Datos', 'MiGuguel.Datos.Bloqueos.pas'), LPlan.Archivos[0]);
end;

procedure TTestsTuGuguel.UsesEnComentariosNoCuentan;
var
  LPlan: TPlanTuGuguel;
  LUnidad: string;
begin
  // Registro menciona Otro2 solo en comentarios: sin grupo, Otro2 no debe entrar.
  Assert.IsTrue(Fijar('sin_comentarios', [], LPlan));
  for LUnidad in LPlan.Unidades do
    Assert.AreNotEqual('MiGuguel.Nucleo.Otro2', LUnidad);
end;

procedure TTestsTuGuguel.GrupoAnadeSuCierre;
var
  LPlan: TPlanTuGuguel;
  LUnidades: string;
begin
  Assert.IsTrue(Fijar('con_calidad', ['calidad'], LPlan));
  LUnidades := ';' + string.Join(';', LPlan.Unidades) + ';';
  Assert.IsTrue(Pos(';MiGuguel.Nucleo.Otra;', LUnidades) > 0, 'falta Otra: ' + LUnidades);
  Assert.IsTrue(Pos(';MiGuguel.Nucleo.Otro2;', LUnidades) > 0, 'falta Otro2 (transitiva del grupo): ' + LUnidades);
end;

procedure TTestsTuGuguel.GruposSeLeenDelDpr;
var
  LGrupos: TArray<TGrupoTuGuguel>;
begin
  LGrupos := TTuGuguel.Grupos(FRaiz);
  Assert.AreEqual(1, CuantosGrupos(LGrupos), 'solo hay un bloque SIN_ en el dpr de prueba');
  Assert.AreEqual('calidad', LGrupos[0].Nombre);
  Assert.AreEqual(1, Cuantos(LGrupos[0].Unidades));
  Assert.AreEqual('miguguel.nucleo.otra', LGrupos[0].Unidades[0]);
end;

procedure TTestsTuGuguel.RaizDeProyectoAceptaLaRaizYSrc;
var
  LRaiz: string;
begin
  Assert.IsTrue(TTuGuguel.RaizDeProyecto(FRaiz, LRaiz), 'la raíz del proyecto');
  Assert.AreEqual(FRaiz, LRaiz);
  // El trabajo «miguguel» que indexa solo src\ (lo que daba el 500 de /tuguguel).
  Assert.IsTrue(TTuGuguel.RaizDeProyecto(TPath.Combine(FRaiz, 'src') + '\', LRaiz), 'src\');
  Assert.AreEqual(FRaiz, LRaiz);
end;

procedure TTestsTuGuguel.RaizDeProyectoSinDprDaFalso;
var
  LRaiz: string;
begin
  Assert.IsFalse(TTuGuguel.RaizDeProyecto(TPath.Combine(FRaiz, 'src\Nucleo'), LRaiz), 'dos niveles por debajo');
  Assert.AreEqual('', LRaiz);
  Assert.IsFalse(TTuGuguel.RaizDeProyecto('', LRaiz), 'vacía');
end;

procedure TTestsTuGuguel.MakerAiSoloSeOfreceSiElOrigenTraeLaUnidadYLaBiblioteca;
var
  LGrupos: TArray<TGrupoTuGuguel>;
  LPlan: TPlanTuGuguel;
  LMotivo: string;
begin
  Assert.AreEqual(1, CuantosGrupos(TTuGuguel.Grupos(FRaiz)), 'sin la unidad ni vendor, solo el grupo del .dpr');
  // Solo la unidad, sin la biblioteca de terceros: el proyecto no compilaría, así que no se ofrece.
  Escribir(TPath.Combine(FRaiz, 'src\Semantica\MiGuguel.Semantica.MakerAi.pas'),
    'unit MiGuguel.Semantica.MakerAi;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.' + sLineBreak);
  Assert.AreEqual(1, CuantosGrupos(TTuGuguel.Grupos(FRaiz)), 'sin vendor no se ofrece');
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'vendor\MakerAi-13\Source'));
  LGrupos := TTuGuguel.Grupos(FRaiz);
  Assert.AreEqual(2, CuantosGrupos(LGrupos), 'con la unidad y vendor sí');
  Assert.AreEqual('makerai', LGrupos[1].Nombre);
  Assert.IsTrue(TTuGuguel.Planificar(FRaiz, 'con_makerai', ['makerai'], LPlan, LMotivo), LMotivo);
  Assert.IsTrue(Pos(';MiGuguel.Semantica.MakerAi;', ';' + string.Join(';', LPlan.Unidades) + ';') > 0,
    'el plan lleva la unidad de MakerAI');
end;

procedure TTestsTuGuguel.CrearCopiaArchivosIdenticos;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
  I: Integer;
begin
  Assert.IsTrue(Fijar('copia', [], LPlan));
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  for I := 0 to Integer(High(LPlan.Archivos)) do
    Assert.AreEqual(Hash(TPath.Combine(TPath.Combine(FRaiz, 'src'), LPlan.Archivos[I])),
      Hash(TPath.Combine(TPath.Combine(LPlan.Destino, 'src'), LPlan.Archivos[I])),
      'archivo distinto: ' + LPlan.Archivos[I]);
end;

procedure TTestsTuGuguel.CrearEscribeDprConRutasIn;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
  LDpr: string;
begin
  Assert.IsTrue(Fijar('dpr', [], LPlan));
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  LDpr := TFile.ReadAllText(TPath.Combine(LPlan.Destino, 'dpr.dpr'), TEncoding.UTF8);
  Assert.IsTrue(Pos('MiGuguel.Nucleo.Listas in ''src\Nucleo\MiGuguel.Nucleo.Listas.pas''', LDpr) > 0, LDpr);
  Assert.IsTrue(Pos('{$APPTYPE CONSOLE}', LDpr) > 0);
end;

procedure TTestsTuGuguel.CrearEscribeCompilarCmdConCdYRutasU;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
  LCmd: string;
begin
  Assert.IsTrue(Fijar('cmd', [], LPlan));
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  LCmd := TFile.ReadAllText(TPath.Combine(LPlan.Destino, 'compilar.cmd'), TEncoding.ANSI);
  Assert.IsTrue(Pos('cd /d "%~dp0"', LCmd) > 0, 'falta el cd a la carpeta del proyecto');
  Assert.IsTrue(Pos('-U', LCmd) > 0, 'falta la opción -U');
  Assert.IsTrue(Pos('src\Nucleo', LCmd) > 0, 'falta src\Nucleo en -U');
  Assert.IsTrue(Pos('src\Datos', LCmd) > 0, 'falta src\Datos en -U');
  Assert.IsTrue(Pos(' cmd.dpr', LCmd) > 0, 'el compilar.cmd debe compilar cmd.dpr');
end;

procedure TTestsTuGuguel.CrearNoSobrescribeUnProyecto;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
begin
  Assert.IsTrue(Fijar('una_vez', [], LPlan));
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  Assert.IsFalse(TTuGuguel.Crear(LPlan, LMotivo));
  Assert.IsTrue(Pos('Ya existe', LMotivo) > 0, LMotivo);
end;

procedure TTestsTuGuguel.ProyectosListaLosCreados;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
  LLista: TArray<string>;
begin
  Assert.AreEqual(0, Cuantos(TTuGuguel.Proyectos));
  Assert.IsTrue(Fijar('listado', [], LPlan));
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  LLista := TTuGuguel.Proyectos;
  Assert.AreEqual(1, Cuantos(LLista));
  Assert.AreEqual('listado', LLista[0]);
end;

function TTestsTuGuguelCompilacion.Raiz: string;
begin
  // El ejecutable de pruebas está en tests\tuguguel: la raíz de MiGuguel son dos niveles más arriba.
  Result := ExpandFileName(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\..'));
end;

function TTestsTuGuguelCompilacion.Ejecutar(const AComando, ADirectorio: string): Cardinal;
var
  LInfo: TStartupInfo;
  LProceso: TProcessInformation;
  LLinea: string;
begin
  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.cb := SizeOf(LInfo);
  LInfo.dwFlags := STARTF_USESHOWWINDOW;
  LInfo.wShowWindow := SW_HIDE;
  LLinea := 'cmd.exe /c "' + AComando + '"';
  Assert.IsTrue(CreateProcess(nil, PChar(LLinea), nil, nil, False, 0, nil, PChar(ADirectorio), LInfo, LProceso),
    'no se pudo lanzar: ' + AComando);
  try
    WaitForSingleObject(LProceso.hProcess, 300000);
    GetExitCodeProcess(LProceso.hProcess, Result);
  finally
    CloseHandle(LProceso.hThread);
    CloseHandle(LProceso.hProcess);
  end;
end;

function TTestsTuGuguelCompilacion.Leer(const ARuta: string): string;
begin
  Result := TFile.ReadAllText(ARuta, TEncoding.ANSI);
end;

function TTestsTuGuguelCompilacion.Planificar(const ANombre: string; out APlan: TPlanTuGuguel): Boolean;
var
  LMotivo: string;
begin
  Result := TTuGuguel.Planificar(Raiz, ANombre, [], APlan, LMotivo);
  Assert.IsTrue(Result, LMotivo);
end;

procedure TTestsTuGuguelCompilacion.Preparar;
begin
  FTemporal := TPath.Combine(TPath.GetTempPath, 'miguguel-tuguguel-comp-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FTemporal);
  TTuGuguel.FijarCarpeta(TPath.Combine(FTemporal, 'proyectos'));
end;

procedure TTestsTuGuguelCompilacion.Limpiar;
begin
  TTuGuguel.FijarCarpeta(CarpetaPorDefecto);
  if TDirectory.Exists(FTemporal) then
    TDirectory.Delete(FTemporal, True);
end;

procedure TTestsTuGuguelCompilacion.CompilarProyectoGeneradoDaOkYEjecuta;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
  LEjecucion: string;
  LCodigo: Cardinal;
begin
  Assert.IsTrue(TFile.Exists(TPath.Combine(Raiz, 'src\Nucleo\MiGuguel.Nucleo.Configuracion.pas')),
    'no se encuentra la raíz de MiGuguel: ' + Raiz);
  Assert.IsTrue(Planificar('compila_ok', LPlan));
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);

  Ejecutar('"' + TPath.Combine(LPlan.Destino, 'compilar.cmd') + '"', LPlan.Destino);
  Assert.AreEqual('ok', Trim(Leer(TPath.Combine(LPlan.Destino, 'salida\estado.txt'))),
    'estado tras compilar: ' + Leer(TPath.Combine(LPlan.Destino, 'salida\compilacion.log')));
  Assert.IsTrue(TFile.Exists(TPath.Combine(LPlan.Destino, 'compila_ok.exe')), 'no se generó el ejecutable');

  LCodigo := Ejecutar('"' + TPath.Combine(LPlan.Destino, 'compila_ok.exe') + '" > "' + TPath.Combine(LPlan.Destino, 'salida\ejecucion.txt') + '"', LPlan.Destino);
  LEjecucion := Leer(TPath.Combine(LPlan.Destino, 'salida\ejecucion.txt'));
  Assert.AreEqual(Cardinal(0), LCodigo, 'código de salida del ejecutable (salida: [' + LEjecucion + '])');
  Assert.IsTrue(Pos('generado con TuGuguel', LEjecucion) > 0, 'salida del ejecutable: ' + LEjecucion);
end;

procedure TTestsTuGuguelCompilacion.SinRadStudioEnBdsLoDice;
var
  LPlan: TPlanTuGuguel;
  LMotivo, LAntes: string;
begin
  Assert.IsTrue(Planificar('compila_sin_bds', LPlan));
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  // El compilar.cmd hereda las variables de este proceso: se le da una carpeta con paréntesis donde no hay nada.
  LAntes := GetEnvironmentVariable('BDS');
  SetEnvironmentVariable('BDS', PChar(TPath.Combine(FTemporal, 'no hay (x86)')));
  try
    Ejecutar('"' + TPath.Combine(LPlan.Destino, 'compilar.cmd') + '"', LPlan.Destino);
  finally
    if LAntes = '' then
      SetEnvironmentVariable('BDS', nil)
    else
      SetEnvironmentVariable('BDS', PChar(LAntes));
  end;
  Assert.AreEqual('fallo', Trim(Leer(TPath.Combine(LPlan.Destino, 'salida\estado.txt'))));
  Assert.IsTrue(Pos('no hay (x86)', Leer(TPath.Combine(LPlan.Destino, 'salida\compilacion.log'))) > 0,
    'el log dice dónde ha buscado');
end;

procedure TTestsTuGuguelCompilacion.UnidadRotaDaFalloYLoRegistra;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
begin
  Assert.IsTrue(Planificar('compila_roto', LPlan));
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  // Se rompe una unidad del proyecto generado, nunca la fuente de MiGuguel.
  TFile.WriteAllText(TPath.Combine(LPlan.Destino, 'src\Nucleo\MiGuguel.Nucleo.Listas.pas'),
    'unit MiGuguel.Nucleo.Listas;' + sLineBreak + 'interface' + sLineBreak + 'esto no compila;' + sLineBreak +
    'implementation' + sLineBreak + 'end.' + sLineBreak, TEncoding.UTF8);

  Ejecutar('"' + TPath.Combine(LPlan.Destino, 'compilar.cmd') + '"', LPlan.Destino);
  Assert.AreEqual('fallo', Trim(Leer(TPath.Combine(LPlan.Destino, 'salida\estado.txt'))));
  Assert.IsTrue(Pos('Error', Leer(TPath.Combine(LPlan.Destino, 'salida\compilacion.log'))) > 0,
    'el log no registra el error de compilación');
end;
procedure TTestsTuGuguel.CrearEnlazaSinCopiarArchivos;
var
  LPlan: TPlanTuGuguel;
  LMotivo, LDpr, LOrigen: string;
begin
  Assert.IsTrue(Fijar('enlazado', [], LPlan));
  LPlan.Enlazar := True;
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  Assert.IsFalse(TDirectory.Exists(TPath.Combine(LPlan.Destino, 'src')), 'el modo enlace no debe copiar archivos');
  LOrigen := TPath.Combine(IncludeTrailingPathDelimiter(FRaiz) + 'src', 'Nucleo\MiGuguel.Nucleo.Listas.pas');
  LDpr := TFile.ReadAllText(TPath.Combine(LPlan.Destino, 'enlazado.dpr'), TEncoding.UTF8);
  Assert.IsTrue(Pos(LOrigen, LDpr) > 0, 'el .dpr debe apuntar al original: ' + LDpr);
end;

procedure TTestsTuGuguelCompilacion.CompilarEnlazadoConGrupoIaDaOk;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
begin
  // El grupo ia trae MakerAI (vendor): el proyecto debe compilar con las rutas de vendor.
  Assert.IsTrue(TTuGuguel.Planificar(Raiz, 'con_ia', ['ia'], LPlan, LMotivo), LMotivo);
  LPlan.Enlazar := True;
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  Ejecutar('"' + TPath.Combine(LPlan.Destino, 'compilar.cmd') + '"', LPlan.Destino);
  Assert.AreEqual('ok', Trim(Leer(TPath.Combine(LPlan.Destino, 'salida\estado.txt'))),
    'estado tras compilar: ' + Leer(TPath.Combine(LPlan.Destino, 'salida\compilacion.log')));
end;
procedure TTestsTuGuguelCompilacion.CompilarEnlazadoConGrupoMakerAiDaOk;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
begin
  // El grupo virtual makerai: la unidad de MakerAI y la biblioteca de vendor, con sus rutas en compilar.cmd.
  Assert.IsTrue(TTuGuguel.Planificar(Raiz, 'con_makerai', ['makerai'], LPlan, LMotivo), LMotivo);
  LPlan.Enlazar := True;
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  Ejecutar('"' + TPath.Combine(LPlan.Destino, 'compilar.cmd') + '"', LPlan.Destino);
  Assert.AreEqual('ok', Trim(Leer(TPath.Combine(LPlan.Destino, 'salida\estado.txt'))),
    'estado tras compilar: ' + Leer(TPath.Combine(LPlan.Destino, 'salida\compilacion.log')));
end;

procedure TTestsTuGuguel.PlanWebIncluyeSuCierre;
var
  LPlan: TPlanTuGuguel;
  LMotivo, LUnidades: string;
begin
  Assert.IsTrue(TTuGuguel.Planificar(FRaiz, 'web_fixture', [], LPlan, LMotivo, True), LMotivo);
  Assert.IsTrue(LPlan.Web);
  Assert.AreEqual(6969, LPlan.Puerto);
  Assert.AreEqual(3, Cuantos(LPlan.Unidades), 'servidor, enrutador y registro de rutas');
  LUnidades := ';' + string.Join(';', LPlan.Unidades) + ';';
  Assert.IsTrue(Pos(';MiGuguel.Web.Minimo.Servidor;', LUnidades) > 0, LUnidades);
  Assert.IsTrue(Pos(';MiGuguel.Web.Minimo.Enrutador;', LUnidades) > 0, LUnidades);
  Assert.IsTrue(Pos(';MiGuguel.Web.Rutas;', LUnidades) > 0, LUnidades);
  Assert.IsTrue(Pos(';MiGuguel.Nucleo.Listas;', LUnidades) = 0, 'la web mínima no lleva la base de consola');
end;

procedure TTestsTuGuguel.PlanWebRechazaGrupos;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
begin
  Assert.IsFalse(TTuGuguel.Planificar(FRaiz, 'web_grupos', ['calidad'], LPlan, LMotivo, True));
  Assert.IsTrue(Pos('no llevan grupos', LMotivo) > 0, LMotivo);
end;

procedure TTestsTuGuguel.CrearWebEscribeArranqueDelServidor;
var
  LPlan: TPlanTuGuguel;
  LMotivo, LDpr: string;
begin
  Assert.IsTrue(TTuGuguel.Planificar(FRaiz, 'web_dpr', [], LPlan, LMotivo, True), LMotivo);
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  LDpr := TFile.ReadAllText(TPath.Combine(LPlan.Destino, 'web_dpr.dpr'), TEncoding.UTF8);
  Assert.IsTrue(Pos('TServidorMinimo.Create(6969)', LDpr) > 0, LDpr);
  Assert.IsTrue(Pos('MiGuguel.Web.Minimo.Servidor in ', LDpr) > 0, LDpr);
end;

function TTestsTuGuguelCompilacion.Pedir(const AUrl: string; out ACodigo: Integer; out ACuerpo: string): Boolean;
var
  LHttp: TIdHTTP;
begin
  ACodigo := 0;
  ACuerpo := '';
  LHttp := TIdHTTP.Create(nil);
  try
    try
      ACuerpo := LHttp.Get(AUrl);
      ACodigo := LHttp.ResponseCode;
      Result := True;
    except
      on E: EIdHTTPProtocolException do
      begin
        // Respuesta con código de error (por ejemplo 404): el servidor sí responde.
        ACodigo := E.ErrorCode;
        ACuerpo := E.ErrorMessage;
        Result := True;
      end;
      on E: Exception do
        // Nadie escucha en esa dirección: la conexión se rechaza.
        Result := False;
    end;
  finally
    LHttp.Free;
  end;
end;
function TTestsTuGuguelCompilacion.EnviarJson(const AUrl, ACuerpo, AOrigen: string; out ACodigo: Integer;
  out ARespuesta: string; const AAutorizacion: string): Boolean;
var
  LHttp: TIdHTTP;
  LDatos: TStringStream;
begin
  ACodigo := 0;
  ARespuesta := '';
  LHttp := TIdHTTP.Create(nil);
  LDatos := TStringStream.Create(ACuerpo, TEncoding.UTF8);
  try
    LHttp.Request.ContentType := 'application/json';
    LHttp.Request.CharSet := 'utf-8';
    if AOrigen <> '' then
      LHttp.Request.CustomHeaders.Values['Origin'] := AOrigen;
    if AAutorizacion <> '' then
      LHttp.Request.CustomHeaders.Values['Authorization'] := AAutorizacion;
    try
      ARespuesta := LHttp.Post(AUrl, LDatos);
      ACodigo := LHttp.ResponseCode;
      Result := True;
    except
      on E: EIdHTTPProtocolException do
      begin
        ACodigo := E.ErrorCode;
        ARespuesta := E.ErrorMessage;
        Result := True;
      end;
      on E: Exception do
        Result := False;
    end;
  finally
    LDatos.Free;
    LHttp.Free;
  end;
end;

function TTestsTuGuguelCompilacion.Enviar(const AUrl, ACuerpo: string; out ACodigo: Integer): Boolean;
var
  LHttp: TIdHTTP;
  LDatos: TStringStream;
begin
  ACodigo := 0;
  LHttp := TIdHTTP.Create(nil);
  LDatos := TStringStream.Create(ACuerpo, TEncoding.UTF8);
  try
    LHttp.Request.ContentType := 'application/x-www-form-urlencoded';
    LHttp.HandleRedirects := False;
    try
      LHttp.Post(AUrl, LDatos);
      ACodigo := LHttp.ResponseCode;
      Result := True;
    except
      on E: EIdHTTPProtocolException do
      begin
        // La redirección 303 tras indexar es la respuesta correcta.
        ACodigo := E.ErrorCode;
        Result := E.ErrorCode = 303;
      end;
      on E: Exception do
        Result := False;
    end;
  finally
    LDatos.Free;
    LHttp.Free;
  end;
end;

function TTestsTuGuguelCompilacion.Lanzar(const AExe, ADirectorio: string; out AProceso: TProcessInformation): Boolean;
var
  LInfo: TStartupInfo;
  LLinea: string;
begin
  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.cb := SizeOf(LInfo);
  LInfo.dwFlags := STARTF_USESHOWWINDOW;
  LInfo.wShowWindow := SW_HIDE;
  LLinea := '"' + AExe + '"';
  Result := CreateProcess(nil, PChar(LLinea), nil, nil, False, 0, nil, PChar(ADirectorio), LInfo, AProceso);
end;

procedure TTestsTuGuguel.CrearWebCopiaElDfmDelServidor;
var
  LPlan: TPlanTuGuguel;
  LMotivo: string;
begin
  // El servidor web tiene formulario: en modo copia el .dfm debe ir junto al .pas, o el compilador no lo encuentra.
  Assert.IsTrue(TTuGuguel.Planificar(FRaiz, 'web_dfm', [], LPlan, LMotivo, True), LMotivo);
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  Assert.IsTrue(TFile.Exists(TPath.Combine(LPlan.Destino, 'src\Web\MiGuguel.Web.Minimo.Servidor.dfm')), 'falta el .dfm');
end;
procedure TTestsTuGuguelCompilacion.ProyectoWebRespondeEn6969;
const
  Url = 'http://127.0.0.1:6969/';
var
  LPlan: TPlanTuGuguel;
  LMotivo, LCuerpo: string;
  LCodigo, I: Integer;
  LSalida: Cardinal;
  LProceso: TProcessInformation;
  LListo: Boolean;
begin
  Assert.IsFalse(Pedir(Url, LCodigo, LCuerpo), 'el puerto 6969 ya está ocupado: para el proceso que lo usa antes de probar');
  Assert.IsTrue(TTuGuguel.Planificar(Raiz, 'web_6969', [], LPlan, LMotivo, True), LMotivo);
  LPlan.Enlazar := True;
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  Ejecutar('"' + TPath.Combine(LPlan.Destino, 'compilar.cmd') + '"', LPlan.Destino);
  Assert.AreEqual('ok', Trim(Leer(TPath.Combine(LPlan.Destino, 'salida\estado.txt'))),
    'estado tras compilar: ' + Leer(TPath.Combine(LPlan.Destino, 'salida\compilacion.log')));

  Assert.IsTrue(Lanzar(TPath.Combine(LPlan.Destino, 'web_6969.exe'), LPlan.Destino, LProceso), 'no se pudo arrancar el servidor');
  try
    LListo := False;
    for I := 1 to 60 do
    begin
      if Pedir(Url, LCodigo, LCuerpo) then
      begin
        LListo := True;
        Break;
      end;
      Sleep(250);
    end;
    GetExitCodeProcess(LProceso.hProcess, LSalida);
    Assert.IsTrue(LListo, 'el servidor no respondió en 6969 (código del proceso: ' + IntToStr(LSalida) + ', 259 = sigue en marcha)');
    Assert.AreEqual(200, LCodigo);
    Assert.IsTrue(Pos('generado con TuGuguel', LCuerpo) > 0, LCuerpo);
    Assert.IsTrue(Pedir('http://127.0.0.1:6969/estado', LCodigo, LCuerpo) and (LCodigo = 200) and (Pos('Activo', LCuerpo) > 0),
      'la página /estado no responde como se espera');
    Assert.IsTrue(Pedir('http://127.0.0.1:6969/no-existe', LCodigo, LCuerpo) and (LCodigo = 404), 'una ruta inexistente debe dar 404');
    Assert.IsTrue(Pedir('http://127.0.0.1:6969/estaticos/app.css', LCodigo, LCuerpo) and (LCodigo = 200) and (LCuerpo <> ''),
      'el recurso estático debe servirse');
    Assert.IsTrue(Pedir('http://127.0.0.1:6969/estaticos/nada.css', LCodigo, LCuerpo) and (LCodigo = 404), 'un recurso inexistente debe dar 404');
  finally
    TerminateProcess(LProceso.hProcess, 0);
    CloseHandle(LProceso.hThread);
    CloseHandle(LProceso.hProcess);
  end;
end;
procedure TTestsTuGuguelCompilacion.ProyectoCustomBuscaEn6969;
const
  Url = 'http://127.0.0.1:6969/';
  // McpToken de custom.ini: con él, POST /mcp exige «Authorization: Bearer <token>».
  Token = 'prueba-6969';
  ConToken = 'Bearer ' + Token;
var
  LPlan: TPlanTuGuguel;
  LMotivo, LCuerpo: string;
  LCodigo, I: Integer;
  LSalida: Cardinal;
  LProceso: TProcessInformation;
  LListo: Boolean;
  LId: string;
  LJson: TJSONValue;
begin
  Assert.IsFalse(Pedir(Url, LCodigo, LCuerpo), 'el puerto 6969 ya está ocupado: para el proceso que lo usa antes de probar');
  Assert.IsTrue(TTuGuguel.Planificar(Raiz, 'custom_6969', [], LPlan, LMotivo, True, TTuGuguel.ExtrasCustom), LMotivo);
  LPlan.Enlazar := True;
  Assert.IsTrue(TTuGuguel.Crear(LPlan, LMotivo), LMotivo);
  Assert.IsTrue(TFile.Exists(TPath.Combine(LPlan.Destino, 'LEEME.md')), 'el proyecto debe llevar la guía básica');
  Assert.IsTrue(TFile.Exists(TPath.Combine(LPlan.Destino, 'docs\MANUAL_USUARIO.md')), 'el proyecto debe llevar el manual de usuario');
  Assert.IsTrue(TFile.Exists(TPath.Combine(LPlan.Destino, 'docs\MANUAL_PROGRAMADOR.md')), 'el proyecto debe llevar el manual de programador');
  Assert.IsTrue(TFile.Exists(TPath.Combine(LPlan.Destino, 'docs\MANUAL_IA_AVANZADO.md')), 'el proyecto debe llevar el manual de IA');
  Ejecutar('"' + TPath.Combine(LPlan.Destino, 'compilar.cmd') + '"', LPlan.Destino);
  Assert.AreEqual('ok', Trim(Leer(TPath.Combine(LPlan.Destino, 'salida\estado.txt'))),
    'estado tras compilar: ' + Leer(TPath.Combine(LPlan.Destino, 'salida\compilacion.log')));

  TFile.WriteAllText(TPath.Combine(LPlan.Destino, 'custom.ini'), '[Servidor]' + sLineBreak + 'McpToken=' + Token + sLineBreak);
  Assert.IsTrue(Lanzar(TPath.Combine(LPlan.Destino, 'custom_6969.exe'), LPlan.Destino, LProceso), 'no se pudo arrancar el servidor');
  try
    LListo := False;
    for I := 1 to 60 do
    begin
      if Pedir(Url + 'buscar', LCodigo, LCuerpo) then
      begin
        LListo := True;
        Break;
      end;
      Sleep(250);
    end;
    GetExitCodeProcess(LProceso.hProcess, LSalida);
    Assert.IsTrue(LListo, 'el servidor no respondió en 6969 (código del proceso: ' + IntToStr(LSalida) + ', 259 = sigue en marcha)');
    Assert.AreEqual(200, LCodigo);
    Assert.IsTrue(Pos('<form', LCuerpo) > 0, 'la página de búsqueda no tiene formulario');
    Assert.IsTrue(Pedir(Url + 'buscar?q=TBuscador', LCodigo, LCuerpo) and (LCodigo = 200) and (Pos('coincidencias', LCuerpo) > 0),
      'la búsqueda debe responder con el recuento de coincidencias');
    Assert.IsTrue(TFile.Exists(TPath.Combine(LPlan.Destino, 'datos\indice.db')), 'el arranque debe crear la base de datos');
    // Indexar una carpeta real (solo se lee) y buscar en ella.
    Assert.IsTrue(Enviar(Url + 'utilidades/indexar', 'nombre=nucleo&ruta=' + TNetEncoding.URL.Encode(Raiz + '\src\Nucleo'), LCodigo),
      'el formulario de indexar debe responder');
    LListo := False;
    for I := 1 to 240 do
    begin
      if Pedir(Url + 'utilidades', LCodigo, LCuerpo) and (Pos('Terminado', LCuerpo) > 0) then
      begin
        LListo := True;
        Break;
      end;
      Sleep(500);
    end;
    Assert.IsTrue(LListo, 'la indexación debe terminar y verse en /utilidades');
    Assert.IsTrue(Pedir(Url + 'buscar?q=TConfiguracion', LCodigo, LCuerpo) and (Pos(' coincidencias', LCuerpo) > 0) and (Pos('0 coincidencias', LCuerpo) = 0),
      'la búsqueda debe encontrar TConfiguracion en el trabajo indexado');
    // Cada resultado abre su archivo por id.
    LId := TRegEx.Match(LCuerpo, '/archivo\?id=(\d+)').Groups[1].Value;
    Assert.AreNotEqual('', LId, 'los resultados deben enlazar /archivo?id=');
    Assert.IsTrue(Pedir(Url + 'archivo?id=' + LId, LCodigo, LCuerpo) and (LCodigo = 200) and (Pos('id="l1"', LCuerpo) > 0),
      '/archivo debe mostrar el archivo con sus líneas');
    Assert.IsTrue(Pedir(Url + 'archivo?id=999999', LCodigo, LCuerpo) and (LCodigo = 404), 'un id que no está da 404');
    Assert.IsTrue(Pedir(Url + 'dependencias?unidad=MiGuguel.Nucleo.Configuracion', LCodigo, LCuerpo) and (LCodigo = 200) and
      (Pos('La usan (', LCuerpo) > 0) and (Pos('La usan (0)', LCuerpo) = 0), '/dependencias debe listar quién usa la unidad');
    // API JSON.
    Assert.IsTrue(Pedir(Url + 'api/buscar?q=TConfiguracion', LCodigo, LCuerpo) and (LCodigo = 200), '/api/buscar responde');
    LJson := TJSONObject.ParseJSONValue(LCuerpo);
    try
      Assert.IsTrue((LJson is TJSONObject) and (LJson.GetValue<Integer>('total') > 0), LCuerpo);
    finally
      LJson.Free;
    end;
    Assert.IsTrue(Pedir(Url + 'api/dependencias?unidad=MiGuguel.Nucleo.Configuracion', LCodigo, LCuerpo) and
      (Pos('"usada_por":[{', LCuerpo) > 0), LCuerpo);
    // MCP con token: sin él o con otro, 401; con él, inicializar, listar y llamar; desde otro origen, 403.
    Assert.IsTrue(EnviarJson(Url + 'mcp', '{"jsonrpc":"2.0","id":1,"method":"tools/list"}', '', LCodigo, LCuerpo) and
      (LCodigo = 401), 'sin el token del proyecto no se atiende: ' + IntToStr(LCodigo));
    Assert.IsTrue(EnviarJson(Url + 'mcp', '{"jsonrpc":"2.0","id":1,"method":"tools/list"}', '', LCodigo, LCuerpo,
      'Bearer otro') and (LCodigo = 401), 'con otro token tampoco: ' + IntToStr(LCodigo));
    Assert.IsTrue(EnviarJson(Url + 'mcp', '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}',
      '', LCodigo, LCuerpo, ConToken) and (LCodigo = 200) and (Pos('"protocolVersion":"2025-06-18"', LCuerpo) > 0), LCuerpo);
    Assert.IsTrue(EnviarJson(Url + 'mcp', '{"jsonrpc":"2.0","method":"notifications/initialized"}', '', LCodigo, LCuerpo,
      ConToken) and (LCodigo = 202), 'una notificación se acepta sin cuerpo');
    Assert.IsTrue(EnviarJson(Url + 'mcp', '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"find_usages",' +
      '"arguments":{"name":"TConfiguracionMinima"}}}', '', LCodigo, LCuerpo, ConToken) and (LCodigo = 200) and
      (Pos('"isError":false', LCuerpo) > 0) and (Pos('archivo(s)', LCuerpo) > 0), LCuerpo);
    Assert.IsTrue(EnviarJson(Url + 'mcp', '{"jsonrpc":"2.0","id":3,"method":"tools/list"}', 'http://malo.example', LCodigo,
      LCuerpo, ConToken) and (LCodigo = 403), 'un POST de otro origen no se atiende, ni con el token');
    Assert.IsTrue(Pedir(Url, LCodigo, LCuerpo) and (Pos('Servidor MCP', LCuerpo) > 0) and (Pos('href="/dependencias"', LCuerpo) > 0),
      'el inicio debe presentar el MCP y las dependencias');
  finally
    TerminateProcess(LProceso.hProcess, 0);
    CloseHandle(LProceso.hThread);
    CloseHandle(LProceso.hProcess);
  end;
end;
initialization
  TDUnitX.RegisterTestFixture(TTestsTuGuguel);
  TDUnitX.RegisterTestFixture(TTestsTuGuguelCompilacion);

end.
