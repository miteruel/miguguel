// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.McpAtlas;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Tests.BaseIndice;

type
  /// <summary>
  /// La herramienta MCP atlas_revisar, con un Atlas falso (un .bat que escribe el JSON donde le dice --output) y la configuración puesta
  /// a mano: lo que rechaza, la vista previa sin confirmar y lo que lanza con confirmar=1.
  /// </summary>
  [TestFixture]
  TTestsMcpAtlas = class(TBaseIndice)
  strict private
    FConfig: TConfiguracion;
    FFalso: string;
    FMarca: string;
    procedure QuitarConfiguracion;
    procedure Configurar(const ALineas: array of string);
    function Llamar(const AHerramienta, AArgumentos: string): string;
    function PostRevisar(const ACuerpo: string; out ACodigo: Integer): string;
  protected
    procedure Montar; override;
    procedure AntesDeLimpiar; override;
  public
    [Test] procedure SinConfiguracionCargadaLoDice;
    [Test] procedure ApagadoRechazaYExplicaComoActivarlo;
    [Test] procedure SinEjecutableOSinAutorizarSeRechaza;
    [Test] procedure SinConfirmarSoloHaceVistaPrevia;
    [Test] procedure ConConfirmarLanzaAtlasYDevuelveSusHallazgos;
    [Test] procedure UnaReglaNoFiableSeRechazaSinLanzarNada;
    [Test] procedure ElProyectoPedidoDebeSerUnoDeLaRaiz;
    [Test] procedure ElGrupoAtlasEsOpcional;
    // La página /atlas: mismas comprobaciones que la herramienta, con el mismo Atlas falso.
    [Test] procedure PaginaSinConfiguracionOApagadaLoDice;
    [Test] procedure PaginaConTodoListoEnsenaElFormulario;
    [Test] procedure PaginaRevisaConElFalsoYEnsenaLaTabla;
    [Test] procedure PaginaRechazaReglaTrabajoYProyectoSinLanzarNada;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Atlas,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Tests.WebFalso,
  MiGuguel.Web.Controladores.Atlas,
  MiGuguel.Web.Mcp;

const
  JsonUnHallazgo = '{"files":[{"path":"src/Uno.pas","findings":[{"rule":"unused-uses","severity":"hint","confidence":"high",' +
    '"message":"Nothing from X is used","range":{"start":{"line":9,"character":2}}}]}],"summary":{}}';

procedure TTestsMcpAtlas.Montar;
begin
  Escribir(TPath.Combine(Raiz, 'p\App.dproj'), '<Project/>');
  Escribir(TPath.Combine(Raiz, 'p\Otro.dproj'), '<Project/>');
  Escribir(TPath.Combine(Raiz, 'p\Uno.pas'), 'unit Uno;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  CrearEIndexar('at', TPath.Combine(Raiz, 'p'), ['pas']);
  // Atlas falso: deja una marca de que se ejecutó, guarda sus argumentos y escribe el JSON donde dice --output.
  FMarca := TPath.Combine(Raiz, 'falso\marca.txt');
  FFalso := TPath.Combine(Raiz, 'falso\atlas-falso.bat');
  TDirectory.CreateDirectory(TPath.Combine(Raiz, 'falso'));
  TFile.WriteAllText(FFalso, '@echo off' + sLineBreak + 'echo %*> "%~dp0marca.txt"' + sLineBreak + ':b' + sLineBreak +
    'if "%~1"=="" goto fin' + sLineBreak + 'if "%~1"=="--output" set "OUT=%~2"' + sLineBreak + 'shift' + sLineBreak + 'goto b' + sLineBreak +
    ':fin' + sLineBreak + '>"%OUT%" echo ' + JsonUnHallazgo + sLineBreak + 'exit /b 0' + sLineBreak, TEncoding.ASCII);
end;

procedure TTestsMcpAtlas.Configurar(const ALineas: array of string);
var
  LRuta: string;
  LTodas: TArray<string>;
  I: Integer;
begin
  QuitarConfiguracion;
  SetLength(LTodas, Integer(Length(ALineas)) + 1);
  LTodas[0] := '[General]';
  for I := 0 to Integer(High(ALineas)) do
    LTodas[I + 1] := ALineas[I];
  LRuta := TPath.Combine(Raiz, 'MiGuguel.ini');
  TFile.WriteAllLines(LRuta, LTodas);
  FConfig := TConfiguracion.Create(LRuta);
  TEntorno.FijarConfiguracion(FConfig);
end;

procedure TTestsMcpAtlas.QuitarConfiguracion;
begin
  TEntorno.FijarConfiguracion(nil);
  FreeAndNil(FConfig);
end;

procedure TTestsMcpAtlas.AntesDeLimpiar;
begin
  QuitarConfiguracion;
  TAtlas.Restablecer;
end;

function TTestsMcpAtlas.Llamar(const AHerramienta, AArgumentos: string): string;
var
  LEstado: Integer;
begin
  Result := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"' + AHerramienta +
    '","arguments":' + AArgumentos + '}}', LEstado);
  Assert.AreEqual(200, LEstado, AHerramienta + ': ' + Result);
  Assert.IsFalse(Result.Contains('Error interno'), AHerramienta + ': ' + Result);
end;

function TTestsMcpAtlas.PostRevisar(const ACuerpo: string; out ACodigo: Integer): string;
var
  LPeticion: TPeticionFalsa;
begin
  LPeticion := TPeticionFalsa.Crear('POST', '/atlas/revisar', '', ACuerpo);
  try
    Result := TControladorAtlas.ContenidoRevisar(LPeticion, ACodigo);
  finally
    LPeticion.Free;
  end;
end;

procedure TTestsMcpAtlas.PaginaSinConfiguracionOApagadaLoDice;
var
  LCodigo: Integer;
  LHtml: string;
begin
  QuitarConfiguracion;
  Assert.Contains(TControladorAtlas.ContenidoPagina, 'no ha cargado su configuraci');
  Configurar([]);
  LHtml := TControladorAtlas.ContenidoPagina;
  Assert.Contains(LHtml, 'plugin Atlas está apagado');
  Assert.DoesNotContain(LHtml, '<form', 'apagado no hay formulario');
  LHtml := PostRevisar('trabajo=at&regla=unused-uses', LCodigo);
  Assert.AreEqual(400, LCodigo);
  Assert.IsFalse(TFile.Exists(FMarca), 'apagado no lanza nada');
end;

procedure TTestsMcpAtlas.PaginaConTodoListoEnsenaElFormulario;
var
  LHtml: string;
begin
  Configurar(['AtlasActivo=1', 'AtlasExe=' + FFalso, 'AtlasTrabajos=otro']);
  Assert.Contains(TControladorAtlas.ContenidoPagina, 'Ningún trabajo autorizado');
  Configurar(['AtlasActivo=1', 'AtlasExe=' + FFalso, 'AtlasTrabajos=at', 'AtlasTiempoMaxSeg=77']);
  LHtml := TControladorAtlas.ContenidoPagina;
  Assert.Contains(LHtml, 'action="/atlas/revisar"');
  Assert.Contains(LHtml, '<option value="at"');
  Assert.Contains(LHtml, '77 s', 'el tiempo máximo sale de la configuración');
  Assert.IsFalse(TFile.Exists(FMarca), 'enseñar la página no lanza Atlas');
end;

procedure TTestsMcpAtlas.PaginaRevisaConElFalsoYEnsenaLaTabla;
var
  LCodigo: Integer;
  LHtml: string;
begin
  Configurar(['AtlasActivo=1', 'AtlasExe=' + FFalso, 'AtlasTrabajos=at']);
  LHtml := PostRevisar('trabajo=at&regla=unused-uses&unidad=Uno&proyecto=Otro.dproj', LCodigo);
  Assert.AreEqual(200, LCodigo, LHtml);
  Assert.IsTrue(TFile.Exists(FMarca), 'se lanzó el Atlas falso');
  Assert.Contains(TFile.ReadAllText(FMarca), 'Otro.dproj', 'con el proyecto pedido');
  Assert.Contains(LHtml, '<h2>Resultado</h2>');
  Assert.Contains(LHtml, 'Uno.pas');
  Assert.Contains(LHtml, 'Nothing from X is used');
end;

procedure TTestsMcpAtlas.PaginaRechazaReglaTrabajoYProyectoSinLanzarNada;
var
  LCodigo: Integer;
  LHtml: string;
begin
  Configurar(['AtlasActivo=1', 'AtlasExe=' + FFalso, 'AtlasTrabajos=at']);
  LHtml := PostRevisar('trabajo=at&regla=no-fiable', LCodigo);
  Assert.AreEqual(400, LCodigo);
  Assert.Contains(LHtml, 'regla no está permitida');
  LHtml := PostRevisar('trabajo=otro&regla=unused-uses', LCodigo);
  Assert.AreEqual(400, LCodigo);
  Assert.Contains(LHtml, 'no está autorizado');
  LHtml := PostRevisar('trabajo=at&regla=unused-uses&proyecto=..%5CFuera.dproj', LCodigo);
  Assert.AreEqual(400, LCodigo);
  Assert.Contains(LHtml, 'debe ser uno de los .dproj');
  LHtml := PostRevisar('trabajo=at&regla=unused-uses&unidad=a%3Bdel', LCodigo);
  Assert.AreEqual(400, LCodigo);
  Assert.IsFalse(TFile.Exists(FMarca), 'ningún rechazo lanza Atlas');
end;

procedure TTestsMcpAtlas.SinConfiguracionCargadaLoDice;
begin
  QuitarConfiguracion;
  Assert.IsTrue(Llamar('atlas_revisar', '{"root":"at","regla":"unused-uses"}').Contains('ha cargado su configuraci'));
end;

procedure TTestsMcpAtlas.ApagadoRechazaYExplicaComoActivarlo;
var
  LRespuesta: string;
begin
  Configurar([]);
  LRespuesta := Llamar('atlas_revisar', '{"root":"at","regla":"unused-uses","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('AtlasActivo=1'), 'dice cómo activarlo: ' + LRespuesta);
  Assert.IsFalse(TFile.Exists(FMarca), 'apagado no lanza nada');
end;

procedure TTestsMcpAtlas.SinEjecutableOSinAutorizarSeRechaza;
var
  LRespuesta: string;
begin
  Configurar(['AtlasActivo=1', 'AtlasExe=' + TPath.Combine(Raiz, 'no-existe.exe'), 'AtlasTrabajos=at']);
  LRespuesta := Llamar('atlas_revisar', '{"root":"at","regla":"unused-uses","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('ejecutable de Atlas no existe'), 'ejecutable inexistente: ' + LRespuesta);

  Configurar(['AtlasActivo=1', 'AtlasExe=' + FFalso, 'AtlasTrabajos=otro']);
  LRespuesta := Llamar('atlas_revisar', '{"root":"at","regla":"unused-uses","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('autorizado para'), 'trabajo sin autorizar: ' + LRespuesta);
  Assert.IsFalse(TFile.Exists(FMarca), 'sin autorización no se lanza');
end;

procedure TTestsMcpAtlas.SinConfirmarSoloHaceVistaPrevia;
var
  LRespuesta: string;
begin
  Configurar(['AtlasActivo=1', 'AtlasExe=' + FFalso, 'AtlasTrabajos=at']);
  LRespuesta := Llamar('atlas_revisar', '{"root":"at","regla":"unused-uses","unidad":"Uno"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('Vista previa'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('confirmar=1'), LRespuesta);
  Assert.IsFalse(TFile.Exists(FMarca), 'la vista previa no ejecuta Atlas');
end;

procedure TTestsMcpAtlas.ConConfirmarLanzaAtlasYDevuelveSusHallazgos;
var
  LRespuesta: string;
begin
  Configurar(['AtlasActivo=1', 'AtlasExe=' + FFalso, 'AtlasTrabajos= at ']);
  LRespuesta := Llamar('atlas_revisar', '{"root":"at","regla":"unused-uses","unidad":"Uno","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(TFile.Exists(FMarca), 'se ejecutó Atlas');
  Assert.IsTrue(LRespuesta.Contains('src/Uno.pas:10 [high] Nothing from X is used'), LRespuesta);
  Assert.IsTrue(TFile.ReadAllText(FMarca).Contains('App.dproj'), 'sobre el primer proyecto de la raíz: ' + TFile.ReadAllText(FMarca));
  Assert.IsTrue(TFile.ReadAllText(FMarca).Contains('--units Uno'), TFile.ReadAllText(FMarca));
end;

procedure TTestsMcpAtlas.UnaReglaNoFiableSeRechazaSinLanzarNada;
var
  LRespuesta: string;
begin
  Configurar(['AtlasActivo=1', 'AtlasExe=' + FFalso, 'AtlasTrabajos=at']);
  LRespuesta := Llamar('atlas_revisar', '{"root":"at","regla":"security-sql-injection","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  // La respuesta es JSON con los acentos escapados (est\u00E1): se busca la parte sin acentos.
  Assert.IsTrue(LRespuesta.Contains(' permitida. Las que acertaron'), LRespuesta);
  Assert.IsFalse(TFile.Exists(FMarca), 'no se lanza');
  Assert.IsTrue(Llamar('atlas_revisar', '{"root":"at","confirmar":"1"}').Contains('regla'), 'regla es obligatoria');
end;

procedure TTestsMcpAtlas.ElProyectoPedidoDebeSerUnoDeLaRaiz;
var
  LRespuesta: string;
begin
  Configurar(['AtlasActivo=1', 'AtlasExe=' + FFalso, 'AtlasTrabajos=at']);
  LRespuesta := Llamar('atlas_revisar', '{"root":"at","regla":"unused-uses","proyecto":"Otro.dproj","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), 'acepta otro de la raíz: ' + LRespuesta);
  Assert.IsTrue(TFile.ReadAllText(FMarca).Contains('Otro.dproj'), TFile.ReadAllText(FMarca));
  LRespuesta := Llamar('atlas_revisar', '{"root":"at","regla":"unused-uses","proyecto":"..\\Fuera.dproj","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('proyecto debe ser'), 'una ruta fuera de la raíz se rechaza: ' + LRespuesta);
end;

procedure TTestsMcpAtlas.ElGrupoAtlasEsOpcional;
begin
  Assert.AreEqual('atlas', TCatalogoHerramientas.Grupo('atlas_revisar'));
  Assert.IsTrue(TModulos.Compilado('atlas'), 'el plugin Atlas entra en las pruebas');
  Assert.IsTrue(TModulos.Activo('atlas', 'todos'));
  Assert.IsFalse(TModulos.Activo('atlas', 'calidad'), 'fuera de Modulos no está activo');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMcpAtlas);

end.
