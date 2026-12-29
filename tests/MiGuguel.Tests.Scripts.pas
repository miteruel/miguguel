// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Scripts;

// La lista cerrada de scripts que ejecutar_script puede lanzar, y su lanzamiento con scripts falsos (nunca los de verdad).

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsScriptsProyecto = class
  public
    [Test] procedure LaListaTieneLosScriptsDelLibroYDeGuguLlm;
    [Test] procedure CadaScriptEstaDentroDeToolsYTieneInterpreteConocido;
    [Test] procedure UnNombreDesconocidoNoSeEncuentra;
    [Test] procedure GenerarLibroAdmiteSoloA4YA5;
    [Test] procedure UnaOpcionNoSePuedeUsarParaMeterTextoEnLaLineaDeComandos;
    [Test] procedure LosScriptsSinOpcionesNoAdmitenNinguna;
    [Test] procedure CadaScriptRealExisteEnElProyecto;
  end;

  [TestFixture]
  TTestsLanzarScripts = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FLogs: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure UnScriptDePowerShellSeLanzaYSeLeeSuSalida;
    [Test] procedure ElScriptRecibeLaOpcionYNoLaRaiz;
    [Test] procedure UnScriptDePythonSeLanza;
    [Test] procedure UnScriptFueraDeLaRaizSeRechaza;
    [Test] procedure UnInterpreteDesconocidoSeRechaza;
    [Test] procedure UnScriptQueFallaQuedaComoFallo;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Comprobaciones,
  MiGuguel.Nucleo.ScriptsProyecto;

{ TTestsScriptsProyecto }

procedure TTestsScriptsProyecto.LaListaTieneLosScriptsDelLibroYDeGuguLlm;
var
  LScript: TScriptProyecto;
  LNombre: string;
begin
  for LNombre in ['generar_libro', 'generar_imagenes_libro', 'inventario_libro', 'generar_material_libro',
    'generar_docs_mcp', 'prueba_gugullm', 'comprobar_usos'] do
    Assert.IsTrue(TScriptsProyecto.Buscar(LNombre, LScript), LNombre);
  Assert.AreEqual(10, Integer(Length(TScriptsProyecto.Todos)), 'si anades uno, anade su prueba y su documentacion');
end;

procedure TTestsScriptsProyecto.CadaScriptEstaDentroDeToolsYTieneInterpreteConocido;
var
  LScript: TScriptProyecto;
begin
  for LScript in TScriptsProyecto.Todos do
  begin
    Assert.IsTrue(LScript.Ruta.StartsWith('tools\'), LScript.Nombre + ': ' + LScript.Ruta);
    Assert.IsFalse(LScript.Ruta.Contains('..'), LScript.Nombre);
    Assert.IsTrue((LScript.Interprete = 'powershell') or (LScript.Interprete = 'python'), LScript.Nombre);
    // comprobar_usos tarda unas dos horas (compila cada unidad sin cada uses): por eso el limite es de tres horas.
    Assert.IsTrue((LScript.MinutosMax >= 1) and (LScript.MinutosMax <= 180), LScript.Nombre + ': tiempo maximo razonable');
    Assert.IsTrue(LScript.Descripcion <> '', LScript.Nombre);
    Assert.IsTrue(LScript.Escribe <> '', LScript.Nombre + ': dice que escribe');
  end;
end;

procedure TTestsScriptsProyecto.UnNombreDesconocidoNoSeEncuentra;
var
  LScript: TScriptProyecto;
begin
  Assert.IsFalse(TScriptsProyecto.Buscar('comprobar-todo', LScript));
  Assert.IsFalse(TScriptsProyecto.Buscar('..\..\windows\system32\cmd', LScript));
  Assert.IsFalse(TScriptsProyecto.Buscar('', LScript));
  Assert.IsTrue(TScriptsProyecto.Buscar('  Generar_Libro ', LScript), 'sin distinguir mayusculas ni espacios');
end;

procedure TTestsScriptsProyecto.GenerarLibroAdmiteSoloA4YA5;
var
  LScript: TScriptProyecto;
  LArgumento, LMotivo: string;
begin
  Assert.IsTrue(TScriptsProyecto.Buscar('generar_libro', LScript));
  Assert.IsTrue(TScriptsProyecto.Argumento(LScript, '', LArgumento, LMotivo), 'por defecto');
  Assert.AreEqual('a4', LArgumento);
  Assert.IsTrue(TScriptsProyecto.Argumento(LScript, 'A5', LArgumento, LMotivo), LMotivo);
  Assert.AreEqual('a5', LArgumento);
  Assert.IsFalse(TScriptsProyecto.Argumento(LScript, 'a3', LArgumento, LMotivo));
  Assert.IsTrue(LMotivo <> '');
end;

procedure TTestsScriptsProyecto.UnaOpcionNoSePuedeUsarParaMeterTextoEnLaLineaDeComandos;
var
  LScript: TScriptProyecto;
  LArgumento, LMotivo, LOpcion: string;
begin
  Assert.IsTrue(TScriptsProyecto.Buscar('generar_libro', LScript));
  for LOpcion in ['a4 & calc', 'a4; calc', 'a4 "x"', 'a4|a5', '| calc', '..\a4', 'a4 -Raiz C:\'] do
  begin
    Assert.IsFalse(TScriptsProyecto.Argumento(LScript, LOpcion, LArgumento, LMotivo), LOpcion);
    Assert.AreEqual('', LArgumento, 'no devuelve nada si no vale');
  end;
end;

procedure TTestsScriptsProyecto.LosScriptsSinOpcionesNoAdmitenNinguna;
var
  LScript: TScriptProyecto;
  LArgumento, LMotivo: string;
begin
  Assert.IsTrue(TScriptsProyecto.Buscar('inventario_libro', LScript));
  Assert.IsTrue(TScriptsProyecto.Argumento(LScript, '', LArgumento, LMotivo));
  Assert.AreEqual('', LArgumento);
  Assert.IsFalse(TScriptsProyecto.Argumento(LScript, 'a4', LArgumento, LMotivo));
  Assert.IsTrue(Pos('no admite', LMotivo) > 0, LMotivo);
end;

procedure TTestsScriptsProyecto.CadaScriptRealExisteEnElProyecto;
var
  LScript: TScriptProyecto;
  LRaiz: string;
begin
  // Los tests corren en tests\: la raiz del proyecto esta un nivel por encima. Si renombras un script, esto avisa.
  LRaiz := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..'));
  for LScript in TScriptsProyecto.Todos do
    Assert.IsTrue(TFile.Exists(TPath.Combine(LRaiz, LScript.Ruta)), LScript.Ruta);
end;

{ TTestsLanzarScripts }

procedure TTestsLanzarScripts.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-scripts-test-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'proyecto');
  FLogs := TPath.Combine(FCarpeta, 'logs');
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'tools'));
  TComprobaciones.SegundosPorMinuto := 60;
end;

procedure TTestsLanzarScripts.Limpiar;
begin
  TComprobaciones.DetenerTodo;
  try
    TDirectory.Delete(FCarpeta, True);
  except
    on E: Exception do
      ;
  end;
end;

procedure TTestsLanzarScripts.UnScriptDePowerShellSeLanzaYSeLeeSuSalida;
var
  LId, LMotivo: string;
  LInfo: TInfoComprobacion;
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, 'tools\falso.ps1'), 'Write-Host "hecho el trabajo"' + sLineBreak + 'exit 0',
    TEncoding.ASCII);
  Assert.IsTrue(TComprobaciones.IniciarScript('a', FRaiz, FLogs, 'prueba', 'falso', 'tools\falso.ps1', 'powershell', '',
    False, 5, 0, LId, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 60000), 'termino');
  Assert.IsTrue(TComprobaciones.Estado(LId, LInfo));
  Assert.AreEqual(Ord(ecOk), Ord(LInfo.Estado), LInfo.Cola);
  Assert.AreEqual('falso', LInfo.Script, 'consta que era un script y cual');
  Assert.IsTrue(LInfo.Cola.Contains('hecho el trabajo'), LInfo.Cola);
end;

procedure TTestsLanzarScripts.ElScriptRecibeLaOpcionYNoLaRaiz;
var
  LId, LMotivo: string;
  LInfo: TInfoComprobacion;
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, 'tools\opcion.ps1'),
    'Write-Host ("argumentos: " + $args.Count + " [" + ($args -join ",") + "]")' + sLineBreak + 'exit 0', TEncoding.ASCII);
  Assert.IsTrue(TComprobaciones.IniciarScript('a', FRaiz, FLogs, 'prueba', 'opcion', 'tools\opcion.ps1', 'powershell', 'a5',
    False, 5, 0, LId, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 60000));
  Assert.IsTrue(TComprobaciones.Estado(LId, LInfo));
  Assert.IsTrue(LInfo.Cola.Contains('argumentos: 1 [a5]'), 'solo la opcion, sin -Raiz: ' + LInfo.Cola);
end;

procedure TTestsLanzarScripts.UnScriptDePythonSeLanza;
var
  LId, LMotivo: string;
  LInfo: TInfoComprobacion;
begin
  if FileSearch('python.exe', GetEnvironmentVariable('PATH')) = '' then
  begin
    Assert.Pass('python no esta en el PATH de este equipo: no se puede probar');
    Exit;
  end;
  TFile.WriteAllText(TPath.Combine(FRaiz, 'tools\falso.py'), 'import sys' + sLineBreak + 'print("hola desde python", len(sys.argv))' +
    sLineBreak, TEncoding.ASCII);
  Assert.IsTrue(TComprobaciones.IniciarScript('a', FRaiz, FLogs, 'prueba', 'falso_py', 'tools\falso.py', 'python', '', False, 5,
    0, LId, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 60000));
  Assert.IsTrue(TComprobaciones.Estado(LId, LInfo));
  Assert.AreEqual(Ord(ecOk), Ord(LInfo.Estado), LInfo.Cola);
  Assert.IsTrue(LInfo.Cola.Contains('hola desde python 1'), LInfo.Cola);
end;

procedure TTestsLanzarScripts.UnScriptFueraDeLaRaizSeRechaza;
var
  LId, LMotivo: string;
begin
  Assert.IsFalse(TComprobaciones.IniciarScript('a', FRaiz, FLogs, 'prueba', 'x', '..\fuera.ps1', 'powershell', '', False, 5, 0,
    LId, LMotivo));
  Assert.IsTrue(Pos('dentro de la ra', LMotivo) > 0, LMotivo);
  Assert.IsFalse(TComprobaciones.IniciarScript('a', FRaiz, FLogs, 'prueba', 'x', 'tools\noexiste.ps1', 'powershell', '', False,
    5, 0, LId, LMotivo), 'tampoco si no existe');
  Assert.IsFalse(TComprobaciones.HayEnMarcha);
end;

procedure TTestsLanzarScripts.UnInterpreteDesconocidoSeRechaza;
var
  LId, LMotivo: string;
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, 'tools\falso.ps1'), 'exit 0', TEncoding.ASCII);
  Assert.IsFalse(TComprobaciones.IniciarScript('a', FRaiz, FLogs, 'prueba', 'x', 'tools\falso.ps1', 'cmd', '', False, 5, 0, LId,
    LMotivo));
  Assert.IsTrue(Pos('Int', LMotivo) > 0, LMotivo);
end;

procedure TTestsLanzarScripts.UnScriptQueFallaQuedaComoFallo;
var
  LId, LMotivo: string;
  LInfo: TInfoComprobacion;
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, 'tools\roto.ps1'), 'Write-Host "algo salio mal"' + sLineBreak + 'exit 3', TEncoding.ASCII);
  Assert.IsTrue(TComprobaciones.IniciarScript('a', FRaiz, FLogs, 'prueba', 'roto', 'tools\roto.ps1', 'powershell', '', False, 5,
    0, LId, LMotivo), LMotivo);
  Assert.IsTrue(TComprobaciones.Esperar(LId, 60000));
  Assert.IsTrue(TComprobaciones.Estado(LId, LInfo));
  Assert.AreEqual(Ord(ecFallo), Ord(LInfo.Estado));
  Assert.AreEqual(3, LInfo.CodigoSalida);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsScriptsProyecto);
  TDUnitX.RegisterTestFixture(TTestsLanzarScripts);

end.
