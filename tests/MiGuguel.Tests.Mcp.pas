// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Mcp;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsMcp = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    function Llamar(const ACuerpo: string; out AEstado: Integer): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure SoloAceptaHostsLocales;
    [Test] procedure CatalogoSugiereHerramientasParaUnaTarea;
    [Test] procedure ArgumentosConTildeSeCopianSinError;
    [Test] procedure PuertaDeCommitDaUnVeredictoConSusMotivos;
{$IFDEF SIN_CALIDAD}
    [Ignore('Cuenta las herramientas del perfil completo.')]
{$ENDIF}
    [Test] procedure InicializaYAnunciaLasHerramientas;
    [Test] procedure InicializarExplicaComoRegistrarLaSesion;
    [Test] procedure LasNotificacionesNoTienenRespuesta;
    [Test] procedure JsonRotoYMetodoDesconocidoSonErroresDelProtocolo;
    [Test] procedure UnErrorDeHerramientaLlevaSuCodigo;
    [Test] procedure UnResultadoPendienteSeEntregaUnaVez;
    [Test] procedure FindUsagesYDependenciasDanContenidoEstructurado;
    [Test] procedure ResultadoPendienteDesconocidoNoSeEncuentra;
    [Test] procedure SearchCodeDevuelveRutasYLineas;
    [Test] procedure FindUsagesDevuelveLasLlamadas;
    [Test] procedure UnitDependenciesDevuelveLoQueUsa;
{$IFDEF SIN_IA}
    [Ignore('Requiere el grupo ia (ask_code).')]
{$ENDIF}
    [Test] procedure AskCodeSinSemanticaEsUnErrorDeHerramienta;
    [Test] procedure HerramientaDesconocidaYArgumentosFaltantes;
    [Test] procedure RecortarTextoCortaPorLineaYAvisa;
    [Test] procedure RecortarResultadoSoloTocaLosTextosLargos;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Nucleo.ResultadosPendientes,
  MiGuguel.Web.Mcp,
  MiGuguel.Tests.McpEscritura,
  MiGuguel.Web.Mcp.Comun;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Fuente =
    'unit u;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak + '  TAlfa = class' + sLineBreak +
    '    procedure Hacer;' + sLineBreak + '    function CalcularIva: Integer;' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'function TAlfa.CalcularIva: Integer;' + sLineBreak + 'begin' + sLineBreak +
    '  Result := 21;' + sLineBreak + 'end;' + sLineBreak + 'procedure TAlfa.Hacer;' + sLineBreak + 'begin' + sLineBreak +
    '  Writeln(CalcularIva);' + sLineBreak + 'end;' + sLineBreak + 'end.';

procedure TTestsMcp.Preparar;
var
  LId: Integer;
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-mcp-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices\a');
  TDirectory.CreateDirectory(FRaiz);
  TFile.WriteAllText(TPath.Combine(FRaiz, 'u.pas'), Fuente, TEncoding.UTF8);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  LId := TRepositorioTrabajos.Crear(FConexion, 'a', FRaiz, ['pas'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsMcp.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsMcp.Llamar(const ACuerpo: string; out AEstado: Integer): string;
begin
  Result := TServidorMcp.Procesar(ACuerpo, AEstado);
end;

procedure TTestsMcp.SoloAceptaHostsLocales;
begin
  Assert.IsTrue(TServidorMcp.HostLocal(''), 'sin cabecera vale');
  Assert.IsTrue(TServidorMcp.HostLocal('127.0.0.1:8080'));
  Assert.IsTrue(TServidorMcp.HostLocal('localhost'));
  Assert.IsTrue(TServidorMcp.HostLocal('http://localhost:3000'));
  Assert.IsTrue(TServidorMcp.HostLocal('[::1]:8080'));
  Assert.IsFalse(TServidorMcp.HostLocal('evil.com'));
  Assert.IsFalse(TServidorMcp.HostLocal('https://evil.com:8080'));
  Assert.IsFalse(TServidorMcp.HostLocal('localhost.evil.com'), 'no basta con empezar por localhost');
  Assert.IsFalse(TServidorMcp.HostLocal('http://127.0.0.1.evil.com'));
end;

procedure TTestsMcp.InicializaYAnunciaLasHerramientas;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}', LEstado);
  Assert.AreEqual(200, LEstado);
  Assert.IsTrue(LRespuesta.Contains('"protocolVersion":"2025-03-26"'), 'responde con la versión del cliente');
  Assert.IsTrue(LRespuesta.Contains('"id":1'));
  Assert.IsTrue(LRespuesta.Contains('MiGuguel'));

  LRespuesta := Llamar('{"jsonrpc":"2.0","id":"a","method":"tools/list"}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('search_code'));
  Assert.IsTrue(LRespuesta.Contains('find_usages'));
  Assert.IsTrue(TodoElListado('').Contains('ask_code'), 'ask_code esta en alguna de las paginas');
  Assert.IsTrue(LRespuesta.Contains('"id":"a"'), 'el id se devuelve tal cual');
end;

procedure TTestsMcp.InicializarExplicaComoRegistrarLaSesion;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26"}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('instructions'), 'devuelve instrucciones');
  // Con el grupo de coordinación activo, las instrucciones explican el buzón; sin él, no.
  if TModulos.Disponible(TModulos.GrupoDeHerramienta('registrar_sesion'), PerfilActivo) then
  begin
    Assert.IsTrue(LRespuesta.Contains('registrar_sesion'), 'dice que hay que registrar la sesión');
    Assert.IsTrue(LRespuesta.Contains('retomar=true'), 'y cómo recuperar el nombre');
    Assert.IsTrue(LRespuesta.Contains('token'), 'y que hay un token que guardar y pasar');
    Assert.IsTrue(LRespuesta.Contains('<herramienta>-<proyecto>'), 'con la forma del nombre');
    Assert.IsFalse(LRespuesta.Contains('claude-miguguel'), 'sin nombres de este proyecto: el servidor sirve a cualquiera');
  end
  else
    Assert.IsFalse(LRespuesta.Contains('registrar_sesion'), 'sin coordinación no habla del buzón');
end;

procedure TTestsMcp.LasNotificacionesNoTienenRespuesta;
var
  LEstado: Integer;
begin
  Assert.AreEqual('', Llamar('{"jsonrpc":"2.0","method":"notifications/initialized"}', LEstado));
  Assert.AreEqual(202, LEstado);
end;

procedure TTestsMcp.JsonRotoYMetodoDesconocidoSonErroresDelProtocolo;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{roto', LEstado);
  Assert.IsTrue(LRespuesta.Contains('-32700'));
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":5,"method":"no/existe"}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('-32601'));
  Assert.IsTrue(LRespuesta.Contains('"id":5'));
end;

procedure TTestsMcp.SearchCodeDevuelveRutasYLineas;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"search_code",' +
    '"arguments":{"query":"calculariva"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('u.pas'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('"isError":false'));
  Assert.IsTrue(LRespuesta.Contains('CalcularIva'));

  LRespuesta := Llamar('{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"search_code",' +
    '"arguments":{"query":"u.pas","mode":"archivos"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('u.pas'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('"modo":"archivos"') and LRespuesta.Contains('"resultados":[{"ruta":'),
    'contenido estructurado de la búsqueda por archivos: ' + LRespuesta);

  // El contenido lleva las líneas con su número, y una búsqueda sin resultados sigue siendo estructurada.
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":31,"method":"tools/call","params":{"name":"search_code",' +
    '"arguments":{"query":"calculariva"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"modo":"contenido"') and LRespuesta.Contains('"lineas":[{"linea":'), LRespuesta);
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":32,"method":"tools/call","params":{"name":"search_code",' +
    '"arguments":{"query":"zzzinexistentezzz"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"total":0') and LRespuesta.Contains('"resultados":[]'), LRespuesta);

  // camino: sin camino también da estructura.
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":33,"method":"tools/call","params":{"name":"camino",' +
    '"arguments":{"from":"u","to":"noexiste"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"existe":false') and LRespuesta.Contains('"camino":[]'), LRespuesta);

  // riesgo_cambio: un nombre que no está indexado se dice en la estructura, no solo en el texto.
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":34,"method":"tools/call","params":{"name":"riesgo_cambio",' +
    '"arguments":{"name":"NoExisteEsto"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"conocido":false') and LRespuesta.Contains('"riesgo":"desconocido"') and
    LRespuesta.Contains('"motivos":[]'), LRespuesta);
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":35,"method":"tools/call","params":{"name":"riesgo_cambio",' +
    '"arguments":{"name":"CalcularIva"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"conocido":true') and LRespuesta.Contains('"usos_codigo":'), LRespuesta);

  // buscar_firma: con y sin resultados lleva la lista estructurada.
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":36,"method":"tools/call","params":{"name":"buscar_firma",' +
    '"arguments":{"root":"a","texto":"zzzinexistentezzz"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"resultados":[]') and LRespuesta.Contains('"pagina":1'), LRespuesta);
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":37,"method":"tools/call","params":{"name":"buscar_firma",' +
    '"arguments":{"root":"a","texto":"CalcularIva"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"firma":'), LRespuesta);
end;

procedure TTestsMcp.FindUsagesYDependenciasDanContenidoEstructurado;
var
  LEstado: Integer;
  LRespuesta: string;
  LJson: TJSONValue;
  LEstructura: TJSONObject;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":80,"method":"tools/call","params":{"name":"find_usages",' +
    '"arguments":{"name":"CalcularIva"}}}', LEstado);
  LJson := TJSONObject.ParseJSONValue(LRespuesta);
  try
    LEstructura := ((LJson as TJSONObject).GetValue('result') as TJSONObject).GetValue('structuredContent') as TJSONObject;
    Assert.IsNotNull(LEstructura, 'find_usages debe dar structuredContent: ' + LRespuesta);
    Assert.AreEqual('CalcularIva', LEstructura.GetValue('nombre').Value);
    Assert.IsTrue(LEstructura.GetValue('archivos') is TJSONArray);
    Assert.IsTrue((LEstructura.GetValue('total_archivos') as TJSONNumber).AsInt > 0, LRespuesta);
  finally
    LJson.Free;
  end;
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":81,"method":"tools/call","params":{"name":"unit_dependencies",' +
    '"arguments":{"unit":"NoExisteNinguna"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"structuredContent":{"unidad":"NoExisteNinguna","usa":[],"usada_por":[],' +
    '"circulares":[]}'), 'también sin dependencias: ' + LRespuesta);
end;

procedure TTestsMcp.UnResultadoPendienteSeEntregaUnaVez;
var
  LId, LSegundos: Integer;
  LHerramienta, LJson: string;
  LEstado: Integer;
  LRespuesta: string;
begin
  TResultadosPendientes.Vaciar;
  LId := TResultadosPendientes.Registrar('codigo_dificil');
  Assert.IsTrue(TResultadosPendientes.Consultar(LId, LHerramienta, LJson, LSegundos) = epEnMarcha);
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":70,"method":"tools/call","params":{"name":"resultado_pendiente",' +
    '"arguments":{"id":' + IntToStr(LId) + '}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('sigue en marcha'), LRespuesta);
  TResultadosPendientes.Completar(LId, '{"content":[{"type":"text","text":"listo: 3 rutinas"}],"isError":false}');
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":71,"method":"tools/call","params":{"name":"resultado_pendiente",' +
    '"arguments":{"id":' + IntToStr(LId) + '}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('listo: 3 rutinas'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('codigo_dificil'), 'dice de qué herramienta es: ' + LRespuesta);
  Assert.IsTrue(TResultadosPendientes.Consultar(LId, LHerramienta, LJson, LSegundos) = epDesconocido,
    'se entrega una sola vez');
end;

procedure TTestsMcp.ResultadoPendienteDesconocidoNoSeEncuentra;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":72,"method":"tools/call","params":{"name":"resultado_pendiente",' +
    '"arguments":{"id":999999}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"miguguel/error":"no_encontrado"'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('999999'), 'el id no se recorta como un límite: ' + LRespuesta);
end;

procedure TTestsMcp.UnErrorDeHerramientaLlevaSuCodigo;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":61,"method":"tools/call","params":{"name":"search_code",' +
    '"arguments":{}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('"miguguel/error":"argumento_invalido"'), LRespuesta);
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":63,"method":"tools/call","params":{"name":"find_usages",' +
    '"arguments":{"name":"CalcularIva","root":"no-existe"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"miguguel/error":"no_encontrado"'), 'un root inexistente no es «sin usos»: ' + LRespuesta);
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":62,"method":"tools/call","params":{"name":"search_code",' +
    '"arguments":{"query":"calculariva"}}}', LEstado);
  Assert.IsFalse(LRespuesta.Contains('miguguel/error'), 'un resultado sin error no lleva código');
end;

procedure TTestsMcp.ArgumentosConTildeSeCopianSinError;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  // Igual que el servidor: una petición con una letra acentuada escapada en JSON debe contestar sin error interno.
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":60,"method":"tools/call","params":{"name":"estado_indice",'+
    '"arguments":{"x":"qu\u00E9"}}}', LEstado);
  Assert.IsFalse(LRespuesta.Contains('Error interno'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
end;

procedure TTestsMcp.CatalogoSugiereHerramientasParaUnaTarea;
var
  LEstado, LPrimera, LTercera: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":20,"method":"tools/call","params":{"name":"catalogo",' +
    '"arguments":{"tarea":"quiero saber dónde se usa un identificador"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('find_usages'), LRespuesta);

  // Las palabras raras mandan y la negación apunta a «sin_…»: para lo que no tiene pruebas, sin_prueba va entre las tres primeras.
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":26,"method":"tools/call","params":{"name":"catalogo",' +
    '"arguments":{"tarea":"quiero saber qué unidades no tienen pruebas"}}}', LEstado);
  LPrimera := Pos('\r\n- ', LRespuesta);
  LTercera := PosEx('\r\n- ', LRespuesta, PosEx('\r\n- ', LRespuesta, LPrimera + 1) + 1);
  Assert.IsTrue(Pos('- sin_prueba', LRespuesta) > 0, LRespuesta);
  Assert.IsTrue((LTercera = 0) or (Pos('- sin_prueba', LRespuesta) < LTercera), 'sin_prueba entre las tres primeras: ' + LRespuesta);

  // Una tarea sin palabras útiles se rechaza con un mensaje, no con un error del servidor.
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":21,"method":"tools/call","params":{"name":"catalogo",' +
    '"arguments":{"tarea":"a de"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);

  // Una tarea sin coincidencias lo dice y no inventa herramientas.
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":22,"method":"tools/call","params":{"name":"catalogo",' +
    '"arguments":{"tarea":"zzzzqqqq"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('Ninguna herramienta encaja'), LRespuesta);
end;

procedure TTestsMcp.PuertaDeCommitDaUnVeredictoConSusMotivos;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":23,"method":"tools/call","params":{"name":"puerta_de_commit",' +
    '"arguments":{"root":"a"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('puerta de commit'), LRespuesta);
  // Sin git en la raíz, la puerta lo dice y cuenta solo lo cambiado desde la última indexación.
  Assert.IsTrue(LRespuesta.Contains('Sin repositorio git'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('00F3n, 0 archivo(s).'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('No se ha compilado'), 'avisa de lo que no comprueba');

  // Un cambio en disco sin reindexar se cuenta.
  TFile.WriteAllText(TPath.Combine(FRaiz, 'u.pas'), Fuente + sLineBreak + '// cambio', TEncoding.UTF8);
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":24,"method":"tools/call","params":{"name":"puerta_de_commit",' +
    '"arguments":{"root":"a"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('00F3n, 1 archivo(s) (las relaciones'), LRespuesta);

  LRespuesta := Llamar('{"jsonrpc":"2.0","id":25,"method":"tools/call","params":{"name":"puerta_de_commit",' +
    '"arguments":{"root":"noexiste"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"isError":true') and LRespuesta.Contains('noexiste'), LRespuesta);
end;

procedure TTestsMcp.FindUsagesDevuelveLasLlamadas;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"find_usages",' +
    '"arguments":{"name":"TAlfa.CalcularIva"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('Writeln(CalcularIva)'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('TAlfa.Hacer'), 'indica la rutina que llama');
  Assert.IsTrue(LRespuesta.Contains('"offset":0'), 'sin offset empieza en 0: ' + LRespuesta);

  // offset salta archivos: pasado el último, no quedan usos pero el total sigue siendo el real.
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"find_usages",' +
    '"arguments":{"name":"TAlfa.CalcularIva","offset":50}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('No quedan usos') and LRespuesta.Contains('"offset":50') and
    not LRespuesta.Contains('"total_archivos":0'), LRespuesta);
end;

procedure TTestsMcp.UnitDependenciesDevuelveLoQueUsa;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"unit_dependencies",' +
    '"arguments":{"unit":"u"}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  // La unidad de prueba no tiene cláusula uses: la herramienta lo dice en lugar de devolver una lista vacía.
  Assert.IsTrue(LRespuesta.Contains('No hay dependencias'), LRespuesta);
end;

procedure TTestsMcp.AskCodeSinSemanticaEsUnErrorDeHerramienta;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"ask_code",' +
    '"arguments":{"question":"que hace?"}}}', LEstado);
  Assert.AreEqual(200, LEstado);
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('SemanticaActiva'));
end;

procedure TTestsMcp.HerramientaDesconocidaYArgumentosFaltantes;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"borrar_todo"}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('-32602'));
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"search_code","arguments":{}}}', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"isError":true'));
  Assert.IsTrue(LRespuesta.Contains('query'));
end;

procedure TTestsMcp.RecortarTextoCortaPorLineaYAvisa;
var
  LTexto, LRecortado: string;
  I: Integer;
begin
  LTexto := '';
  for I := 1 to 100 do
    LTexto := LTexto + 'linea ' + Format('%.3d', [I]) + sLineBreak;
  Assert.AreEqual(LTexto, RecortarTextoMcp(LTexto, 0), 'con 0 no hay tope');
  Assert.AreEqual(LTexto, RecortarTextoMcp(LTexto, Length(LTexto)), 'lo que cabe no se toca');
  LRecortado := RecortarTextoMcp(LTexto, 100);
  Assert.IsTrue(LRecortado.StartsWith('linea 001'), LRecortado);
  Assert.IsTrue(Pos('Respuesta recortada', LRecortado) > 0, 'avisa del recorte');
  Assert.IsTrue(Pos(IntToStr(Length(LTexto)), LRecortado) > 0, 'dice el tamaño original');
  // Cada línea mide 11 caracteres: con 100 caben 9 enteras y la décima no se parte.
  Assert.IsTrue(Pos('linea 009' + sLineBreak + '[Respuesta', LRecortado) > 0, LRecortado);
  Assert.AreEqual(0, Pos('linea 010', LRecortado), 'la línea que no cabe entera no sale');
  // Sin saltos de línea se corta por el carácter.
  LRecortado := RecortarTextoMcp(StringOfChar('x', 500), 100);
  Assert.IsTrue(LRecortado.StartsWith(StringOfChar('x', 100) + sLineBreak + '[Respuesta'), LRecortado);
end;

procedure TTestsMcp.RecortarResultadoSoloTocaLosTextosLargos;
var
  LResultado: TJSONObject;
  LTexto: string;
begin
  LResultado := ResultadoTexto(StringOfChar('a', 50), False);
  try
    RecortarResultadoMcp(LResultado, 100);
    LTexto := ((LResultado.GetValue('content') as TJSONArray).Items[0] as TJSONObject).GetValue('text').Value;
    Assert.AreEqual(StringOfChar('a', 50), LTexto, 'lo corto no cambia');
    RecortarResultadoMcp(LResultado, 20);
    LTexto := ((LResultado.GetValue('content') as TJSONArray).Items[0] as TJSONObject).GetValue('text').Value;
    Assert.IsTrue(LTexto.StartsWith(StringOfChar('a', 20) + sLineBreak + '[Respuesta recortada'), LTexto);
    Assert.IsFalse((LResultado.GetValue('isError') as TJSONBool).AsBoolean, 'recortar no lo convierte en error');
  finally
    LResultado.Free;
  end;
  RecortarResultadoMcp(nil, 20);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMcp);

end.
