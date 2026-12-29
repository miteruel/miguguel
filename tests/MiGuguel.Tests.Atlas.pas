// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Atlas;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>
  /// El cliente del plugin Atlas, con un AtlasServer falso (un .bat que escribe el JSON donde le dice --output): interruptores,
  /// lectura del JSON, reglas permitidas y lo que pasa con una versión o un resultado que no llegan. No hace falta el Atlas de verdad.
  /// </summary>
  [TestFixture]
  TTestsAtlas = class
  strict private
    FCarpeta: string;
    function Falso(const ANombre, ALineas: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure ElInterruptorDeEstadoMandaSobreElIni;
    [Test] procedure ElEjecutableElegidoSoloAceptaAtlasServerExistente;
    [Test] procedure LosTrabajosElegidosMandanSobreElIni;
    [Test] procedure SoloSeAceptanLasReglasQueAcertaron;
    [Test] procedure ElJsonSeLeeComoArchivoLineaConfianzaYMensaje;
    [Test] procedure ElJsonRespetaElMaximoDeLineasYCuentaTodos;
    [Test] procedure UnaUnidadConCaracteresRarosSeRechazaSinLanzarNada;
    [Test] procedure RevisarLeeLoQueEscribeAtlas;
    [Test] procedure RevisarPasaLaReglaLaUnidadYElIndiceAparte;
    [Test] procedure SinResultadoOConCodigoDeErrorLoDice;
    [Test] procedure LaVersionSeLeeDeLoQueDiceAlArrancar;
    [Test] procedure ProyectosDeListaSoloLosDproj;
    [Test] procedure ProyectosDeBuscaEnLasSubcarpetas;
    [Test] procedure ElegirProyectoPorRutaONombreUnico;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Atlas;

const
  // Hallazgo mínimo de --check: una línea 0-based (4 = línea 5).
  JsonUnHallazgo = '{"files":[{"path":"src/A.pas","findings":[{"rule":"unused-uses","severity":"hint","confidence":"high",' +
    '"message":"Nothing from X is used","range":{"start":{"line":4,"character":2}}}]}],"summary":{}}';

procedure TTestsAtlas.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-test-atlas-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TAtlas.Restablecer;
end;

procedure TTestsAtlas.Limpiar;
begin
  TAtlas.Restablecer;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

/// <summary>Crea un .bat con esas líneas y devuelve su ruta.</summary>
function TTestsAtlas.Falso(const ANombre, ALineas: string): string;
begin
  Result := TPath.Combine(FCarpeta, ANombre);
  TFile.WriteAllText(Result, '@echo off' + sLineBreak + ALineas + sLineBreak, TEncoding.ASCII);
end;

procedure TTestsAtlas.ElInterruptorDeEstadoMandaSobreElIni;
begin
  Assert.IsTrue(TAtlas.Activo(True), 'sin interruptor vale el .ini (sí)');
  Assert.IsFalse(TAtlas.Activo(False), 'sin interruptor vale el .ini (no)');
  TAtlas.FijarActivo(False);
  Assert.IsFalse(TAtlas.Activo(True), 'apagado desde /estado gana al .ini');
  TAtlas.FijarActivo(True);
  Assert.IsTrue(TAtlas.Activo(False), 'encendido desde /estado gana al .ini');
  TAtlas.Restablecer;
  Assert.IsFalse(TAtlas.Activo(False), 'restablecido');
end;

procedure TTestsAtlas.ElEjecutableElegidoSoloAceptaAtlasServerExistente;
var
  LMotivo, LBueno, LOtro: string;
begin
  LBueno := TPath.Combine(FCarpeta, TAtlas.NombreEjecutable);
  TFile.WriteAllText(LBueno, 'x', TEncoding.ASCII);
  LOtro := TPath.Combine(FCarpeta, 'otro.exe');
  TFile.WriteAllText(LOtro, 'x', TEncoding.ASCII);
  Assert.AreEqual('del-ini.exe', TAtlas.Exe('del-ini.exe'), 'sin elegir vale el .ini');
  Assert.IsFalse(TAtlas.FijarExe('', LMotivo), 'vacío');
  Assert.IsFalse(TAtlas.FijarExe(LOtro, LMotivo), 'otro nombre de archivo');
  Assert.IsTrue(Pos(TAtlas.NombreEjecutable, LMotivo) > 0, 'el motivo dice el nombre que vale');
  Assert.IsFalse(TAtlas.FijarExe(TPath.Combine(FCarpeta, 'no\' + TAtlas.NombreEjecutable), LMotivo), 'no existe');
  Assert.AreEqual('del-ini.exe', TAtlas.Exe('del-ini.exe'), 'un rechazo no cambia nada');
  Assert.IsTrue(TAtlas.FijarExe(LBueno, LMotivo), LMotivo);
  Assert.AreEqual(TPath.GetFullPath(LBueno), TAtlas.Exe('del-ini.exe'), 'lo elegido gana al .ini');
  Assert.IsTrue(Length(TAtlas.Candidatos(FCarpeta)) >= 1, 'la carpeta con un AtlasServer.exe lo ofrece');
end;

procedure TTestsAtlas.LosTrabajosElegidosMandanSobreElIni;
begin
  Assert.IsTrue(TAtlas.TrabajoAutorizado(' miguguel , otro ', 'MiGuguel'), 'sin elegir vale el .ini, sin distinguir mayúsculas');
  Assert.IsFalse(TAtlas.TrabajoAutorizado('miguguel', 'migu'), 'el nombre tiene que ser entero');
  Assert.IsFalse(TAtlas.TrabajoAutorizado('', 'miguguel'), 'sin lista no se autoriza ninguno');
  TAtlas.FijarTrabajos([' uno ', 'dos', 'uno', '']);
  Assert.AreEqual('uno,dos', TAtlas.Trabajos('del-ini'), 'se recortan, se quitan vacíos y repetidos');
  Assert.IsFalse(TAtlas.TrabajoAutorizado('miguguel', 'miguguel'), 'lo elegido sustituye al .ini');
  TAtlas.FijarTrabajos([]);
  Assert.AreEqual('', TAtlas.Trabajos('miguguel'), 'una lista elegida vacía no vuelve al .ini');
end;

procedure TTestsAtlas.SoloSeAceptanLasReglasQueAcertaron;
var
  LResultado: TResultadoAtlas;
begin
  Assert.IsTrue(TAtlas.EsReglaFiable('unused-uses'));
  Assert.IsTrue(TAtlas.EsReglaFiable('load-without-encoding'));
  Assert.IsFalse(TAtlas.EsReglaFiable('security-sql-injection'), 'falsa en la prueba sobre MiGuguel');
  Assert.IsFalse(TAtlas.EsReglaFiable('unresolved-identifier'), 'no ve FireDAC sin el IDE');
  Assert.IsFalse(TAtlas.EsReglaFiable(''));
  LResultado := TAtlas.Revisar(Falso('a.bat', 'exit /b 0'), TPath.Combine(FCarpeta, 'P.dproj'), 'security-sql-injection', '', 5000, 50);
  Assert.IsFalse(LResultado.Correcto);
  Assert.IsTrue(Pos('no está permitida', LResultado.Texto) > 0, LResultado.Texto);
end;

procedure TTestsAtlas.ElJsonSeLeeComoArchivoLineaConfianzaYMensaje;
var
  LTotal: Integer;
begin
  Assert.AreEqual('src/A.pas:5 [high] Nothing from X is used', TAtlas.FormatearJson(JsonUnHallazgo, 100, LTotal),
    'la línea del JSON es de base 0 y se enseña de base 1');
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual('', TAtlas.FormatearJson('esto no es json', 100, LTotal), 'un JSON ilegible no da líneas');
  Assert.AreEqual(0, LTotal);
  Assert.AreEqual('', TAtlas.FormatearJson('{"files":[],"summary":{}}', 100, LTotal), 'sin archivos');
end;

procedure TTestsAtlas.ElJsonRespetaElMaximoDeLineasYCuentaTodos;
var
  LJson, LTexto: string;
  LTotal, I: Integer;
begin
  LJson := '{"files":[{"path":"src/B.pas","findings":[';
  for I := 1 to 5 do
    LJson := LJson + IfThen(I > 1, ',', '') + '{"rule":"r","severity":"hint","confidence":"high","message":"m' + IntToStr(I) +
      '","range":{"start":{"line":' + IntToStr(I) + ',"character":0}}}';
  LJson := LJson + ']}],"summary":{}}';
  LTexto := TAtlas.FormatearJson(LJson, 2, LTotal);
  Assert.AreEqual(5, LTotal, 'cuenta todos aunque corte');
  Assert.IsTrue(Pos('m2', LTexto) > 0, LTexto);
  Assert.IsFalse(Pos('m3', LTexto) > 0, 'solo dos líneas: ' + LTexto);
end;

procedure TTestsAtlas.UnaUnidadConCaracteresRarosSeRechazaSinLanzarNada;
var
  LMarca: string;
  LResultado: TResultadoAtlas;
begin
  LMarca := TPath.Combine(FCarpeta, 'marca.txt');
  LResultado := TAtlas.Revisar(Falso('b.bat', 'echo x> "%~dp0marca.txt"'), TPath.Combine(FCarpeta, 'P.dproj'), 'unused-uses',
    'Uni" & calc', 5000, 50);
  Assert.IsFalse(LResultado.Correcto);
  Assert.IsTrue(Pos('unidad debe ser', LResultado.Texto) > 0, LResultado.Texto);
  Assert.IsFalse(TFile.Exists(LMarca), 'no se lanzó nada');
end;

procedure TTestsAtlas.RevisarLeeLoQueEscribeAtlas;
var
  LExe, LProyecto: string;
  LResultado: TResultadoAtlas;
begin
  LProyecto := TPath.Combine(FCarpeta, 'P.dproj');
  TFile.WriteAllText(LProyecto, '<Project/>');
  // Busca --output en los argumentos y escribe ahí el JSON.
  LExe := Falso('atlas.bat', ':b' + sLineBreak + 'if "%~1"=="" goto fin' + sLineBreak + 'if "%~1"=="--output" set "OUT=%~2"' + sLineBreak +
    'shift' + sLineBreak + 'goto b' + sLineBreak + ':fin' + sLineBreak + '>"%OUT%" echo ' + JsonUnHallazgo + sLineBreak + 'exit /b 0');
  LResultado := TAtlas.Revisar(LExe, LProyecto, 'unused-uses', 'Uni', 20000, 50);
  Assert.IsTrue(LResultado.Correcto, LResultado.Texto);
  Assert.AreEqual(1, LResultado.Total);
  Assert.IsTrue(Pos('1 hallazgo(s) de «unused-uses» en Uni', LResultado.Texto) > 0, LResultado.Texto);
  Assert.IsTrue(Pos('src/A.pas:5 [high] Nothing from X is used', LResultado.Texto) > 0, LResultado.Texto);
end;

procedure TTestsAtlas.RevisarPasaLaReglaLaUnidadYElIndiceAparte;
var
  LExe, LProyecto, LArgs: string;
  LResultado: TResultadoAtlas;
begin
  LProyecto := TPath.Combine(FCarpeta, 'P.dproj');
  TFile.WriteAllText(LProyecto, '<Project/>');
  LArgs := TPath.Combine(FCarpeta, 'args.txt');
  LExe := Falso('atlas2.bat', 'echo %*> "%~dp0args.txt"' + sLineBreak + 'exit /b 0');
  LResultado := TAtlas.Revisar(LExe, LProyecto, 'load-without-encoding', 'MiGuguel.Web.*', 20000, 50);
  Assert.IsFalse(LResultado.Correcto, 'el falso no deja resultado');
  Assert.IsTrue(TFile.Exists(LArgs), 'se lanzó');
  Assert.IsTrue(Pos('--check', TFile.ReadAllText(LArgs)) > 0, TFile.ReadAllText(LArgs));
  Assert.IsTrue(Pos('--rules load-without-encoding', TFile.ReadAllText(LArgs)) > 0, TFile.ReadAllText(LArgs));
  Assert.IsTrue(Pos('--units MiGuguel.Web.*', TFile.ReadAllText(LArgs)) > 0, TFile.ReadAllText(LArgs));
  Assert.IsTrue(Pos('--fail-on never', TFile.ReadAllText(LArgs)) > 0, 'nunca falla por hallazgos');
  Assert.IsTrue(Pos('--index-cache', TFile.ReadAllText(LArgs)) > 0, 'el índice va aparte');
  Assert.IsTrue(Pos('--fix', TFile.ReadAllText(LArgs)) = 0, 'nunca se pide --fix');
end;

procedure TTestsAtlas.SinResultadoOConCodigoDeErrorLoDice;
var
  LProyecto: string;
  LResultado: TResultadoAtlas;
begin
  LProyecto := TPath.Combine(FCarpeta, 'P.dproj');
  TFile.WriteAllText(LProyecto, '<Project/>');
  LResultado := TAtlas.Revisar(Falso('c.bat', 'echo fallo interno 1>&2' + sLineBreak + 'exit /b 3'), LProyecto, 'unused-uses', '', 20000, 50);
  Assert.IsFalse(LResultado.Correcto);
  Assert.IsTrue(Pos('código 3', LResultado.Texto) > 0, LResultado.Texto);
  LResultado := TAtlas.Revisar(TPath.Combine(FCarpeta, 'no-existe.exe'), LProyecto, 'unused-uses', '', 20000, 50);
  Assert.IsTrue(Pos('No existe el ejecutable', LResultado.Texto) > 0, LResultado.Texto);
  LResultado := TAtlas.Revisar(Falso('d.bat', 'exit /b 0'), TPath.Combine(FCarpeta, 'Falta.dproj'), 'unused-uses', '', 20000, 50);
  Assert.IsTrue(Pos('No existe el proyecto', LResultado.Texto) > 0, LResultado.Texto);
end;

procedure TTestsAtlas.LaVersionSeLeeDeLoQueDiceAlArrancar;
var
  LVersion: string;
begin
  Assert.IsTrue(TAtlas.Version(Falso('v.bat', 'echo {"message":"Atlas 2.1.0 gestartet"}' + sLineBreak + 'exit /b 1'), LVersion));
  Assert.AreEqual('Atlas 2.1.0', LVersion);
  Assert.IsFalse(TAtlas.Version(Falso('w.bat', 'echo hola'), LVersion), 'sin la versión no la inventa');
  Assert.IsFalse(TAtlas.Version(TPath.Combine(FCarpeta, 'no-existe.exe'), LVersion));
end;

procedure TTestsAtlas.ProyectosDeListaSoloLosDproj;
var
  LProyectos: TArray<string>;
begin
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'B.dproj'), '<Project/>');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'A.dproj'), '<Project/>');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'G.groupproj'), '<Project/>');
  LProyectos := TAtlas.ProyectosDe(FCarpeta);
  Assert.AreEqual(2, Integer(Length(LProyectos)), 'los .groupproj no cuentan: Atlas analiza un .dproj');
  Assert.AreEqual('A.dproj', LProyectos[0]);
  Assert.AreEqual('B.dproj', LProyectos[1]);
end;

procedure TTestsAtlas.ProyectosDeBuscaEnLasSubcarpetas;
var
  LProyectos: TArray<string>;

  procedure Crear(const ARelativa: string);
  begin
    TDirectory.CreateDirectory(ExtractFileDir(TPath.Combine(FCarpeta, ARelativa)));
    TFile.WriteAllText(TPath.Combine(FCarpeta, ARelativa), '<Project/>');
  end;

begin
  Crear('Raiz.dproj');
  Crear('cliente\Cliente.dproj');
  Crear('a\b\c\Hondo.dproj');
  Crear('a\b\c\d\Demasiado.dproj');
  Crear('__history\Viejo.dproj');
  Crear('vendor\Tercero.dproj');
  Crear('.git\Oculto.dproj');
  Crear('excluida\Fuera.dproj');
  LProyectos := TAtlas.ProyectosDe(FCarpeta, ['excluida']);
  Assert.AreEqual(3, Integer(Length(LProyectos)), string.Join(', ', LProyectos));
  Assert.AreEqual('Raiz.dproj', LProyectos[0], 'primero los de la raíz');
  Assert.AreEqual('cliente\Cliente.dproj', LProyectos[1], 'después nivel a nivel, como ruta relativa');
  Assert.AreEqual('a\b\c\Hondo.dproj', LProyectos[2], 'hasta tres niveles por debajo de la raíz');
  Assert.AreEqual(0, Integer(Length(TAtlas.ProyectosDe(TPath.Combine(FCarpeta, 'no-existe')))), 'una carpeta que no existe');
end;

procedure TTestsAtlas.ElegirProyectoPorRutaONombreUnico;
var
  LElegido: string;
  LProyectos: TArray<string>;
begin
  LProyectos := TArray<string>.Create('Raiz.dproj', 'cliente\Cliente.dproj', 'uno\Comun.dproj', 'dos\Comun.dproj');
  Assert.IsTrue(TAtlas.ElegirProyecto(LProyectos, '', LElegido));
  Assert.AreEqual('Raiz.dproj', LElegido, 'sin pedir nada, el primero');
  Assert.IsTrue(TAtlas.ElegirProyecto(LProyectos, 'cliente.dproj', LElegido));
  Assert.AreEqual('cliente\Cliente.dproj', LElegido, 'por el nombre, si es único, con sus mayúsculas');
  Assert.IsTrue(TAtlas.ElegirProyecto(LProyectos, 'dos/Comun.dproj', LElegido));
  Assert.AreEqual('dos\Comun.dproj', LElegido, 'por la ruta relativa, también con barras normales');
  Assert.IsFalse(TAtlas.ElegirProyecto(LProyectos, 'Comun.dproj', LElegido), 'un nombre repetido necesita la ruta');
  Assert.IsFalse(TAtlas.ElegirProyecto(LProyectos, '..\otro\X.dproj', LElegido), 'nada fuera de la lista');
  Assert.IsFalse(TAtlas.ElegirProyecto(nil, '', LElegido), 'sin proyectos');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAtlas);

end.
