// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Atencion;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  MiGuguel.Busqueda.Atencion;

type
  /// <summary>La portada de atención, sobre un repositorio git de verdad en una carpeta temporal.</summary>
  [TestFixture]
  TTestsAtencion = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    procedure Git(const AArgumentos: array of string);
    procedure Escribir(const ANombre: string; AFecha: TDateTime);
    /// <summary>Un encargo de hace AMinutos que duró uno y cambió esos archivos. Devuelve el id.</summary>
    function Encargo(const ASesion: string; AMinutos: Integer; const ARespuesta: string; const AArchivos: TArray<string>): Integer;
    procedure Accion(const ASesion, ATipo, AResultado: string; AHaceSegundos: Integer);
    function UnRepo: TRepoAtencion;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test]
    [TestCase('Pregunta', 'Hecho. ¿Lo confirmo?,True')]
    [TestCase('Con formato', '**¿Sigo?** ,True')]
    [TestCase('Entre comillas', 'Dime: «¿sigo?»,True')]
    [TestCase('Pregunta en medio', '¿Por qué fallaba? Por el BOM.,False')]
    [TestCase('Vacio', ',False')]
    procedure SoloPreguntaSiAcabaEnPregunta(const ATexto: string; AEsperado: Boolean);
    [Test] procedure UnRepositorioLimpioSoloDiceQueNoTieneRemoto;
    [Test] procedure LoQueNoTieneCommitSaleConSuFechaYSuEncargo;
    [Test] procedure SeCuentanLosCommitsSinSubirDeCualquierRama;
    [Test] procedure RevisadoDesapareceYVuelveSiElAgenteSigue;
    [Test] procedure RevisarHastaNoTocaLoPosterior;
    [Test] procedure SoloEsperaRespuestaLoUltimoDeLaSesion;
    [Test] procedure ElMasRecienteVaPrimeroAunqueOtroFalle;
    [Test] procedure ElResumenDeHoyCuentaTambienLosQueNoSalen;
    [Test] procedure ElCodigoCambiadoTrasLasPruebasSaleYLosDocumentosNo;
    [Test] procedure SinPruebasVistasNoSeDiceNada;
    [Test] procedure ElResumenDeGitNoVuelveAPreguntarEnseguida;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Repos;

const
  RutaDllRelativa = '..\sqlite3.dll';

function Texto(AFecha: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', AFecha);
end;

procedure TTestsAtencion.Git(const AArgumentos: array of string);
var
  LResultado: TResultadoGit;
begin
  LResultado := TGit.Ejecutar(FRaiz, AArgumentos);
  Assert.IsTrue(LResultado.Correcto, LResultado.Salida);
end;

procedure TTestsAtencion.Escribir(const ANombre: string; AFecha: TDateTime);
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, ANombre), Texto(AFecha), TEncoding.UTF8);
  TFile.SetLastWriteTime(TPath.Combine(FRaiz, ANombre), AFecha);
end;

procedure TTestsAtencion.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-atencion-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'repo');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'repo', FRaiz, ['pas'], [], 1024 * 1024);
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO carpetas (trabajo_id, ruta, ruta_minusculas, nombre) ' +
    'SELECT id, ?, ?, ''repo'' FROM trabajos', [FRaiz, FRaiz.ToLower]);
  Git(['init', '-q']);
  Git(['config', 'user.name', 'prueba']);
  Git(['config', 'user.email', 'prueba@example.com']);
  Git(['config', 'core.autocrlf', 'false']);
  Escribir('uno.pas', IncHour(Now, -5));
  Git(['add', '-A']);
  Git(['commit', '-q', '-m', 'Primero']);
end;

procedure TTestsAtencion.Limpiar;
var
  LArchivo: string;
begin
  TFabricaConexiones.Liberar;
  TRepos.OlvidarLista;
  if not TDirectory.Exists(FCarpeta) then
    Exit;
  // Los objetos de git son de solo lectura y así no se dejan borrar.
  for LArchivo in TDirectory.GetFiles(FCarpeta, '*', TSearchOption.soAllDirectories) do
    TFile.SetAttributes(LArchivo, []);
  TDirectory.Delete(FCarpeta, True);
end;

function TTestsAtencion.Encargo(const ASesion: string; AMinutos: Integer; const ARespuesta: string;
  const AArchivos: TArray<string>): Integer;
var
  LEncargo: TEncargo;
  LArchivos: TArray<TArchivoEncargo>;
  LArchivo: TArchivoEncargo;
  LNombre: string;
begin
  LEncargo := Default(TEncargo);
  LEncargo.Sesion := ASesion;
  LEncargo.Peticion := 'Haz algo';
  LEncargo.Trabajos := 'repo';
  LEncargo.Inicio := Texto(IncMinute(Now, -AMinutos));
  Result := TEncargos.Abrir(LEncargo, [], 0);
  for LNombre in AArchivos do
  begin
    LArchivo.Trabajo := 'repo';
    LArchivo.Ruta := TPath.Combine(FRaiz, LNombre);
    LArchivo.Cambio := 'modificado';
    LArchivo.SinConfirmar := True;
    LArchivos := LArchivos + [LArchivo];
  end;
  TEncargos.Cerrar(Result, TEncargos.Cerrado, ARespuesta, '', LArchivos, []);
  TFabricaConexiones.Conexion.ExecSQL('UPDATE encargos SET fin = ? WHERE id = ?',
    [Texto(IncMinute(Now, 1 - AMinutos)), Result]);
end;

procedure TTestsAtencion.Accion(const ASesion, ATipo, AResultado: string; AHaceSegundos: Integer);
var
  LAccion: TAccionAgente;
begin
  LAccion := Default(TAccionAgente);
  LAccion.Origen := TBitacora.Observado;
  LAccion.Sesion := ASesion;
  LAccion.Trabajo := 'repo';
  LAccion.Tipo := ATipo;
  LAccion.Resultado := AResultado;
  LAccion.Resumen := 'probar.cmd';
  LAccion.Fecha := Texto(IncSecond(Now, -AHaceSegundos));
  TBitacora.Registrar(LAccion, 0);
end;

function TTestsAtencion.UnRepo: TRepoAtencion;
var
  LConError: TArray<TRepositorio>;
  LRepos: TArray<TRepoAtencion>;
begin
  TRepos.OlvidarLista;
  LRepos := TAtencion.Repositorios(LConError);
  Assert.AreEqual(0, Integer(Length(LConError)));
  Assert.AreEqual(1, Integer(Length(LRepos)));
  Result := LRepos[0];
end;

procedure TTestsAtencion.SoloPreguntaSiAcabaEnPregunta(const ATexto: string; AEsperado: Boolean);
begin
  Assert.AreEqual(AEsperado, TAtencion.AcabaPreguntando(ATexto));
end;

procedure TTestsAtencion.UnRepositorioLimpioSoloDiceQueNoTieneRemoto;
var
  LRepo: TRepoAtencion;
begin
  LRepo := UnRepo;
  Assert.IsTrue(LRepo.SinRemoto);
  Assert.AreEqual(0, LRepo.TotalArchivos);
  Assert.AreEqual(0, LRepo.CommitsSinSubir);
end;

procedure TTestsAtencion.LoQueNoTieneCommitSaleConSuFechaYSuEncargo;
var
  LRepo: TRepoAtencion;
  LAntiguo: TDateTime;
  LId: Integer;
begin
  LAntiguo := IncHour(Now, -3);
  Escribir('uno.pas', LAntiguo);
  Escribir('nuevo.pas', IncHour(Now, -1));
  Encargo('s1', 90, 'Hecho', ['uno.pas']);
  LId := Encargo('s1', 60, 'Hecho', ['uno.pas']);
  LRepo := UnRepo;
  Assert.AreEqual(2, LRepo.TotalArchivos, 'el nuevo también cuenta');
  Assert.AreEqual(Texto(LAntiguo), LRepo.DesdeCuando);
  Assert.AreEqual(1, Integer(Length(LRepo.Encargos)));
  Assert.AreEqual(LId, LRepo.Encargos[0], 'el último que lo tocó');
end;

procedure TTestsAtencion.SeCuentanLosCommitsSinSubirDeCualquierRama;
var
  LRemoto: string;
begin
  LRemoto := TPath.Combine(FCarpeta, 'remoto.git');
  Git(['init', '-q', '--bare', LRemoto]);
  Git(['remote', 'add', 'origin', LRemoto]);
  Assert.AreEqual(1, UnRepo.CommitsSinSubir, 'con remoto y sin haber subido nada');
  Git(['push', '-q', 'origin', 'HEAD']);
  Assert.AreEqual(0, UnRepo.CommitsSinSubir);
  Git(['checkout', '-q', '-b', 'otra']);
  Git(['commit', '-q', '--allow-empty', '-m', 'Olvidado']);
  Git(['checkout', '-q', '-']);
  Assert.AreEqual(1, UnRepo.CommitsSinSubir, 'el de la otra rama');
  Assert.IsFalse(UnRepo.SinRemoto);
end;

procedure TTestsAtencion.RevisadoDesapareceYVuelveSiElAgenteSigue;
var
  LId: Integer;
  LEncargo: TEncargo;
begin
  LId := Encargo('s1', 10, 'Hecho', ['uno.pas']);
  Encargo('s2', 9, 'No hacía falta cambiar nada', []);
  Assert.AreEqual(1, Integer(Length(TAtencion.Encargos)), 'sin archivos ni fallos no pide nada');
  Assert.IsFalse(TEncargos.Revisar(LId, 'otra fecha'), 'no es lo que la persona estaba viendo');
  TEncargos.Obtener(LId, LEncargo);
  Assert.IsTrue(TEncargos.Revisar(LId, LEncargo.Fin));
  Assert.AreEqual(0, Integer(Length(TAtencion.Encargos)));
  TEncargos.Cerrar(LId, TEncargos.Cerrado, 'Y algo más', '', TEncargos.Archivos(LId), []);
  Assert.AreEqual(1, Integer(Length(TAtencion.Encargos)), 'siguió después de revisarlo');
end;

procedure TTestsAtencion.RevisarHastaNoTocaLoPosterior;
var
  LAntes, LDespues: Integer;
  LEncargo: TEncargo;
begin
  LAntes := Encargo('s1', 30, 'Hecho', ['uno.pas']);
  LDespues := Encargo('s2', 10, 'Hecho', ['uno.pas']);
  TEncargos.Obtener(LAntes, LEncargo);
  TEncargos.RevisarHasta(LEncargo.Fin);
  Assert.AreEqual(1, Integer(Length(TAtencion.Encargos)));
  Assert.AreEqual(LDespues, TAtencion.Encargos[0].Encargo.Id);
end;

procedure TTestsAtencion.SoloEsperaRespuestaLoUltimoDeLaSesion;
var
  LLista: TArray<TEncargoAtencion>;
  LUltimo: Integer;
begin
  Encargo('s1', 30, '¿Sigo?', []);
  LUltimo := Encargo('s1', 20, '¿Hago el commit?', []);
  LLista := TAtencion.Encargos;
  Assert.AreEqual(1, Integer(Length(LLista)), 'la primera pregunta ya se contestó');
  Assert.AreEqual(LUltimo, LLista[0].Encargo.Id);
  Assert.IsTrue(LLista[0].EsperaRespuesta);
end;

procedure TTestsAtencion.ElResumenDeHoyCuentaTambienLosQueNoSalen;
var
  LRevisado: Integer;
  LHoy: TResumenHoy;
  LAyer: string;
begin
  LRevisado := Encargo('s1', 1, 'Hecho', ['uno.pas']);
  Encargo('s2', 1, 'Hecho', ['uno.pas']);
  Encargo('s3', 1, 'Contestado', []);
  Encargo('s4', 1, 'Hecho', ['uno.pas']);
  // Las fechas se ponen a mano: con «hace un minuto», a medianoche serían de ayer.
  TFabricaConexiones.Conexion.ExecSQL('UPDATE encargos SET inicio = ?, fin = ?', [Texto(Date), Texto(IncSecond(Date))]);
  TFabricaConexiones.Conexion.ExecSQL('UPDATE encargos SET revisado = fin WHERE id = ?', [LRevisado]);
  LAyer := Texto(IncHour(Date, -5));
  TFabricaConexiones.Conexion.ExecSQL('UPDATE encargos SET inicio = ?, fin = ? WHERE sesion = ''s4''', [LAyer, LAyer]);
  LHoy := TAtencion.ResumenHoy(TAtencion.Encargos);
  Assert.AreEqual(3, LHoy.Total);
  Assert.AreEqual(1, LHoy.PorRevisar, 'el de ayer sale en la lista, pero no cuenta como de hoy');
  Assert.AreEqual(1, LHoy.Revisados);
end;

procedure TTestsAtencion.ElMasRecienteVaPrimeroAunqueOtroFalle;
var
  LFalla: Integer;
  LLista: TArray<TEncargoAtencion>;
begin
  LFalla := Encargo('s1', 30, 'Hecho', []);
  Accion('s1', 'prueba', 'ok', 30 * 60 - 10);
  Accion('s1', 'prueba', 'fallo', 30 * 60 - 20);
  Encargo('s2', 20, 'Hecho', ['uno.pas']);
  LLista := TAtencion.Encargos;
  Assert.AreEqual(2, Integer(Length(LLista)));
  Assert.AreEqual('', LLista[0].Fallando);
  Assert.AreEqual(LFalla, LLista[1].Encargo.Id);
  Assert.AreEqual('probar.cmd', LLista[1].Fallando);
  Accion('s2', 'prueba', 'ok', 60);
  Assert.AreEqual(1, Integer(Length(TAtencion.Encargos)), 'otra sesión las vio pasar después');
end;

procedure TTestsAtencion.ElCodigoCambiadoTrasLasPruebasSaleYLosDocumentosNo;
var
  LLista: TArray<TTrabajoSinProbar>;
begin
  Accion('s1', 'prueba', 'ok', 20 * 60);
  Escribir('uno.pas', IncMinute(Now, -30));
  Escribir('dos.pas', IncMinute(Now, -10));
  Escribir('leeme.md', IncMinute(Now, -10));
  Encargo('s1', 40, 'Hecho', ['uno.pas', 'dos.pas', 'leeme.md', 'borrado.pas']);
  LLista := TAtencion.SinProbar;
  Assert.AreEqual(1, Integer(Length(LLista)));
  Assert.AreEqual(1, LLista[0].Total);
  Assert.IsTrue(LLista[0].Muestra[0].EndsWith('dos.pas'));
  Accion('s1', 'prueba', 'fallo', 60);
  Assert.AreEqual(1, Integer(Length(TAtencion.SinProbar)), 'unas pruebas que fallan no valen');
  Accion('s1', 'prueba', 'ok', 30);
  Assert.AreEqual(0, Integer(Length(TAtencion.SinProbar)));
end;

procedure TTestsAtencion.ElResumenDeGitNoVuelveAPreguntarEnseguida;
begin
  Escribir('uno.pas', Now);
  TRepos.OlvidarLista;
  Assert.AreEqual(1, TAtencion.ResumenGit.ConCambios, 'la base es otra que en la prueba anterior: se pregunta');
  Assert.AreEqual(0, TAtencion.ResumenGit.SinSubir, 'sin remoto no avisa');
  Git(['commit', '-q', '-a', '-m', 'Segundo']);
  TRepos.OlvidarLista;
  Assert.AreEqual(1, TAtencion.ResumenGit.ConCambios, 'lo último que dijo git');
  UnRepo;
  Assert.AreEqual(0, TAtencion.ResumenGit.ConCambios, 'ver la portada entera lo pone al día');
end;

procedure TTestsAtencion.SinPruebasVistasNoSeDiceNada;
begin
  Escribir('uno.pas', Now);
  Encargo('s1', 5, 'Hecho', ['uno.pas']);
  Assert.AreEqual(0, Integer(Length(TAtencion.SinProbar)));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAtencion);

end.
