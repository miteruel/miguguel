// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Evaluaciones;

// La evaluacion de modelos sobre un archivo: el almacen (evaluaciones, resultados, hallazgos), el consenso entre modelos y el
// proceso completo con modelos falsos (el hola antes de preguntar, los tiempos, los tramos, los fallos de un modelo, los
// hallazgos con cita valida e inventada y la descarga final).

interface

uses
  System.Classes,
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Un modelo falso que mide como Ollama, anota en un registro lo que le preguntan y puede fallar en la llamada N.</summary>
  TMedidoFalso = class(TInterfacedObject, IProveedorChatMedido)
  strict private
    FModelo: string;
    FRespuesta: string;
    FLog: TStrings;
    FLlamadas: Integer;
    FFalloEn: Integer;
  public
    constructor Create(const AModelo, ARespuesta: string; ALog: TStrings; AFalloEn: Integer = 0);
    function NombreModelo: string;
    function Responder(const ASistema, APregunta: string): string;
    function ResponderMedido(const ASistema, APregunta: string; AMaxTokens: Integer; out AMedidas: TMedidasChat): string;
    procedure Descargar;
  end;

  [TestFixture]
  TTestsEvaluaciones = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FRuta: string;
    FConexion: TFDConnection;
    FTrabajo: Integer;
    FLog: TStringList;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ElAlmacenGuardaYDevuelveResultadosYHallazgos;
    [Test] procedure BorrarUnaEvaluacionSeLlevaSusResultados;
    [Test] procedure LasRecientesSalenDeTodosLosTrabajosYSeLimitan;
    [Test] procedure AlArrancarLasQueQuedaronEnMarchaPasanAInterrumpidas;
    [Test] procedure UnaEnMarchaSinHiloSeMuestraComoInterrumpida;
    [Test] procedure ElArchivoDeUnaEvaluacionSeEncuentraPorSuRuta;
    [Test] procedure SoloLosPromptsHallazgosPidenJson;
    [Test] procedure ElConsensoAgrupaLineasCercanasDeVariosModelos;
    [Test] procedure ElConsensoIgnoraLasCitasInventadasYNoMezclaPrompts;
    [Test] procedure CadaModeloRecibeElHolaAntesDeLaPregunta;
    [Test] procedure SeGuardanTiemposTokensYHallazgosConSuCita;
    [Test] procedure UnArchivoGrandeSeMandaPorTramos;
    [Test] procedure UnPromptLibreSoloMandaElPrincipioDelArchivo;
    [Test] procedure UnModeloQueFallaEnElHolaNoRecibePreguntasYLosDemasSiguen;
    [Test] procedure UnFalloEnLaPreguntaParaEseModeloPeroNoLosDemas;
    [Test] procedure SeDescargaCadaModeloAlTerminarSalvoQueSePida;
    [Test] procedure IniciarRechazaLoQueNoValeYLanzaEnSegundoPlano;
    [Test] procedure ReabrirYBorrarUnResultadoDejanLoDemasIntacto;
    [Test] procedure UnaEvaluacionCortadaSeContinuaSoloConLoQueFalta;
    [Test] procedure UnHolaFallidoSeRepiteSinDejarDosFilas;
    [Test] procedure NoSeContinuaUnArchivoCambiadoNiUnaEvaluacionCompleta;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Evaluaciones,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Semantica.EvaluadorModelos;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Nl = sLineBreak;
  CitaFuga = 'Q := TStringList.Create;';
  CitaSql = 'Consulta.Abrir(''SELECT * FROM t WHERE x = '' + Valor)';
  PromptHallazgos = 'hallazgos.unidad';

function JsonFuga: string;
begin
  Result := '{"linea": 6, "tipo": "fuga", "severidad": "grave", "confianza": "media", "texto": "no se libera", "cita": "' +
    CitaFuga + '"}';
end;

function JsonSql(const ASeveridad: string): string;
begin
  Result := '{"linea": 10, "tipo": "sql", "severidad": "' + ASeveridad + '", "confianza": "media", "texto": "sql concatenado", ' +
    '"cita": "' + CitaSql + '"}';
end;

function JsonInventado: string;
begin
  Result := '{"linea": 3, "tipo": "inventado", "severidad": "info", "texto": "no existe", "cita": "Foo.Bar.Baz;"}';
end;

function RespuestaA: string;
begin
  Result := '[' + JsonFuga + ',' + JsonSql('grave') + ']';
end;

function RespuestaB: string;
begin
  Result := '[' + JsonSql('aviso') + ',' + JsonInventado + ']';
end;

function Hallazgo(const AModelo, APrompt: string; ALinea: Integer; AValida: Boolean): THallazgoEvaluado;
begin
  Result := Default(THallazgoEvaluado);
  Result.Modelo := AModelo;
  Result.Prompt := APrompt;
  Result.Linea := ALinea;
  Result.Valida := AValida;
  Result.Texto := 'texto';
  Result.Cita := 'cita';
end;

{ TMedidoFalso }

constructor TMedidoFalso.Create(const AModelo, ARespuesta: string; ALog: TStrings; AFalloEn: Integer);
begin
  inherited Create;
  FModelo := AModelo;
  FRespuesta := ARespuesta;
  FLog := ALog;
  FFalloEn := AFalloEn;
end;

function TMedidoFalso.NombreModelo: string;
begin
  Result := FModelo;
end;

function TMedidoFalso.Responder(const ASistema, APregunta: string): string;
var
  LMedidas: TMedidasChat;
begin
  Result := ResponderMedido(ASistema, APregunta, 0, LMedidas);
end;

function TMedidoFalso.ResponderMedido(const ASistema, APregunta: string; AMaxTokens: Integer;
  out AMedidas: TMedidasChat): string;
begin
  Inc(FLlamadas);
  FLog.Add(FModelo + ':' + IfThen(ASistema = '', 'hola', 'pregunta') + ':' + IntToStr(Length(APregunta)));
  if FLlamadas = FFalloEn then
    raise Exception.Create('fallo de prueba en ' + FModelo);
  AMedidas := Default(TMedidasChat);
  AMedidas.EsperaS := 1.5;
  // La carga solo se paga la primera vez, como en Ollama.
  if FLlamadas = 1 then
    AMedidas.CargaS := 0.5;
  AMedidas.EntradaTok := 10;
  AMedidas.EntradaS := 0.25;
  AMedidas.SalidaTok := 5;
  AMedidas.SalidaS := 0.5;
  AMedidas.RazonFin := 'stop';
  if ASistema = '' then
    Result := 'hola'
  else
    Result := FRespuesta;
end;

procedure TMedidoFalso.Descargar;
begin
  FLog.Add(FModelo + ':descargar');
end;

{ TTestsEvaluaciones }

procedure TTestsEvaluaciones.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-eval-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(FRaiz);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  FConexion := TFabricaConexiones.Conexion;
  FRuta := TPath.Combine(FRaiz, 'Uno.pas');
  TFile.WriteAllText(FRuta,
    'unit Uno;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'procedure P;' + Nl + 'begin' + Nl +
    '  ' + CitaFuga + Nl + '  // uno' + Nl + '  // dos' + Nl + '  // tres' + Nl + '  Datos := ' + CitaSql + ';' + Nl +
    '  Q.Free;' + Nl + 'end;' + Nl + 'end.', TEncoding.UTF8);
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'ev', FRaiz, ['pas'], [], MegaByte);
  FLog := TStringList.Create;
end;

procedure TTestsEvaluaciones.Limpiar;
begin
  TEvaluadorModelos.Parar;
  TEvaluadorModelos.Esperar(10000);
  FreeAndNil(FLog);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsEvaluaciones.ElAlmacenGuardaYDevuelveResultadosYHallazgos;
var
  LId: Integer;
  LResultado: TResultadoEvaluacion;
  LLeido: TArray<TResultadoEvaluacion>;
  LEvaluacion: TEvaluacion;
begin
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'abc', 'a,b', PromptHallazgos, 16384);
  Assert.IsTrue(LId > 0);
  Assert.IsTrue(TEvaluaciones.Obtener(LId, LEvaluacion));
  Assert.AreEqual('en marcha', LEvaluacion.Estado);
  Assert.AreEqual('a,b', LEvaluacion.Modelos);
  Assert.AreEqual(16384, LEvaluacion.Contexto);
  LResultado := Default(TResultadoEvaluacion);
  LResultado.EvaluacionId := LId;
  LResultado.Modelo := 'a';
  LResultado.Prompt := PromptHallazgos;
  LResultado.Tipo := 'pregunta';
  LResultado.Tramos := 2;
  LResultado.EsperaS := 12.5;
  LResultado.CargaS := 3.25;
  LResultado.SalidaTok := 77;
  LResultado.RazonFin := 'stop';
  LResultado.Respuesta := 'texto de la respuesta';
  LResultado.Hallazgos := 1;
  LResultado.Validos := 1;
  TEvaluaciones.GuardarResultado(LResultado, [Hallazgo('a', PromptHallazgos, 7, True)]);
  TEvaluaciones.Terminar(LId, 'terminada', '');
  LLeido := TEvaluaciones.Resultados(LId);
  Assert.AreEqual(1, Integer(Length(LLeido)));
  Assert.AreEqual(12.5, LLeido[0].EsperaS, 0.001);
  Assert.AreEqual(3.25, LLeido[0].CargaS, 0.001);
  Assert.AreEqual(77, LLeido[0].SalidaTok);
  Assert.AreEqual(2, LLeido[0].Tramos);
  Assert.AreEqual('texto de la respuesta', LLeido[0].Respuesta);
  Assert.AreEqual(1, Integer(Length(TEvaluaciones.Hallazgos(LId))));
  Assert.IsTrue(TEvaluaciones.Hallazgos(LId)[0].Valida);
  TEvaluaciones.Obtener(LId, LEvaluacion);
  Assert.AreEqual('terminada', LEvaluacion.Estado);
  Assert.IsTrue(LEvaluacion.Fin <> '');
end;

procedure TTestsEvaluaciones.LasRecientesSalenDeTodosLosTrabajosYSeLimitan;
var
  LOtroTrabajo, I: Integer;
  LRecientes: TArray<TEvaluacion>;
begin
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'otra'));
  LOtroTrabajo := TRepositorioTrabajos.Crear(FConexion, 'otro', TPath.Combine(FCarpeta, 'otra'), ['pas'], [], MegaByte);
  for I := 1 to 3 do
    TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a', PromptHallazgos, 0);
  TEvaluaciones.Crear(LOtroTrabajo, FRuta, 'Uno', 'h', 'b', PromptHallazgos, 0);
  LRecientes := TEvaluaciones.Recientes(10);
  Assert.AreEqual(4, Integer(Length(LRecientes)), 'las de los dos trabajos');
  Assert.AreEqual(LOtroTrabajo, LRecientes[0].TrabajoId, 'la ultima primero');
  Assert.AreEqual(2, Integer(Length(TEvaluaciones.Recientes(2))), 'el limite');
end;

procedure TTestsEvaluaciones.AlArrancarLasQueQuedaronEnMarchaPasanAInterrumpidas;
var
  LViva, LTerminada: Integer;
  LEvaluacion: TEvaluacion;
begin
  LViva := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a', PromptHallazgos, 0);
  LTerminada := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a', PromptHallazgos, 0);
  TEvaluaciones.Terminar(LTerminada, 'terminada', '');
  Assert.AreEqual(1, TEvaluaciones.CerrarInterrumpidas, 'solo la que seguia en marcha');
  TEvaluaciones.Obtener(LViva, LEvaluacion);
  Assert.AreEqual('interrumpida', LEvaluacion.Estado);
  Assert.IsTrue(LEvaluacion.Error <> '', 'dice por que');
  Assert.IsTrue(LEvaluacion.Fin <> '');
  TEvaluaciones.Obtener(LTerminada, LEvaluacion);
  Assert.AreEqual('terminada', LEvaluacion.Estado, 'las terminadas no se tocan');
  Assert.AreEqual(0, TEvaluaciones.CerrarInterrumpidas, 'una segunda vez no hay nada');
end;

procedure TTestsEvaluaciones.UnaEnMarchaSinHiloSeMuestraComoInterrumpida;
var
  LId: Integer;
  LEvaluacion: TEvaluacion;
begin
  // Quedo 'en marcha' en la base de un arranque anterior y ahora no hay ninguna ejecutandose.
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a', PromptHallazgos, 0);
  TEvaluaciones.Obtener(LId, LEvaluacion);
  Assert.AreEqual('en marcha', LEvaluacion.Estado);
  Assert.AreEqual('interrumpida', TEvaluadorModelos.EstadoVisible(LEvaluacion));
  LEvaluacion.Estado := 'terminada';
  Assert.AreEqual('terminada', TEvaluadorModelos.EstadoVisible(LEvaluacion), 'lo demas se muestra tal cual');
end;

procedure TTestsEvaluaciones.ElArchivoDeUnaEvaluacionSeEncuentraPorSuRuta;
var
  LTrabajo, LArchivo: Integer;
  LRuta: string;
begin
  Assert.AreEqual(0, TEvaluaciones.ArchivoIdDe(FTrabajo, FRuta), 'sin indexar no hay archivo');
  // Una fila de archivo a mano: sin carpeta indexada, asi que se apagan un momento las claves foraneas.
  FConexion.ExecSQL('PRAGMA foreign_keys = OFF');
  try
    FConexion.ExecSQL('INSERT INTO archivos (trabajo_id, carpeta_id, ruta, ruta_minusculas, nombre, extension, tamano, ' +
      'fecha_modificacion) VALUES (?, 0, ?, ?, ''Uno.pas'', ''pas'', 10, ''2026-01-01 00:00:00'')', [FTrabajo, FRuta, LowerCase(FRuta)]);
  finally
    FConexion.ExecSQL('PRAGMA foreign_keys = ON');
  end;
  LArchivo := TEvaluaciones.ArchivoIdDe(FTrabajo, FRuta);
  Assert.IsTrue(LArchivo > 0);
  Assert.IsTrue(TEvaluaciones.ArchivoPorId(LArchivo, LTrabajo, LRuta));
  Assert.AreEqual(FTrabajo, LTrabajo);
  Assert.AreEqual(FRuta, LRuta);
  Assert.AreEqual(0, TEvaluaciones.ArchivoIdDe(FTrabajo, FRuta + '.no'), 'otra ruta, otro archivo');
end;

procedure TTestsEvaluaciones.BorrarUnaEvaluacionSeLlevaSusResultados;
var
  LId, LOtra: Integer;
  LResultado: TResultadoEvaluacion;
begin
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'abc', 'a', PromptHallazgos, 0);
  LOtra := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'abc', 'a', PromptHallazgos, 0);
  LResultado := Default(TResultadoEvaluacion);
  LResultado.EvaluacionId := LId;
  LResultado.Modelo := 'a';
  TEvaluaciones.GuardarResultado(LResultado, [Hallazgo('a', PromptHallazgos, 7, True)]);
  Assert.AreEqual(2, Integer(Length(TEvaluaciones.Listar(FTrabajo, FRuta, 10))));
  Assert.AreEqual(LOtra, TEvaluaciones.Listar(FTrabajo, FRuta, 10)[0].Id, 'la mas reciente primero');
  Assert.IsTrue(TEvaluaciones.Borrar(LId));
  Assert.IsFalse(TEvaluaciones.Borrar(LId), 'ya no existe');
  Assert.AreEqual(0, Integer(Length(TEvaluaciones.Resultados(LId))));
  Assert.AreEqual(0, Integer(Length(TEvaluaciones.Hallazgos(LId))));
  Assert.AreEqual(1, Integer(Length(TEvaluaciones.Listar(FTrabajo, '', 10))));
end;

procedure TTestsEvaluaciones.SoloLosPromptsHallazgosPidenJson;
begin
  Assert.IsTrue(TEvaluadorModelos.EsDeHallazgos('hallazgos.unidad'));
  Assert.IsTrue(TEvaluadorModelos.EsDeHallazgos('hallazgos.estricto'));
  Assert.IsFalse(TEvaluadorModelos.EsDeHallazgos('resumen.unidad'));
  Assert.IsFalse(TEvaluadorModelos.EsDeHallazgos(''));
end;

procedure TTestsEvaluaciones.ElConsensoAgrupaLineasCercanasDeVariosModelos;
var
  LGrupos: TArray<TGrupoConsenso>;
begin
  LGrupos := TEvaluadorModelos.Consenso([
    Hallazgo('a', 'p', 10, True), Hallazgo('b', 'p', 11, True), Hallazgo('c', 'p', 12, True),
    Hallazgo('a', 'p', 30, True), Hallazgo('a', 'p', 31, True)]);
  Assert.AreEqual(2, Integer(Length(LGrupos)));
  Assert.AreEqual(10, LGrupos[0].Linea, 'el mas respaldado primero');
  Assert.AreEqual(3, Integer(Length(LGrupos[0].Modelos)));
  Assert.AreEqual(30, LGrupos[1].Linea);
  Assert.AreEqual(1, Integer(Length(LGrupos[1].Modelos)), 'un mismo modelo no cuenta dos veces');
end;

procedure TTestsEvaluaciones.ElConsensoIgnoraLasCitasInventadasYNoMezclaPrompts;
var
  LGrupos: TArray<TGrupoConsenso>;
begin
  LGrupos := TEvaluadorModelos.Consenso([
    Hallazgo('a', 'p1', 10, True), Hallazgo('b', 'p1', 10, False), Hallazgo('b', 'p2', 10, True)]);
  Assert.AreEqual(2, Integer(Length(LGrupos)), 'un grupo por prompt');
  Assert.AreEqual(1, Integer(Length(LGrupos[0].Modelos)), 'la cita inventada de b no suma');
  Assert.AreEqual(1, Integer(Length(LGrupos[1].Modelos)));
  Assert.AreEqual(0, Integer(Length(TEvaluadorModelos.Consenso(nil))));
end;

procedure TTestsEvaluaciones.CadaModeloRecibeElHolaAntesDeLaPregunta;
var
  LId: Integer;
begin
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a,b', PromptHallazgos, 0);
  TEvaluadorModelos.Correr(LId, FRuta, ['a', 'b'], [PromptHallazgos],
    function(const AModelo: string): IProveedorChatMedido
    begin
      Result := TMedidoFalso.Create(AModelo, '[]', FLog);
    end, 20000, False);
  Assert.AreEqual(6, FLog.Count, FLog.Text);
  // Un modelo entero (hola, pregunta, descarga) antes de empezar con el siguiente: la carga de cada uno se mide limpia.
  Assert.IsTrue(StartsText('a:hola', FLog[0]), FLog.Text);
  Assert.IsTrue(StartsText('a:pregunta', FLog[1]), FLog.Text);
  Assert.AreEqual('a:descargar', FLog[2]);
  Assert.IsTrue(StartsText('b:hola', FLog[3]), FLog.Text);
  Assert.AreEqual('b:descargar', FLog[5]);
end;

procedure TTestsEvaluaciones.SeGuardanTiemposTokensYHallazgosConSuCita;
var
  LId: Integer;
  LResultados: TArray<TResultadoEvaluacion>;
  LHallazgos: TArray<THallazgoEvaluado>;
  LGrupos: TArray<TGrupoConsenso>;
  LEvaluacion: TEvaluacion;
begin
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a,b', PromptHallazgos, 0);
  TEvaluadorModelos.Correr(LId, FRuta, ['a', 'b'], [PromptHallazgos],
    function(const AModelo: string): IProveedorChatMedido
    begin
      if AModelo = 'a' then
        Result := TMedidoFalso.Create(AModelo, RespuestaA, FLog)
      else
        Result := TMedidoFalso.Create(AModelo, RespuestaB, FLog);
    end, 20000, False);
  LResultados := TEvaluaciones.Resultados(LId);
  Assert.AreEqual(4, Integer(Length(LResultados)), 'un hola y una pregunta por modelo');
  Assert.AreEqual('hola', LResultados[0].Tipo);
  Assert.AreEqual(0.5, LResultados[0].CargaS, 0.001, 'la carga se mide en el hola');
  Assert.AreEqual('pregunta', LResultados[1].Tipo);
  Assert.AreEqual(0.0, LResultados[1].CargaS, 0.001, 'la pregunta ya no paga la carga');
  Assert.AreEqual(1.5, LResultados[1].EsperaS, 0.001);
  Assert.AreEqual(10, LResultados[1].EntradaTok);
  Assert.AreEqual(5, LResultados[1].SalidaTok);
  Assert.AreEqual('stop', LResultados[1].RazonFin);
  Assert.AreEqual(2, LResultados[1].Hallazgos);
  Assert.AreEqual(2, LResultados[1].Validos);
  Assert.AreEqual(0, LResultados[1].Inventados);
  Assert.AreEqual(2, LResultados[3].Hallazgos);
  Assert.AreEqual(1, LResultados[3].Validos);
  Assert.AreEqual(1, LResultados[3].Inventados, 'la cita que no esta en el archivo');
  LHallazgos := TEvaluaciones.Hallazgos(LId);
  Assert.AreEqual(4, Integer(Length(LHallazgos)));
  LGrupos := TEvaluadorModelos.Consenso(LHallazgos);
  Assert.AreEqual(2, Integer(Length(LGrupos)), 'la fuga (solo a) y el sql (a y b)');
  Assert.AreEqual(10, LGrupos[0].Linea);
  Assert.AreEqual(2, Integer(Length(LGrupos[0].Modelos)), 'el sql lo ven los dos modelos');
  Assert.AreEqual(6, LGrupos[1].Linea);
  TEvaluaciones.Obtener(LId, LEvaluacion);
  Assert.AreEqual('terminada', LEvaluacion.Estado);
end;

procedure TTestsEvaluaciones.UnArchivoGrandeSeMandaPorTramos;
var
  LId: Integer;
  LPregunta: TResultadoEvaluacion;
begin
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a', PromptHallazgos, 0);
  // Con un tope diminuto, el archivo de diez lineas no cabe en una llamada.
  TEvaluadorModelos.Correr(LId, FRuta, ['a'], [PromptHallazgos],
    function(const AModelo: string): IProveedorChatMedido
    begin
      Result := TMedidoFalso.Create(AModelo, '[]', FLog);
    end, 60, False);
  LPregunta := TEvaluaciones.Resultados(LId)[1];
  Assert.IsTrue(LPregunta.Tramos > 1, 'tramos: ' + IntToStr(LPregunta.Tramos));
  Assert.IsTrue(LPregunta.Tramos <= 6);
  Assert.AreEqual(LPregunta.Tramos + 2, FLog.Count, 'un hola, un tramo por llamada y la descarga: ' + FLog.Text);
  Assert.IsTrue(Pos('--- tramo 2', LPregunta.Respuesta) > 0, 'la respuesta guarda cada tramo');
  Assert.AreEqual(1.5 * LPregunta.Tramos, LPregunta.EsperaS, 0.001, 'el tiempo suma los tramos');
end;

procedure TTestsEvaluaciones.UnPromptLibreSoloMandaElPrincipioDelArchivo;
var
  LId: Integer;
  LPregunta: TResultadoEvaluacion;
begin
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a', 'resumen.unidad', 0);
  TEvaluadorModelos.Correr(LId, FRuta, ['a'], ['resumen.unidad'],
    function(const AModelo: string): IProveedorChatMedido
    begin
      Result := TMedidoFalso.Create(AModelo, 'Un resumen.', FLog);
    end, 60, False);
  LPregunta := TEvaluaciones.Resultados(LId)[1];
  Assert.AreEqual(1, LPregunta.Tramos);
  Assert.IsTrue(Pos('Un resumen.', LPregunta.Respuesta) > 0);
  Assert.AreEqual(0, LPregunta.Hallazgos, 'un prompt que no es de hallazgos no se interpreta');
  Assert.IsTrue(StartsText('a:pregunta:60', FLog[1]), 'solo el principio, de AMaxCaracteres: ' + FLog.Text);
end;

procedure TTestsEvaluaciones.UnModeloQueFallaEnElHolaNoRecibePreguntasYLosDemasSiguen;
var
  LId: Integer;
  LResultados: TArray<TResultadoEvaluacion>;
begin
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a,b', PromptHallazgos, 0);
  TEvaluadorModelos.Correr(LId, FRuta, ['a', 'b'], [PromptHallazgos],
    function(const AModelo: string): IProveedorChatMedido
    begin
      if AModelo = 'a' then
        Result := TMedidoFalso.Create(AModelo, '[]', FLog, 1)
      else
        Result := TMedidoFalso.Create(AModelo, '[]', FLog);
    end, 20000, False);
  LResultados := TEvaluaciones.Resultados(LId);
  Assert.AreEqual(3, Integer(Length(LResultados)), 'el hola fallido de a y el hola y la pregunta de b');
  Assert.AreEqual('a', LResultados[0].Modelo);
  Assert.IsTrue(Pos('fallo de prueba', LResultados[0].Error) > 0, LResultados[0].Error);
  Assert.AreEqual('b', LResultados[1].Modelo);
  Assert.AreEqual('', LResultados[1].Error);
  Assert.AreEqual('pregunta', LResultados[2].Tipo);
end;

procedure TTestsEvaluaciones.UnFalloEnLaPreguntaParaEseModeloPeroNoLosDemas;
var
  LId: Integer;
  LResultados: TArray<TResultadoEvaluacion>;
begin
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a,b', PromptHallazgos + ',resumen.unidad', 0);
  // a falla en su segunda llamada (la primera pregunta): no hace el segundo prompt. b lo hace todo.
  TEvaluadorModelos.Correr(LId, FRuta, ['a', 'b'], [PromptHallazgos, 'resumen.unidad'],
    function(const AModelo: string): IProveedorChatMedido
    begin
      if AModelo = 'a' then
        Result := TMedidoFalso.Create(AModelo, '[]', FLog, 2)
      else
        Result := TMedidoFalso.Create(AModelo, '[]', FLog);
    end, 20000, False);
  LResultados := TEvaluaciones.Resultados(LId);
  // a: hola y la pregunta fallida. b: hola y las dos preguntas.
  Assert.AreEqual(5, Integer(Length(LResultados)));
  Assert.AreEqual('a', LResultados[1].Modelo);
  Assert.IsTrue(LResultados[1].Error <> '', 'la pregunta de a quedo con su error');
  Assert.AreEqual('b', LResultados[2].Modelo);
  Assert.AreEqual('', LResultados[4].Error);
  Assert.AreEqual('resumen.unidad', LResultados[4].Prompt);
end;

procedure TTestsEvaluaciones.SeDescargaCadaModeloAlTerminarSalvoQueSePida;
var
  LId: Integer;
  LFabrica: TFabricaProveedorMedido;
  LDescargas: Integer;
  LLinea: string;
begin
  LFabrica := function(const AModelo: string): IProveedorChatMedido
    begin
      Result := TMedidoFalso.Create(AModelo, '[]', FLog);
    end;
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a,b', PromptHallazgos, 0);
  TEvaluadorModelos.Correr(LId, FRuta, ['a', 'b'], [PromptHallazgos], LFabrica, 20000, False);
  LDescargas := 0;
  for LLinea in FLog do
    if EndsText(':descargar', LLinea) then
      Inc(LDescargas);
  Assert.AreEqual(2, LDescargas);
  FLog.Clear;
  TEvaluadorModelos.Correr(LId, FRuta, ['a', 'b'], [PromptHallazgos], LFabrica, 20000, True);
  for LLinea in FLog do
    Assert.IsFalse(EndsText(':descargar', LLinea), 'con conservar cargado no se descarga');
end;

procedure TTestsEvaluaciones.IniciarRechazaLoQueNoValeYLanzaEnSegundoPlano;
var
  LId: Integer;
  LMotivo: string;
  LFabrica: TFabricaProveedorMedido;
  LEvaluacion: TEvaluacion;
begin
  LFabrica := function(const AModelo: string): IProveedorChatMedido
    begin
      Result := TMedidoFalso.Create(AModelo, '[]', FLog);
    end;
  Assert.IsFalse(TEvaluadorModelos.Iniciar(FTrabajo, FRuta + '.no', ['a'], [PromptHallazgos], LFabrica, 20000, 0, False, LId, LMotivo));
  Assert.IsTrue(Pos('no existe', LMotivo) > 0, LMotivo);
  Assert.IsFalse(TEvaluadorModelos.Iniciar(FTrabajo, FRuta, ['a'], ['no.existe'], LFabrica, 20000, 0, False, LId, LMotivo));
  Assert.IsTrue(Pos('prompt', LMotivo) > 0, LMotivo);
  Assert.IsFalse(TEvaluadorModelos.Iniciar(FTrabajo, FRuta, [' '], [PromptHallazgos], LFabrica, 20000, 0, False, LId, LMotivo));
  Assert.IsTrue(Pos('modelos', LMotivo) > 0, LMotivo);
  Assert.AreEqual(0, Integer(Length(TEvaluaciones.Listar(FTrabajo, '', 10))), 'lo rechazado no deja rastro');
  Assert.IsTrue(TEvaluadorModelos.Iniciar(FTrabajo, FRuta, ['a', 'a', 'b'], [PromptHallazgos], LFabrica, 20000, 16384, False, LId, LMotivo),
    LMotivo);
  Assert.IsTrue(TEvaluadorModelos.Esperar(30000), 'termina');
  Assert.AreEqual('terminada', TEvaluadorModelos.Info.Estado);
  Assert.IsTrue(TEvaluaciones.Obtener(LId, LEvaluacion));
  Assert.AreEqual('a,b', LEvaluacion.Modelos, 'sin repetidos');
  Assert.AreEqual('terminada', LEvaluacion.Estado);
  Assert.AreEqual(4, Integer(Length(TEvaluaciones.Resultados(LId))));
end;

procedure TTestsEvaluaciones.ReabrirYBorrarUnResultadoDejanLoDemasIntacto;
var
  LId: Integer;
  LResultado: TResultadoEvaluacion;
  LEvaluacion: TEvaluacion;
begin
  LId := TEvaluaciones.Crear(FTrabajo, FRuta, 'Uno', 'h', 'a,b', PromptHallazgos, 0);
  LResultado := Default(TResultadoEvaluacion);
  LResultado.EvaluacionId := LId;
  LResultado.Tipo := 'pregunta';
  LResultado.Prompt := PromptHallazgos;
  LResultado.Modelo := 'a';
  TEvaluaciones.GuardarResultado(LResultado, [Hallazgo('a', PromptHallazgos, 6, True)]);
  LResultado.Modelo := 'b';
  TEvaluaciones.GuardarResultado(LResultado, [Hallazgo('b', PromptHallazgos, 6, True)]);
  Assert.AreEqual(1, TEvaluaciones.BorrarResultado(LId, 'a', PromptHallazgos, 'pregunta'));
  Assert.AreEqual(1, Integer(Length(TEvaluaciones.Resultados(LId))), 'solo queda el de b');
  Assert.AreEqual(1, Integer(Length(TEvaluaciones.Hallazgos(LId))), 'y solo su hallazgo');
  Assert.AreEqual('b', TEvaluaciones.Hallazgos(LId)[0].Modelo);
  Assert.AreEqual(0, TEvaluaciones.BorrarResultado(LId, 'a', PromptHallazgos, 'pregunta'), 'borrar dos veces no falla');

  TEvaluaciones.Terminar(LId, 'detenida', 'se corto');
  Assert.IsTrue(TEvaluaciones.Reabrir(LId));
  Assert.IsTrue(TEvaluaciones.Obtener(LId, LEvaluacion));
  Assert.AreEqual('en marcha', LEvaluacion.Estado);
  Assert.AreEqual('', LEvaluacion.Error);
  Assert.AreEqual('', LEvaluacion.Fin);
  Assert.IsFalse(TEvaluaciones.Reabrir(LId + 100), 'una evaluacion que no existe no se reabre');
end;

procedure TTestsEvaluaciones.UnaEvaluacionCortadaSeContinuaSoloConLoQueFalta;
var
  LId: Integer;
  LMotivo, LLinea: string;
  LEvaluacion: TEvaluacion;
  LResultados: TArray<TResultadoEvaluacion>;
  LResultado: TResultadoEvaluacion;
  LCuentaA, LDeB: Integer;
begin
  // Primera pasada: a falla en su segunda llamada (la primera pregunta) y no hace el segundo prompt. b lo hace todo.
  Assert.IsTrue(TEvaluadorModelos.Iniciar(FTrabajo, FRuta, ['a', 'b'], [PromptHallazgos, 'resumen.unidad'],
    function(const AModelo: string): IProveedorChatMedido
    begin
      if AModelo = 'a' then
        Result := TMedidoFalso.Create(AModelo, '[]', FLog, 2)
      else
        Result := TMedidoFalso.Create(AModelo, '[]', FLog);
    end, 20000, 16384, False, LId, LMotivo), LMotivo);
  Assert.IsTrue(TEvaluadorModelos.Esperar(30000), 'termina');
  Assert.AreEqual(2, TEvaluadorModelos.Pendientes(LId), 'a debe repetir la pregunta fallida y hacer el segundo prompt');

  FLog.Clear;
  Assert.IsTrue(TEvaluadorModelos.Continuar(LId,
    function(const AModelo: string): IProveedorChatMedido
    begin
      Result := TMedidoFalso.Create(AModelo, '[]', FLog);
    end, 20000, False, LMotivo), LMotivo);
  Assert.IsTrue(TEvaluadorModelos.Esperar(30000), 'termina otra vez');
  Assert.AreEqual('terminada', TEvaluadorModelos.Info.Estado);
  Assert.IsTrue(TEvaluaciones.Obtener(LId, LEvaluacion));
  Assert.AreEqual('terminada', LEvaluacion.Estado);
  Assert.AreEqual('', LEvaluacion.Error);

  LCuentaA := 0;
  LDeB := 0;
  for LLinea in FLog do
  begin
    if StartsText('a:', LLinea) and not EndsText(':descargar', LLinea) then
      Inc(LCuentaA);
    if StartsText('b:', LLinea) then
      Inc(LDeB);
  end;
  Assert.AreEqual(3, LCuentaA, 'a: un hola de recarga y sus dos preguntas: ' + FLog.Text);
  Assert.AreEqual(0, LDeB, 'b ya estaba completo y no se toca: ' + FLog.Text);

  LResultados := TEvaluaciones.Resultados(LId);
  Assert.AreEqual(6, Integer(Length(LResultados)), 'hola y dos preguntas de cada modelo, sin duplicados');
  for LResultado in LResultados do
    Assert.AreEqual('', LResultado.Error, 'ya no queda ningun error: ' + LResultado.Modelo + ' ' + LResultado.Prompt);
  Assert.AreEqual(0, TEvaluadorModelos.Pendientes(LId));
end;

procedure TTestsEvaluaciones.UnHolaFallidoSeRepiteSinDejarDosFilas;
var
  LId, LHolas: Integer;
  LMotivo: string;
  LResultado: TResultadoEvaluacion;
begin
  Assert.IsTrue(TEvaluadorModelos.Iniciar(FTrabajo, FRuta, ['a'], [PromptHallazgos],
    function(const AModelo: string): IProveedorChatMedido
    begin
      Result := TMedidoFalso.Create(AModelo, '[]', FLog, 1);
    end, 20000, 16384, False, LId, LMotivo), LMotivo);
  Assert.IsTrue(TEvaluadorModelos.Esperar(30000));
  Assert.AreEqual(1, Integer(Length(TEvaluaciones.Resultados(LId))), 'solo el hola fallido');
  Assert.AreEqual(2, TEvaluadorModelos.Pendientes(LId), 'el hola y la pregunta');

  Assert.IsTrue(TEvaluadorModelos.Continuar(LId,
    function(const AModelo: string): IProveedorChatMedido
    begin
      Result := TMedidoFalso.Create(AModelo, '[]', FLog);
    end, 20000, False, LMotivo), LMotivo);
  Assert.IsTrue(TEvaluadorModelos.Esperar(30000));
  LHolas := 0;
  for LResultado in TEvaluaciones.Resultados(LId) do
    if LResultado.Tipo = 'hola' then
    begin
      Inc(LHolas);
      Assert.AreEqual('', LResultado.Error, 'el hola nuevo sustituye al fallido');
    end;
  Assert.AreEqual(1, LHolas);
  Assert.AreEqual(2, Integer(Length(TEvaluaciones.Resultados(LId))));
  Assert.AreEqual(0, TEvaluadorModelos.Pendientes(LId));
end;

procedure TTestsEvaluaciones.NoSeContinuaUnArchivoCambiadoNiUnaEvaluacionCompleta;
var
  LId: Integer;
  LMotivo: string;
  LFabrica: TFabricaProveedorMedido;
begin
  LFabrica := function(const AModelo: string): IProveedorChatMedido
    begin
      Result := TMedidoFalso.Create(AModelo, '[]', FLog);
    end;
  Assert.IsTrue(TEvaluadorModelos.Iniciar(FTrabajo, FRuta, ['a'], [PromptHallazgos],
    function(const AModelo: string): IProveedorChatMedido
    begin
      Result := TMedidoFalso.Create(AModelo, '[]', FLog, 2);
    end, 20000, 16384, False, LId, LMotivo), LMotivo);
  Assert.IsTrue(TEvaluadorModelos.Esperar(30000));
  Assert.AreEqual(1, TEvaluadorModelos.Pendientes(LId), 'la pregunta fallida');

  TFile.AppendAllText(FRuta, Nl + '// cambio', TEncoding.UTF8);
  Assert.IsFalse(TEvaluadorModelos.Continuar(LId, LFabrica, 20000, False, LMotivo));
  Assert.IsTrue(Pos('cambiado', LMotivo) > 0, LMotivo);
  Assert.AreEqual(1, TEvaluadorModelos.Pendientes(LId), 'rechazar no toca nada');

  // Una evaluacion sin nada pendiente tampoco se continua.
  Assert.IsTrue(TEvaluadorModelos.Iniciar(FTrabajo, FRuta, ['a'], [PromptHallazgos], LFabrica, 20000, 16384, False, LId, LMotivo),
    LMotivo);
  Assert.IsTrue(TEvaluadorModelos.Esperar(30000));
  Assert.AreEqual(0, TEvaluadorModelos.Pendientes(LId));
  Assert.IsFalse(TEvaluadorModelos.Continuar(LId, LFabrica, 20000, False, LMotivo));
  Assert.IsTrue(Pos('pendiente', LMotivo) > 0, LMotivo);
  Assert.IsFalse(TEvaluadorModelos.Continuar(LId + 100, LFabrica, 20000, False, LMotivo), 'una que no existe');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEvaluaciones);

end.
