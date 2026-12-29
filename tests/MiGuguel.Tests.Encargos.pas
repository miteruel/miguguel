// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Encargos;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  MiGuguel.Busqueda.CambiosEncargo;

type
  /// <summary>Los encargos a los agentes, sobre un repositorio git de verdad en una carpeta temporal.</summary>
  [TestFixture]
  TTestsEncargos = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    procedure Git(const AArgumentos: array of string);
    procedure Escribir(const ANombre, ATexto: string);
    procedure ConfirmarA(AFecha: TDateTime; const AMensaje: string);
    function Evento(const AEvento, ASesion, APeticion, ATexto: string; const AAutorizados: string = 'repo';
      const ACarpeta: string = ''): Integer;
    /// <summary>«nombre:cambio» de cada archivo del encargo, por orden y con espacios entre medias.</summary>
    function Lineas(AId: Integer; const ANombre: string; out AOrigen: TOrigenCambio): string;
    function Cambios(AId: Integer): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SinAutorizarNoSeGuardaNada;
    [Test] procedure SalenTodosLosCambiosYNoLosQueYaEstaban;
    [Test] procedure UnCommitDentroDelEncargoQuedaConSusArchivos;
    [Test] procedure ConfirmarLoQueYaEstabaCambiadoNoCuentaComoCambio;
    [Test] procedure UnaSesionAbiertaEnLaCarpetaDeArribaTambienVale;
    [Test] procedure PedirOtraCosaCierraElAnteriorComoInterrumpido;
    [Test] procedure SiSigueSoloSeAnadeAlMismoEncargo;
    [Test]
    [TestCase('Tarea en segundo plano', '<task-notification>#<task-id>b1</task-id>#</task-notification>')]
    [TestCase('Subagente', '<agent-message from="a1">#[Subagent hand-back] Listo')]
    procedure UnAvisoInternoSigueElEncargoDeLaPersona(const AAviso: string);
    [Test] procedure UnAvisoInternoConElEncargoAbiertoNoLoInterrumpe;
    [Test] procedure CortarLoQueSiguioPorUnAvisoGuardaSusCambios;
    [Test] procedure HablarDeUnAvisoEsUnaPeticion;
    [Test] procedure DosSesionesALaVezSeAvisan;
    [Test] procedure LosTokensVanASuEncargoYNoSeSumanDosVeces;
    [Test] procedure LosTokensDeOtraPeticionNoSeCuelanEnElEncargo;
    [Test] procedure LoEscritoAMediasDiceQuienLlevaSusTokens;
    [Test] procedure UnosTokensMalFormadosNoEstropeanElFinal;
    [Test] procedure LosSecretosNoSeGuardanYElTextoLargoSi;
    [Test] procedure UnaAccionQueLlegaTrasElFinalCuentaEnSuEncargo;
    [Test] procedure BorrarQuitaElEncargoYSusAcciones;
    [Test] procedure SeBuscaPorPeticionRespuestaArchivoYCommit;
    [Test] procedure SinGitSeGuardaYSeDice;
    [Test] procedure LasLineasSalenDeSusCommits;
    [Test] procedure LasLineasSalenDelCommitPosterior;
    [Test] procedure LasLineasSinConfirmarSalenDeLoQueHayAhora;
    [Test] procedure LoIgnoradoPorGitNoSeEnsena;
    [Test] procedure UnRepositorioDentroDelTrabajoTambienSeMira;
    [Test] procedure UnaCarpetaQueSeSaleDelTrabajoNoSeMira;
    [Test] procedure ElParcheNoConfundeGuionesConCabeceras;
    [Test] procedure LaRespuestaConFormatoNoPideNadaFuera;
  end;

implementation

uses
  Winapi.Windows,
  System.DateUtils,
  System.IOUtils,
  System.JSON,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.Tokens,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.EncargoTokens,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Bitacora,
  MiGuguel.Busqueda.Encargos,
  MiGuguel.Web.Controladores.Encargos;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsEncargos.Git(const AArgumentos: array of string);
var
  LResultado: TResultadoGit;
begin
  LResultado := TGit.Ejecutar(FRaiz, AArgumentos);
  Assert.IsTrue(LResultado.Correcto, LResultado.Salida);
end;

procedure TTestsEncargos.Escribir(const ANombre, ATexto: string);
begin
  TDirectory.CreateDirectory(ExtractFilePath(TPath.Combine(FRaiz, ANombre)));
  TFile.WriteAllText(TPath.Combine(FRaiz, ANombre), ATexto, TEncoding.UTF8);
end;

/// <summary>Un commit de todo con esa fecha: las de git van por segundos, y la prueba dura menos.</summary>
procedure TTestsEncargos.ConfirmarA(AFecha: TDateTime; const AMensaje: string);
begin
  SetEnvironmentVariable('GIT_COMMITTER_DATE', PChar(FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', AFecha)));
  try
    Git(['commit', '-q', '-a', '-m', AMensaje]);
  finally
    SetEnvironmentVariable('GIT_COMMITTER_DATE', nil);
  end;
end;

procedure TTestsEncargos.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-encargos-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'repo');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'repo', FRaiz, ['pas'], [], 1024 * 1024);
  Git(['init', '-q']);
  Git(['config', 'user.name', 'prueba']);
  Git(['config', 'user.email', 'prueba@example.com']);
  Git(['config', 'core.autocrlf', 'false']);
  Escribir('uno.pas', 'uno');
  Escribir('dos.pas', 'dos');
  Escribir('tres.pas', 'tres');
  Git(['add', '-A']);
  Git(['commit', '-q', '-m', 'Primero']);
end;

procedure TTestsEncargos.UnaAccionQueLlegaTrasElFinalCuentaEnSuEncargo;

  procedure Llega(AHaceMs: Integer);
  var
    LEvento: TJSONObject;
    LAccion: TAccionAgente;
    LMotivo: string;
  begin
    LEvento := TJSONObject.ParseJSONValue('{"evento":"PostToolUse","sesion":"s1","herramienta":"Bash","comando":"ls",' +
      '"hace_ms":' + IntToStr(AHaceMs) + '}') as TJSONObject;
    try
      Assert.IsTrue(TAnalisisBitacora.AccionDeHook(LEvento, LAccion, LMotivo), LMotivo);
    finally
      LEvento.Free;
    end;
    TBitacora.Registrar(LAccion, 0);
  end;

var
  LId: Integer;
  LEncargo: TEncargo;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Haz algo');
  Evento('Stop', 's1', 'p1', 'Hecho');
  // Como si hubiera durado de hace 30 s a hace 10 s.
  TFabricaConexiones.Conexion.ExecSQL('UPDATE encargos SET inicio = ?, fin = ? WHERE id = ?',
    [FormatDateTime('yyyy-mm-dd hh:nn:ss', IncSecond(Now, -30)), FormatDateTime('yyyy-mm-dd hh:nn:ss', IncSecond(Now, -10)), LId]);
  Llega(0);
  TEncargos.Obtener(LId, LEncargo);
  Assert.AreEqual(0, LEncargo.TotalAcciones, 'lo que pasó después del final no es suyo');
  Llega(15000);
  TEncargos.Obtener(LId, LEncargo);
  Assert.AreEqual(1, LEncargo.TotalAcciones, 'lo que pasó antes, aunque llegue tarde, sí');
end;

procedure TTestsEncargos.Limpiar;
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

function TTestsEncargos.Evento(const AEvento, ASesion, APeticion, ATexto, AAutorizados, ACarpeta: string): Integer;
var
  LEvento: TJSONObject;
  LMotivo: string;
begin
  LEvento := TJSONObject.Create;
  try
    LEvento.AddPair('evento', AEvento).AddPair('sesion', ASesion).AddPair('peticion_id', APeticion)
      .AddPair('cliente', 'prueba').AddPair('texto', ATexto);
    if ACarpeta = '' then
      LEvento.AddPair('carpeta', FRaiz)
    else
      LEvento.AddPair('carpeta', ACarpeta);
    Result := TAnalisisEncargos.Evento(LEvento, AAutorizados, 0, LMotivo);
    if Result = 0 then
      Assert.AreNotEqual('', LMotivo, 'si no se guarda, se dice por qué');
  finally
    LEvento.Free;
  end;
end;

/// <summary>Las líneas añadidas y quitadas de ese archivo, seguidas: «-uno+dos».</summary>
function TTestsEncargos.Lineas(AId: Integer; const ANombre: string; out AOrigen: TOrigenCambio): string;
var
  LEncargo: TEncargo;
  LArchivo: TArchivoEncargo;
  LCambio: TCambioArchivo;
  LLinea: TLineaCambio;
begin
  Result := '';
  AOrigen := ocNinguno;
  TEncargos.Obtener(AId, LEncargo);
  for LArchivo in TEncargos.Archivos(AId) do
    if SameText(ExtractFileName(LArchivo.Ruta), ANombre) then
    begin
      LCambio := TCambiosEncargo.DeArchivo(LEncargo, LArchivo);
      AOrigen := LCambio.Origen;
      for LLinea in LCambio.Lineas do
        if LLinea.Tipo = tcAnadida then
          Result := Result + '+' + LLinea.Texto.Replace(#$FEFF, '')
        else if LLinea.Tipo = tcQuitada then
          Result := Result + '-' + LLinea.Texto.Replace(#$FEFF, '');
      Exit;
    end;
  Assert.Fail('el archivo no está en el encargo: ' + ANombre);
end;

function TTestsEncargos.Cambios(AId: Integer): string;
var
  LArchivo: TArchivoEncargo;
begin
  Result := '';
  for LArchivo in TEncargos.Archivos(AId) do
  begin
    Assert.IsTrue(LArchivo.Ruta.ToLower.StartsWith(FCarpeta.ToLower) or TFile.Exists(LArchivo.Ruta) or
      (LArchivo.Cambio = 'borrado'), 'la ruta es completa: ' + LArchivo.Ruta);
    Result := Trim(Result + ' ' + ExtractFileName(LArchivo.Ruta) + ':' + LArchivo.Cambio);
  end;
end;

procedure TTestsEncargos.SinAutorizarNoSeGuardaNada;
begin
  Assert.AreEqual(0, Evento('UserPromptSubmit', 's1', 'p1', 'Haz algo', ''));
  Assert.AreEqual(0, Evento('UserPromptSubmit', 's1', 'p1', 'Haz algo', 'otro'));
  Assert.AreEqual(0, Evento('UserPromptSubmit', 's1', 'p1', 'Haz algo', 'repo', 'C:\otra-carpeta'));
  Assert.AreEqual(0, Evento('Stop', 's1', 'p1', 'Hecho'));
  Assert.AreEqual(0, TEncargos.Total);
end;

procedure TTestsEncargos.SalenTodosLosCambiosYNoLosQueYaEstaban;
var
  LId: Integer;
  LEncargo: TEncargo;
begin
  // Antes de empezar: dos.pas ya estaba cambiado y viejo.txt ya sobraba.
  Escribir('dos.pas', 'dos cambiado antes');
  Escribir('viejo.txt', 'viejo');
  Escribir('sigue.txt', 'a');
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Cambia uno');
  Assert.IsTrue(LId > 0);
  Escribir('uno.pas', 'uno cambiado');
  Escribir('sigue.txt', 'b');
  Escribir('sub\año nuevo.pas', 'nuevo');
  TFile.Delete(TPath.Combine(FRaiz, 'tres.pas'));
  Assert.AreEqual(LId, Evento('Stop', 's1', 'p1', 'Hecho'));
  Assert.AreEqual('sigue.txt:modificado año nuevo.pas:nuevo tres.pas:borrado uno.pas:modificado', Cambios(LId));
  Assert.IsTrue(TEncargos.Obtener(LId, LEncargo));
  Assert.AreEqual('cerrado', LEncargo.Estado);
  Assert.AreEqual('Cambia uno', LEncargo.Peticion);
  Assert.AreEqual('Hecho', LEncargo.Respuesta);
  Assert.AreEqual('repo', LEncargo.Trabajos);
  Assert.AreEqual('', LEncargo.Avisos);
  Assert.AreEqual(4, LEncargo.TotalArchivos);
end;

procedure TTestsEncargos.LasLineasSalenDeSusCommits;
var
  LId: Integer;
  LOrigen: TOrigenCambio;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Cambia y confirma');
  Escribir('uno.pas', 'uno cambiado');
  Escribir('con [corchetes].pas', 'nuevo');
  Git(['rm', '-q', 'tres.pas']);
  Git(['add', '-A']);
  Git(['commit', '-q', '-m', 'Primero del encargo']);
  Escribir('uno.pas', 'uno otra vez');
  Git(['commit', '-q', '-a', '-m', 'Segundo del encargo']);
  Evento('Stop', 's1', 'p1', 'Hecho');
  // Lo que venga después no es de este encargo.
  Escribir('uno.pas', 'de otro');
  Assert.AreEqual('-uno+uno cambiado-uno cambiado+uno otra vez', Lineas(LId, 'uno.pas', LOrigen));
  Assert.IsTrue(LOrigen = ocSusCommits);
  Assert.AreEqual('+nuevo', Lineas(LId, 'con [corchetes].pas', LOrigen));
  Assert.AreEqual('-tres', Lineas(LId, 'tres.pas', LOrigen));
end;

procedure TTestsEncargos.LasLineasSalenDelCommitPosterior;
var
  LId: Integer;
  LOrigen: TOrigenCambio;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Cambia uno');
  Escribir('uno.pas', 'uno cambiado');
  Evento('Stop', 's1', 'p1', 'Hecho');
  Evento('UserPromptSubmit', 's1', 'p2', 'Haz el commit');
  ConfirmarA(IncHour(Now), 'Lo confirma');
  Evento('Stop', 's1', 'p2', 'Hecho');
  Escribir('uno.pas', 'mucho después');
  ConfirmarA(IncHour(Now, 2), 'Otro');
  Assert.AreEqual('-uno+uno cambiado', Lineas(LId, 'uno.pas', LOrigen));
  Assert.IsTrue(LOrigen = ocCommitPosterior);
end;

procedure TTestsEncargos.LasLineasSinConfirmarSalenDeLoQueHayAhora;
var
  LId: Integer;
  LOrigen: TOrigenCambio;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Cambia uno');
  Escribir('uno.pas', 'uno cambiado');
  Escribir('nuevo.pas', 'a' + #13#10 + 'b' + #13#10);
  Evento('Stop', 's1', 'p1', 'Hecho');
  Assert.AreEqual('-uno+uno cambiado', Lineas(LId, 'uno.pas', LOrigen));
  Assert.IsTrue(LOrigen = ocSinConfirmar);
  Assert.AreEqual('+a+b', Lineas(LId, 'nuevo.pas', LOrigen), 'el que git no sigue sale entero');
  Assert.IsTrue(LOrigen = ocSinConfirmar);
  Escribir('uno.pas', 'uno');
  Assert.AreEqual('', Lineas(LId, 'uno.pas', LOrigen), 'deshecho: no hay nada que enseñar');
  Assert.IsTrue(LOrigen = ocNinguno);
end;

procedure TTestsEncargos.LoIgnoradoPorGitNoSeEnsena;
var
  LId: Integer;
  LOrigen: TOrigenCambio;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Crea la configuración');
  Escribir('secreto.ini', 'clave');
  Evento('Stop', 's1', 'p1', 'Hecho');
  Escribir('.gitignore', '*.ini');
  Assert.AreEqual('', Lineas(LId, 'secreto.ini', LOrigen));
  Assert.IsTrue(LOrigen = ocNinguno);
end;

procedure TTestsEncargos.UnRepositorioDentroDelTrabajoTambienSeMira;
var
  LId: Integer;
  LOrigen: TOrigenCambio;
  LFuera, LDentro: string;
  LEncargo: TEncargo;
begin
  // Un repositorio con otro dentro: el de fuera lo ignora.
  LFuera := FRaiz;
  LDentro := TPath.Combine(FRaiz, 'sub\propio');
  Escribir('.gitignore', '/sub/propio/');
  Escribir('sub\propio\codigo.pas', 'antes');
  Git(['add', '-A']);
  Git(['commit', '-q', '-m', 'Ignora el de dentro']);
  FRaiz := LDentro;
  try
    Git(['init', '-q']);
    Git(['config', 'user.name', 'prueba']);
    Git(['config', 'user.email', 'prueba@example.com']);
    Git(['config', 'core.autocrlf', 'false']);
    Git(['add', '-A']);
    Git(['commit', '-q', '-m', 'El de dentro']);
    LId := Evento('UserPromptSubmit', 's1', 'p1', 'Cambia los dos', 'repo', TPath.Combine(LDentro, '..\propio'));
    Escribir('codigo.pas', 'despues');
    Git(['commit', '-q', '-a', '-m', 'Commit de dentro']);
    Escribir('nuevo.pas', 'x');
    FRaiz := LFuera;
    Escribir('uno.pas', 'uno cambiado');
    Git(['commit', '-q', '-a', '-m', 'Commit de fuera']);
    Evento('Stop', 's1', 'p1', 'Hecho', 'repo', LDentro);
  finally
    FRaiz := LFuera;
  end;
  Assert.AreEqual('codigo.pas:modificado nuevo.pas:nuevo uno.pas:modificado', Cambios(LId));
  Assert.AreEqual(2, Integer(Length(TEncargos.Commits(LId))), 'los commits de los dos');
  Assert.AreEqual('-antes+despues', Lineas(LId, 'codigo.pas', LOrigen));
  Assert.IsTrue(LOrigen = ocSusCommits);
  Assert.AreEqual('-uno+uno cambiado', Lineas(LId, 'uno.pas', LOrigen));
  Assert.AreEqual('+x', Lineas(LId, 'nuevo.pas', LOrigen));
  Assert.IsTrue(LOrigen = ocSinConfirmar);
  TEncargos.Obtener(LId, LEncargo);
  Assert.AreEqual('', LEncargo.Avisos);
  Assert.AreEqual('repo', LEncargo.Trabajos);
end;

procedure TTestsEncargos.UnaCarpetaQueSeSaleDelTrabajoNoSeMira;
var
  LId: Integer;
  LFoto: TFotoEncargo;
begin
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'otro'));
  Assert.IsTrue(TGit.Ejecutar(TPath.Combine(FCarpeta, 'otro'), ['init', '-q']).Correcto);
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Hola', 'repo', FRaiz + '\..\otro');
  for LFoto in TEncargos.Fotos(LId) do
    Assert.AreEqual(FRaiz.ToLower, LFoto.Raiz.ToLower);
end;

procedure TTestsEncargos.ElParcheNoConfundeGuionesConCabeceras;
var
  LCambio: TCambioArchivo;
begin
  LCambio := TCambiosEncargo.LeerParche('@commit abc1234 Asunto'#10#10'diff --git a/x b/x'#10'--- a/x'#10'+++ b/x'#10 +
    '@@ -10,3 +10,3 @@ algo'#10' igual'#13#10'--- menos'#10'+++ mas'#10'\ No newline at end of file'#10);
  Assert.AreEqual(5, Integer(Length(LCambio.Lineas)));
  Assert.IsTrue(LCambio.Lineas[0].Tipo = tcCommit);
  Assert.AreEqual('igual', LCambio.Lineas[2].Texto);
  Assert.AreEqual('-- menos', LCambio.Lineas[3].Texto);
  Assert.AreEqual(11, LCambio.Lineas[3].Antes);
  Assert.AreEqual('++ mas', LCambio.Lineas[4].Texto);
  Assert.AreEqual(11, LCambio.Lineas[4].Despues);
end;

procedure TTestsEncargos.LaRespuestaConFormatoNoPideNadaFuera;
var
  LHtml: string;
begin
  LHtml := TControladorEncargos.ConFormato('**Hecho** en `x.pas` <b>ya</b> ![foto](https://malo.example/a.png) ' +
    '[borra](/encargos/borrar) [web](https://bueno.example)');
  Assert.IsTrue(LHtml.Contains('<strong>Hecho</strong>'), LHtml);
  Assert.IsTrue(LHtml.Contains('<code>x.pas</code>'), LHtml);
  Assert.IsTrue(LHtml.Contains('&lt;b&gt;ya'), LHtml);
  Assert.IsFalse(LHtml.Contains('<img'), LHtml);
  Assert.IsFalse(LHtml.Contains('/encargos/borrar'), LHtml);
  Assert.IsTrue(LHtml.Contains('href="https://bueno.example"'), LHtml);
end;

procedure TTestsEncargos.UnCommitDentroDelEncargoQuedaConSusArchivos;
var
  LId: Integer;
  LCommits: TArray<TCommitEncargo>;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Cambia uno y confirma');
  Escribir('uno.pas', 'uno cambiado');
  Escribir('cuatro.pas', 'cuatro');
  Git(['rm', '-q', 'tres.pas']);
  Git(['add', '-A']);
  Git(['commit', '-q', '-m', 'Cambia uno, añade cuatro']);
  Evento('Stop', 's1', 'p1', 'Hecho');
  Assert.AreEqual('cuatro.pas:nuevo tres.pas:borrado uno.pas:modificado', Cambios(LId));
  LCommits := TEncargos.Commits(LId);
  Assert.AreEqual(1, Integer(Length(LCommits)));
  Assert.AreEqual('Cambia uno, añade cuatro', LCommits[0].Asunto);
  Assert.AreEqual(40, Length(LCommits[0].CommitGit));
end;

procedure TTestsEncargos.ConfirmarLoQueYaEstabaCambiadoNoCuentaComoCambio;
var
  LId: Integer;
  LEncargo: TEncargo;
begin
  Escribir('uno.pas', 'cambiado en un encargo anterior');
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'haz el commit');
  Git(['commit', '-q', '-a', '-m', 'Lo de antes']);
  Evento('Stop', 's1', 'p1', 'Hecho');
  Assert.AreEqual('uno.pas:confirmado', Cambios(LId));
  TEncargos.Obtener(LId, LEncargo);
  Assert.AreEqual(0, LEncargo.TotalArchivos);
  Assert.AreEqual(1, LEncargo.TotalCommits);
end;

procedure TTestsEncargos.UnaSesionAbiertaEnLaCarpetaDeArribaTambienVale;
var
  LId: Integer;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Desde arriba', 'REPO, otro', FCarpeta);
  Assert.IsTrue(LId > 0);
  Escribir('uno.pas', 'x');
  Evento('Stop', 's1', 'p1', 'Hecho', 'repo', FCarpeta);
  Assert.AreEqual('uno.pas:modificado', Cambios(LId));
end;

procedure TTestsEncargos.PedirOtraCosaCierraElAnteriorComoInterrumpido;
var
  LUno, LDos: Integer;
  LEncargo: TEncargo;
begin
  LUno := Evento('UserPromptSubmit', 's1', 'p1', 'Primero');
  Escribir('uno.pas', 'x');
  LDos := Evento('UserPromptSubmit', 's1', 'p2', 'Mejor esto');
  Escribir('dos.pas', 'x');
  Evento('Stop', 's1', 'p2', 'Hecho');
  TEncargos.Obtener(LUno, LEncargo);
  Assert.AreEqual('interrumpido', LEncargo.Estado);
  Assert.AreEqual('uno.pas:modificado', Cambios(LUno));
  Assert.AreEqual('dos.pas:modificado', Cambios(LDos), 'lo del primero no se le cuenta al segundo');
  Assert.AreEqual(0, Integer(Length(TEncargos.Fotos(LUno))), 'la foto del anterior ya no hace falta');
end;

procedure TTestsEncargos.SiSigueSoloSeAnadeAlMismoEncargo;
var
  LId: Integer;
  LEncargo: TEncargo;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Lanza las pruebas');
  Escribir('uno.pas', 'x');
  Evento('Stop', 's1', 'p1', 'Lanzadas en segundo plano');
  Escribir('dos.pas', 'x');
  Assert.AreEqual(LId, Evento('Stop', 's1', 'p-sin-registrar', 'Ya han terminado'));
  TEncargos.Obtener(LId, LEncargo);
  Assert.IsTrue(LEncargo.Respuesta.Contains('Lanzadas en segundo plano'), LEncargo.Respuesta);
  Assert.IsTrue(LEncargo.Respuesta.Contains('Ya han terminado'), LEncargo.Respuesta);
  Assert.AreEqual('dos.pas:modificado uno.pas:modificado', Cambios(LId));
end;

procedure TTestsEncargos.UnAvisoInternoSigueElEncargoDeLaPersona(const AAviso: string);
var
  LId: Integer;
  LEncargo: TEncargo;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Haz las cinco');
  Escribir('uno.pas', 'x');
  Evento('Stop', 's1', 'p1', 'Lanzadas en segundo plano');
  Assert.AreEqual(LId, Evento('UserPromptSubmit', 's1', 'p2', AAviso.Replace('#', #10)));
  Escribir('dos.pas', 'x');
  Assert.AreEqual(LId, Evento('Stop', 's1', 'p2', 'Ya han terminado'));
  Assert.AreEqual(1, TEncargos.Total, 'el aviso no es un encargo');
  TEncargos.Obtener(LId, LEncargo);
  Assert.AreEqual('Haz las cinco', LEncargo.Peticion);
  Assert.AreEqual('cerrado', LEncargo.Estado);
  Assert.IsTrue(LEncargo.Respuesta.Contains('Lanzadas en segundo plano'), LEncargo.Respuesta);
  Assert.IsTrue(LEncargo.Respuesta.Contains('Ya han terminado'), LEncargo.Respuesta);
  Assert.AreEqual('dos.pas:modificado uno.pas:modificado', Cambios(LId));
  // Lo siguiente que pide la persona es otro encargo y no toca el final del anterior.
  Assert.AreNotEqual(LId, Evento('UserPromptSubmit', 's1', 'p3', 'Otra cosa'));
  TEncargos.Obtener(LId, LEncargo);
  Assert.AreEqual('cerrado', LEncargo.Estado);
end;

procedure TTestsEncargos.UnAvisoInternoConElEncargoAbiertoNoLoInterrumpe;
var
  LId: Integer;
  LEncargo: TEncargo;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Haz las cinco');
  Escribir('uno.pas', 'x');
  Assert.AreEqual(LId, Evento('UserPromptSubmit', 's1', 'p2', '<agent-message from="a1">Listo'));
  TEncargos.Obtener(LId, LEncargo);
  Assert.AreEqual('abierto', LEncargo.Estado);
  Evento('Stop', 's1', 'p2', 'Hecho');
  TEncargos.Obtener(LId, LEncargo);
  Assert.AreEqual('cerrado', LEncargo.Estado);
  Assert.AreEqual('uno.pas:modificado', Cambios(LId));
end;

procedure TTestsEncargos.CortarLoQueSiguioPorUnAvisoGuardaSusCambios;
var
  LUno, LDos: Integer;
  LEncargo: TEncargo;
begin
  LUno := Evento('UserPromptSubmit', 's1', 'p1', 'Haz las cinco');
  Evento('Stop', 's1', 'p1', 'Lanzadas');
  Evento('UserPromptSubmit', 's1', 'p2', '<task-notification>fin</task-notification>');
  Escribir('uno.pas', 'x');
  LDos := Evento('UserPromptSubmit', 's1', 'p3', 'Para, mejor esto');
  Evento('Stop', 's1', 'p3', 'Hecho');
  TEncargos.Obtener(LUno, LEncargo);
  Assert.AreEqual('interrumpido', LEncargo.Estado);
  Assert.AreEqual('uno.pas:modificado', Cambios(LUno));
  Assert.AreEqual('', Cambios(LDos));
end;

procedure TTestsEncargos.HablarDeUnAvisoEsUnaPeticion;
var
  LUno: Integer;
begin
  LUno := Evento('UserPromptSubmit', 's1', 'p1', 'Primero');
  Evento('Stop', 's1', 'p1', 'Hecho');
  Assert.AreNotEqual(LUno, Evento('UserPromptSubmit', 's1', 'p2', 'Qué es <task-notification>?'));
end;

/// <summary>El final de una petición con su lista de tokens.</summary>
function FinConTokens(const APeticion, ATokens, ACarpeta: string): Integer;
var
  LEvento: TJSONObject;
  LMotivo: string;
begin
  LEvento := TJSONObject.Create;
  try
    LEvento.AddPair('evento', 'Stop').AddPair('sesion', 's1').AddPair('peticion_id', APeticion).AddPair('texto', 'Hecho')
      .AddPair('carpeta', ACarpeta).AddPair('tokens', TJSONObject.ParseJSONValue(ATokens));
    Result := TAnalisisEncargos.Evento(LEvento, 'repo', 0, LMotivo);
  finally
    LEvento.Free;
  end;
end;

procedure TTestsEncargos.LosTokensVanASuEncargoYNoSeSumanDosVeces;
const
  Primera = '{"p":"p1","i":false,"m":"claude-x","e":1,"c5":2,"c1":3,"l":4,"s":5}';
  Aviso = '{"p":"aviso","i":true,"m":"claude-x","e":0,"c5":0,"c1":0,"l":0,"s":10},{"p":"aviso","i":true,"m":"claude-y","s":1}';
var
  LPrimero, LSegundo: Integer;
  LTokens: TArray<TTokensModelo>;
begin
  // El primero se interrumpe: no tiene final, y sus tokens llegan con el siguiente.
  LPrimero := Evento('UserPromptSubmit', 's1', 'p1', 'Una cosa');
  LSegundo := Evento('UserPromptSubmit', 's1', 'p2', 'Otra');
  Assert.AreEqual(LSegundo, FinConTokens('p2', '[' + Primera + ',' + Aviso + ',{"p":"p2","m":"claude-x","s":7}]', FRaiz));
  FinConTokens('p2', '[' + Primera + ',' + Aviso + ',{"p":"p2","m":"claude-x","s":8}]', FRaiz);
  LTokens := TEncargoTokens.DeEncargo(LPrimero);
  Assert.AreEqual(2, Integer(Length(LTokens)));
  Assert.AreEqual('claude-x', LTokens[0].Modelo);
  Assert.AreEqual(Int64(15), LTokens[0].Salida, 'lo suyo y lo del aviso interno, una sola vez');
  Assert.AreEqual(Int64(10), LTokens[0].EntradaTotal);
  LTokens := TEncargoTokens.DeEncargo(LSegundo);
  Assert.AreEqual(1, Integer(Length(LTokens)));
  Assert.AreEqual(Int64(8), LTokens[0].Salida, 'vale la última cuenta');
  TEncargos.Borrar(LPrimero);
  Assert.AreEqual(0, Integer(Length(TEncargoTokens.DeEncargo(LPrimero))), 'se van con el encargo');
end;

procedure TTestsEncargos.LosTokensDeOtraPeticionNoSeCuelanEnElEncargo;
var
  LId: Integer;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Una cosa');
  // p0 no se registró, y su aviso tampoco es de nadie.
  FinConTokens('p1', '[{"p":"p1","m":""},{"p":"p0","i":false,"m":"claude-x","s":100},{"p":"a0","i":true,"m":"claude-x","s":100}]', FRaiz);
  Assert.AreEqual(0, Integer(Length(TEncargoTokens.DeEncargo(LId))));
end;

procedure TTestsEncargos.LoEscritoAMediasDiceQuienLlevaSusTokens;
var
  LPrimero, LUltimo: Integer;
begin
  // Escribir mientras el agente trabaja abre otro encargo con la misma petición.
  LPrimero := Evento('UserPromptSubmit', 's1', 'p1', 'Una cosa');
  LUltimo := Evento('UserPromptSubmit', 's1', 'p1', 'Y otra');
  Assert.AreEqual(0, TEncargoTokens.ContadoEn(LPrimero), 'todavía no hay cuenta');
  FinConTokens('p1', '[{"p":"p1","m":"claude-x","s":9}]', FRaiz);
  Assert.AreEqual(LUltimo, TEncargoTokens.ContadoEn(LPrimero));
  Assert.AreEqual(0, TEncargoTokens.ContadoEn(LUltimo), 'los suyos son suyos');
  Assert.AreEqual(Int64(9), TEncargoTokens.DeEncargo(LUltimo)[0].Salida);
end;

procedure TTestsEncargos.UnosTokensMalFormadosNoEstropeanElFinal;
var
  LId: Integer;
  LEncargo: TEncargo;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Una cosa');
  Assert.AreEqual(LId, FinConTokens('p1', '[7,{"m":"x"},{"p":"p1","i":"quizá","m":"claude-x","e":"muchos","l":-5,"s":3}]', FRaiz));
  Assert.IsTrue(TEncargos.Obtener(LId, LEncargo));
  Assert.AreEqual(TEncargos.Cerrado, LEncargo.Estado);
  Assert.AreEqual(Int64(0), TEncargoTokens.DeEncargo(LId)[0].EntradaTotal);
end;

procedure TTestsEncargos.DosSesionesALaVezSeAvisan;
var
  LUno, LDos: Integer;
  LEncargo: TEncargo;
begin
  LUno := Evento('UserPromptSubmit', 's1', 'p1', 'Una');
  LDos := Evento('UserPromptSubmit', 's2', 'p9', 'Otra');
  Escribir('uno.pas', 'x');
  Evento('Stop', 's1', 'p1', 'Hecho');
  Evento('Stop', 's2', 'p9', 'Hecho');
  TEncargos.Obtener(LUno, LEncargo);
  Assert.IsTrue(LEncargo.Avisos.Contains('otra sesión'), LEncargo.Avisos);
  TEncargos.Obtener(LDos, LEncargo);
  Assert.IsTrue(LEncargo.Avisos.Contains('otra sesión'), 'también la que acabó después: ' + LEncargo.Avisos);
end;

procedure TTestsEncargos.LosSecretosNoSeGuardanYElTextoLargoSi;
var
  LId: Integer;
  LLargo: string;
  LEncargo: TEncargo;
begin
  LLargo := StringOfChar(Char('ñ'), 60000) + 'fin';
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'usa API_KEY="s3cr3t" para entrar');
  Evento('Stop', 's1', 'p1', LLargo);
  TEncargos.Obtener(LId, LEncargo);
  Assert.IsFalse(LEncargo.Peticion.Contains('s3cr3t'), LEncargo.Peticion);
  Assert.IsTrue(LEncargo.Peticion.Contains('para entrar'), LEncargo.Peticion);
  Assert.AreEqual(Length(LLargo), Length(LEncargo.Respuesta));
  Assert.IsTrue(LEncargo.Respuesta.EndsWith('ñfin'));
end;

function Observada(const ASesion: string): TAccionAgente;
begin
  Result := Default(TAccionAgente);
  Result.Origen := TBitacora.Observado;
  Result.Sesion := ASesion;
  Result.Tipo := 'comando';
  Result.Resultado := 'fallo';
  Result.Resumen := 'ls';
end;

procedure TTestsEncargos.BorrarQuitaElEncargoYSusAcciones;
var
  LId: Integer;
  LEncargo: TEncargo;
begin
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Una');
  Escribir('uno.pas', 'x');
  TBitacora.Registrar(Observada('s1'), 0);
  TBitacora.Registrar(Observada('s2'), 0);
  Evento('Stop', 's1', 'p1', 'Hecho');
  TEncargos.Obtener(LId, LEncargo);
  Assert.AreEqual(1, LEncargo.TotalAcciones, 'solo las de su sesión');
  Assert.AreEqual(1, LEncargo.TotalFallos);
  Assert.IsTrue(TEncargos.Borrar(LId));
  Assert.IsFalse(TEncargos.Borrar(LId), 'ya no está');
  Assert.AreEqual(0, TEncargos.Total);
  Assert.AreEqual(0, Integer(Length(TEncargos.Archivos(LId))));
  Assert.AreEqual(1, TBitacora.Total, 'la de la otra sesión se queda');
end;

procedure TTestsEncargos.SeBuscaPorPeticionRespuestaArchivoYCommit;

  function Hallados(const ATexto: string): Integer;
  var
    LFiltro: TFiltroEncargos;
  begin
    LFiltro := Default(TFiltroEncargos);
    LFiltro.Texto := ATexto;
    LFiltro.Trabajo := 'Repo';
    Result := Integer(Length(TEncargos.Listar(LFiltro)));
  end;

begin
  Evento('UserPromptSubmit', 's1', 'p1', 'Arregla el buscador al 100%');
  Escribir('uno.pas', 'x');
  Git(['commit', '-q', '-a', '-m', 'Arreglo confirmado']);
  Evento('Stop', 's1', 'p1', 'Era un índice mal puesto');
  Evento('UserPromptSubmit', 's1', 'p2', 'Otra cosa');
  Assert.AreEqual(1, Hallados('buscador'));
  Assert.AreEqual(1, Hallados('mal puesto'));
  Assert.AreEqual(1, Hallados('UNO.pas'));
  Assert.AreEqual(1, Hallados('Arreglo confirmado'));
  Assert.AreEqual(1, Hallados('100%'));
  Assert.AreEqual(0, Hallados('1%0'), 'el % es un carácter, no un comodín');
  Assert.AreEqual(2, Hallados(''));
end;

procedure TTestsEncargos.SinGitSeGuardaYSeDice;
var
  LOtra: string;
  LId: Integer;
  LEncargo: TEncargo;
begin
  LOtra := TPath.Combine(FCarpeta, 'sin-git');
  TDirectory.CreateDirectory(LOtra);
  TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'suelto', LOtra, ['pas'], [], 1024 * 1024);
  LId := Evento('UserPromptSubmit', 's1', 'p1', 'Algo', 'suelto', LOtra);
  Evento('Stop', 's1', 'p1', 'Hecho', 'suelto', LOtra);
  Assert.IsTrue(TEncargos.Obtener(LId, LEncargo));
  Assert.IsTrue(LEncargo.Avisos.Contains('sin git'), LEncargo.Avisos);
  Assert.AreEqual('Hecho', LEncargo.Respuesta);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEncargos);

end.
