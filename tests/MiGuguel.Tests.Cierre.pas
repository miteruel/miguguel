// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Cierre;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsParametros = class
  public
    [Test] procedure DecodificaElValorDeUnPar;
    [Test] procedure UnParametroAusenteEsVacio;
    [Test] procedure MarkdownTitulosYListas;
    [Test] procedure MarkdownEscapaYFiltraEnlaces;
    [Test] procedure MarkdownTablaYCodigo;
    [Test] procedure MarkdownConvierteElApostrofo;
  end;

  [TestFixture]
  TTestsSemantica = class
  public
    [Test] procedure ProveedorFalsoEsDeterminista;
    [Test] procedure OllamaDesactivadoLanzaError;
    [Test] procedure OllamaInaccesibleLanzaErrorControlado;
    [Test] procedure OllamaRealGeneraVectores;
    [Test] procedure PromptIncluyeFragmentosNumeradosYLaPregunta;
    [Test] procedure ChatOllamaDesactivadoLanzaError;
    [Test] procedure ChatOllamaInaccesibleLanzaErrorControlado;
    [Test] procedure ChatOllamaRealResponde;
    [Test] procedure BandejaActivaPorDefectoYSeDesactiva;
    [Test] procedure SemanticaEstaDesactivadaPorDefecto;
    [Test] procedure FusionaRankingsConRRF;
    [Test] procedure FusionSinListasEsVacia;
  end;

  [TestFixture]
  TTestsCierre = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string; AGenerarEmbeddings: Boolean = True): Integer;
    procedure Indexar(AId: Integer);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure VerTodasLasCoincidenciasDeUnArchivo;
    [Test] procedure UnaUnionDeCarpetaNoSeIndexaDosVeces;
    [Test] procedure LosEmbeddingsSeBorranConSuTrabajo;
    [Test] procedure GeneradorRellenaSoloLoQueFalta;
    [Test] procedure GeneradorSoloTocaLosFragmentosDeSuTrabajo;
    [Test] procedure BuscadorSemanticoPrimeroElMismoFragmento;
    [Test] procedure PreguntadorUsaLasFuentesYLlamaAlChat;
    [Test] procedure PreguntadorSinFuentesNoLlamaAlChat;
    [Test] procedure BusquedaVecDaElMismoResultado;
    [Test] procedure CambiarUnArchivoNoRehaceLaTablaVec;
    [Test] procedure ConDemasiadosVectoresLaTablaVecNoSeMantiene;
    [Test] procedure TrozosDelTextoLargoSeSolapan;
    [Test] procedure BuscadorSemanticoPagina;
    [Test] procedure MigracionDesdeV1AnadeLasColumnasDeEmbeddings;
    [Test] procedure LasRafagasDeEmbeddingsHacenDescansosEntreLotes;
    [Test] procedure FaseEmbeddingsSeMarcaYSeLimpiaAlTerminar;
    [Test] procedure GenerarEmbeddingsSeGuardaPorTrabajo;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  System.Classes,
  System.Diagnostics,
  Winapi.ShellAPI,
  Winapi.Windows,
  Data.DB,
  FireDAC.Stan.Param,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Fusion,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Esquema,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.Rafagas,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Falso,
  MiGuguel.Semantica.Generador,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Semantica.OllamaChat,
  MiGuguel.Semantica.Preguntas,
  MiGuguel.Semantica.Trozos,
  MiGuguel.Semantica.Vectores,
  MiGuguel.Web.Markdown,
  MiGuguel.Web.Parametros;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

/// <summary>Primer valor de una consulta de recuento.</summary>
function ContarSql(AConexion: TFDConnection; const ASql: string): Int64;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open(ASql);
    Result := LConsulta.Fields[0].AsLargeInt;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>Crea una unión de carpeta con mklink /J y espera a que aparezca.</summary>
function CrearUnion(const AEnlace, AReal: string): Boolean;
var
  LReloj: Integer;
begin
  ShellExecute(0, 'open', 'cmd.exe', PChar('/c mklink /J "' + AEnlace + '" "' + AReal + '"'), nil, SW_HIDE);
  for LReloj := 1 to 50 do
  begin
    if TDirectory.Exists(AEnlace) then
      Exit(True);
    TThread.Sleep(100);
  end;
  Result := False;
end;

{ TTestsParametros }

procedure TTestsParametros.DecodificaElValorDeUnPar;
begin
  Assert.AreEqual('a b"c', BuscarEnPares('q=a+b%22c&x=1', 'q'));
  Assert.AreEqual('1', BuscarEnPares('q=a+b%22c&x=1', 'x'));
end;

procedure TTestsParametros.UnParametroAusenteEsVacio;
begin
  Assert.AreEqual('', BuscarEnPares('q=1', 'otro'));
  Assert.AreEqual('', BuscarEnPares('', 'q'));
end;

procedure TTestsParametros.MarkdownTitulosYListas;
var
  LHtml: string;
begin
  LHtml := MarkdownAHtml('## Uso' + sLineBreak + sLineBreak + '- uno' + sLineBreak + '- dos' + sLineBreak +
    sLineBreak + 'Texto **fuerte**.');
  Assert.IsTrue(LHtml.Contains('<h2 id="uso">Uso</h2>'), 'título con ancla');
  Assert.IsTrue(LHtml.Contains('<ul><li>uno</li><li>dos</li></ul>'), 'lista de viñetas');
  Assert.IsTrue(LHtml.Contains('<p>Texto <strong>fuerte</strong>.</p>'), 'negrita dentro de párrafo');
end;

procedure TTestsParametros.MarkdownEscapaYFiltraEnlaces;
var
  LHtml: string;
begin
  LHtml := MarkdownAHtml('<script>x</script> [mal](javascript:alert(1)) [bien](https://ejemplo.com)');
  Assert.IsFalse(LHtml.Contains('<script>'), 'el HTML del texto se escapa');
  Assert.IsFalse(LHtml.Contains('javascript:'), 'una URL no permitida queda solo como texto');
  Assert.IsTrue(LHtml.Contains('<a href="https://ejemplo.com">bien</a>'), 'un enlace https se conserva');
end;

procedure TTestsParametros.MarkdownConvierteElApostrofo;
begin
  Assert.AreEqual('<p>L&#39;any de <em>l&#39;Hug</em> y <code>&#39;x&#39;</code></p>',
    MarkdownAHtml('L''any de *l''Hug* y `''x''`').Trim, 'en el texto, en la cursiva y en el código en línea');
  Assert.AreEqual('<pre><code>S := &#39;a&#39;;</code></pre>',
    MarkdownAHtml('```' + sLineBreak + 'S := ''a'';' + sLineBreak + '```'), 'en un bloque de código');
end;

procedure TTestsParametros.MarkdownTablaYCodigo;
var
  LHtml: string;
begin
  LHtml := MarkdownAHtml('| Escribes | Significa |' + sLineBreak + '|---|---|' + sLineBreak + '| `a<b` | ok |');
  Assert.IsTrue(LHtml.Contains('<table><thead><tr><th>Escribes</th><th>Significa</th></tr></thead>'), 'cabecera de tabla');
  Assert.IsTrue(LHtml.Contains('<td><code>a&lt;b</code></td>'), 'código en celda escapado');
  Assert.AreEqual('<pre><code>if a &lt; b then</code></pre>',
    MarkdownAHtml('```' + sLineBreak + 'if a < b then' + sLineBreak + '```'), 'bloque de código escapado');
end;

procedure TTestsCierre.GenerarEmbeddingsSeGuardaPorTrabajo;
var
  LActivo, LDesactivado: Integer;
  LTrabajo: TTrabajo;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'sin-emb'));
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'con-emb'));
  LDesactivado := Crear('sin-emb', TPath.Combine(FRaiz, 'sin-emb'), False);
  LActivo := Crear('con-emb', TPath.Combine(FRaiz, 'con-emb'));

  Assert.IsFalse(TRepositorioTrabajos.Obtener(FConexion, LDesactivado).GenerarEmbeddings, 'desactivado al crear');
  Assert.IsTrue(TRepositorioTrabajos.Obtener(FConexion, LActivo).GenerarEmbeddings, 'activado por defecto');

  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, LDesactivado);
  LTrabajo.GenerarEmbeddings := True;
  TRepositorioTrabajos.Actualizar(FConexion, LTrabajo);
  Assert.IsTrue(TRepositorioTrabajos.Obtener(FConexion, LDesactivado).GenerarEmbeddings, 'se puede activar al editar');
end;

procedure TTestsCierre.FaseEmbeddingsSeMarcaYSeLimpiaAlTerminar;
var
  LId: Integer;
  LTrabajo: TTrabajo;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'fase'));
  LId := Crear('fase', TPath.Combine(FRaiz, 'fase'));

  TRepositorioTrabajos.ComenzarEmbeddings(FConexion, LId);
  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, LId);
  Assert.AreEqual(FaseEmbeddings, LTrabajo.Fase);
  Assert.AreEqual(0, LTrabajo.EmbeddingsTotales);

  TRepositorioTrabajos.ActualizarEmbeddings(FConexion, LId, 2, 5);
  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, LId);
  Assert.AreEqual(2, LTrabajo.EmbeddingsProcesados);
  Assert.AreEqual(5, LTrabajo.EmbeddingsTotales);

  TRepositorioTrabajos.MarcarFin(FConexion, LId, EstadoTerminado, '');
  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, LId);
  Assert.AreEqual(FaseIndexado, LTrabajo.Fase, 'al terminar, el trabajo vuelve a la fase de indexado');
  Assert.AreEqual(EstadoTerminado, LTrabajo.Estado);
end;

procedure TTestsCierre.MigracionDesdeV1AnadeLasColumnasDeEmbeddings;
begin
  // Simula una base creada con la versión 1 del esquema y la actualiza a la actual.
  FConexion.ExecSQL('ALTER TABLE trabajos DROP COLUMN embeddings_totales');
  FConexion.ExecSQL('ALTER TABLE trabajos DROP COLUMN embeddings_procesados');
  FConexion.ExecSQL('ALTER TABLE trabajos DROP COLUMN fase');
  FConexion.ExecSQL('ALTER TABLE trabajos DROP COLUMN generar_embeddings');
  FConexion.ExecSQL('ALTER TABLE trabajos DROP COLUMN vigilar');
  FConexion.ExecSQL('ALTER TABLE trabajos DROP COLUMN visible');
  // Tabla de la v37: una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE estructuras');
  // Tabla de la v38 (con sus columnas de la v39): una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE tareas_gugu');
  // Tabla de la auditoría del MCP (v44): una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE mcp_auditoria');
  // Tablas de las evaluaciones de modelos (v43): una base v1 no las tiene.
  FConexion.ExecSQL('DROP TABLE evaluaciones_hallazgos');
  FConexion.ExecSQL('DROP TABLE evaluaciones_resultados');
  FConexion.ExecSQL('DROP TABLE evaluaciones');
  // Tablas del índice de hallazgos (v42): una base v1 no las tiene.
  FConexion.ExecSQL('DROP TABLE hallazgos_analisis');
  FConexion.ExecSQL('DROP TABLE hallazgos');
  // Tablas de GuGu-LLM (v40 y v41): una base v1 no las tiene.
  FConexion.ExecSQL('DROP TABLE gugu_auditoria');
  FConexion.ExecSQL('DROP TABLE gugu_sobres');
  FConexion.ExecSQL('DROP TABLE gugu_sesiones');
  // Tablas de la v5 (referencias y resúmenes): una base v1 no las tiene.
  FConexion.ExecSQL('DROP TABLE proyecto_miembros');
  FConexion.ExecSQL('DROP TABLE cambios');
  FConexion.ExecSQL('DROP TABLE ignorados');
  FConexion.ExecSQL('DROP TABLE notas');
  FConexion.ExecSQL('DROP TABLE dependencias');
  FConexion.ExecSQL('DROP TABLE referencias');
  FConexion.ExecSQL('DROP TABLE resumenes');
  // Índice de la v9: una base v1 no lo tiene.
  FConexion.ExecSQL('DROP INDEX ix_fragmentos_simbolo');
  // Tabla de la v11: una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE clics');
  // Tabla de la v12: una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE ramas_excluidas');
  // Tabla de la v13: una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE fotos');
  // Tablas de las versiones 22, 23 y 24: una base v1 no las tiene.
  FConexion.ExecSQL('DROP TABLE ajustes_internos');
  FConexion.ExecSQL('DROP TABLE uso_mcp');
  FConexion.ExecSQL('DROP TABLE instantaneas_rutinas');
  // Tablas de las versiones 20 y 21: una base v1 no las tiene.
  FConexion.ExecSQL('DROP TABLE cambios_historial');
  FConexion.ExecSQL('DROP TABLE decisiones');
  // Tabla de la v19: una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE trabajo_fases');
  // Tabla de la v18: una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE parejas');
  // Tabla de la v33 (suscripciones a carpetas): una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE suscripciones_carpeta');
  // Tabla de la v32 (vectores de carpetas): una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE embeddings_carpetas');
  // Tabla de la v31 (historia de ultraresúmenes): una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE resumenes_carpetas_historial');
  // Tabla de la v30 (registro de errores): una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE errores');
  // Tabla de la v35 (sesiones registradas del buzón; la columna en_respuesta_a se va con el buzón): una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE sesiones');
  // Tabla de la v34 (historial de tareas con su duración): una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE tareas_perfil');
  // Tabla de la v29 (ultraresumen por carpeta): una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE resumenes_carpetas');
  // Tablas y columna de la v28 (trabajos de parcelas): una base v1 no las tiene.
  FConexion.ExecSQL('DROP TABLE parcelas_carpetas');
  FConexion.ExecSQL('DROP TABLE parcelas_archivos');
  FConexion.ExecSQL('ALTER TABLE trabajos DROP COLUMN tipo');
  // Tablas y columnas de la v17: una base v1 no las tiene.
  FConexion.ExecSQL('DROP TABLE reclamos');
  FConexion.ExecSQL('DROP TABLE suscripciones');
  FConexion.ExecSQL('ALTER TABLE trabajos DROP COLUMN extraer_entidades');
  FConexion.ExecSQL('ALTER TABLE trabajos DROP COLUMN generar_resumenes');
  // Tabla de la v16: una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE buzon');
  // Tabla de la v15: una base v1 no la tiene.
  FConexion.ExecSQL('DROP TABLE tipos_manuales');
  // Tablas de la v14: una base v1 no las tiene. Primero las que referencian a entidades.
  FConexion.ExecSQL('DROP TABLE entidades_archivos');
  FConexion.ExecSQL('DROP TABLE entidades_relaciones');
  FConexion.ExecSQL('DROP TABLE entidades');
  // Columna de la v25: una base v1 no la tiene.
  FConexion.ExecSQL('ALTER TABLE simbolos DROP COLUMN publico');
  // Tablas de la v26: una base v1 no las tiene.
  FConexion.ExecSQL('DROP TABLE avisos_recibidos');
  FConexion.ExecSQL('DROP TABLE pruebas_fallos');
  FConexion.ExecSQL('DROP TABLE gugu_eventos');
  FConexion.ExecSQL('PRAGMA user_version = 1');

  TMigraciones.Aplicar(FConexion);

  Assert.AreEqual(Int64(VersionEsquemaActual), ContarSql(FConexion, 'PRAGMA user_version'));
  Assert.AreEqual(Int64(4), ContarSql(FConexion,
    'SELECT COUNT(*) FROM pragma_table_info(''trabajos'') WHERE name IN (''fase'', ''embeddings_totales'', ''embeddings_procesados'', ''generar_embeddings'')'));
end;

procedure TTestsCierre.GeneradorRellenaSoloLoQueFalta;
var
  LId, LFragmentos: Integer;
  LProveedor: IProveedorEmbeddings;
begin
  Escribir(TPath.Combine(FRaiz, 'gen\g.pas'), 'unit g; interface type TG = class end; implementation end.');
  LId := Crear('gen', TPath.Combine(FRaiz, 'gen'));
  Indexar(LId);
  LFragmentos := Integer(ContarSql(FConexion, 'SELECT COUNT(*) FROM fragmentos'));
  Assert.IsTrue(LFragmentos > 0, 'el analizador Pascal genera fragmentos');

  LProveedor := TProveedorEmbeddingsFalso.Create;
  Assert.AreEqual(LFragmentos, TGeneradorEmbeddings.Generar(FConexion, LProveedor, 0, nil), 'un vector por fragmento');
  Assert.AreEqual(Int64(LFragmentos), ContarSql(FConexion, 'SELECT COUNT(*) FROM embeddings'));
  Assert.AreEqual(0, TGeneradorEmbeddings.Generar(FConexion, LProveedor, 0, nil), 'segunda pasada: nada pendiente');
end;

procedure TTestsCierre.LasRafagasDeEmbeddingsHacenDescansosEntreLotes;
var
  LId, I, LFragmentos: Integer;
  LProveedor: IProveedorEmbeddings;
  LReloj: TStopwatch;
begin
  // 40 archivos: al menos 40 fragmentos, o sea más de dos lotes de 16.
  for I := 1 to 40 do
    Escribir(TPath.Combine(FRaiz, 'raf\r' + IntToStr(I) + '.pas'), 'unit r' + IntToStr(I) + '; interface implementation end.');
  LId := Crear('raf', TPath.Combine(FRaiz, 'raf'));
  Indexar(LId);
  LFragmentos := Integer(ContarSql(FConexion, 'SELECT COUNT(*) FROM fragmentos'));
  Assert.IsTrue(LFragmentos > 32, 'hay más de dos lotes');
  LProveedor := TProveedorEmbeddingsFalso.Create;

  // Ráfaga de 1 y descanso de 120 ms: entre un lote y el siguiente hay una pausa (al menos 2 pausas).
  TRafagas.Configurar(0, 0, 1, 120);
  try
    LReloj := TStopwatch.StartNew;
    Assert.AreEqual(LFragmentos, TGeneradorEmbeddings.Generar(FConexion, LProveedor, 0, nil), 'se generan todos igualmente');
    Assert.IsTrue(LReloj.ElapsedMilliseconds >= 200, 'con descansos tarda al menos 2 x 120 ms: ' + IntToStr(LReloj.ElapsedMilliseconds));
  finally
    TRafagas.Configurar(0, 0, 0, 0);
  end;
end;

procedure TTestsCierre.GeneradorSoloTocaLosFragmentosDeSuTrabajo;
var
  LIdA, LIdB: Integer;
  LFragmentosA, LFragmentosB: Int64;
  LProveedor: IProveedorEmbeddings;

  function ConVector(AId: Integer): Int64;
  begin
    Result := ContarSql(FConexion, 'SELECT COUNT(DISTINCT e.fragmento_id) FROM embeddings e JOIN fragmentos f ' +
      'ON f.id = e.fragmento_id JOIN archivos a ON a.id = f.archivo_id WHERE a.trabajo_id = ' + IntToStr(AId));
  end;

begin
  Escribir(TPath.Combine(FRaiz, 'ga\a.pas'), 'unit a; interface type TA = class end; implementation end.');
  Escribir(TPath.Combine(FRaiz, 'gb\b.pas'), 'unit b; interface type TB = class end; procedure P; implementation ' +
    'procedure P; begin end; end.');
  LIdA := Crear('ga', TPath.Combine(FRaiz, 'ga'));
  LIdB := Crear('gb', TPath.Combine(FRaiz, 'gb'));
  Indexar(LIdA);
  Indexar(LIdB);
  LFragmentosA := ContarSql(FConexion, 'SELECT COUNT(*) FROM fragmentos f JOIN archivos a ON a.id = f.archivo_id ' +
    'WHERE a.trabajo_id = ' + IntToStr(LIdA));
  LFragmentosB := ContarSql(FConexion, 'SELECT COUNT(*) FROM fragmentos f JOIN archivos a ON a.id = f.archivo_id ' +
    'WHERE a.trabajo_id = ' + IntToStr(LIdB));
  Assert.IsTrue((LFragmentosA > 0) and (LFragmentosB > 0), 'los dos trabajos tienen fragmentos');

  // La fase de embeddings de A procesaba también los fragmentos de B (y de cualquier trabajo cancelado u oculto).
  LProveedor := TProveedorEmbeddingsFalso.Create;
  TGeneradorEmbeddings.Generar(FConexion, LProveedor, LIdA, nil);
  Assert.AreEqual(LFragmentosA, ConVector(LIdA), 'todos los de A tienen vector');
  Assert.AreEqual(Int64(0), ConVector(LIdB), 'ninguno de B: no es su trabajo');

  TGeneradorEmbeddings.Generar(FConexion, LProveedor, LIdB, nil);
  Assert.AreEqual(LFragmentosB, ConVector(LIdB), 'B los genera en su propia fase');
end;

procedure TTestsCierre.BuscadorSemanticoPrimeroElMismoFragmento;
var
  LId, LFragmentoId: Integer;
  LProveedor: IProveedorEmbeddings;
  LBuscador: IBuscadorSemantico;
  LResultados: TArray<TResultadoSemantico>;
  LConsulta: TFDQuery;
  LTexto: string;
  LAmbito: TAmbitoBusqueda;
  LTotal: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'bus\b.pas'), 'unit b; interface type TB = class end; implementation end.');
  LId := Crear('bus', TPath.Combine(FRaiz, 'bus'));
  Indexar(LId);
  LProveedor := TProveedorEmbeddingsFalso.Create;
  TGeneradorEmbeddings.Generar(FConexion, LProveedor, 0, nil);

  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT id, texto FROM fragmentos ORDER BY id LIMIT 1');
    LFragmentoId := LConsulta.Fields[0].AsInteger;
    LTexto := LConsulta.Fields[1].AsString;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;

  LBuscador := TBuscadorSemantico.Create(LProveedor);
  LAmbito := Default(TAmbitoBusqueda);
  LResultados := LBuscador.Buscar(LTexto, LAmbito, 0, 5, LTotal);
  Assert.IsTrue(Length(LResultados) > 0, 'hay resultados');
  Assert.AreEqual(LFragmentoId, LResultados[0].FragmentoId, 'el mismo texto queda el primero');
  Assert.IsTrue(LResultados[0].Similitud > 0.999, 'coseno ~1 para el mismo texto');
  Assert.IsTrue(LTotal >= Integer(Length(LResultados)), 'el total cuenta todos los fragmentos');
end;

procedure TTestsCierre.PreguntadorUsaLasFuentesYLlamaAlChat;
var
  LId: Integer;
  LProveedor: IProveedorEmbeddings;
  LChatFalso: TProveedorChatFalso;
  LChat: IProveedorChat;
  LAmbito: TAmbitoBusqueda;
  LRespuesta: TRespuestaPregunta;
  LConsulta: TFDQuery;
  LTexto: string;
begin
  Escribir(TPath.Combine(FRaiz, 'preg\p.pas'), 'unit p; interface type TP = class end; implementation end.');
  LId := Crear('preg', TPath.Combine(FRaiz, 'preg'));
  Indexar(LId);
  LProveedor := TProveedorEmbeddingsFalso.Create;
  TGeneradorEmbeddings.Generar(FConexion, LProveedor, 0, nil);

  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT texto FROM fragmentos ORDER BY id LIMIT 1');
    LTexto := LConsulta.Fields[0].AsString;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;

  LChatFalso := TProveedorChatFalso.Create;
  LChat := LChatFalso;
  LAmbito := Default(TAmbitoBusqueda);
  LRespuesta := TPreguntador.Preguntar(TBuscadorSemantico.Create(LProveedor), LChat, LTexto, LAmbito);

  Assert.IsTrue(Length(LRespuesta.Fuentes) > 0, 'hay fuentes');
  Assert.AreEqual('Respuesta de prueba [1].', LRespuesta.Texto, 'la respuesta es la del modelo');
  Assert.AreEqual(1, LChatFalso.Llamadas, 'se consulta al modelo una sola vez');
  Assert.IsTrue(LChatFalso.UltimoUsuario.Contains('Pregunta: ' + LTexto), 'la pregunta va en el prompt');
  Assert.IsTrue(LChatFalso.UltimoUsuario.Contains('[1]'), 'las fuentes van numeradas en el prompt');
end;

procedure TTestsCierre.PreguntadorSinFuentesNoLlamaAlChat;
var
  LProveedor: IProveedorEmbeddings;
  LChatFalso: TProveedorChatFalso;
  LChat: IProveedorChat;
  LAmbito: TAmbitoBusqueda;
  LRespuesta: TRespuestaPregunta;
begin
  // Sin ningún vector guardado, no hay con qué responder: no se llama al modelo.
  LProveedor := TProveedorEmbeddingsFalso.Create;
  LChatFalso := TProveedorChatFalso.Create;
  LChat := LChatFalso;
  LAmbito := Default(TAmbitoBusqueda);
  LRespuesta := TPreguntador.Preguntar(TBuscadorSemantico.Create(LProveedor), LChat, 'cualquier cosa', LAmbito);

  Assert.AreEqual(0, Integer(Length(LRespuesta.Fuentes)), 'sin fuentes');
  Assert.AreEqual('', LRespuesta.Texto, 'sin respuesta');
  Assert.AreEqual(0, LChatFalso.Llamadas, 'el modelo no se consulta');
end;

procedure TTestsCierre.BusquedaVecDaElMismoResultado;
var
  LId, LFragmentoId: Integer;
  LProveedor: IProveedorEmbeddings;
  LBuscador: IBuscadorSemantico;
  LAmbito: TAmbitoBusqueda;
  LResultados: TArray<TResultadoSemantico>;
  LConsulta: TFDQuery;
  LTexto: string;
  LTotal: Integer;
begin
  // Este test necesita vec0.dll junto al ejecutable de tests: si falta, falla con un mensaje claro en vez de pasar en silencio.
  Assert.IsTrue(TFabricaConexiones.VecDisponible, 'vec0.dll no se ha cargado: ponla junto al ejecutable de tests');

  Escribir(TPath.Combine(FRaiz, 'vec\v.pas'), 'unit v; interface type TV = class end; implementation end.');
  LId := Crear('vec', TPath.Combine(FRaiz, 'vec'));
  Indexar(LId);
  LProveedor := TProveedorEmbeddingsFalso.Create;
  TGeneradorEmbeddings.Generar(FConexion, LProveedor, 0, nil);

  Assert.IsTrue(TVectoresVec.Existe(FConexion, LProveedor.NombreModelo, LProveedor.Dimension), 'la tabla vec0 se crea');
  Assert.AreEqual(ContarSql(FConexion, 'SELECT COUNT(*) FROM embeddings'),
    ContarSql(FConexion, 'SELECT COUNT(*) FROM ' + TVectoresVec.NombreTabla(LProveedor.NombreModelo, LProveedor.Dimension)),
    'una fila en vec0 por vector');

  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT id, texto FROM fragmentos ORDER BY id LIMIT 1');
    LFragmentoId := LConsulta.Fields[0].AsInteger;
    LTexto := LConsulta.Fields[1].AsString;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;

  LBuscador := TBuscadorSemantico.Create(LProveedor);
  LAmbito := Default(TAmbitoBusqueda);
  LResultados := LBuscador.Buscar(LTexto, LAmbito, 0, 5, LTotal);
  Assert.IsTrue(Length(LResultados) > 0, 'vec0 devuelve resultados');
  Assert.AreEqual(LFragmentoId, LResultados[0].FragmentoId, 'el mismo texto queda el primero también con vec0');
  Assert.IsTrue(LResultados[0].Similitud > 0.999, 'distancia coseno ~0 para el mismo texto');
end;

/// <summary>Filas que sobran o faltan en la tabla vec0 respecto a embeddings.</summary>
function DiferenciasVec(AConexion: TFDConnection; const ATabla: string): Integer;
begin
  Result := Integer(ContarSql(AConexion, 'SELECT (SELECT COUNT(*) FROM ' + ATabla + ' WHERE rowid NOT IN (SELECT rowid FROM embeddings)) + ' +
    '(SELECT COUNT(*) FROM embeddings WHERE rowid NOT IN (SELECT rowid FROM ' + ATabla + '))'));
end;

procedure TTestsCierre.CambiarUnArchivoNoRehaceLaTablaVec;
var
  LId: Integer;
  LProveedor: IProveedorEmbeddings;
  LTabla: string;
  LMarca: Int64;
begin
  Assert.IsTrue(TFabricaConexiones.VecDisponible, 'vec0.dll no se ha cargado');
  Escribir(TPath.Combine(FRaiz, 'vec\a.pas'), 'unit a; interface type TA = class end; implementation end.');
  Escribir(TPath.Combine(FRaiz, 'vec\b.pas'), 'unit b; interface type TB = class end; implementation end.');
  LId := Crear('vec', TPath.Combine(FRaiz, 'vec'));
  Indexar(LId);
  LProveedor := TProveedorEmbeddingsFalso.Create;
  TGeneradorEmbeddings.Generar(FConexion, LProveedor, 0, nil);
  LTabla := TVectoresVec.NombreTabla(LProveedor.NombreModelo, LProveedor.Dimension);

  // El vector de a.pas se cambia a mano solo en vec0: si la tabla se rehiciera entera, volvería el de embeddings.
  LMarca := FConexion.ExecSQLScalar('SELECT MIN(e.rowid) FROM embeddings e JOIN fragmentos f ON f.id = e.fragmento_id ' +
    'JOIN archivos a ON a.id = f.archivo_id WHERE a.nombre = ''a.pas''');
  FConexion.ExecSQL('DELETE FROM ' + LTabla + ' WHERE rowid = ?', [LMarca]);
  FConexion.ExecSQL('INSERT INTO ' + LTabla + ' (rowid, embedding) SELECT ?, vector FROM embeddings WHERE rowid <> ? ' +
    'AND vector <> (SELECT vector FROM embeddings WHERE rowid = ?) LIMIT 1', [LMarca, LMarca, LMarca]);

  Escribir(TPath.Combine(FRaiz, 'vec\b.pas'), 'unit b; interface type TB = class X: Integer; end; TC = class end; implementation end.');
  Indexar(LId);
  Assert.IsTrue(DiferenciasVec(FConexion, LTabla) > 0, 'al reindexar, los vectores viejos de b.pas sobran en vec0');
  Assert.IsTrue(TGeneradorEmbeddings.Generar(FConexion, LProveedor, 0, nil) > 0);
  Assert.AreEqual(0, DiferenciasVec(FConexion, LTabla), 'las mismas filas que embeddings');
  Assert.AreEqual<Int64>(1, ContarSql(FConexion, 'SELECT COUNT(*) FROM ' + LTabla + ' v JOIN embeddings e ON e.rowid = v.rowid ' +
    'WHERE v.embedding <> e.vector'), 'solo sigue distinta la fila marcada: no se ha rehecho');

  // Una fila que falta se repone con su vector.
  FConexion.ExecSQL('DELETE FROM ' + LTabla + ' WHERE rowid = ?', [LMarca]);
  Assert.IsTrue(TVectoresVec.Sincronizar(FConexion, LProveedor.NombreModelo, LProveedor.Dimension));
  Assert.AreEqual(0, DiferenciasVec(FConexion, LTabla), 'vuelve la que faltaba');
  Assert.AreEqual<Int64>(0, ContarSql(FConexion, 'SELECT COUNT(*) FROM ' + LTabla + ' v JOIN embeddings e ON e.rowid = v.rowid ' +
    'WHERE v.embedding <> e.vector'), 'con el vector bueno');
end;

procedure TTestsCierre.ConDemasiadosVectoresLaTablaVecNoSeMantiene;
var
  LId, LVectores, I: Integer;
  LProveedor: IProveedorEmbeddings;
  LAmbito: TAmbitoBusqueda;
  LConTabla, LSinTabla: TArray<TResultadoSemantico>;
  LTabla: string;
  LTotal, LTotalSin: Integer;
begin
  Assert.IsTrue(TFabricaConexiones.VecDisponible, 'vec0.dll no se ha cargado');
  for I := 1 to 6 do
    Escribir(TPath.Combine(FRaiz, Format('vec\u%d.pas', [I])),
      Format('unit u%d; interface type TClase%d = class end; implementation end.', [I, I]));
  LId := Crear('vec', TPath.Combine(FRaiz, 'vec'));
  Indexar(LId);
  LProveedor := TProveedorEmbeddingsFalso.Create;
  TGeneradorEmbeddings.Generar(FConexion, LProveedor, 0, nil);
  LTabla := TVectoresVec.NombreTabla(LProveedor.NombreModelo, LProveedor.Dimension);
  LVectores := Integer(ContarSql(FConexion, 'SELECT COUNT(*) FROM embeddings'));
  LAmbito := Default(TAmbitoBusqueda);
  LConTabla := TBuscadorSemantico.Create(LProveedor).Buscar('TClase3', LAmbito, 0, 50, LTotal);
  try
    // No caben por uno: la tabla, pequeña, se borra, y la búsqueda da lo mismo sin ella.
    TVectoresVec.MaxFilas := LVectores - 1;
    LSinTabla := TBuscadorSemantico.Create(LProveedor).Buscar('TClase3', LAmbito, 0, 50, LTotalSin);
    Assert.IsFalse(TVectoresVec.Existe(FConexion, LProveedor.NombreModelo, LProveedor.Dimension), 'no se mantiene');
    Assert.AreEqual(LTotal, LTotalSin, 'los mismos resultados sin la tabla');
    for I := 0 to Integer(High(LConTabla)) do
      Assert.IsTrue(Abs(LConTabla[I].Similitud - LSinTabla[I].Similitud) < 0.0001, 'y con el mismo parecido');

    // Vuelven a caber justos: se crea y se llena.
    TVectoresVec.MaxFilas := LVectores;
    Assert.IsTrue(TVectoresVec.Sincronizar(FConexion, LProveedor.NombreModelo, LProveedor.Dimension));
    Assert.AreEqual(0, DiferenciasVec(FConexion, LTabla), 'la tabla vuelve completa');

    // Una grande que ya no se usa se deja como está: borrarla retendría la base.
    TVectoresVec.MaxFilas := 1;
    Assert.IsFalse(TVectoresVec.Sincronizar(FConexion, LProveedor.NombreModelo, LProveedor.Dimension));
    Assert.AreEqual<Int64>(LVectores, ContarSql(FConexion, 'SELECT COUNT(*) FROM ' + LTabla), 'la grande no se toca');

    // Abandonada con filas de más (rowid reutilizados), al volver a caber se rehace y no se fía de ninguna.
    FConexion.ExecSQL('DELETE FROM embeddings WHERE rowid NOT IN (SELECT MIN(rowid) FROM embeddings)');
    FConexion.ExecSQL('UPDATE embeddings SET vector = (SELECT embedding FROM ' + LTabla + ' ORDER BY rowid DESC LIMIT 1)');
    Assert.IsTrue(TVectoresVec.Sincronizar(FConexion, LProveedor.NombreModelo, LProveedor.Dimension));
    Assert.AreEqual<Int64>(1, ContarSql(FConexion, 'SELECT COUNT(*) FROM ' + LTabla + ' v JOIN embeddings e ON e.rowid = v.rowid ' +
      'WHERE v.embedding = e.vector'), 'con el vector de ahora');
    Assert.AreEqual(0, DiferenciasVec(FConexion, LTabla), 'y ninguna fila vieja');
  finally
    TVectoresVec.MaxFilas := TVectoresVec.MaxVecinos;
  end;
end;

procedure TTestsCierre.TrozosDelTextoLargoSeSolapan;
var
  LTexto: string;
  LTrozos: TArray<string>;
begin
  LTrozos := TrozosDeTexto('corto');
  Assert.AreEqual(1, Integer(Length(LTrozos)), 'un texto corto es un único trozo');
  Assert.AreEqual('corto', LTrozos[0]);

  LTexto := StringOfChar('a', TamanoTrozo * 2);
  LTrozos := TrozosDeTexto(LTexto);
  Assert.IsTrue(Length(LTrozos) >= 2, 'un texto de dos trozos se divide');
  Assert.AreEqual(TamanoTrozo, Integer(Length(LTrozos[0])), 'el primer trozo ocupa TamanoTrozo');
  // Cada trozo nuevo empieza TamanoTrozo - SolapeTrozo más adelante; el último llega hasta el final.
  Assert.AreEqual(Integer(Length(LTexto)) - (Integer(Length(LTrozos)) - 1) * (TamanoTrozo - SolapeTrozo),
    Integer(Length(LTrozos[High(LTrozos)])), 'el último trozo termina al final del texto');
end;

procedure TTestsCierre.BuscadorSemanticoPagina;
var
  LId: Integer;
  LProveedor: IProveedorEmbeddings;
  LBuscador: IBuscadorSemantico;
  LAmbito: TAmbitoBusqueda;
  LPagina: TArray<TResultadoSemantico>;
  LTotal: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'pag\p.pas'), 'unit p; interface type TP = class end; implementation end.');
  LId := Crear('pag', TPath.Combine(FRaiz, 'pag'));
  Indexar(LId);
  LProveedor := TProveedorEmbeddingsFalso.Create;
  TGeneradorEmbeddings.Generar(FConexion, LProveedor, 0, nil);

  LBuscador := TBuscadorSemantico.Create(LProveedor);
  LAmbito := Default(TAmbitoBusqueda);
  LPagina := LBuscador.Buscar('clase', LAmbito, 0, 1, LTotal);
  Assert.AreEqual(1, Integer(Length(LPagina)), 'una página de un resultado');
  Assert.IsTrue(LTotal >= 1, 'el total no depende de la página');

  LPagina := LBuscador.Buscar('clase', LAmbito, LTotal + 10, 1, LTotal);
  Assert.AreEqual(0, Integer(Length(LPagina)), 'una página más allá del total sale vacía');
end;

{ TTestsSemantica }

procedure TTestsSemantica.FusionaRankingsConRRF;
var
  LA, LB, LFusion: TArray<Integer>;
begin
  LA := [1, 2, 3];
  LB := [3, 1];
  // Con K=60: el 1 suma 1/61 + 1/62 y el 3 suma 1/63 + 1/61, así que el 1 va primero, luego el 3 y luego el 2.
  LFusion := FusionarRankings([LA, LB]);
  Assert.AreEqual(3, Integer(Length(LFusion)));
  Assert.AreEqual(1, LFusion[0]);
  Assert.AreEqual(3, LFusion[1]);
  Assert.AreEqual(2, LFusion[2]);
end;

procedure TTestsSemantica.FusionSinListasEsVacia;
var
  LVacia, LFusion: TArray<Integer>;
begin
  LVacia := nil;
  LFusion := FusionarRankings([LVacia, LVacia]);
  Assert.AreEqual(0, Integer(Length(LFusion)));
end;

procedure TTestsSemantica.ProveedorFalsoEsDeterminista;
var
  LProveedor: IProveedorEmbeddings;
  LVectores: TArray<TArray<Single>>;
  I: Integer;
begin
  LProveedor := TProveedorEmbeddingsFalso.Create;
  LVectores := LProveedor.GenerarEmbeddings(['cliente', 'cliente', 'pedido']);
  Assert.AreEqual(3, Integer(Length(LVectores)));
  Assert.AreEqual(LProveedor.Dimension, Integer(Length(LVectores[0])));
  for I := 0 to LProveedor.Dimension - 1 do
    Assert.AreEqual(LVectores[0][I], LVectores[1][I], 'mismo texto, mismo vector');
  Assert.IsFalse(LVectores[0][0] = LVectores[2][0], 'textos distintos, vectores distintos');
end;

procedure TTestsSemantica.OllamaDesactivadoLanzaError;
var
  LOllama: IProveedorEmbeddings;
  LLanzado: Boolean;
begin
  LOllama := TProveedorOllama.Create('http://localhost:11434', 'nomic-embed-text', False);
  LLanzado := False;
  try
    LOllama.GenerarEmbeddings(['x']);
  except
    on EProveedorDesactivado do
      LLanzado := True;
  end;
  Assert.IsTrue(LLanzado, 'desactivado: no debe intentar nada');
end;

procedure TTestsSemantica.OllamaInaccesibleLanzaErrorControlado;
var
  LOllama: IProveedorEmbeddings;
  LLanzado: Boolean;
begin
  // Puerto 1 en loopback: nada escucha ahí, así que la conexión se rechaza al instante.
  LOllama := TProveedorOllama.Create('http://127.0.0.1:1', 'nomic-embed-text', True);
  LLanzado := False;
  try
    LOllama.GenerarEmbeddings(['x']);
  except
    on EProveedorOllama do
      LLanzado := True;
  end;
  Assert.IsTrue(LLanzado, 'Ollama no accesible: error controlado, nunca una excepción sin tipo');
  Assert.AreEqual(0, LOllama.Dimension, 'sin respuesta, la dimensión sigue sin conocerse');
end;

procedure TTestsSemantica.OllamaRealGeneraVectores;
var
  LOllama: IProveedorEmbeddings;
  LVectores: TArray<TArray<Single>>;
begin
  // Solo se ejecuta contra un Ollama vivo con nomic-embed-text; si no responde, el test se omite.
  LOllama := TProveedorOllama.Create('http://127.0.0.1:11434', 'nomic-embed-text', True);
  try
    LVectores := LOllama.GenerarEmbeddings(['procedimiento de prueba', 'TCliente = class']);
  except
    on EProveedorOllama do
      Exit;
  end;
  Assert.AreEqual(2, Integer(Length(LVectores)), 'un vector por texto');
  Assert.AreEqual(768, LOllama.Dimension, 'nomic-embed-text devuelve 768 dimensiones');
  Assert.AreEqual(LOllama.Dimension, Integer(Length(LVectores[0])));
end;

procedure TTestsSemantica.PromptIncluyeFragmentosNumeradosYLaPregunta;
var
  LFuentes: TArray<TResultadoSemantico>;
  LPrompt: string;
begin
  SetLength(LFuentes, 2);
  LFuentes[0].Ruta := 'C:\proyectos\uFactura.pas';
  LFuentes[0].Simbolo := 'TFactura.Total';
  LFuentes[0].LineaInicio := 10;
  LFuentes[0].LineaFin := 14;
  LFuentes[0].Texto := 'begin Result := 1; end;';
  LFuentes[1].Ruta := 'C:\proyectos\uCliente.pas';
  LFuentes[1].LineaInicio := 3;
  LFuentes[1].LineaFin := 5;
  LFuentes[1].Texto := 'procedure Guardar;';

  LPrompt := TPreguntador.ConstruirPrompt('¿Cómo se calcula el total?', LFuentes);

  Assert.IsTrue(LPrompt.Contains('[1] uFactura.pas · rutina TFactura.Total · líneas 10-14'), 'primera fuente con su rutina');
  Assert.IsTrue(LPrompt.Contains('[2] uCliente.pas · líneas 3-5'), 'segunda fuente, sin rutina');
  Assert.IsFalse(LPrompt.Contains('[2] uCliente.pas · rutina'), 'sin rutina no se escribe «rutina»');
  Assert.IsTrue(LPrompt.Contains('begin Result := 1; end;'), 'el texto del fragmento va en el prompt');
  Assert.IsTrue(LPrompt.Contains('Pregunta: ¿Cómo se calcula el total?'), 'la pregunta va al final');
  Assert.IsTrue(TPreguntador.PromptSistema.Contains('SOLO'), 'las instrucciones piden usar solo los fragmentos');
end;

procedure TTestsSemantica.ChatOllamaDesactivadoLanzaError;
var
  LChat: IProveedorChat;
  LLanzado: Boolean;
begin
  LChat := TProveedorOllamaChat.Create('http://127.0.0.1:11434', 'llama3.2', False);
  LLanzado := False;
  try
    LChat.Responder('sistema', 'pregunta');
  except
    on EProveedorDesactivado do
      LLanzado := True;
  end;
  Assert.IsTrue(LLanzado, 'desactivado: no debe intentar nada');
end;

procedure TTestsSemantica.ChatOllamaInaccesibleLanzaErrorControlado;
var
  LChat: IProveedorChat;
  LLanzado: Boolean;
begin
  // Puerto 1 en loopback: nada escucha ahí, así que la conexión se rechaza al instante.
  LChat := TProveedorOllamaChat.Create('http://127.0.0.1:1', 'llama3.2', True);
  LLanzado := False;
  try
    LChat.Responder('sistema', 'pregunta');
  except
    on EProveedorOllama do
      LLanzado := True;
  end;
  Assert.IsTrue(LLanzado, 'Ollama no accesible: error controlado, nunca una excepción sin tipo');
end;

procedure TTestsSemantica.ChatOllamaRealResponde;
var
  LChat: IProveedorChat;
  LRespuesta: string;
begin
  // Solo con un Ollama vivo que tenga el modelo de chat; si no responde o falta el modelo, el test se omite.
  LChat := TProveedorOllamaChat.Create('http://127.0.0.1:11434', 'llama3.2', True);
  try
    LRespuesta := LChat.Responder('Eres un asistente muy breve.', 'Responde solo con la palabra OK.');
  except
    on EProveedorOllama do
      Exit;
  end;
  Assert.IsTrue(Trim(LRespuesta) <> '', 'el modelo devuelve algún texto');
end;

procedure TTestsSemantica.BandejaActivaPorDefectoYSeDesactiva;
var
  LCarpeta, LIni: string;
  LConfig: TConfiguracion;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-ban-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(LCarpeta);
  try
    LIni := TPath.Combine(LCarpeta, TConfiguracion.NombreArchivoIni);
    // Sin .ini, se crea con los valores por defecto: la bandeja está activa.
    LConfig := TConfiguracion.Create(LIni);
    try
      Assert.IsTrue(LConfig.Bandeja, 'por defecto, la bandeja está activa');
    finally
      LConfig.Free;
    end;

    TFile.WriteAllText(LIni, '[General]' + sLineBreak + 'Bandeja=0' + sLineBreak, TEncoding.UTF8);
    LConfig := TConfiguracion.Create(LIni);
    try
      Assert.IsFalse(LConfig.Bandeja, 'Bandeja=0 vuelve al modo consola');
    finally
      LConfig.Free;
    end;
  finally
    TDirectory.Delete(LCarpeta, True);
  end;
end;

procedure TTestsSemantica.SemanticaEstaDesactivadaPorDefecto;
var
  LCarpeta, LIni: string;
  LConfig: TConfiguracion;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-sem-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(LCarpeta);
  LIni := TPath.Combine(LCarpeta, TConfiguracion.NombreArchivoIni);
  LConfig := TConfiguracion.Create(LIni);
  try
    Assert.IsFalse(LConfig.SemanticaActiva);
    Assert.AreEqual('http://localhost:11434', LConfig.OllamaUrl);
    Assert.AreEqual('nomic-embed-text', LConfig.OllamaModelo);
  finally
    LConfig.Free;
    TDirectory.Delete(LCarpeta, True);
  end;
end;

{ TTestsCierre }

procedure TTestsCierre.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-cierre-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsCierre.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsCierre.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsCierre.Crear(const ANombre, ARuta: string; AGenerarEmbeddings: Boolean): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte, AGenerarEmbeddings);
end;

procedure TTestsCierre.Indexar(AId: Integer);
var
  LMotor: TMotorIndexador;
begin
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, AId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsCierre.VerTodasLasCoincidenciasDeUnArchivo;
var
  LRaiz: string;
  LContenido: TStringBuilder;
  LTotal, I: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
  LConsulta: TConsulta;
begin
  LRaiz := TPath.Combine(FRaiz, 'ver');
  LContenido := TStringBuilder.Create;
  try
    for I := 1 to 8 do
      LContenido.AppendLine('linea ' + IntToStr(I) + ' con cliente');
    Escribir(TPath.Combine(LRaiz, 'muchas.txt.pas'), LContenido.ToString);
  finally
    LContenido.Free;
  end;
  Indexar(Crear('ver', LRaiz));

  LConsulta := TParserConsulta.Analizar('cliente');
  LArchivos := TBuscador.Contenido(LConsulta, 1, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual(8, LArchivos[0].TotalLineas, 'el total cuenta todas las coincidencias');
  Assert.AreEqual(5, Integer(Length(LArchivos[0].Lineas)), 'por defecto solo se muestran 5');

  LArchivos := TBuscador.Contenido(LConsulta, 1, LTotal, LArchivos[0].Id);
  Assert.AreEqual(8, Integer(Length(LArchivos[0].Lineas)), 'con ver= se muestran todas');
end;

procedure TTestsCierre.UnaUnionDeCarpetaNoSeIndexaDosVeces;
var
  LReal, LEnlace: string;
  LId: Integer;
begin
  LReal := TPath.Combine(FRaiz, 'union\real');
  Escribir(TPath.Combine(LReal, 'a.pas'), 'unit a; interface implementation end.');
  LEnlace := TPath.Combine(TPath.Combine(FRaiz, 'union'), 'enlace');
  // Unión de carpeta (junction): apunta a la carpeta real y no debe seguirse.
  TDirectory.CreateDirectory(LEnlace);
  TDirectory.Delete(LEnlace, False);
  Assert.IsTrue(CrearUnion(LEnlace, LReal), 'mklink /J debe crear la unión');

  LId := Crear('union', TPath.Combine(FRaiz, 'union'));
  Indexar(LId);
  Assert.AreEqual(Int64(1), ContarSql(FConexion, 'SELECT COUNT(*) FROM archivos'),
    'el archivo aparece una sola vez');
  // El recuento previo tampoco la sigue: antes el total contaba también lo de dentro de la unión y salía 1/2.
  Assert.AreEqual(Int64(1), ContarSql(FConexion, 'SELECT archivos_totales FROM trabajos WHERE id = ' + IntToStr(LId)),
    'el total no cuenta lo que hay tras la unión');
  Assert.AreEqual(Int64(1), ContarSql(FConexion, 'SELECT archivos_procesados FROM trabajos WHERE id = ' + IntToStr(LId)));
end;

procedure TTestsCierre.LosEmbeddingsSeBorranConSuTrabajo;
var
  LId, LFragmentos, LEmbeddings: Integer;
  LProveedor: IProveedorEmbeddings;
  LVectores: TArray<TArray<Single>>;
  LConsulta: TFDQuery;
  LComando: TFDCommand;
  LBytes: TBytes;
  LFragmentoId: Integer;
  LTextos: TArray<string>;
begin
  Escribir(TPath.Combine(FRaiz, 'sem\s.pas'), 'unit s; interface type TA = class end; implementation end.');
  LId := Crear('sem', TPath.Combine(FRaiz, 'sem'));
  Indexar(LId);

  // Relleno de embeddings con el proveedor falso: así se prueba la tabla sin Ollama.
  LProveedor := TProveedorEmbeddingsFalso.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT id, texto FROM fragmentos');
    while not LConsulta.Eof do
    begin
      LFragmentoId := LConsulta.Fields[0].AsInteger;
      SetLength(LTextos, 1);
      LTextos[0] := LConsulta.Fields[1].AsString;
      LVectores := LProveedor.GenerarEmbeddings(LTextos);
      SetLength(LBytes, Length(LVectores[0]) * SizeOf(Single));
      Move(LVectores[0][0], LBytes[0], Length(LBytes));
      LComando := TFDCommand.Create(nil);
      try
        LComando.Connection := FConexion;
        LComando.CommandText.Text :=
          'INSERT INTO embeddings (fragmento_id, modelo, dimension, vector, fecha) VALUES (:f, :m, :d, :v, :t)';
        LComando.ParamByName('f').AsInteger := LFragmentoId;
        LComando.ParamByName('m').AsString := LProveedor.NombreModelo;
        LComando.ParamByName('d').AsInteger := LProveedor.Dimension;
        LComando.ParamByName('v').DataType := ftBlob;
        LComando.ParamByName('v').Value := LBytes;
        LComando.ParamByName('t').AsString := '2026-10-20';
        LComando.Execute;
      finally
        LComando.Free;
      end;
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;

  LFragmentos := Integer(ContarSql(FConexion, 'SELECT COUNT(*) FROM fragmentos'));
  LEmbeddings := Integer(ContarSql(FConexion, 'SELECT COUNT(*) FROM embeddings'));
  Assert.IsTrue(LFragmentos > 0, 'el indexador genera fragmentos por función');
  Assert.AreEqual(LFragmentos, LEmbeddings, 'un embedding por fragmento');

  TRepositorioTrabajos.Eliminar(FConexion, LId);

  Assert.AreEqual(Int64(0), ContarSql(FConexion, 'SELECT COUNT(*) FROM embeddings'),
    'al borrar el trabajo también se borran sus embeddings');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsParametros);
  TDUnitX.RegisterTestFixture(TTestsSemantica);
  TDUnitX.RegisterTestFixture(TTestsCierre);

end.
