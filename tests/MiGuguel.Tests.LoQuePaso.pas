// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.LoQuePaso;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Encargos,
  MiGuguel.Busqueda.ConfianzaEncargo,
  MiGuguel.Busqueda.Contraste;

type
  /// <summary>Lo dicho frente a lo visto, la jornada, lo que se repite y el motivo de una línea.</summary>
  [TestFixture]
  TTestsLoQuePaso = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    /// <summary>Todo cuelga de esta hora, de ayer: así ninguna prueba cruza la medianoche.</summary>
    FBase: TDateTime;
    function Hora(AMinuto: Integer): string;
    procedure Git(const AArgumentos: array of string);
    procedure Escribir(const ANombre: string; const ALineas: TArray<string>);
    /// <summary>Un encargo del minuto ADesde al AHasta. Con AHasta = 0 queda abierto.</summary>
    function Encargo(const ASesion: string; ADesde, AHasta: Integer; const ARespuesta: string; const AArchivos: TArray<string>;
      const ACommits: TArray<string> = []): Integer;
    procedure Accion(const ASesion, ATipo, AResultado: string; AMinuto: Integer; const AResumen: string = 'probar.cmd';
      const ASalida: string = ''; const AArchivos: string = '');
    function Veredicto(AId: Integer): TVeredictoDicho;
    function Nota(AId: Integer; out ATextos: string): TNivelConfianza;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test]
    [TestCase('Pasan', 'Hecho. Las 2061 pruebas pasan.;P', ';')]
    [TestCase('Paso con tilde', 'La comprobación completa pasó;P', ';')]
    [TestCase('Si con tilde', 'Sí: las pruebas pasan.;P', ';')]
    [TestCase('Recuento', 'Resultado: 40 de 40 pruebas;P', ';')]
    [TestCase('Sin fallos', 'Las pruebas pasan sin ningún fallo.;P', ';')]
    [TestCase('Ingles', 'All tests pass.;P', ';')]
    [TestCase('Con formato', '**Todas las pruebas pasan**;P', ';')]
    [TestCase('Compila y prueba', 'El proyecto compila sin avisos y las pruebas pasan.;PC', ';')]
    [TestCase('Commit', 'He hecho el commit en master.;K', ';')]
    [TestCase('Commit hecho', 'Commit hecho en master: f99d570.;K', ';')]
    [TestCase('Niega', 'Las pruebas no pasan.;', ';')]
    [TestCase('Fallan', 'Compila bien, pero dos pruebas fallan.;C', ';')]
    [TestCase('Condicion', 'Si las pruebas pasan, hago el commit.;', ';')]
    [TestCase('Pregunta', '¿Las pruebas pasan en tu equipo?;', ';')]
    [TestCase('Encargo', 'Recompila y reinicia el servidor.;', ';')]
    [TestCase('Paso de una lista', 'Las pruebas son el paso siguiente.;', ';')]
    [TestCase('Falta', 'Falta que las pruebas pasen en verde.;', ';')]
    [TestCase('No hay commit', 'No he hecho commit.;', ';')]
    [TestCase('Cita', '> Las pruebas pasan;', ';')]
    procedure SoloSeReconocenAfirmacionesClaras(const ATexto, AEsperado: string);
    [Test] procedure ElCodigoDeLaRespuestaNoCuenta;
    [Test] procedure SiSeVieronPasarQuedaVisto;
    [Test] procedure SiLoUltimoFalloLoDice;
    [Test] procedure SiCambioCodigoDespuesLoDice;
    [Test] procedure SiNoSeVieronLoDiceSoloSiLaSesionSeObserva;
    [Test] procedure LoDeUnEncargoAnteriorValeSiNoSeHaCambiadoCodigo;
    [Test] procedure EnSegundoPlanoNoSeAcusa;
    [Test] procedure ElCommitSeVeEnElRepositorio;
    [Test] procedure LaJornadaAgrupaPorTrabajoYDiceLoQueQuedoAMedias;
    [Test] procedure UnaPreguntaContestadaDespuesNoQuedaAMedias;
    [Test] procedure ElMarkdownSoloDeLoHechoCallaLosFallosYNoLlevaFormatoAjeno;
    [Test] procedure ElMismoErrorEnDosSesionesSaleUnaVezConSuArreglo;
    [Test] procedure UnCodigoDeSalidaSinMensajeNoCuenta;
    [Test] procedure ElArchivoQueRecaeSalePrimero;
    [Test] procedure LosDocumentosSoloSalenSiSePiden;
    [Test] procedure LaLineaLlevaAlEncargoQueHizoSuCommit;
    [Test] procedure LaLineaSinCommitLlevaALosQueLaDejaronAsi;
    [Test] procedure UnArchivoNuevoOSinEsaLinea;
    [Test] procedure LaConfianzaSigueALoQueSeVio;
    [Test] procedure SinCodigoNiAfirmacionesNoHayNota;
    [Test] procedure SiLasPruebasNuevasNoSeCuentanLoDice;
    [Test] procedure LoBorradoYLosAjustesSeNombran;
    [Test] procedure SeCuentanLasPruebasDeLaSalida;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.Tokens,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.EncargoTokens,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Jornada,
  MiGuguel.Busqueda.Llegada,
  MiGuguel.Busqueda.Repetidos;

function TTestsLoQuePaso.Hora(AMinuto: Integer): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', IncMinute(FBase, AMinuto));
end;

procedure TTestsLoQuePaso.Git(const AArgumentos: array of string);
var
  LResultado: TResultadoGit;
begin
  LResultado := TGit.Ejecutar(FRaiz, AArgumentos);
  Assert.IsTrue(LResultado.Correcto, LResultado.Salida);
end;

procedure TTestsLoQuePaso.Escribir(const ANombre: string; const ALineas: TArray<string>);
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, ANombre), string.Join(#13#10, ALineas) + #13#10, TEncoding.UTF8);
end;

procedure TTestsLoQuePaso.Preparar;
begin
  FBase := IncHour(IncDay(Date, -1), 10);
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-paso-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'repo');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\sqlite3.dll')), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'repo', FRaiz, ['pas'], [], 1024 * 1024);
end;

procedure TTestsLoQuePaso.Limpiar;
var
  LArchivo: string;
begin
  TFabricaConexiones.Liberar;
  if not TDirectory.Exists(FCarpeta) then
    Exit;
  // Los objetos de git son de solo lectura y así no se dejan borrar.
  for LArchivo in TDirectory.GetFiles(FCarpeta, '*', TSearchOption.soAllDirectories) do
    TFile.SetAttributes(LArchivo, []);
  TDirectory.Delete(FCarpeta, True);
end;

function TTestsLoQuePaso.Encargo(const ASesion: string; ADesde, AHasta: Integer; const ARespuesta: string;
  const AArchivos, ACommits: TArray<string>): Integer;
var
  LEncargo: TEncargo;
  LArchivos: TArray<TArchivoEncargo>;
  LArchivo: TArchivoEncargo;
  LCommits: TArray<TCommitEncargo>;
  LCommit: TCommitEncargo;
  LTexto: string;
begin
  LEncargo := Default(TEncargo);
  LEncargo.Sesion := ASesion;
  LEncargo.Peticion := 'Haz <b>algo</b> en ' + ASesion;
  LEncargo.Trabajos := 'repo';
  LEncargo.Inicio := Hora(ADesde);
  Result := TEncargos.Abrir(LEncargo, [], 0);
  if AHasta = 0 then
    Exit;
  for LTexto in AArchivos do
  begin
    LArchivo.Trabajo := 'repo';
    // «+» delante es un archivo nuevo y «-» uno borrado.
    LArchivo.Ruta := TPath.Combine(FRaiz, LTexto.TrimLeft(['+', '-']));
    LArchivo.Cambio := 'modificado';
    if LTexto.StartsWith('+') then
      LArchivo.Cambio := 'nuevo'
    else if LTexto.StartsWith('-') then
      LArchivo.Cambio := 'borrado';
    LArchivo.SinConfirmar := Length(ACommits) = 0;
    LArchivos := LArchivos + [LArchivo];
  end;
  for LTexto in ACommits do
  begin
    LCommit.Trabajo := 'repo';
    LCommit.CommitGit := LTexto;
    LCommit.Asunto := 'Asunto';
    LCommits := LCommits + [LCommit];
  end;
  TEncargos.Cerrar(Result, TEncargos.Cerrado, ARespuesta, '', LArchivos, LCommits);
  TFabricaConexiones.Conexion.ExecSQL('UPDATE encargos SET fin = ? WHERE id = ?', [Hora(AHasta), Result]);
end;

procedure TTestsLoQuePaso.Accion(const ASesion, ATipo, AResultado: string; AMinuto: Integer; const AResumen, ASalida,
  AArchivos: string);
var
  LAccion: TAccionAgente;
begin
  LAccion := Default(TAccionAgente);
  LAccion.Origen := TBitacora.Observado;
  LAccion.Sesion := ASesion;
  LAccion.Trabajo := 'repo';
  LAccion.Tipo := ATipo;
  LAccion.Resultado := AResultado;
  LAccion.Resumen := AResumen;
  LAccion.Detalle := AResumen;
  if ASalida <> '' then
    LAccion.Detalle := AResumen + sLineBreak + sLineBreak + ASalida;
  LAccion.Archivos := AArchivos;
  LAccion.Fecha := Hora(AMinuto);
  TBitacora.Registrar(LAccion, 0);
end;

function TTestsLoQuePaso.Veredicto(AId: Integer): TVeredictoDicho;
var
  LEncargo: TEncargo;
  LContrastes: TArray<TContrasteDicho>;
begin
  Assert.IsTrue(TEncargos.Obtener(AId, LEncargo));
  LContrastes := TContrasteEncargo.DeEncargo(LEncargo);
  Assert.AreEqual(1, Integer(Length(LContrastes)));
  Assert.AreNotEqual('', TContrasteEncargo.Explicar(LContrastes[0]));
  Result := LContrastes[0].Veredicto;
end;

function TTestsLoQuePaso.Nota(AId: Integer; out ATextos: string): TNivelConfianza;
var
  LEncargo: TEncargo;
  LConfianza: TConfianza;
  LPunto: TPuntoConfianza;
begin
  Assert.IsTrue(TEncargos.Obtener(AId, LEncargo));
  LConfianza := TConfianzaEncargo.De(LEncargo);
  ATextos := '';
  for LPunto in LConfianza.Puntos do
    ATextos := ATextos + LPunto.Texto + #10;
  Result := LConfianza.Nivel;
end;

procedure TTestsLoQuePaso.LaConfianzaSigueALoQueSeVio;
var
  LTextos: string;
begin
  Accion('bien', 'edicion', 'ok', 1, 'Edit Uno.pas', '', 'e:\x\Uno.pas');
  Accion('bien', 'prueba', 'ok', 2);
  Assert.AreEqual(ncCuadra, Nota(Encargo('bien', 0, 5, 'Hecho.', ['Uno.pas']), LTextos), LTextos);
  Accion('despues', 'prueba', 'ok', 1);
  Accion('despues', 'edicion', 'ok', 2, 'Edit Uno.pas', '', 'e:\x\Uno.pas');
  Assert.AreEqual(ncMirar, Nota(Encargo('despues', 0, 5, 'Hecho.', ['Uno.pas']), LTextos), LTextos);
  Accion('falla', 'prueba', 'fallo', 1);
  Assert.AreEqual(ncMirar, Nota(Encargo('falla', 0, 5, 'Hecho.', ['Uno.pas']), LTextos), LTextos);
  Accion('fondo', 'prueba', 'desconocido', 1);
  Assert.AreEqual(ncFalta, Nota(Encargo('fondo', 0, 5, 'Las pruebas pasan.', ['Uno.pas']), LTextos), LTextos);
  Accion('nada', 'compilacion', 'ok', 1);
  Assert.AreEqual(ncFalta, Nota(Encargo('nada', 0, 5, 'Las pruebas pasan.', ['Uno.pas']), LTextos), LTextos);
  // Lo de las pruebas se dice una vez, aunque el agente también lo afirme.
  Assert.AreEqual(2, Integer(Length(LTextos.Split([#10], TStringSplitOptions.ExcludeEmpty))), LTextos);
  Assert.AreEqual(ncFalta, Nota(Encargo('muda', 0, 5, 'Hecho.', ['Uno.pas']), LTextos), LTextos);
end;

procedure TTestsLoQuePaso.SinCodigoNiAfirmacionesNoHayNota;
var
  LTextos: string;
begin
  Assert.AreEqual(ncNada, Nota(Encargo('a', 0, 5, 'Te explico.', ['manual.md']), LTextos), LTextos);
  Assert.AreEqual(ncNada, Nota(Encargo('a', 6, 0, '', []), LTextos), LTextos);
end;

procedure TTestsLoQuePaso.SiLasPruebasNuevasNoSeCuentanLoDice;
var
  LTextos: string;
begin
  Accion('otra', 'prueba', 'ok', 1, 'probar.cmd', '  Tests Found   : 10');
  Accion('a', 'prueba', 'ok', 4, 'probar.cmd', '  Tests Found   : 10');
  Assert.AreEqual(ncFalta, Nota(Encargo('a', 2, 5, 'Hecho.', ['+tests\Nueva.pas']), LTextos), LTextos);
  Assert.Contains(LTextos, 'Nueva.pas');
  Accion('b', 'prueba', 'ok', 8, 'probar.cmd', '  Tests Found   : 12');
  Assert.AreEqual(ncCuadra, Nota(Encargo('b', 6, 9, 'Hecho.', ['+tests\Otra.pas']), LTextos), LTextos);
  Assert.Contains(LTextos, '12');
  // Menos que antes: pudo lanzar solo unas, y no se dice nada.
  Accion('c', 'prueba', 'ok', 12, 'Tests.exe --run:Mas', '  Tests Found   : 3');
  Assert.AreEqual(ncCuadra, Nota(Encargo('c', 10, 13, 'Hecho.', ['+tests\Mas.pas']), LTextos), LTextos);
  Assert.DoesNotContain(LTextos, 'Mas.pas');
end;

procedure TTestsLoQuePaso.LoBorradoYLosAjustesSeNombran;
var
  LTextos: string;
begin
  Assert.AreEqual(ncFalta, Nota(Encargo('a', 0, 5, 'Hecho.', ['-viejo.md', '-sitio\movido.md', '+otro\movido.md']), LTextos), LTextos);
  Assert.Contains(LTextos, 'viejo.md');
  Assert.DoesNotContain(LTextos, 'movido.md');
  Assert.AreEqual(ncNada, Nota(Encargo('limpia esto', 6, 7, 'Hecho.', ['-viejo.md']), LTextos), LTextos);
  Assert.AreEqual(ncFalta, Nota(Encargo('a', 8, 9, 'Hecho.', ['.claude\settings.json']), LTextos), LTextos);
  Assert.Contains(LTextos, 'settings.json');
end;

procedure TTestsLoQuePaso.SeCuentanLasPruebasDeLaSalida;
begin
  Assert.AreEqual(2310, TConfianzaEncargo.PruebasContadas('Done testing.'#13#10'Tests Found   : 2310'#13#10'Tests Passed  : 2310'));
  Assert.AreEqual(12, TConfianzaEncargo.PruebasContadas('==== 12 passed in 0.4s ===='));
  Assert.AreEqual(0, TConfianzaEncargo.PruebasContadas('  TuGuguel Tests Found   : 27'));
end;

procedure TTestsLoQuePaso.SoloSeReconocenAfirmacionesClaras(const ATexto, AEsperado: string);
const
  Letras: array[TClaseDicho] of string = ('P', 'C', 'K');
var
  LDicho: TDicho;
  LHay: string;
begin
  LHay := '';
  for LDicho in TContrasteEncargo.Dichos(ATexto) do
    LHay := LHay + Letras[LDicho.Clase];
  Assert.AreEqual(AEsperado, LHay);
end;

procedure TTestsLoQuePaso.ElCodigoDeLaRespuestaNoCuenta;
begin
  Assert.AreEqual(0, Integer(Length(TContrasteEncargo.Dichos('Mira:'#10'```'#10'todas las pruebas pasan'#10'```'#10'| pruebas | pasan |'))));
end;

procedure TTestsLoQuePaso.SiSeVieronPasarQuedaVisto;
begin
  Accion('a', 'edicion', 'ok', 1, 'Edit Uno.pas', '', 'e:\x\Uno.pas');
  Accion('a', 'prueba', 'fallo', 2);
  Accion('a', 'prueba', 'ok', 3);
  Accion('a', 'edicion', 'ok', 4, 'Edit manual.md', '', 'e:\x\manual.md');
  Assert.AreEqual(vdVisto, Veredicto(Encargo('a', 0, 5, 'Las pruebas pasan.', ['Uno.pas'])));
end;

procedure TTestsLoQuePaso.SiLoUltimoFalloLoDice;
begin
  Accion('a', 'prueba', 'ok', 1);
  Accion('a', 'prueba', 'fallo', 2);
  Assert.AreEqual(vdFallo, Veredicto(Encargo('a', 0, 5, 'Las pruebas pasan.', [])));
end;

procedure TTestsLoQuePaso.SiCambioCodigoDespuesLoDice;
begin
  Accion('a', 'prueba', 'ok', 1);
  Accion('a', 'edicion', 'ok', 2, 'Edit Uno.pas', '', 'e:\x\Uno.pas');
  Assert.AreEqual(vdAntesDeCambiar, Veredicto(Encargo('a', 0, 5, 'Las pruebas pasan.', ['Uno.pas'])));
end;

procedure TTestsLoQuePaso.SiNoSeVieronLoDiceSoloSiLaSesionSeObserva;
begin
  Accion('a', 'comando', 'ok', 1, 'git status');
  Assert.AreEqual(vdSinVer, Veredicto(Encargo('a', 0, 5, 'Las pruebas pasan.', [])));
  Assert.AreEqual(vdSinObservar, Veredicto(Encargo('muda', 0, 5, 'Las pruebas pasan.', [])));
end;

procedure TTestsLoQuePaso.LoDeUnEncargoAnteriorValeSiNoSeHaCambiadoCodigo;
begin
  Accion('a', 'prueba', 'ok', 1);
  Encargo('a', 0, 2, 'Hecho.', []);
  Assert.AreEqual(vdVisto, Veredicto(Encargo('a', 3, 4, 'Las pruebas pasaron.', ['manual.md'])));
  Assert.AreEqual(vdAntesDeCambiar, Veredicto(Encargo('a', 5, 6, 'Las pruebas pasaron.', ['Uno.pas'])));
end;

procedure TTestsLoQuePaso.EnSegundoPlanoNoSeAcusa;
begin
  Accion('a', 'prueba', 'desconocido', 1);
  Assert.AreEqual(vdSinSaber, Veredicto(Encargo('a', 0, 5, 'Las pruebas pasan.', [])));
end;

procedure TTestsLoQuePaso.ElCommitSeVeEnElRepositorio;
begin
  Accion('a', 'comando', 'ok', 1, 'git status');
  Assert.AreEqual(vdVisto, Veredicto(Encargo('a', 0, 5, 'Commit hecho.', ['Uno.pas'], ['abc123'])));
  Assert.AreEqual(vdSinVer, Veredicto(Encargo('a', 6, 7, 'Commit hecho.', ['Uno.pas'])));
end;

procedure TTestsLoQuePaso.LaJornadaAgrupaPorTrabajoYDiceLoQueQuedoAMedias;
var
  LJornada: TJornada;
begin
  Encargo('ayer', -24 * 60, -24 * 60 + 1, 'Hecho.', ['Viejo.pas']);
  Encargo('a', 0, 2, 'Hecho.', ['Uno.pas', 'Dos.pas'], ['abc123']);
  Accion('b', 'prueba', 'fallo', 4);
  Encargo('b', 3, 5, 'No he podido.', ['Uno.pas']);
  Encargo('c', 6, 0, '', []);
  TEncargoTokens.Guardar(TJornadas.Entre(Hora(-60), Hora(60), '').Grupos[0].Encargos[0].Encargo.Id, 'p', [Default(TTokensModelo)]);
  LJornada := TJornadas.Entre(Hora(-60), Hora(60), '');
  Assert.AreEqual(3, LJornada.TotalEncargos);
  Assert.AreEqual(1, Integer(Length(LJornada.Tokens)));
  Assert.AreEqual(1, LJornada.SinTokens, 'el terminado sin cuenta; el que sigue en marcha aún no puede tenerla');
  Assert.AreEqual(2, LJornada.TotalArchivos);
  Assert.AreEqual(1, LJornada.TotalCommits);
  Assert.AreEqual(2, LJornada.TotalAMedias);
  Assert.AreEqual(1, Integer(Length(LJornada.Grupos)));
  Assert.AreEqual('a', LJornada.Grupos[0].Encargos[0].Encargo.Sesion, 'del más antiguo al más reciente');
  Assert.IsFalse(LJornada.Grupos[0].Encargos[0].AMedias);
  Assert.AreEqual('probar.cmd', LJornada.Grupos[0].Encargos[1].Fallando);
  Assert.AreEqual(0, TJornadas.Entre(Hora(-60), Hora(60), 'otro').TotalEncargos);
end;

procedure TTestsLoQuePaso.UnaPreguntaContestadaDespuesNoQuedaAMedias;
begin
  Encargo('a', 0, 1, '¿Sigo?', []);
  Assert.AreEqual(1, TJornadas.Entre(Hora(-1), Hora(2), '').TotalAMedias);
  Encargo('a', 3, 4, 'Hecho.', []);
  Assert.AreEqual(0, TJornadas.Entre(Hora(-1), Hora(2), '').TotalAMedias);
end;

procedure TTestsLoQuePaso.ElMarkdownSoloDeLoHechoCallaLosFallosYNoLlevaFormatoAjeno;
var
  LJornada: TJornada;
  LTodo, LHecho: string;
begin
  Accion('b', 'prueba', 'fallo', 4);
  Encargo('b', 3, 5, 'Las pruebas pasan.', ['Uno.pas'], ['abc123']);
  LJornada := TJornadas.Entre(Hora(0), Hora(60), '');
  LTodo := TJornadas.Markdown(LJornada, 'Mi día', False);
  LHecho := TJornadas.Markdown(LJornada, 'Mi día', True);
  Assert.Contains(LTodo, 'probar.cmd');
  Assert.Contains(LTodo, 'Las pruebas pasan');
  Assert.DoesNotContain(LHecho, 'probar.cmd');
  Assert.DoesNotContain(LHecho, 'Las pruebas pasan');
  Assert.Contains(LHecho, 'abc123');
  Assert.Contains(LHecho, 'Haz \<b\>algo');
end;

procedure TTestsLoQuePaso.ElMismoErrorEnDosSesionesSaleUnaVezConSuArreglo;
var
  LFallos: TArray<TFalloRepetido>;
begin
  Accion('a', 'compilacion', 'fallo', 1, 'construir.cmd', 'E:\x\src\Uno.pas(12) Error: E2003 Undeclared identifier: ''TCosa''');
  Accion('a', 'edicion', 'ok', 2, 'Edit Uno.pas');
  Accion('a', 'compilacion', 'ok', 3, 'construir.cmd');
  Accion('b', 'compilacion', 'fallo', 10, 'construir.cmd', 'C:\otra\Uno.pas(98) Error: E2003 Undeclared identifier: ''TCosa''');
  Accion('b', 'compilacion', 'fallo', 11, 'construir.cmd', 'Uno.pas(3) Error: E2010 Incompatible types');
  LFallos := TRepetidos.Fallos(Hora(0), '');
  Assert.AreEqual(1, Integer(Length(LFallos)), 'el que sale una vez no se repite');
  Assert.AreEqual(2, LFallos[0].Veces);
  Assert.AreEqual(2, LFallos[0].Sesiones);
  Assert.AreEqual('Uno.pas Error: E2003 Undeclared identifier: ''TCosa''', LFallos[0].Firma);
  Assert.AreEqual(Hora(10), LFallos[0].Ultima.Fecha);
  Assert.IsTrue(LFallos[0].Arreglado, 'el último no se arregló, pero el de antes sí');
  Assert.AreEqual(Hora(3), LFallos[0].Buena.Fecha);
  Assert.AreEqual(1, Integer(Length(LFallos[0].Entremedias)));
  Assert.AreEqual('Edit Uno.pas', LFallos[0].Entremedias[0].Resumen);
end;

procedure TTestsLoQuePaso.UnCodigoDeSalidaSinMensajeNoCuenta;
begin
  Accion('a', 'comando', 'fallo', 1, 'grep nada docs', 'Exit code 1');
  Accion('b', 'comando', 'fallo', 2, 'grep nada docs', 'Exit code 1');
  Assert.AreEqual(0, Integer(Length(TRepetidos.Fallos(Hora(0), ''))));
  Accion('a', 'comando', 'fallo', 3, 'python t.py', 'Exit code 1'#10'Traceback (most recent call last):'#10'KeyError: ''x''');
  Accion('a', 'comando', 'ok', 4, 'ls');
  Accion('a', 'comando', 'fallo', 5, 'python t.py', 'Exit code 1'#10'Traceback (most recent call last):'#10'KeyError: ''x''');
  Accion('a', 'comando', 'ok', 6, 'python otro.py');
  Assert.AreEqual('KeyError: ''x''', TRepetidos.Fallos(Hora(0), '')[0].Firma);
  Assert.AreEqual(Hora(6), TRepetidos.Fallos(Hora(0), '')[0].Buena.Fecha, 'ls no es el mismo programa');
end;

procedure TTestsLoQuePaso.ElArchivoQueRecaeSalePrimero;
var
  LArchivos: TArray<TArchivoConflictivo>;
begin
  Accion('a', 'prueba', 'ok', 1);
  Encargo('a', 0, 2, '', ['Recae.pas', 'Mucho.pas']);
  Encargo('b', 3, 4, '', ['Recae.pas', 'Mucho.pas', 'Poco.pas']);
  Encargo('c', 5, 6, '', ['Mucho.pas']);
  Accion('d', 'prueba', 'fallo', 8);
  Accion('d', 'prueba', 'ok', 9);
  Encargo('d', 7, 10, '', ['Recae.pas']);
  LArchivos := TRepetidos.Archivos(Hora(0), 'REPO', False);
  Assert.AreEqual(2, Integer(Length(LArchivos)));
  Assert.AreEqual('Recae.pas', ExtractFileName(LArchivos[0].Ruta));
  Assert.AreEqual(1, LArchivos[0].Recaidas);
  Assert.AreEqual(1, LArchivos[0].ConFallos);
  Assert.AreEqual('Mucho.pas', ExtractFileName(LArchivos[1].Ruta));
  Assert.AreEqual(3, Integer(Length(LArchivos[1].Encargos)));
  Assert.AreEqual(0, LArchivos[1].Recaidas);
end;

procedure TTestsLoQuePaso.LosDocumentosSoloSalenSiSePiden;
begin
  Encargo('a', 0, 1, '', ['manual.md']);
  Encargo('b', 2, 3, '', ['manual.md']);
  Encargo('c', 4, 5, '', ['manual.md']);
  Assert.AreEqual(0, Integer(Length(TRepetidos.Archivos(Hora(0), '', False))));
  Assert.AreEqual(1, Integer(Length(TRepetidos.Archivos(Hora(0), '', True))));
  Assert.AreEqual(0, Integer(Length(TRepetidos.Archivos(Hora(0), 'otro', True))));
end;

procedure TTestsLoQuePaso.LaLineaLlevaAlEncargoQueHizoSuCommit;
var
  LHash: string;
  LId: Integer;
  LLinea: TLineaArchivo;

  procedure Confirmar(const AAsunto: string; AMinuto: Integer);
  begin
    Git(['add', '-A']);
    Git(['-c', 'user.name=prueba', '-c', 'user.email=prueba@example.com', 'commit', '-q', '-m', AAsunto]);
    LHash := Trim(TGit.Ejecutar(FRaiz, ['rev-parse', 'HEAD']).Salida);
  end;

begin
  Git(['init', '-q']);
  Git(['config', 'core.autocrlf', 'false']);
  Escribir('Viejo.pas', ['uno', 'dos', 'tres']);
  Confirmar('Primero', 0);
  // Un commit lleva la hora del reloj: el encargo la rodea.
  Git(['mv', 'Viejo.pas', 'Año.pas']);
  Escribir('Año.pas', ['uno', 'DOS', 'tres']);
  Confirmar('Segundo · con acento', 0);
  LId := Encargo('a', 0, 24 * 60 * 2, '', ['Año.pas'], [LHash]);
  LLinea := TLlegada.DeLinea(TPath.Combine(FRaiz, 'Año.pas'), 2);
  Assert.IsTrue(LLinea.ConGit);
  Assert.IsFalse(LLinea.SinConfirmar);
  Assert.AreEqual(LHash, LLinea.Commit.CommitGit);
  Assert.AreEqual('Segundo · con acento', LLinea.Commit.Asunto);
  Assert.AreEqual(laEste, LLinea.Commit.Llegada);
  Assert.AreEqual(LId, LLinea.Commit.Encargos[0]);
  Assert.AreEqual('Primero', TLlegada.DeLinea(TPath.Combine(FRaiz, 'Año.pas'), 1).Commit.Asunto);
end;

procedure TTestsLoQuePaso.LaLineaSinCommitLlevaALosQueLaDejaronAsi;
var
  LLinea: TLineaArchivo;
begin
  Git(['init', '-q']);
  Git(['config', 'core.autocrlf', 'false']);
  Escribir('Uno.pas', ['uno', 'dos']);
  Encargo('antes', 0, 1, '', ['Uno.pas']);
  Git(['add', '-A']);
  Git(['-c', 'user.name=prueba', '-c', 'user.email=prueba@example.com', 'commit', '-q', '-m', 'Primero']);
  Escribir('Uno.pas', ['uno', 'DOS']);
  Assert.AreEqual(laSoloCommit, TLlegada.DeLinea(TPath.Combine(FRaiz, 'Uno.pas'), 2).Commit.Llegada, 'a mano');
  Encargo('a', 24 * 60 * 2, 24 * 60 * 2 + 1, '', ['Uno.pas']);
  LLinea := TLlegada.DeLinea(TPath.Combine(FRaiz, 'Uno.pas'), 2);
  Assert.IsTrue(LLinea.SinConfirmar);
  Assert.AreEqual(1, Integer(Length(LLinea.Commit.Encargos)), 'el de antes del commit no pudo escribirla');
  Assert.IsFalse(TLlegada.DeLinea(TPath.Combine(FRaiz, 'Uno.pas'), 1).SinConfirmar);
end;

procedure TTestsLoQuePaso.UnArchivoNuevoOSinEsaLinea;
begin
  Escribir('Uno.pas', ['uno']);
  Assert.IsFalse(TLlegada.DeLinea(TPath.Combine(FRaiz, 'Uno.pas'), 1).ConGit, 'sin repositorio');
  Git(['init', '-q']);
  Assert.IsTrue(TLlegada.DeLinea(TPath.Combine(FRaiz, 'Uno.pas'), 1).SinConfirmar);
  Git(['add', '-A']);
  Git(['-c', 'user.name=prueba', '-c', 'user.email=prueba@example.com', 'commit', '-q', '-m', 'Primero']);
  Assert.IsFalse(TLlegada.DeLinea(TPath.Combine(FRaiz, 'Uno.pas'), 99).ConGit);
  Assert.IsFalse(TLlegada.DeLinea(TPath.Combine(FRaiz, 'Uno.pas'), 0).ConGit);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsLoQuePaso);

end.
