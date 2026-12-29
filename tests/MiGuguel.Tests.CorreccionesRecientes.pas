// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CorreccionesRecientes;

// Regresiones de cuatro fallos de la auditoría del 2026-11-03: el log de TuGuguel mientras el compilador lo escribe (F1),
// el uso de herramientas que contaba nombres inexistentes (F2), el aviso de aridad con valores por defecto (F3).
// F4 (MakerAI con el driver de ollama ignora MakerAiUrl) no se prueba aquí: el ajuste depende del orden de asignación
// dentro del driver de MakerAI y se comprueba en vivo con MakerAiUrl puesta en MiGuguel.ini.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsAridadDefectos = class
  public
    [Test] procedure ValoresPorDefectoCuentanComoOpcionales;
    [Test] procedure SinValoresPorDefectoSonTodosObligatorios;
  end;

  [TestFixture]
  TTestsTuGuguelEnUso = class
  strict private
    FCarpeta, FCarpetaAnterior: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ConElEstadoBloqueadoNoRevientaYAvisa;
  end;

  [TestFixture]
  TTestsFiltroDeCliente = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure FiltraPorElUserAgentAunqueLaAuditoriaAntepongaLaIp;
  end;

  [TestFixture]
  TTestsUsoDeNombresDesconocidos = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure UnNombreInventadoNoEntraEnElUso;
    [Test] procedure UnaHerramientaRealSiEntraEnElUso;
    [Test] procedure LoQuePideLaWebSeCuentaAparte;
    [Test] procedure LaPaginaDeHerramientasQuedaAuditadaComoWeb;
    [Test] procedure LasSeccionesYA2AQuedanEnLaAuditoria;
    [Test] procedure LaAuditoriaSeFiltraPorOrigenYElUsoSoloCuentaAgentes;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Aridad,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.AuditoriaMcp,
  MiGuguel.Datos.UsoMcp,
  MiGuguel.Nucleo.TuGuguel,
  MiGuguel.Web.Controladores.Paneles,
  MiGuguel.Web.Mcp;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsAridadDefectos.ValoresPorDefectoCuentanComoOpcionales;
var
  LFirma: string;
begin
  // Como en CrearProveedorMakerAi de la interfaz: el último parámetro tiene valor por defecto.
  LFirma := 'function CrearProveedor(const A, B: string; C: Boolean; D: Integer = 0): IProveedor';
  Assert.AreEqual(4, TAridad.NumeroParametros(LFirma));
  Assert.AreEqual(3, TAridad.NumeroParametrosObligatorios(LFirma));
end;

procedure TTestsAridadDefectos.SinValoresPorDefectoSonTodosObligatorios;
var
  LFirma: string;
begin
  LFirma := 'function CrearProveedor(const A, B: string; C: Boolean; D: Integer): IProveedor';
  Assert.AreEqual(4, TAridad.NumeroParametros(LFirma));
  Assert.AreEqual(4, TAridad.NumeroParametrosObligatorios(LFirma));
end;

procedure TTestsTuGuguelEnUso.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-tuguguel-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'proy\salida'));
  FCarpetaAnterior := TTuGuguel.Carpeta;
  TTuGuguel.FijarCarpeta(FCarpeta);
end;

procedure TTestsTuGuguelEnUso.Limpiar;
begin
  TTuGuguel.FijarCarpeta(FCarpetaAnterior);
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsTuGuguelEnUso.ConElEstadoBloqueadoNoRevientaYAvisa;
var
  LBloqueo: TFileStream;
  LResultado: string;
begin
  // Un proceso que escribe el estado lo tiene abierto sin compartir: leerlo no debe lanzar una excepción.
  LBloqueo := TFileStream.Create(TPath.Combine(FCarpeta, 'proy\salida\estado.txt'), fmCreate or fmShareExclusive);
  try
    LResultado := TTuGuguel.Resultado('proy');
  finally
    LBloqueo.Free;
  end;
  Assert.IsTrue(Pos('en uso', LResultado) > 0, LResultado);
end;

procedure TTestsUsoDeNombresDesconocidos.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-uso-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

procedure TTestsUsoDeNombresDesconocidos.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

/// <summary>Cuántas veces consta una herramienta en el uso; 0 si no consta.</summary>
function UsosDe(const ANombre: string): Integer;
var
  LUso: TUsoHerramienta;
begin
  Result := 0;
  for LUso in TUsoMcp.Listar do
    if LUso.Nombre = ANombre then
      Exit(LUso.Llamadas);
end;

procedure TTestsUsoDeNombresDesconocidos.UnNombreInventadoNoEntraEnElUso;
var
  LEstado: Integer;
begin
  TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"nada_asi","arguments":{}}}', LEstado);
  Assert.AreEqual(0, UsosDe('nada_asi'), 'Un nombre que no es herramienta no debe contarse');
end;

procedure TTestsUsoDeNombresDesconocidos.UnaHerramientaRealSiEntraEnElUso;
var
  LEstado: Integer;
begin
  TServidorMcp.Procesar('{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"catalogo","arguments":{}}}', LEstado);
  Assert.IsTrue(UsosDe('catalogo') >= 1, 'Una herramienta real sí debe contarse');
end;

procedure TTestsUsoDeNombresDesconocidos.LaPaginaDeHerramientasQuedaAuditadaComoWeb;
var
  LEstado: Integer;
  LEventos: TArray<TEventoAuditoria>;
begin
  // /herramienta llama por el camino de un agente con el cliente de la web: queda auditada y su uso cuenta como web.
  TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"modulos_activos","arguments":{}}}',
    '', ClienteWeb, '', LEstado);
  Assert.AreEqual(0, UsosDe('modulos_activos'), 'no cuenta como uso de un agente');
  Assert.AreEqual(1, TUsoMcp.ListarOrigen(ouWeb)[0].Llamadas);
  LEventos := TAuditoriaMcp.Listar('modulos_activos', '', 10);
  Assert.AreEqual(1, Integer(Length(LEventos)), 'queda en la auditoría');
  Assert.AreEqual(ClienteWeb, LEventos[0].Cliente);
end;

procedure TTestsUsoDeNombresDesconocidos.LasSeccionesYA2AQuedanEnLaAuditoria;
var
  LArgumentos, LRespuesta: TJSONObject;
  LConocida, LEsError: Boolean;
  LEventos: TArray<TEventoAuditoria>;
begin
  // Las secciones de las páginas y A2A no pasan por Procesar: antes no dejaban rastro en la auditoría.
  LArgumentos := TJSONObject.Create;
  try
    TControladorPaneles.TextoDe('modulos_activos', LArgumentos, LEsError);
    LRespuesta := LlamarHerramientaAuditada('modulos_activos', LArgumentos, ClienteA2A, ouA2A, LConocida);
    LRespuesta.Free;
  finally
    LArgumentos.Free;
  end;
  Assert.IsTrue(LConocida);
  LEventos := TAuditoriaMcp.Listar('modulos_activos', '', 10);
  Assert.AreEqual(2, Integer(Length(LEventos)));
  Assert.IsTrue(((LEventos[0].Cliente = ClienteSecciones) and (LEventos[1].Cliente = ClienteA2A)) or
    ((LEventos[1].Cliente = ClienteSecciones) and (LEventos[0].Cliente = ClienteA2A)),
    LEventos[0].Cliente + ' / ' + LEventos[1].Cliente);
  Assert.AreEqual(0, UsosDe('modulos_activos'), 'siguen sin contar como uso de un agente');
end;

procedure TTestsUsoDeNombresDesconocidos.LaAuditoriaSeFiltraPorOrigenYElUsoSoloCuentaAgentes;
var
  LEstado: Integer;
  LArgumentos, LRespuesta: TJSONObject;
  LConocida, LEsError: Boolean;
  LOrigen: TOrigenAuditoria;
  LEstadistica: TEstadisticaHerramienta;
  LLlamadas: Integer;
begin
  // Una llamada de cada origen: un agente, /herramienta, una sección y A2A.
  TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"modulos_activos","arguments":{}}}',
    '', '127.0.0.1 · claude-code/2.1.400 (cli)', '', LEstado);
  TServidorMcp.Procesar('{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"modulos_activos","arguments":{}}}',
    '', ClienteWeb, '', LEstado);
  LArgumentos := TJSONObject.Create;
  try
    TControladorPaneles.TextoDe('modulos_activos', LArgumentos, LEsError);
    LRespuesta := LlamarHerramientaAuditada('modulos_activos', LArgumentos, ClienteA2A, ouA2A, LConocida);
    LRespuesta.Free;
  finally
    LArgumentos.Free;
  end;
  Assert.AreEqual(4, Integer(Length(TAuditoriaMcp.Listar('modulos_activos', '', 10))), 'todas');
  Assert.AreEqual(1, Integer(Length(TAuditoriaMcp.Listar('modulos_activos', '', 10, oaAgentes))), 'la del agente');
  Assert.AreEqual(2, Integer(Length(TAuditoriaMcp.Listar('modulos_activos', '', 10, oaWeb))), '/herramienta y la sección');
  Assert.AreEqual(1, Integer(Length(TAuditoriaMcp.Listar('modulos_activos', '', 10, oaA2A))));
  Assert.IsTrue(StartsStr(PrefijoClienteWeb, ClienteWeb) and StartsStr(PrefijoClienteWeb, ClienteSecciones),
    'los clientes de la web se reconocen por el prefijo');
  Assert.IsTrue(TAuditoriaMcp.OrigenDeCliente(ClienteSecciones) = oaWeb);
  Assert.IsTrue(TAuditoriaMcp.OrigenDeCliente('127.0.0.1 · codex/1.0') = oaAgentes);
  // El uso por herramienta dice qué usan los agentes: abrir una página no lo infla.
  LLlamadas := 0;
  for LEstadistica in TAuditoriaMcp.PorHerramienta do
    if LEstadistica.Herramienta = 'modulos_activos' then
      LLlamadas := LEstadistica.Llamadas;
  Assert.AreEqual(1, LLlamadas);
  Assert.IsTrue(TAuditoriaMcp.OrigenDeTexto('', oaAgentes, LOrigen) and (LOrigen = oaAgentes));
  Assert.IsTrue(TAuditoriaMcp.OrigenDeTexto('TODOS', oaAgentes, LOrigen) and (LOrigen = oaTodos));
  Assert.IsFalse(TAuditoriaMcp.OrigenDeTexto('otro', oaAgentes, LOrigen));
end;

procedure TTestsUsoDeNombresDesconocidos.LoQuePideLaWebSeCuentaAparte;
var
  LArgumentos, LRespuesta: TJSONObject;
  LConocida: Boolean;
  LUsos: TArray<TUsoHerramienta>;
begin
  // Una página web llama a la herramienta como lo haría un agente, pero no cuenta como uso del MCP.
  LArgumentos := TJSONObject.Create;
  try
    LRespuesta := LlamarHerramientaConLimite('modulos_activos', LArgumentos, LConocida, ouWeb);
    LRespuesta.Free;
    LRespuesta := LlamarHerramientaConLimite('modulos_activos', LArgumentos, LConocida, ouWeb);
    LRespuesta.Free;
    LRespuesta := LlamarHerramientaConLimite('modulos_activos', LArgumentos, LConocida, ouA2A);
    LRespuesta.Free;
  finally
    LArgumentos.Free;
  end;
  Assert.IsTrue(LConocida);
  Assert.AreEqual(0, UsosDe('modulos_activos'), 'lo de la web y A2A no cuenta como uso de un agente');
  LUsos := TUsoMcp.ListarOrigen(ouWeb);
  Assert.AreEqual(1, Integer(Length(LUsos)));
  Assert.AreEqual('modulos_activos', LUsos[0].Nombre);
  Assert.AreEqual(2, LUsos[0].Llamadas);
  Assert.AreEqual(1, TUsoMcp.ListarOrigen(ouA2A)[0].Llamadas);
  Assert.AreEqual(0, Integer(Length(TUsoMcp.Listar)), 'uso_mcp sigue vacío');
end;

procedure TTestsFiltroDeCliente.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-cliente-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

procedure TTestsFiltroDeCliente.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsFiltroDeCliente.FiltraPorElUserAgentAunqueLaAuditoriaAntepongaLaIp;
begin
  // La auditoría guarda «IP · User-Agent»; el informe pide solo el User-Agent.
  TAuditoriaMcp.Registrar('search_code', 'low', 'ninguna', 'ok', '', '127.0.0.1 ' + Char($00B7) + ' claude-code/9.9 (cli)',
    '', '', '', 5, 90);
  Assert.AreEqual(1, Integer(Length(TAuditoriaMcp.Desde('claude-code/9.9 (cli)', '2000-01-01 00:00:00', 50))));
  Assert.AreEqual(1, Integer(Length(TAuditoriaMcp.Desde('127.0.0.1 ' + Char($00B7) + ' claude-code/9.9 (cli)',
    '2000-01-01 00:00:00', 50))), 'el nombre completo tambien sirve');
  Assert.AreEqual(0, Integer(Length(TAuditoriaMcp.Desde('otro-cliente', '2000-01-01 00:00:00', 50))));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAridadDefectos);
  TDUnitX.RegisterTestFixture(TTestsTuGuguelEnUso);
  TDUnitX.RegisterTestFixture(TTestsUsoDeNombresDesconocidos);
  TDUnitX.RegisterTestFixture(TTestsFiltroDeCliente);

end.
