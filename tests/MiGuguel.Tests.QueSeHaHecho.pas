// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.QueSeHaHecho;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  MiGuguel.Datos.Encargos,
  MiGuguel.Busqueda.Llegada,
  MiGuguel.Busqueda.Todo;

type
  /// <summary>
  /// «Cómo se llegó aquí», «Buscar en todo» y los diálogos archivados en GuGu, sobre un repositorio git de verdad en una carpeta
  /// temporal.
  /// </summary>
  [TestFixture]
  TTestsQueSeHaHecho = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    procedure Git(const AArgumentos: array of string);
    procedure Escribir(const ANombre, ATexto: string);
    function Archivo(const ANombre: string): string;
    /// <summary>Un encargo terminado, con sus fechas puestas a mano.</summary>
    function Encargo(const APeticion, ARespuesta, AInicio, AFin: string; const AArchivos: TArray<TArchivoEncargo>;
      const ACommits: TArray<TCommitEncargo>; const ACliente: string = 'claude-code'): Integer;
    function Toque(AId: Integer; const AInicio, AFin, ACambio: string; ASinConfirmar: Boolean;
      const ACommits: TArray<string>): TToqueArchivo;
    function Commits(const AFechas: array of string): TArray<TCommitArchivo>;
    function Buscar(AFuente: TFuenteTodo; const ATexto: string; const AAgente: string = ''; ADias: Integer = 0;
      const ATrabajo: string = ''): TRespuestaTodo;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure UnCommitHechoDentroDelUnicoEncargoEsSuyo;
    [Test] procedure SiSeConfirmaDespuesSeDice;
    [Test] procedure SiLoTocaronVariosSalenTodos;
    [Test] procedure QuienLoDejoConfirmadoNoCuentaParaElSiguienteCommit;
    [Test] procedure SinEncargosQuedaSoloElCommit;
    [Test] procedure LaHistoriaDeUnArchivoJuntaTodo;
    [Test] procedure SinGitLaHistoriaNoFalla;
    [Test] procedure UnExperimentoSeReconocePorElNombreDeLaUnidad;
    [Test] procedure LaBusquedaNoMiraAcentosNiMayusculasYPideTodasLasPalabras;
    [Test] procedure CadaFuenteEncuentraLoSuyo;
    [Test] procedure LosFiltrosDejanFueraLoQueNoSePuedeFiltrar;
    [Test] procedure SiHayMasDeLosQueCabenSeDice;
    [Test] procedure ArchivarUnDialogoLoCopiaUnaVezYSobreviveAlEncargo;
    [Test] procedure UnDialogoTocadoSeNota;
    [Test] procedure UnEncargoAbiertoNoSeArchiva;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.GuguCapturados,
  MiGuguel.Datos.GuguLlm,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Notas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Experimentos;

const
  RutaDllRelativa = '..\sqlite3.dll';

function Hora(AMinutos: Integer): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', IncMinute(Now, AMinutos));
end;

function UnArchivo(const ARuta, ACambio: string; ASinConfirmar: Boolean): TArchivoEncargo;
begin
  Result.Trabajo := 'repo';
  Result.Ruta := ARuta;
  Result.Cambio := ACambio;
  Result.SinConfirmar := ASinConfirmar;
end;

procedure TTestsQueSeHaHecho.Git(const AArgumentos: array of string);
var
  LResultado: TResultadoGit;
begin
  LResultado := TGit.Ejecutar(FRaiz, AArgumentos);
  Assert.IsTrue(LResultado.Correcto, LResultado.Salida);
end;

procedure TTestsQueSeHaHecho.Escribir(const ANombre, ATexto: string);
begin
  TDirectory.CreateDirectory(ExtractFilePath(Archivo(ANombre)));
  TFile.WriteAllText(Archivo(ANombre), ATexto, TEncoding.UTF8);
end;

function TTestsQueSeHaHecho.Archivo(const ANombre: string): string;
begin
  Result := TPath.Combine(FRaiz, ANombre);
end;

procedure TTestsQueSeHaHecho.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-hecho-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'repo');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'repo', FRaiz, ['pas'], [], 1024 * 1024);
end;

procedure TTestsQueSeHaHecho.Limpiar;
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

function TTestsQueSeHaHecho.Encargo(const APeticion, ARespuesta, AInicio, AFin: string; const AArchivos: TArray<TArchivoEncargo>;
  const ACommits: TArray<TCommitEncargo>; const ACliente: string): Integer;
var
  LEncargo: TEncargo;
begin
  LEncargo := Default(TEncargo);
  LEncargo.Sesion := 's-1';
  LEncargo.Cliente := ACliente;
  LEncargo.Trabajos := 'repo';
  LEncargo.Peticion := APeticion;
  Result := TEncargos.Abrir(LEncargo, [], 0);
  TEncargos.Cerrar(Result, TEncargos.Cerrado, ARespuesta, '', AArchivos, ACommits);
  TFabricaConexiones.Conexion.ExecSQL('UPDATE encargos SET inicio = ?, fin = ? WHERE id = ?', [AInicio, AFin, Result]);
end;

function TTestsQueSeHaHecho.Toque(AId: Integer; const AInicio, AFin, ACambio: string; ASinConfirmar: Boolean;
  const ACommits: TArray<string>): TToqueArchivo;
begin
  Result := Default(TToqueArchivo);
  Result.Encargo.Id := AId;
  Result.Encargo.Inicio := AInicio;
  Result.Encargo.Fin := AFin;
  Result.Cambio := ACambio;
  Result.SinConfirmar := ASinConfirmar;
  Result.Commits := ACommits;
end;

/// <summary>Un commit por fecha, del más reciente al más antiguo, con hash c1, c2...</summary>
function TTestsQueSeHaHecho.Commits(const AFechas: array of string): TArray<TCommitArchivo>;
var
  I: Integer;
begin
  SetLength(Result, Length(AFechas));
  for I := 0 to Integer(High(AFechas)) do
  begin
    Result[I] := Default(TCommitArchivo);
    Result[I].CommitGit := 'c' + IntToStr(I + 1);
    Result[I].Fecha := AFechas[I];
  end;
end;

procedure TTestsQueSeHaHecho.UnCommitHechoDentroDelUnicoEncargoEsSuyo;
var
  LCommits: TArray<TCommitArchivo>;
begin
  LCommits := Commits(['10:30', '09:00']);
  TLlegada.Atribuir(LCommits, [Toque(7, '10:00', '10:40', 'modificado', False, ['c1'])], '', '');
  Assert.IsTrue(LCommits[0].Llegada = laEste);
  Assert.AreEqual(1, Integer(Length(LCommits[0].Encargos)));
  Assert.AreEqual(7, LCommits[0].Encargos[0]);
  Assert.IsTrue(LCommits[1].Llegada = laSoloCommit, 'el de antes no es suyo');
end;

procedure TTestsQueSeHaHecho.SiSeConfirmaDespuesSeDice;
var
  LCommits: TArray<TCommitArchivo>;
begin
  // Uno lo cambia y el siguiente solo hace el commit: el que cuenta es el primero.
  LCommits := Commits(['11:10', '09:00']);
  TLlegada.Atribuir(LCommits, [Toque(8, '11:00', '11:20', 'confirmado', False, ['c1']),
    Toque(7, '10:00', '10:40', 'modificado', True, [])], '', '');
  Assert.IsTrue(LCommits[0].Llegada = laAntes);
  Assert.AreEqual(7, LCommits[0].Encargos[0]);
end;

procedure TTestsQueSeHaHecho.SiLoTocaronVariosSalenTodos;
var
  LCommits: TArray<TCommitArchivo>;
begin
  LCommits := Commits(['11:10', '09:00']);
  TLlegada.Atribuir(LCommits, [Toque(8, '11:00', '11:20', 'modificado', False, ['c1']),
    Toque(7, '10:00', '10:40', 'modificado', True, [])], '', '');
  Assert.IsTrue(LCommits[0].Llegada = laVarios, 'aunque el commit se hiciera en el segundo');
  Assert.AreEqual(2, Integer(Length(LCommits[0].Encargos)));
end;

procedure TTestsQueSeHaHecho.QuienLoDejoConfirmadoNoCuentaParaElSiguienteCommit;
var
  LCommits: TArray<TCommitArchivo>;
begin
  // El 7 cambia y confirma (c2) y acaba después de su commit; el 8 cambia y confirma (c1). Cada commit es de uno solo.
  LCommits := Commits(['11:10', '10:30', '09:00']);
  TLlegada.Atribuir(LCommits, [Toque(8, '11:00', '11:20', 'modificado', False, ['c1']),
    Toque(7, '10:00', '10:40', 'modificado', False, ['c2'])], '', '');
  Assert.IsTrue(LCommits[0].Llegada = laEste);
  Assert.AreEqual(8, LCommits[0].Encargos[0]);
  Assert.IsTrue(LCommits[1].Llegada = laEste);
  Assert.AreEqual(7, LCommits[1].Encargos[0]);

  // Si el 7 dejó algo sin confirmar, ya no se puede saber.
  TLlegada.Atribuir(LCommits, [Toque(8, '11:00', '11:20', 'modificado', False, ['c1']),
    Toque(7, '10:00', '10:40', 'modificado', True, ['c2'])], '', '');
  Assert.IsTrue(LCommits[0].Llegada = laVarios);
end;

procedure TTestsQueSeHaHecho.SinEncargosQuedaSoloElCommit;
var
  LCommits: TArray<TCommitArchivo>;
begin
  LCommits := Commits(['11:10', '09:00']);
  TLlegada.Atribuir(LCommits, [], '', '11:00');
  Assert.IsTrue(LCommits[0].Llegada = laEnMarcha, 'hay un encargo abierto desde las 11');
  Assert.IsTrue(LCommits[1].Llegada = laSoloCommit);
end;

procedure TTestsQueSeHaHecho.LaHistoriaDeUnArchivoJuntaTodo;
var
  LHistoria: THistoriaArchivo;
begin
  Git(['init', '-q']);
  Git(['config', 'user.name', 'prueba']);
  Git(['config', 'user.email', 'prueba@example.com']);
  Escribir('Uno.pas', 'uno');
  Escribir('Dos.pas', 'dos');
  Escribir('docs\EXPERIMENTOS_FALLIDOS.md', '# Título'#10#10'## Probar otra cosa'#10#10'Se tocó `Uno.pas` y no mejoró.'#10#10 +
    '## Otro'#10#10'Nada que ver.'#10);
  Git(['add', '-A']);
  Git(['commit', '-q', '-m', 'Primero, con acento: ñ']);
  // Al renombrarlo sigue siendo el mismo archivo.
  Git(['mv', 'Uno.pas', 'Uno.Nuevo.pas']);
  Git(['commit', '-q', '-m', 'Cambia de nombre']);
  TDecisiones.Agregar(Archivo('Uno.Nuevo.pas'), 'Se queda aquí', 'ana');
  TNotas.Agregar(Archivo('Uno.Nuevo.pas'), '', 'Ojo con esto', '');
  Encargo('Renombra Uno', 'Hecho', Hora(-10), Hora(1), [UnArchivo(Archivo('Uno.Nuevo.pas'), 'nuevo', True)], []);
  Encargo('Otra cosa', 'Hecho', Hora(-10), Hora(-5), [UnArchivo(Archivo('Dos.pas'), 'modificado', True)], []);

  LHistoria := TLlegada.DeArchivo(Archivo('Uno.Nuevo.pas'));
  Assert.IsTrue(LHistoria.ConGit);
  Assert.AreEqual(2, Integer(Length(LHistoria.Commits)), 'también los de antes de cambiar de nombre');
  Assert.AreEqual('Primero, con acento: ñ', LHistoria.Commits[1].Asunto);
  Assert.AreEqual(19, Integer(Length(LHistoria.Commits[0].Fecha)), LHistoria.Commits[0].Fecha);
  Assert.IsTrue(Abs(SecondsBetween(Now, ISO8601ToDate(LHistoria.Commits[0].Fecha.Replace(' ', 'T'), True))) < 600,
    'la fecha es la hora local: ' + LHistoria.Commits[0].Fecha);
  Assert.AreEqual(1, Integer(Length(LHistoria.Encargos)));
  Assert.AreEqual('Renombra Uno', LHistoria.Encargos[0].Encargo.Peticion);
  Assert.IsTrue(LHistoria.Commits[0].Llegada = laAntes);
  Assert.AreEqual(1, Integer(Length(LHistoria.Decisiones)));
  Assert.AreEqual(1, Integer(Length(LHistoria.Notas)));
  Assert.AreEqual(0, Integer(Length(LHistoria.Experimentos)), 'el experimento nombra Uno.pas, no Uno.Nuevo.pas');
end;

procedure TTestsQueSeHaHecho.SinGitLaHistoriaNoFalla;
var
  LHistoria: THistoriaArchivo;
begin
  Escribir('Uno.pas', 'uno');
  TDecisiones.Agregar(Archivo('Uno.pas'), 'Se queda aquí', '');
  LHistoria := TLlegada.DeArchivo(Archivo('Uno.pas'));
  Assert.IsFalse(LHistoria.ConGit);
  Assert.AreEqual(1, Integer(Length(LHistoria.Decisiones)));
  LHistoria := TLlegada.DeArchivo(Archivo('no-esta\Uno.pas'));
  Assert.IsFalse(LHistoria.ConGit);
end;

procedure TTestsQueSeHaHecho.UnExperimentoSeReconocePorElNombreDeLaUnidad;
var
  LUno: TExperimento;
begin
  LUno.Titulo := 'Acertar la capa';
  LUno.Texto := 'Los fallos (`Indexador.Motor`, `MiGuguel.Datos.Uno`) y tools\medir.ps1. Todo pasa por Web.Rutas.';
  Assert.IsTrue(TExperimentos.Nombra(LUno, 'C:\x\MiGuguel.Indexador.Motor.pas'), 'sin el prefijo del proyecto');
  Assert.IsTrue(TExperimentos.Nombra(LUno, 'C:\x\MiGuguel.Datos.Uno.pas'));
  Assert.IsTrue(TExperimentos.Nombra(LUno, 'C:\x\MiGuguel.Web.Rutas.pas'), 'aunque acabe la frase');
  Assert.IsTrue(TExperimentos.Nombra(LUno, 'C:\x\medir.ps1'));
  Assert.IsFalse(TExperimentos.Nombra(LUno, 'C:\x\MiGuguel.Datos.UnoDos.pas'));
  Assert.IsFalse(TExperimentos.Nombra(LUno, 'C:\x\Todo.pas'), 'una palabra suelta no es la unidad');
end;

function TTestsQueSeHaHecho.Buscar(AFuente: TFuenteTodo; const ATexto, AAgente: string; ADias: Integer;
  const ATrabajo: string): TRespuestaTodo;
var
  LFiltro: TFiltroTodo;
begin
  LFiltro := Default(TFiltroTodo);
  LFiltro.Texto := ATexto;
  LFiltro.Agente := AAgente;
  LFiltro.Dias := ADias;
  LFiltro.Trabajo := ATrabajo;
  LFiltro.ConGugu := True;
  Result := TBuscadorTodo.Buscar(AFuente, LFiltro);
end;

procedure TTestsQueSeHaHecho.LaBusquedaNoMiraAcentosNiMayusculasYPideTodasLasPalabras;
begin
  Encargo('Arregla la COMPILACIÓN del módulo', 'Listo: faltaba una unidad al 100 %', Hora(-10), Hora(-5), [], []);
  Assert.AreEqual(1, Integer(Length(Buscar(ftEncargos, 'compilacion').Resultados)));
  Assert.AreEqual(1, Integer(Length(Buscar(ftEncargos, 'Módulo compilación unidad').Resultados)), 'en cualquier orden y sitio');
  Assert.AreEqual(1, Integer(Length(Buscar(ftEncargos, '"del modulo"').Resultados)));
  Assert.AreEqual(0, Integer(Length(Buscar(ftEncargos, '"modulo del"').Resultados)), 'la frase va tal cual');
  Assert.AreEqual(0, Integer(Length(Buscar(ftEncargos, 'compilacion despliegue').Resultados)));
  Assert.AreEqual(0, Integer(Length(Buscar(ftEncargos, '100_').Resultados)), '_ no es un comodín');
  Assert.AreEqual(1, Integer(Length(Buscar(ftEncargos, '%').Resultados)));
  Assert.AreEqual(0, Integer(Length(Buscar(ftEncargos, '  "" ').Resultados)));
end;

procedure TTestsQueSeHaHecho.CadaFuenteEncuentraLoSuyo;
var
  LAccion: TAccionAgente;
  LCommit: TCommitEncargo;
  LId: Integer;
  LRespuesta: TRespuestaTodo;
  LError, LClave: string;
begin
  Git(['init', '-q']);
  Git(['config', 'user.name', 'prueba']);
  Git(['config', 'user.email', 'prueba@example.com']);
  Escribir('Zorro.pas', 'x');
  Escribir('docs\EXPERIMENTOS_FALLIDOS.md', '## Intento'#10'El zorro no corre más.'#10);
  Git(['add', '-A']);
  // Uno sin cuerpo, que solo casa por el archivo, y otro que casa por el mensaje.
  Git(['commit', '-q', '-m', 'Inicio']);
  Escribir('Otro.pas', 'x');
  Git(['add', '-A']);
  Git(['commit', '-q', '-m', 'Sigue', '-m', 'Por culpa del zorro.']);
  LCommit.Trabajo := 'repo';
  LCommit.CommitGit := Trim(TGit.Ejecutar(FRaiz, ['rev-parse', 'HEAD']).Salida);
  LCommit.Asunto := 'Sigue';
  LId := Encargo('Mira el zorro', 'Mirado', Hora(-10), Hora(-5), [], [LCommit]);

  LRespuesta := Buscar(ftEncargos, 'zorro');
  Assert.AreEqual(1, Integer(Length(LRespuesta.Resultados)));
  Assert.AreEqual('/encargo?id=' + IntToStr(LId), LRespuesta.Resultados[0].Enlace);
  Assert.AreEqual(1, Integer(Length(Buscar(ftEncargos, Copy(LCommit.CommitGit, 1, 10)).Resultados)), 'por su commit');

  LRespuesta := Buscar(ftCommits, 'zorro');
  Assert.AreEqual(2, Integer(Length(LRespuesta.Resultados)), 'por el mensaje y por el archivo');
  Assert.AreEqual(1, Integer(Length(Buscar(ftCommits, 'culpa zorro').Resultados)));
  Assert.AreEqual('/encargo?id=' + IntToStr(LId), Buscar(ftCommits, 'culpa zorro').Resultados[0].Enlace, 'lleva a su encargo');
  Assert.AreEqual(0, Integer(Length(Buscar(ftCommits, 'zorro', 'nadie').Resultados)));

  TDecisiones.Agregar(Archivo('Zorro.pas'), 'No se toca', 'ana');
  TNotas.Agregar(Archivo('Otro.pas'), 'TZorro', 'Revisar', '');
  LRespuesta := Buscar(ftDecisiones, 'zorro');
  Assert.AreEqual(3, Integer(Length(LRespuesta.Resultados)), 'la decisión, la nota y el experimento');
  Assert.AreEqual('repo', LRespuesta.Resultados[0].Trabajo);

  LAccion := Default(TAccionAgente);
  LAccion.Origen := TBitacora.Observado;
  LAccion.Sesion := 's-1';
  LAccion.Tipo := 'comando';
  LAccion.Resultado := 'ok';
  LAccion.Resumen := 'Busca';
  LAccion.Detalle := 'grep zorro';
  LAccion.Trabajo := 'repo';
  TBitacora.Registrar(LAccion, 0);
  Assert.AreEqual(1, Integer(Length(Buscar(ftBitacora, 'zorro').Resultados)));

  TBuzon.Enviar('claude-a', 'codex-b', 'He visto un zorro');
  Assert.AreNotEqual('', TCapturadosGugu.Archivar(LId, LError), LError);
  Assert.AreNotEqual('', TAlmacenGuguLlm.CrearSesion('t', '', 'claude-a', 'codex-b', LClave));
  LRespuesta := Buscar(ftDialogos, 'zorro');
  Assert.AreEqual(2, Integer(Length(LRespuesta.Resultados)), 'el archivado y el del buzón');
end;

procedure TTestsQueSeHaHecho.LosFiltrosDejanFueraLoQueNoSePuedeFiltrar;
var
  LRespuesta: TRespuestaTodo;
begin
  Encargo('Mira el zorro', '', Hora(-10), Hora(-5), [], []);
  Encargo('Mira el zorro', '', Hora(-3 * 24 * 60), Hora(-3 * 24 * 60 + 1), [], [], 'codex');
  Assert.AreEqual(2, Integer(Length(Buscar(ftEncargos, 'zorro').Resultados)));
  Assert.AreEqual(1, Integer(Length(Buscar(ftEncargos, 'zorro', '', 1).Resultados)));
  Assert.AreEqual(1, Integer(Length(Buscar(ftEncargos, 'zorro', 'CODEX').Resultados)));
  Assert.AreEqual(2, Integer(Length(Buscar(ftEncargos, 'zorro', '', 0, 'REPO').Resultados)));
  Assert.AreEqual(0, Integer(Length(Buscar(ftEncargos, 'zorro', '', 0, 'otro').Resultados)));

  TNotas.Agregar(Archivo('Zorro.pas'), '', 'zorro', '');
  LRespuesta := Buscar(ftDecisiones, 'zorro', 'ana');
  Assert.AreEqual(0, Integer(Length(LRespuesta.Resultados)));
  Assert.AreNotEqual('', LRespuesta.Aviso, 'y se dice por qué');
  Assert.AreNotEqual('', Buscar(ftCodigo, 'zorro', '', 1).Aviso);
end;

procedure TTestsQueSeHaHecho.SiHayMasDeLosQueCabenSeDice;
var
  I: Integer;
  LRespuesta: TRespuestaTodo;
begin
  for I := 1 to TBuscadorTodo.MaxPorFuente do
    Encargo('zorro ' + IntToStr(I), '', Hora(-I), Hora(-I), [], []);
  LRespuesta := Buscar(ftEncargos, 'zorro');
  Assert.AreEqual(TBuscadorTodo.MaxPorFuente, Integer(Length(LRespuesta.Resultados)));
  Assert.IsFalse(LRespuesta.HayMas, 'justos, no hay más');
  Encargo('zorro nuevo', '', Hora(0), Hora(0), [], []);
  LRespuesta := Buscar(ftEncargos, 'zorro');
  Assert.AreEqual(TBuscadorTodo.MaxPorFuente, Integer(Length(LRespuesta.Resultados)));
  Assert.IsTrue(LRespuesta.HayMas);
  Assert.AreEqual('zorro nuevo', LRespuesta.Resultados[0].Titulo);
end;

procedure TTestsQueSeHaHecho.ArchivarUnDialogoLoCopiaUnaVezYSobreviveAlEncargo;
var
  LId, LCapturadoId, LError: string;
  LEncargo: Integer;
  LUno: TCapturadoGugu;
  LRoto: Int64;
begin
  LEncargo := Encargo('Haz «esto»', 'Hecho'#10'y probado', Hora(-10), Hora(-5), [UnArchivo('C:\a.pas', 'nuevo', True)], []);
  Assert.AreEqual('', TCapturadosGugu.IdDe(LEncargo), 'aún no está archivado');
  LId := TCapturadosGugu.Archivar(LEncargo, LError);
  Assert.AreNotEqual('', LId, LError);
  LCapturadoId := TCapturadosGugu.Archivar(LEncargo, LError);
  Assert.AreEqual(LId, LCapturadoId, 'otra vez no lo duplica');
  Assert.AreEqual(LId, TCapturadosGugu.IdDe(LEncargo));
  Assert.AreEqual(1, Integer(Length(TCapturadosGugu.Listar(0))));

  Assert.IsTrue(TEncargos.Borrar(LEncargo));
  Assert.IsTrue(TCapturadosGugu.Obtener(LId, LUno), 'la copia sobrevive');
  Assert.AreEqual('Haz «esto»', LUno.Peticion);
  Assert.AreEqual('Hecho'#10'y probado', LUno.Respuesta);
  Assert.AreEqual('nuevo C:\a.pas', LUno.Archivos);
  Assert.IsTrue(TCapturadosGugu.Intacto(LUno));
  Assert.IsTrue(TAlmacenGuguLlm.VerificarAuditoria(LRoto));
  Assert.IsFalse(TAlmacenGuguLlm.ExportarAuditoria('', 100, True).Contains('probado'), 'el texto no va en la auditoría');
end;

procedure TTestsQueSeHaHecho.UnDialogoTocadoSeNota;
var
  LId, LError: string;
  LUno: TCapturadoGugu;
begin
  LId := TCapturadosGugu.Archivar(Encargo('Haz esto', 'Hecho', Hora(-10), Hora(-5), [], []), LError);
  TFabricaConexiones.Conexion.ExecSQL('UPDATE gugu_capturados SET contenido = replace(contenido, ''Hecho'', ''Roto'')');
  Assert.IsTrue(TCapturadosGugu.Obtener(LId, LUno));
  Assert.IsFalse(TCapturadosGugu.Intacto(LUno), 'el contenido no da su hash');
  // Aunque se rehaga el hash, no es el que se anotó.
  TFabricaConexiones.Conexion.ExecSQL('UPDATE gugu_capturados SET contenido = ''{}'', hash = ' +
    '''44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a''');
  Assert.IsTrue(TCapturadosGugu.Obtener(LId, LUno));
  Assert.IsFalse(TCapturadosGugu.Intacto(LUno), 'la auditoría tiene otro');
end;

procedure TTestsQueSeHaHecho.UnEncargoAbiertoNoSeArchiva;
var
  LEncargo: TEncargo;
  LError: string;
begin
  LEncargo := Default(TEncargo);
  LEncargo.Sesion := 's-1';
  Assert.AreEqual('', TCapturadosGugu.Archivar(TEncargos.Abrir(LEncargo, [], 0), LError));
  Assert.AreNotEqual('', LError);
  Assert.AreEqual('', TCapturadosGugu.Archivar(999, LError));
  Assert.AreNotEqual('', LError);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsQueSeHaHecho);

end.
