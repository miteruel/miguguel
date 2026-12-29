// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Bitacora;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsBitacora = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    function Llamar(const AHerramienta, AArgumentos: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SeGuardaYSeFiltraLaMasRecientePrimero;
    [Test] procedure LaUltimaEdicionDeUnArchivo;
    [Test] procedure SePaginaYSeFiltraPorResultado;
    [Test] procedure UnTipoOUnResultadoDesconocidoSeRechaza;
    [Test] procedure PurgarBorraSoloLoAntiguo;
    [Test] procedure ElComandoDiceSiCompilaPruebaOConfirma;
    [Test] procedure NombrarUnScriptNoEsEjecutarlo;
    [Test] procedure EjecutarDentroDeOtroProgramaCuenta;
    [Test] procedure UnasPruebasConFallosNoAcabanBien;
    [Test] procedure ElTrabajoSaleDelComandoSiLaCarpetaNoLoDice;
    [Test] procedure LosSecretosDeUnComandoNoSeGuardan;
    [Test] procedure LoDeCodexSeAnotaConSuNombre;
    [Test] procedure ElEventoDelHookSeConvierteEnAccionObservada;
    [Test] procedure LaFechaDescuentaLoQueTardoElHook;
    [Test] procedure LoDeclaradoSeContrastaConLoObservado;
    [Test] procedure UnComandoEnSegundoPlanoNoAcabaBien;
    [Test] procedure RegistrarAccionAnotaElClienteRealYNoElQueManda;
    [Test] procedure UnaSesionConTokenNoFirmaSinElYConElQuedaVerificada;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  System.JSON,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Bitacora,
  MiGuguel.Web.Mcp;

const
  RutaDllRelativa = '..\sqlite3.dll';

function Accion(const ASesion, ATipo, AResultado, AResumen: string; const AOrigen: string = 'declarado'): TAccionAgente;
begin
  Result := Default(TAccionAgente);
  Result.Origen := AOrigen;
  Result.Sesion := ASesion;
  Result.Tipo := ATipo;
  Result.Resultado := AResultado;
  Result.Resumen := AResumen;
end;

function Todas: TArray<TAccionAgente>;
var
  LFiltro: TFiltroBitacora;
begin
  LFiltro := Default(TFiltroBitacora);
  Result := TBitacora.Listar(LFiltro);
end;

procedure TTestsBitacora.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-bitacora-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'repo');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'repo', FRaiz, ['pas'], [], 1024 * 1024);
end;

procedure TTestsBitacora.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsBitacora.Llamar(const AHerramienta, AArgumentos: string): string;
var
  LEstado: Integer;
begin
  Result := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"' + AHerramienta +
    '","arguments":' + AArgumentos + '}}', '', '127.0.0.1 · cliente-de-prueba/1.0', LEstado);
  Assert.AreEqual(200, LEstado, AHerramienta + ': ' + Result);
end;

procedure TTestsBitacora.LaUltimaEdicionDeUnArchivo;
var
  LAccion: TAccionAgente;

  procedure Anotar(const AResumen, AArchivos, AResultado, AOrigen: string);
  begin
    LAccion := Accion('s', 'edicion', AResultado, AResumen, AOrigen);
    LAccion.Archivos := AArchivos;
    TBitacora.Registrar(LAccion, 90);
  end;

begin
  Anotar('buena', 'E:\p\otra.pas'#10'/e/p/Uno.pas', 'ok', TBitacora.Observado);
  Anotar('de otra carpeta', 'E:\q\uno.pas', 'ok', TBitacora.Observado);
  Anotar('nombre parecido', 'E:\p\miuno.pas', 'ok', TBitacora.Observado);
  Anotar('no se hizo', 'E:\p\uno.pas', 'fallo', TBitacora.Observado);
  Anotar('solo lo dice', 'E:\p\uno.pas', 'ok', TBitacora.Declarado);
  Assert.IsTrue(TBitacora.UltimaEdicion('E:\p\uno.pas', '2000-01-01 00:00:00', LAccion));
  Assert.AreEqual('buena', LAccion.Resumen);
  Assert.IsFalse(TBitacora.UltimaEdicion('E:\p\uno.pas', '2999-01-01 00:00:00', LAccion));
  Assert.AreEqual('', LAccion.Resumen);
end;

procedure TTestsBitacora.SeGuardaYSeFiltraLaMasRecientePrimero;
var
  LFiltro: TFiltroBitacora;
  LAcciones: TArray<TAccionAgente>;
begin
  TBitacora.Registrar(Accion('claude-a', 'edicion', 'ok', 'Edita uno.pas'), 90);
  TBitacora.Registrar(Accion('claude-a', 'prueba', 'fallo', 'Corre las pruebas'), 90);
  TBitacora.Registrar(Accion('codex-b', 'commit', 'ok', 'Confirma'), 90);
  Assert.AreEqual(3, TBitacora.Total);
  LAcciones := Todas;
  Assert.AreEqual('Confirma', LAcciones[0].Resumen, 'la más reciente primero');
  LFiltro := Default(TFiltroBitacora);
  LFiltro.Sesion := 'claude-a';
  Assert.AreEqual(2, Integer(Length(TBitacora.Listar(LFiltro))));
  LFiltro.Tipo := 'prueba';
  LAcciones := TBitacora.Listar(LFiltro);
  Assert.AreEqual(1, Integer(Length(LAcciones)));
  Assert.AreEqual('fallo', LAcciones[0].Resultado);
end;

procedure TTestsBitacora.SePaginaYSeFiltraPorResultado;
var
  LFiltro: TFiltroBitacora;
  LAcciones: TArray<TAccionAgente>;
  I: Integer;
begin
  for I := 1 to 5 do
    TBitacora.Registrar(Accion('a', 'comando', TArray<string>.Create('ok', 'fallo')[Ord(I = 2)], 'n' + IntToStr(I)), 90);
  LFiltro := Default(TFiltroBitacora);
  LFiltro.Limite := 2;
  LFiltro.Salto := 2;
  LAcciones := TBitacora.Listar(LFiltro);
  Assert.AreEqual(2, Integer(Length(LAcciones)));
  Assert.AreEqual('n3', LAcciones[0].Resumen);
  Assert.AreEqual(5, TBitacora.Contar(LFiltro), 'cuenta todas, no la página');
  LFiltro.Salto := 0;
  LFiltro.Resultado := 'fallo';
  Assert.AreEqual(1, TBitacora.Contar(LFiltro));
  Assert.AreEqual('n2', TBitacora.Listar(LFiltro)[0].Resumen);
end;

procedure TTestsBitacora.UnTipoOUnResultadoDesconocidoSeRechaza;
begin
  Assert.WillRaise(procedure begin TBitacora.Registrar(Accion('a', 'borrar_todo', 'ok', 'x'), 90); end, EArgumentException);
  Assert.WillRaise(procedure begin TBitacora.Registrar(Accion('a', 'nota', 'genial', 'x'), 90); end, EArgumentException);
  Assert.WillRaise(procedure begin TBitacora.Registrar(Accion('a', 'nota', 'ok', '   '), 90); end, EArgumentException);
  Assert.WillRaise(procedure begin TBitacora.Registrar(Accion('a', 'nota', 'ok', 'x', 'inventado'), 90); end,
    EArgumentException);
  Assert.AreEqual(0, TBitacora.Total);
end;

procedure TTestsBitacora.LaFechaDescuentaLoQueTardoElHook;

  function SegundosAtras(const AHaceMs: string): Int64;
  var
    LEvento: TJSONObject;
    LAccion: TAccionAgente;
    LMotivo: string;
  begin
    LEvento := TJSONObject.ParseJSONValue('{"evento":"PostToolUse","sesion":"s","herramienta":"Bash","comando":"ls"' +
      AHaceMs + '}') as TJSONObject;
    try
      Assert.IsTrue(TAnalisisBitacora.AccionDeHook(LEvento, LAccion, LMotivo), LMotivo);
    finally
      LEvento.Free;
    end;
    TBitacora.Registrar(LAccion, 0);
    // La guardada, no la calculada. True: sin zona en el texto, no convierte la hora.
    Result := SecondsBetween(Now, ISO8601ToDate(Todas[0].Fecha.Replace(' ', 'T'), True));
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM acciones_agente');
  end;

begin
  // Se guarda por segundos: el margen es de dos.
  Assert.IsTrue(SegundosAtras('') <= 2, 'sin hace_ms, ahora');
  Assert.IsTrue(Abs(SegundosAtras(',"hace_ms":30000') - 30) <= 2, 'medio minuto antes');
  Assert.IsTrue(SegundosAtras(',"hace_ms":-30000') <= 2, 'negativo: ahora');
  Assert.IsTrue(SegundosAtras(',"hace_ms":86400000') <= 2, 'un día: no es de fiar, ahora');
  Assert.IsTrue(SegundosAtras(',"hace_ms":"mucho"') <= 2, 'no es un número: ahora');
end;

procedure TTestsBitacora.PurgarBorraSoloLoAntiguo;
begin
  TBitacora.Registrar(Accion('a', 'nota', 'ok', 'de hoy'), 0);
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO acciones_agente (fecha, origen, sesion, cliente, trabajo, tipo, ' +
    'resultado, resumen, detalle, archivos, commit_git) VALUES (''2020-01-01 10:00:00'', ''declarado'', ''a'', '''', ' +
    ''''', ''nota'', ''ok'', ''de hace años'', '''', '''', '''')');
  Assert.AreEqual(2, TBitacora.Total);
  Assert.AreEqual(1, TBitacora.Purgar(30));
  Assert.AreEqual('de hoy', Todas[0].Resumen);
end;

procedure TTestsBitacora.ElComandoDiceSiCompilaPruebaOConfirma;
begin
  Assert.AreEqual('commit', TAnalisisBitacora.TipoDeComando('git add -A && git commit -q -F - <<EOF'));
  Assert.AreEqual('commit', TAnalisisBitacora.TipoDeComando('git -C E:\repo commit -m x'));
  Assert.AreEqual('comando', TAnalisisBitacora.TipoDeComando('git log --oneline | grep commit'), 'nombrar commit no es confirmar');
  Assert.AreEqual('prueba', TAnalisisBitacora.TipoDeComando('powershell -File tools\comprobar-todo.ps1'));
  Assert.AreEqual('prueba', TAnalisisBitacora.TipoDeComando('.\MiGuguel.Tests.exe --run:X'));
  Assert.AreEqual('prueba', TAnalisisBitacora.TipoDeComando('npm test'));
  Assert.AreEqual('compilacion', TAnalisisBitacora.TipoDeComando('dcc64 -B MiGuguel.dpr'));
  Assert.AreEqual('compilacion', TAnalisisBitacora.TipoDeComando('msbuild Proyecto.dproj /t:Build'));
  Assert.AreEqual('comando', TAnalisisBitacora.TipoDeComando('ls -la'));
end;

procedure TTestsBitacora.NombrarUnScriptNoEsEjecutarlo;
begin
  Assert.AreEqual('comando', TAnalisisBitacora.TipoDeComando('grep -rn probar.cmd docs | head'));
  Assert.AreEqual('comando', TAnalisisBitacora.TipoDeComando('cat tools/comprobar-todo.ps1; sed -n 1,5p construir.cmd'));
  Assert.AreEqual('comando', TAnalisisBitacora.TipoDeComando('echo "git commit -m x && probar.cmd"'));
  Assert.AreEqual('comando', TAnalisisBitacora.TipoDeComando('cat > nota.md <<''FIN'''#10'cmd //c probar.cmd'#10'git commit -m x'#10'FIN'#10'ls'));
  Assert.AreEqual('comando', TAnalisisBitacora.TipoDeComando('ls # luego probar.cmd'));
  Assert.AreEqual('comando', TAnalisisBitacora.TipoDeComando('test -f probar.cmd && echo si'));
  Assert.AreEqual('comando', TAnalisisBitacora.TipoDeComando('python -c "print(''probar.cmd'')"'));
end;

procedure TTestsBitacora.EjecutarDentroDeOtroProgramaCuenta;
begin
  Assert.AreEqual('prueba', TAnalisisBitacora.TipoDeComando('cd /e/repo && cmd //c probar.cmd 2>&1 | tail -5'));
  Assert.AreEqual('prueba', TAnalisisBitacora.TipoDeComando('timeout 600 bash -c "cd x; ./probar.cmd"'));
  Assert.AreEqual('prueba', TAnalisisBitacora.TipoDeComando('$r = & ''E:\repo\probar.cmd'''));
  Assert.AreEqual('prueba', TAnalisisBitacora.TipoDeComando('powershell -NoProfile -ExecutionPolicy Bypass -File tools/probar-bitacora.ps1 -Puerto 8168'));
  Assert.AreEqual('prueba', TAnalisisBitacora.TipoDeComando('python -m pytest -q'));
  Assert.AreEqual('compilacion', TAnalisisBitacora.TipoDeComando('X=1 cmd /c "construir.cmd dist"'));
  Assert.AreEqual('prueba', TAnalisisBitacora.TipoDeComando('cat <<A'#10'nada'#10'A'#10'probar.cmd'), 'lo que va tras el heredoc sí');
  Assert.AreEqual('commit', TAnalisisBitacora.TipoDeComando('probar.cmd; if ($?) { git -c a=b commit -m x }'));
end;

procedure TTestsBitacora.UnasPruebasConFallosNoAcabanBien;
var
  LEvento: TJSONObject;
  LAccion: TAccionAgente;
  LMotivo: string;
begin
  LEvento := TJSONObject.Create;
  try
    LEvento.AddPair('evento', 'PostToolUse').AddPair('sesion', 'uuid-1').AddPair('herramienta', 'Bash')
      .AddPair('comando', 'cmd //c probar.cmd | tail -5').AddPair('salida', 'Tests Passed  : 10'#10'Tests Failed  : 2')
      .AddPair('carpeta', FRaiz);
    Assert.IsTrue(TAnalisisBitacora.AccionDeHook(LEvento, LAccion, LMotivo), LMotivo);
    Assert.AreEqual('fallo', LAccion.Resultado, 'con | tail el código de salida es 0, pero las pruebas fallaron');
  finally
    LEvento.Free;
  end;
end;

procedure TTestsBitacora.ElTrabajoSaleDelComandoSiLaCarpetaNoLoDice;
var
  LBash: string;
begin
  LBash := '/' + LowerCase(FRaiz[1]) + Copy(FRaiz, 3, MaxInt).Replace('\', '/');
  Assert.AreEqual('repo', TAnalisisBitacora.TrabajoDeComando('cd ' + LBash + '; ls'));
  Assert.AreEqual('repo', TAnalisisBitacora.TrabajoDeComando('git -C "' + FRaiz + '" status'));
  Assert.AreEqual('', TAnalisisBitacora.TrabajoDeComando('cd ' + LBash + '-otro; ls'));
end;

procedure TTestsBitacora.LosSecretosDeUnComandoNoSeGuardan;
var
  LTexto: string;
begin
  LTexto := TAnalisisBitacora.Redactar('curl -H "Authorization: Bearer abc123def" http://x && export GITHUB_TOKEN=ghp_' +
    'abcdefghijklmnopqrstuvwx && tool --password hunter2 && set API_KEY="s3cr3t"');
  Assert.IsFalse(LTexto.Contains('abc123def'), LTexto);
  Assert.IsFalse(LTexto.Contains('abcdefghijklmnopqrstuvwx'), LTexto);
  Assert.IsFalse(LTexto.Contains('hunter2'), LTexto);
  Assert.IsFalse(LTexto.Contains('s3cr3t'), LTexto);
  Assert.IsTrue(LTexto.Contains('curl'), 'el resto del comando se conserva: ' + LTexto);

  LTexto := TAnalisisBitacora.Redactar('contraseña=abre77 CONTRASENA = "abre78" LPassword := ''abre''''79''; Clave:=''abre80''');
  Assert.IsFalse(LTexto.Contains('abre'), LTexto);
  Assert.IsFalse(LTexto.Contains('79'), 'la comilla doblada es parte del literal: ' + LTexto);
  Assert.AreEqual('Password := LeerClave; Password := ''''; X := ''a''',
    TAnalisisBitacora.Redactar('Password := LeerClave; Password := ''''; X := ''a'''), 'otra variable o nada no es un secreto');
end;

procedure TTestsBitacora.LoDeCodexSeAnotaConSuNombre;
var
  LEvento: TJSONObject;
  LAccion: TAccionAgente;
  LMotivo: string;
begin
  LEvento := TJSONObject.Create;
  try
    LEvento.AddPair('evento', 'PostToolUse').AddPair('sesion', 'cx-1').AddPair('cliente', 'codex')
      .AddPair('herramienta', 'apply_patch').AddPair('carpeta', FRaiz)
      .AddPair('ruta', TPath.Combine(FRaiz, 'Uno.pas') + #10 + TPath.Combine(FRaiz, 'Dos.pas'));
    Assert.IsTrue(TAnalisisBitacora.AccionDeHook(LEvento, LAccion, LMotivo), LMotivo);
    Assert.AreEqual('codex (hook)', LAccion.Cliente);
    Assert.AreEqual('edicion', LAccion.Tipo);
    Assert.AreEqual('apply_patch Uno.pas (y 1 más)', LAccion.Resumen);
    Assert.AreEqual('repo', LAccion.Trabajo);
    Assert.AreEqual(2, Integer(Length(LAccion.Archivos.Split([#10]))));
  finally
    LEvento.Free;
  end;

  LEvento := TJSONObject.Create;
  try
    LEvento.AddPair('evento', 'PostToolUse').AddPair('sesion', 'cx-1').AddPair('cliente', 'codex')
      .AddPair('herramienta', 'Bash').AddPair('carpeta', FRaiz).AddPair('comando', 'probar.cmd')
      .AddPair('sin_resultado', 'true');
    Assert.IsTrue(TAnalisisBitacora.AccionDeHook(LEvento, LAccion, LMotivo), LMotivo);
    Assert.AreEqual('desconocido', LAccion.Resultado, 'si no se sabe cómo acabó, no se da por bueno');
    Assert.AreEqual('probar.cmd', LAccion.Detalle, 'y no se dice que fuera en segundo plano');
  finally
    LEvento.Free;
  end;
end;

procedure TTestsBitacora.ElEventoDelHookSeConvierteEnAccionObservada;
var
  LEvento: TJSONObject;
  LAccion: TAccionAgente;
  LMotivo: string;
begin
  LEvento := TJSONObject.Create;
  try
    LEvento.AddPair('evento', 'PostToolUse').AddPair('sesion', 'uuid-1').AddPair('herramienta', 'Edit')
      .AddPair('ruta', TPath.Combine(FRaiz, 'src\Uno.pas')).AddPair('carpeta', FRaiz);
    Assert.IsTrue(TAnalisisBitacora.AccionDeHook(LEvento, LAccion, LMotivo), LMotivo);
    Assert.AreEqual('observado', LAccion.Origen);
    Assert.AreEqual('edicion', LAccion.Tipo);
    Assert.AreEqual('ok', LAccion.Resultado);
    Assert.AreEqual('repo', LAccion.Trabajo, 'el trabajo sale de la ruta');
    Assert.AreEqual('Edit Uno.pas', LAccion.Resumen);
  finally
    LEvento.Free;
  end;

  LEvento := TJSONObject.Create;
  try
    LEvento.AddPair('evento', 'PostToolUseFailure').AddPair('sesion', 'uuid-1').AddPair('herramienta', 'Bash')
      .AddPair('comando', 'cmd /c probar.cmd').AddPair('descripcion', 'Corre las pruebas')
      .AddPair('error', 'Tests Failed : 2').AddPair('carpeta', FRaiz);
    Assert.IsTrue(TAnalisisBitacora.AccionDeHook(LEvento, LAccion, LMotivo), LMotivo);
    Assert.AreEqual('prueba', LAccion.Tipo);
    Assert.AreEqual('fallo', LAccion.Resultado);
    Assert.AreEqual('Corre las pruebas', LAccion.Resumen);
    Assert.IsTrue(LAccion.Detalle.Contains('Tests Failed : 2'), LAccion.Detalle);
  finally
    LEvento.Free;
  end;

  LEvento := TJSONObject.Create;
  try
    LEvento.AddPair('sesion', 'uuid-1').AddPair('herramienta', 'Read').AddPair('ruta', 'C:\x.pas');
    Assert.IsFalse(TAnalisisBitacora.AccionDeHook(LEvento, LAccion, LMotivo), 'leer no se anota');
  finally
    LEvento.Free;
  end;
end;

procedure TTestsBitacora.LoDeclaradoSeContrastaConLoObservado;
var
  LAcciones: TArray<TAccionAgente>;
  LPrueba, LCommit, LCompilacion, LEdicion: TAccionAgente;
  I: Integer;
begin
  TBitacora.Registrar(Accion('uuid-1', 'prueba', 'ok', 'probar.cmd', 'observado'), 90);
  TBitacora.Registrar(Accion('uuid-1', 'commit', 'fallo', 'git commit', 'observado'), 90);
  TBitacora.Registrar(Accion('claude-a', 'prueba', 'ok', 'Las pruebas pasan'), 90);
  TBitacora.Registrar(Accion('claude-a', 'commit', 'ok', 'Commit hecho'), 90);
  TBitacora.Registrar(Accion('claude-a', 'compilacion', 'ok', 'Compila limpio'), 90);
  TBitacora.Registrar(Accion('claude-a', 'edicion', 'ok', 'Edita'), 90);
  LAcciones := Todas;
  for I := 0 to Integer(High(LAcciones)) do
    if LAcciones[I].Origen = 'declarado' then
      if LAcciones[I].Tipo = 'prueba' then
        LPrueba := LAcciones[I]
      else if LAcciones[I].Tipo = 'commit' then
        LCommit := LAcciones[I]
      else if LAcciones[I].Tipo = 'compilacion' then
        LCompilacion := LAcciones[I]
      else
        LEdicion := LAcciones[I];
  Assert.IsTrue(TAnalisisBitacora.Contrastar(LPrueba) = caRespaldada, 'el hook vio las pruebas acabar bien');
  Assert.IsTrue(TAnalisisBitacora.Contrastar(LCommit) = caContradicha, 'lo último observado del commit falló');
  Assert.IsTrue(TAnalisisBitacora.Contrastar(LCompilacion) = caSinRespaldo, 'el hook no vio ninguna compilación');
  Assert.IsTrue(TAnalisisBitacora.Contrastar(LEdicion) = caNoAplica, 'una edición no se contrasta');
end;

procedure TTestsBitacora.UnComandoEnSegundoPlanoNoAcabaBien;
var
  LEvento: TJSONObject;
  LAccion, LDeclarada: TAccionAgente;
  LMotivo: string;
begin
  LEvento := TJSONObject.Create;
  try
    LEvento.AddPair('evento', 'PostToolUse').AddPair('sesion', 'uuid-1').AddPair('herramienta', 'Bash')
      .AddPair('comando', './probar.cmd').AddPair('segundo_plano', 'true');
    Assert.IsTrue(TAnalisisBitacora.AccionDeHook(LEvento, LAccion, LMotivo), LMotivo);
  finally
    LEvento.Free;
  end;
  Assert.AreEqual('prueba', LAccion.Tipo);
  Assert.AreEqual('desconocido', LAccion.Resultado, 'al lanzarlo aún no se sabe cómo acaba');
  Assert.IsTrue(LAccion.Detalle.Contains('segundo plano'), LAccion.Detalle);
  // Ni respalda ni contradice a quien dice que las pruebas pasaron.
  TBitacora.Registrar(LAccion, 90);
  TBitacora.Registrar(Accion('claude-a', 'prueba', 'ok', 'Las pruebas pasan'), 90);
  LDeclarada := Todas[0];
  Assert.AreEqual('declarado', LDeclarada.Origen);
  Assert.IsTrue(TAnalisisBitacora.Contrastar(LDeclarada) = caSinRespaldo);
end;

procedure TTestsBitacora.RegistrarAccionAnotaElClienteRealYNoElQueManda;
var
  LRespuesta: string;
  LAcciones: TArray<TAccionAgente>;
begin
  LRespuesta := Llamar('registrar_accion', '{"tipo":"prueba","resultado":"ok","resumen":"Pasan 12 pruebas",' +
    '"root":"repo","archivos":"a.pas","_cliente":"otro-cliente-falso"}');
  Assert.IsFalse(LRespuesta.Contains('"isError":true'), LRespuesta);
  LAcciones := Todas;
  Assert.AreEqual(1, Integer(Length(LAcciones)));
  Assert.AreEqual('127.0.0.1 · cliente-de-prueba/1.0', LAcciones[0].Cliente, 'el cliente lo pone el servidor');
  Assert.AreEqual('repo', LAcciones[0].Trabajo);
  Assert.AreEqual('declarado', LAcciones[0].Origen);
  LRespuesta := Llamar('registrar_accion', '{"tipo":"prueba","resultado":"ok","resumen":"x","root":"no-existe"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), 'un trabajo que no existe se rechaza: ' + LRespuesta);
  LRespuesta := Llamar('bitacora', '{"root":"repo"}');
  Assert.IsTrue(LRespuesta.Contains('Pasan 12 pruebas'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('sin respaldo'), 'nada observado la respalda: ' + LRespuesta);
end;

procedure TTestsBitacora.UnaSesionConTokenNoFirmaSinElYConElQuedaVerificada;
var
  LTokenNuevo, LAviso, LRespuesta: string;
  LActivos: Boolean;
begin
  LActivos := TBuzon.TokensActivos;
  TBuzon.FijarTokens(True);
  try
    Assert.IsTrue(TBuzon.Registrar('claude-repo', 'claude', 'repo', False, '', LTokenNuevo, LAviso), LAviso);
    LRespuesta := Llamar('registrar_accion', '{"tipo":"nota","resultado":"ok","resumen":"x","author":"claude-repo"}');
    Assert.IsTrue(LRespuesta.Contains('"isError":true'), 'sin su token no firma: ' + LRespuesta);
    LRespuesta := Llamar('registrar_accion', '{"tipo":"nota","resultado":"ok","resumen":"con token",' +
      '"author":"claude-repo","token":"' + LTokenNuevo + '"}');
    Assert.IsFalse(LRespuesta.Contains('"isError":true'), LRespuesta);
    Assert.IsTrue(Todas[0].Verificada, 'con su token queda verificada');
    Assert.AreEqual('claude-repo', Todas[0].Sesion);
  finally
    TBuzon.FijarTokens(LActivos);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsBitacora);

end.
