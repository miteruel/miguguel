// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Pastree;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>
  /// El cliente del plugin pastree (MiGuguel.Nucleo.Pastree) con ejecutables falsos: archivos .bat que imitan la salida de
  /// pastree-mcp.exe --script. No hace falta el pastree de verdad ni Delphi para estas pruebas.
  /// </summary>
  [TestFixture]
  TTestsPastree = class
  strict private
    FCarpeta: string;
    FProyecto: string;
    function Falso(const ANombre, ALineas: string): string;
    /// <summary>
    /// Un servidor MCP falso por stdio (PowerShell): responde al saludo y a tools/call con su pid y lo pedido; a diagnostics, con
    /// isError; a lint no contesta.
    /// </summary>
    function FalsoMcp: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ElInterruptorDeEstadoMandaSobreElIni;
    [Test] procedure ElEjecutableElegidoMandaSobreElIniYSoloSeAceptaPastreeMcp;
    [Test] procedure LosTrabajosElegidosMandanSobreElIniYSeAutorizaPorNombreEntero;
    [Test] procedure SoloSeAceptanHerramientasDeLectura;
    [Test] procedure QuitarCabeceraSeparaElTiempoDeLaRespuesta;
    [Test] procedure LlamarPasaElProyectoYLlevaElJsonEnElScript;
    [Test] procedure ElScriptNoLlevaBomPorqueSeLeeLaHerramientaDeLaPrimeraLinea;
    [Test] procedure UnTiempoAgotadoCortaElProceso;
    [Test] procedure UnCodigoDeSalidaDistintoDeCeroEsUnError;
    [Test] procedure UnProyectoOUnEjecutableQueNoExistenSeRechazan;
    [Test] procedure VersionLeeLaLineaDelEjecutable;
    [Test] procedure ProyectosDeListaPrimeroLosGroupprojYSoloNombres;
    [Test] procedure ProyectoDeTrabajoGeneraUnGrupoConLosProyectosDelTrabajo;
    [Test] procedure ProyectoDeTrabajoPrefiereElGrupoDeLaRaizYUnProyectoSoloVaTalCual;
    [Test] procedure UnPastreeAbiertoSeReutilizaEntreLlamadas;
    [Test] procedure UnPastreeAbiertoQueNoRespondeSeCortaYSeVuelveALanzar;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Pastree,
  MiGuguel.Nucleo.PastreeVivo;

procedure TTestsPastree.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-pastree-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  FProyecto := TPath.Combine(FCarpeta, 'App.dproj');
  TFile.WriteAllText(FProyecto, '<Project/>');
end;

procedure TTestsPastree.Limpiar;
begin
  TPastreeVivo.CerrarTodos;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

/// <summary>Crea un .bat con esas líneas y devuelve su ruta.</summary>
function TTestsPastree.Falso(const ANombre, ALineas: string): string;
begin
  Result := TPath.Combine(FCarpeta, ANombre + '.bat');
  TFile.WriteAllText(Result, '@echo off' + sLineBreak + ALineas + sLineBreak, TEncoding.ASCII);
end;

procedure TTestsPastree.ElInterruptorDeEstadoMandaSobreElIni;
begin
  try
    Assert.IsTrue(TPastree.Activo(True), 'sin interruptor vale el .ini (sí)');
    Assert.IsFalse(TPastree.Activo(False), 'sin interruptor vale el .ini (no)');
    TPastree.FijarActivo(False);
    Assert.IsFalse(TPastree.Activo(True), 'apagado desde /estado gana al .ini');
    TPastree.FijarActivo(True);
    Assert.IsTrue(TPastree.Activo(False), 'encendido desde /estado gana al .ini');
  finally
    TPastree.RestablecerActivo;
  end;
  Assert.IsFalse(TPastree.Activo(False), 'restablecido');
end;

procedure TTestsPastree.ElEjecutableElegidoMandaSobreElIniYSoloSeAceptaPastreeMcp;
var
  LMotivo, LFalso, LBueno: string;
begin
  LBueno := TPath.Combine(FCarpeta, TPastree.NombreEjecutable);
  TFile.WriteAllText(LBueno, 'x', TEncoding.ASCII);
  LFalso := TPath.Combine(FCarpeta, 'otro.exe');
  TFile.WriteAllText(LFalso, 'x', TEncoding.ASCII);
  try
    Assert.AreEqual('del-ini.exe', TPastree.Exe('del-ini.exe'), 'sin elegir vale el .ini');
    Assert.IsFalse(TPastree.FijarExe('', LMotivo), 'vacío');
    Assert.IsFalse(TPastree.FijarExe(LFalso, LMotivo), 'otro nombre de archivo');
    Assert.IsTrue(Pos(TPastree.NombreEjecutable, LMotivo) > 0, 'el motivo dice el nombre que vale');
    Assert.IsFalse(TPastree.FijarExe(TPath.Combine(FCarpeta, 'no\' + TPastree.NombreEjecutable), LMotivo), 'no existe');
    Assert.AreEqual('del-ini.exe', TPastree.Exe('del-ini.exe'), 'un rechazo no cambia nada');
    Assert.IsTrue(TPastree.FijarExe(LBueno, LMotivo), LMotivo);
    Assert.AreEqual(TPath.GetFullPath(LBueno), TPastree.Exe('del-ini.exe'), 'lo elegido gana al .ini');
    Assert.IsTrue(Length(TPastree.Candidatos(FCarpeta)) >= 1, 'la carpeta con un pastree-mcp.exe lo ofrece');
  finally
    TPastree.RestablecerActivo;
  end;
  Assert.AreEqual('del-ini.exe', TPastree.Exe('del-ini.exe'), 'restablecido');
end;

procedure TTestsPastree.LosTrabajosElegidosMandanSobreElIniYSeAutorizaPorNombreEntero;
begin
  try
    Assert.IsTrue(TPastree.TrabajoAutorizado(' miguguel , otro ', 'MiGuguel'), 'sin elegir vale el .ini, sin distinguir mayúsculas');
    Assert.IsFalse(TPastree.TrabajoAutorizado('miguguel', 'migu'), 'el nombre tiene que ser entero');
    Assert.IsFalse(TPastree.TrabajoAutorizado('', 'miguguel'), 'sin lista no se autoriza ninguno');
    TPastree.FijarTrabajos([' uno ', 'dos', 'uno', '']);
    Assert.AreEqual('uno,dos', TPastree.Trabajos('del-ini'), 'se recortan, se quitan vacíos y repetidos');
    Assert.IsTrue(TPastree.TrabajoAutorizado('miguguel', 'DOS'));
    Assert.IsFalse(TPastree.TrabajoAutorizado('miguguel', 'miguguel'), 'lo elegido sustituye al .ini');
    TPastree.FijarTrabajos([]);
    Assert.AreEqual('', TPastree.Trabajos('miguguel'), 'una lista elegida vacía no vuelve al .ini');
    Assert.IsFalse(TPastree.TrabajoAutorizado('miguguel', 'miguguel'), 'quitarlos todos desautoriza');
  finally
    TPastree.RestablecerActivo;
  end;
  Assert.AreEqual('del-ini', TPastree.Trabajos('del-ini'), 'restablecido');
end;

procedure TTestsPastree.SoloSeAceptanHerramientasDeLectura;
var
  LResultado: TResultadoPastree;
begin
  Assert.IsTrue(TPastree.EsHerramientaPermitida('references'));
  Assert.IsTrue(TPastree.EsHerramientaPermitida('rename_plan'));
  Assert.IsTrue(TPastree.EsHerramientaPermitida('impact'));
  Assert.IsFalse(TPastree.EsHerramientaPermitida('compile'), 'compile ejecuta el compilador: fuera');
  Assert.IsFalse(TPastree.EsHerramientaPermitida('format'));
  Assert.IsFalse(TPastree.EsHerramientaPermitida(''));
  Assert.IsFalse(TPastree.EsHerramientaPermitida('References'), 'el nombre es exacto');
  LResultado := TPastree.Llamar('no-importa.exe', FProyecto, 'compile', '{}', 5000);
  Assert.IsFalse(LResultado.Correcto);
  Assert.IsTrue(Pos('no está permitida', LResultado.Texto) > 0, 'se rechaza antes de buscar el ejecutable: ' + LResultado.Texto);
end;

procedure TTestsPastree.QuitarCabeceraSeparaElTiempoDeLaRespuesta;
var
  LMs: Integer;
begin
  Assert.AreEqual('uno' + sLineBreak + 'dos',
    TPastree.QuitarCabecera('=== references {"name":"X"}  (524 ms, ~196 tokens)' + #13#10 + 'uno' + #13#10 + 'dos' + #13#10, LMs));
  Assert.AreEqual(524, LMs);
  Assert.AreEqual('sin cabecera', TPastree.QuitarCabecera('  sin cabecera  ', LMs), 'sin cabecera se devuelve recortado');
  Assert.AreEqual(0, LMs);
  Assert.AreEqual('', TPastree.QuitarCabecera('=== status {}  (3 ms, ~1 tokens)', LMs), 'una cabecera sola deja la respuesta vacía');
  Assert.AreEqual(3, LMs);
end;

procedure TTestsPastree.LlamarPasaElProyectoYLlevaElJsonEnElScript;
var
  LExe: string;
  LResultado: TResultadoPastree;
begin
  // El falso imita a pastree: cabecera con el tiempo, y como respuesta sus argumentos y el contenido del script (%6 es el archivo).
  LExe := Falso('pastree-falso', 'echo === references {}  (12 ms, ~3 tokens)' + sLineBreak + 'echo %*' + sLineBreak + 'type %6');
  LResultado := TPastree.Llamar(LExe, FProyecto, 'references', '{"name":"TFoo.Bar"}', 20000);
  Assert.IsTrue(LResultado.Correcto, LResultado.Texto);
  Assert.AreEqual(12, LResultado.Milisegundos);
  Assert.IsTrue(Pos('--project', LResultado.Texto) > 0, 'recibe --project');
  Assert.IsTrue(Pos(FProyecto, LResultado.Texto) > 0, 'con la ruta del proyecto');
  Assert.IsTrue(Pos('--script', LResultado.Texto) > 0, 'y --script, no --call');
  Assert.IsTrue(Pos('references {"name":"TFoo.Bar"}', LResultado.Texto) > 0, 'el JSON viaja en el script, con la herramienta delante');
end;

procedure TTestsPastree.ElScriptNoLlevaBomPorqueSeLeeLaHerramientaDeLaPrimeraLinea;
var
  LExe, LCopia: string;
  LBytes: TBytes;
begin
  // El falso copia el script (%6) a un archivo para poder mirar sus bytes.
  LCopia := TPath.Combine(FCarpeta, 'script-copiado.txt');
  LExe := Falso('pastree-copia', 'echo === status {}  (1 ms, ~1 tokens)' + sLineBreak + 'copy /y %6 "' + LCopia + '" >nul' + sLineBreak + 'echo copiado');
  Assert.IsTrue(TPastree.Llamar(LExe, FProyecto, 'status', '{"a":1}', 20000).Correcto);
  LBytes := TFile.ReadAllBytes(LCopia);
  Assert.IsTrue(Length(LBytes) > 3);
  Assert.AreEqual(Ord('s'), Integer(LBytes[0]), 'empieza por la herramienta, sin BOM UTF-8 (EF BB BF) delante');
  Assert.AreEqual('status {"a":1}', Trim(TEncoding.UTF8.GetString(LBytes)));
end;
procedure TTestsPastree.UnTiempoAgotadoCortaElProceso;
var
  LExe: string;
  LResultado: TResultadoPastree;
begin
  LExe := Falso('pastree-lento', 'ping -n 6 127.0.0.1 >nul');
  LResultado := TPastree.Llamar(LExe, FProyecto, 'status', '{}', 1000);
  Assert.IsFalse(LResultado.Correcto);
  Assert.IsTrue(Pos('no respondió', LResultado.Texto) > 0, LResultado.Texto);
end;

procedure TTestsPastree.UnCodigoDeSalidaDistintoDeCeroEsUnError;
var
  LExe: string;
  LResultado: TResultadoPastree;
begin
  LExe := Falso('pastree-roto', 'echo algo ha ido mal 1>&2' + sLineBreak + 'exit /b 3');
  LResultado := TPastree.Llamar(LExe, FProyecto, 'status', '{}', 20000);
  Assert.IsFalse(LResultado.Correcto);
  Assert.IsTrue(Pos('código 3', LResultado.Texto) > 0, LResultado.Texto);
  Assert.IsTrue(Pos('algo ha ido mal', LResultado.Texto) > 0, 'enseña lo que salió por la salida de errores');
end;

procedure TTestsPastree.UnProyectoOUnEjecutableQueNoExistenSeRechazan;
var
  LExe: string;
begin
  LExe := Falso('pastree-falso', 'echo === status {}  (1 ms, ~1 tokens)' + sLineBreak + 'echo hola');
  Assert.IsFalse(TPastree.Llamar(LExe, TPath.Combine(FCarpeta, 'NoExiste.dproj'), 'status', '{}', 5000).Correcto, 'proyecto inexistente');
  Assert.IsFalse(TPastree.Llamar(TPath.Combine(FCarpeta, 'no-hay.exe'), FProyecto, 'status', '{}', 5000).Correcto, 'ejecutable inexistente');
  Assert.IsFalse(TPastree.Llamar('', FProyecto, 'status', '{}', 5000).Correcto, 'sin ejecutable configurado');
end;

procedure TTestsPastree.VersionLeeLaLineaDelEjecutable;
var
  LExe, LVersion: string;
begin
  LExe := Falso('pastree-version', 'if "%1"=="--version" echo pastree-mcp 9.9.9 (PasTree 1.2.3)');
  Assert.IsTrue(TPastree.Version(LExe, LVersion));
  Assert.AreEqual('pastree-mcp 9.9.9 (PasTree 1.2.3)', LVersion);
  Assert.IsFalse(TPastree.Version(TPath.Combine(FCarpeta, 'no-hay.exe'), LVersion));
  Assert.IsFalse(TPastree.Version('', LVersion));
end;

function TTestsPastree.FalsoMcp: string;
var
  LScript: string;
begin
  LScript := TPath.Combine(FCarpeta, 'falso-mcp.ps1');
  TFile.WriteAllText(LScript,
    '$entrada = [Console]::In' + sLineBreak +
    'while (($l = $entrada.ReadLine()) -ne $null) {' + sLineBreak +
    '  $o = $l | ConvertFrom-Json' + sLineBreak +
    '  if ($o.id -eq $null) { continue }' + sLineBreak +
    '  if ($o.method -eq ''initialize'') { $r = @{ jsonrpc = ''2.0''; id = $o.id; result = @{ protocolVersion = ''2025-06-18'' } } }' + sLineBreak +
    '  elseif ($o.params.name -eq ''lint'') { continue }' + sLineBreak +
    '  else { $a = $o.params.arguments | ConvertTo-Json -Compress' + sLineBreak +
    '    $r = @{ jsonrpc = ''2.0''; id = $o.id; result = @{ content = @(@{ type = ''text''; text = (''pid '' + $PID + '' '' + $o.params.name + '' '' + $a) }); isError = ($o.params.name -eq ''diagnostics'') } } }' + sLineBreak +
    '  [Console]::Out.WriteLine(($r | ConvertTo-Json -Depth 6 -Compress)); [Console]::Out.Flush()' + sLineBreak +
    '}' + sLineBreak, TEncoding.ASCII);
  Result := Falso('pastree-mcp-falso', 'powershell -NoProfile -ExecutionPolicy Bypass -File "' + LScript + '"');
end;

procedure TTestsPastree.ProyectoDeTrabajoGeneraUnGrupoConLosProyectosDelTrabajo;
var
  LProyecto, LDescripcion, LGrupos, LTexto: string;
  LFecha: TDateTime;
begin
  // App.dproj en la raíz (de Preparar), las pruebas en tests\, una copia con el mismo nombre más abajo, y proyectos en carpetas
  // que no son del trabajo: vendor, __history y la que el trabajo excluye.
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'tests'));
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'tests\App.Tests.dproj'), '<Project/>');
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'copias\vieja'));
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'copias\vieja\App.dproj'), '<Project/>');
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'vendor\lib'));
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'vendor\lib\Lib.dproj'), '<Project/>');
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, '__history'));
  TFile.WriteAllText(TPath.Combine(FCarpeta, '__history\Viejo.dproj'), '<Project/>');
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'agentes'));
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'agentes\Agente.dproj'), '<Project/>');
  LGrupos := TPath.Combine(FCarpeta, 'datos\pastree');
  LProyecto := TPastree.ProyectoDeTrabajo(FCarpeta, ['agentes'], LGrupos, 'mi trabajo', LDescripcion);
  Assert.AreEqual(TPath.Combine(LGrupos, 'mi_trabajo.groupproj'), LProyecto, 'un grupo generado fuera del proyecto');
  LTexto := TFile.ReadAllText(LProyecto);
  Assert.Contains(LTexto, '"' + FProyecto + '"', 'con rutas absolutas');
  Assert.Contains(LTexto, TPath.Combine(FCarpeta, 'tests\App.Tests.dproj'), 'las pruebas entran');
  Assert.DoesNotContain(LTexto, 'copias', 'una copia con el mismo nombre no: manda la de arriba');
  Assert.DoesNotContain(LTexto, 'Lib.dproj', 'vendor no');
  Assert.DoesNotContain(LTexto, 'Viejo.dproj', '__history no');
  Assert.DoesNotContain(LTexto, 'Agente.dproj', 'lo que el trabajo excluye no');
  Assert.Contains(LDescripcion, 'grupo de 2 proyectos');
  // Igual otra vez: no se reescribe (pastree volvería a analizar con un grupo más nuevo).
  LFecha := TFile.GetLastWriteTime(LProyecto);
  Sleep(1100);
  TPastree.ProyectoDeTrabajo(FCarpeta, ['agentes'], LGrupos, 'mi trabajo', LDescripcion);
  Assert.AreEqual(LFecha, TFile.GetLastWriteTime(LProyecto), 'sin cambios no se reescribe');
end;

procedure TTestsPastree.ProyectoDeTrabajoPrefiereElGrupoDeLaRaizYUnProyectoSoloVaTalCual;
var
  LDescripcion, LGrupos: string;
begin
  LGrupos := TPath.Combine(FCarpeta, 'datos\pastree');
  Assert.AreEqual(FProyecto, TPastree.ProyectoDeTrabajo(FCarpeta, [], LGrupos, 't', LDescripcion), 'un solo proyecto, tal cual');
  Assert.IsFalse(TDirectory.Exists(LGrupos), 'sin grupo que generar no se escribe nada');
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'tests'));
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'tests\App.Tests.dproj'), '<Project/>');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'Todo.groupproj'), '<Project/>');
  Assert.AreEqual(TPath.Combine(FCarpeta, 'Todo.groupproj'), TPastree.ProyectoDeTrabajo(FCarpeta, [], LGrupos, 't', LDescripcion),
    'el grupo que puso la persona manda');
  Assert.AreEqual('', TPastree.ProyectoDeTrabajo(TPath.Combine(FCarpeta, 'no-existe'), [], LGrupos, 't', LDescripcion));
end;

procedure TTestsPastree.UnPastreeAbiertoSeReutilizaEntreLlamadas;
var
  LExe, LPid: string;
  LUno, LDos: TResultadoPastree;
begin
  LExe := FalsoMcp;
  LUno := TPastree.Llamar(LExe, FProyecto, 'references', '{"symbol":"TFoo.Bar"}', 30000, 5);
  Assert.IsTrue(LUno.Correcto, LUno.Texto);
  Assert.Contains(LUno.Texto, 'references', 'la herramienta llega por tools/call');
  Assert.Contains(LUno.Texto, '"symbol":"TFoo.Bar"', 'con sus argumentos');
  Assert.AreEqual(1, TPastreeVivo.Abiertos, 'el proceso sigue abierto');
  LPid := Copy(LUno.Texto, 1, Pos(' references', LUno.Texto) - 1);
  LDos := TPastree.Llamar(LExe, FProyecto, 'callers', '{"symbol":"X"}', 30000, 5);
  Assert.IsTrue(LDos.Correcto, LDos.Texto);
  Assert.StartsWith(LPid + ' callers', LDos.Texto, 'el mismo proceso responde la segunda vez: ' + LUno.Texto + ' / ' + LDos.Texto);
  Assert.IsFalse(TPastree.Llamar(LExe, FProyecto, 'diagnostics', '{}', 30000, 5).Correcto, 'isError de pastree se dice como error');
  TPastreeVivo.CerrarTodos;
  Assert.AreEqual(0, TPastreeVivo.Abiertos, 'CerrarTodos los cierra');
end;

procedure TTestsPastree.UnPastreeAbiertoQueNoRespondeSeCortaYSeVuelveALanzar;
var
  LExe: string;
  LResultado: TResultadoPastree;
begin
  LExe := FalsoMcp;
  // El falso no contesta a lint: la llamada se corta y el proceso se mata.
  LResultado := TPastree.Llamar(LExe, FProyecto, 'lint', '{}', 6000, 5);
  Assert.IsFalse(LResultado.Correcto, 'sin respuesta no hay resultado');
  Assert.Contains(LResultado.Texto, 'no respondió a tiempo');
  Assert.AreEqual(0, TPastreeVivo.Abiertos, 'el proceso que no respondió se mató');
  LResultado := TPastree.Llamar(LExe, FProyecto, 'status', '{}', 30000, 5);
  Assert.IsTrue(LResultado.Correcto, 'tras un corte, la llamada siguiente lanza otro: ' + LResultado.Texto);
  // Uno que nunca saluda: el arranque se corta a tiempo.
  LResultado := TPastree.Llamar(Falso('pastree-mudo', 'ping -n 30 127.0.0.1 >nul'), FProyecto, 'status', '{}', 1500, 5);
  Assert.IsFalse(LResultado.Correcto);
  Assert.Contains(LResultado.Texto, 'no respondió a tiempo');
end;

procedure TTestsPastree.ProyectosDeListaPrimeroLosGroupprojYSoloNombres;
var
  LProyectos: TArray<string>;
begin
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'B.dproj'), '<Project/>');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'Grupo.groupproj'), '<Project/>');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'notas.txt'), 'x');
  LProyectos := TPastree.ProyectosDe(FCarpeta);
  Assert.AreEqual(3, Integer(Length(LProyectos)), 'App.dproj, B.dproj y el groupproj');
  Assert.AreEqual('Grupo.groupproj', LProyectos[0], 'los groupproj primero');
  Assert.AreEqual('App.dproj', LProyectos[1]);
  Assert.AreEqual('B.dproj', LProyectos[2]);
  Assert.AreEqual(0, Integer(Length(TPastree.ProyectosDe(TPath.Combine(FCarpeta, 'no-existe')))), 'una carpeta que no existe');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPastree);

end.