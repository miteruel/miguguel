// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.McpPastree;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Tests.BaseIndice;

type
  /// <summary>
  /// Las herramientas MCP del plugin pastree, con un pastree falso (un .bat) y la configuración puesta a mano: lo que rechazan, la vista
  /// previa sin confirmar y lo que lanzan con confirmar=1. No hace falta el pastree de verdad.
  /// </summary>
  [TestFixture]
  TTestsMcpPastree = class(TBaseIndice)
  strict private
    FConfig: TConfiguracion;
    FFalso: string;
    FMarca: string;
    /// <summary>Otro pastree falso, que responde lo que haya en refs.txt (con su cabecera de --script).</summary>
    FReferencias: string;
    procedure QuitarConfiguracion;
    procedure ResponderReferencias(const ATexto: string);
    procedure Configurar(const ALineas: array of string);
    function Llamar(const AHerramienta, AArgumentos: string): string;
    function PostConsultar(const ACuerpo: string; out ACodigo: Integer): string;
  protected
    procedure Montar; override;
    procedure AntesDeLimpiar; override;
  public
    [Test] procedure SinConfiguracionCargadaLoDice;
    [Test] procedure ApagadoRechazaYExplicaComoActivarlo;
    [Test] procedure SinEjecutableOSinAutorizarSeRechaza;
    [Test] procedure SinConfirmarSoloHaceVistaPrevia;
    [Test] procedure ConConfirmarLanzaPastreeYDevuelveSuRespuesta;
    [Test] procedure RenombrarAvisaDeQueNoEscribeNada;
    [Test] procedure ConsultarSoloAceptaHerramientasDeLectura;
    [Test] procedure ImpactoPideDiffOSimbolos;
    [Test] procedure ElProyectoPedidoDebeSerUnoDeLaRaiz;
    [Test] procedure ElGrupoPastreeEsOpcional;
    [Test] procedure LeerReferenciasEntiendeLaSalidaDePastree;
    [Test] procedure LeerReferenciasRechazaUnNombreAmbiguo;
    [Test] procedure FindUsagesPorDefectoUsaElIndiceSinLanzarPastree;
    [Test] procedure FindUsagesConPastreeSinConfirmarSoloHaceVistaPrevia;
    [Test] procedure FindUsagesConPastreeYConfirmarLanzaPastree;
    [Test] procedure FindUsagesConPastreeExigeElEjecutableYQueEsteEncendido;
    [Test] procedure FindUsagesConPastreeDevuelveSuErrorSinCaerAlIndice;
    [Test] procedure ElProyectoPedidoPuedeEstarEnUnaSubcarpeta;
    // La página /pastree: mismas comprobaciones que las herramientas, con los mismos pastree falsos.
    [Test] procedure PaginaSinConfiguracionOApagadaLoDice;
    [Test] procedure PaginaConTodoListoEnsenaElFormulario;
    [Test] procedure PaginaReferenciasSaleComoTablaEnlazadaAlVisor;
    [Test] procedure PaginaLlamadoresPasaLaProfundidadYAceptaUnaSubcarpeta;
    [Test] procedure PaginaRechazaSinLanzarNada;
    [Test] procedure PaginaFormularioSenalaLoQueNoExiste;
    [Test] procedure PaginaRecompilaAdmiteElSimboloVacio;
    [Test] procedure PaginaAvisaSiPastreeTomaElCodigoPorBiblioteca;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Nucleo.Pastree,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Tests.WebFalso,
  MiGuguel.Web.Controladores.Pastree,
  MiGuguel.Web.Mcp;

procedure TTestsMcpPastree.Montar;
begin
  Escribir(TPath.Combine(Raiz, 'p\App.dproj'), '<Project/>');
  Escribir(TPath.Combine(Raiz, 'p\Otro.dproj'), '<Project/>');
  Escribir(TPath.Combine(Raiz, 'p\Uno.pas'), 'unit Uno;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  CrearEIndexar('pt', TPath.Combine(Raiz, 'p'), ['pas']);
  // pastree falso: deja una marca de que se ejecutó, imprime la cabecera con el tiempo, sus argumentos y el script (%6).
  FMarca := TPath.Combine(Raiz, 'falso\marca.txt');
  FFalso := TPath.Combine(Raiz, 'falso\pastree-falso.bat');
  TDirectory.CreateDirectory(TPath.Combine(Raiz, 'falso'));
  TFile.WriteAllText(FFalso, '@echo off' + sLineBreak + 'echo x> "%~dp0marca.txt"' + sLineBreak +
    'echo === impact {}  (7 ms, ~1 tokens)' + sLineBreak + 'echo %*' + sLineBreak + 'type %6' + sLineBreak, TEncoding.ASCII);
  FReferencias := TPath.Combine(Raiz, 'falso\pastree-refs.bat');
  TFile.WriteAllText(FReferencias, '@echo off' + sLineBreak + 'echo x> "%~dp0marca.txt"' + sLineBreak +
    'echo === references {}  (5 ms, ~10 tokens)' + sLineBreak + 'type "%~dp0refs.txt"' + sLineBreak, TEncoding.ASCII);
end;

const
  /// <summary>Lo que responde pastree a references (sin la cabecera de --script), con la forma de su versión 0.53.</summary>
  SalidaReferencias =
    'TFoo.Bar (procedure) declared at Uno.pas:10 - 3 references in 2 files' + sLineBreak +
    'Uno.pas' + sLineBreak +
    '  TFoo.Hacer' + sLineBreak +
    '    20  Bar;' + sLineBreak +
    '    21  Self.Bar;' + sLineBreak +
    'sub\Dos.Tests.pas' + sLineBreak +
    '  TPrueba.Algo' + sLineBreak +
    '    7  LFoo.Bar;' + sLineBreak +
    '... 4 more (raise `limit`)' + sLineBreak +
    'not counted above - 1 file(s) outside the index use Uno and write `Bar` (a word match, not resolved):' + sLineBreak +
    '  otros\Fuera.pas:3  Bar; // comentario' + sLineBreak +
    'to index them with the group: the project that compiles them, in "also" of pastree-mcp.json beside App.dproj';
  SalidaAmbigua =
    '`Bar` is ambiguous - 2 declarations. Qualify it (Unit.Type.Member), add `kind`, or pass `file` + `line` + `name`:' + sLineBreak +
    '  Uno.pas:10  TFoo.Bar (procedure)  procedure Bar;' + sLineBreak +
    '  Uno.pas:30  TOtra.Bar (procedure)  procedure Bar;';

procedure TTestsMcpPastree.ResponderReferencias(const ATexto: string);
begin
  TFile.WriteAllText(TPath.Combine(Raiz, 'falso\refs.txt'), ATexto + sLineBreak, TEncoding.ASCII);
end;

procedure TTestsMcpPastree.Configurar(const ALineas: array of string);
var
  LRuta: string;
  LTodas: TArray<string>;
  I: Integer;
begin
  QuitarConfiguracion;
  // El pastree falso es un .bat que responde y termina (--script): sin proceso abierto entre llamadas. Va al final, así que una
  // prueba que ponga PastreeVivoMin antes manda (en un .ini gana la primera).
  SetLength(LTodas, Integer(Length(ALineas)) + 2);
  LTodas[0] := '[General]';
  for I := 0 to Integer(High(ALineas)) do
    LTodas[I + 1] := ALineas[I];
  LTodas[High(LTodas)] := 'PastreeVivoMin=0';
  LRuta := TPath.Combine(Raiz, 'MiGuguel.ini');
  TFile.WriteAllLines(LRuta, LTodas);
  FConfig := TConfiguracion.Create(LRuta);
  TEntorno.FijarConfiguracion(FConfig);
end;

procedure TTestsMcpPastree.QuitarConfiguracion;
begin
  TEntorno.FijarConfiguracion(nil);
  FreeAndNil(FConfig);
end;

procedure TTestsMcpPastree.AntesDeLimpiar;
begin
  QuitarConfiguracion;
end;

function TTestsMcpPastree.Llamar(const AHerramienta, AArgumentos: string): string;
var
  LEstado: Integer;
begin
  Result := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"' + AHerramienta +
    '","arguments":' + AArgumentos + '}}', LEstado);
  Assert.AreEqual(200, LEstado, AHerramienta + ': ' + Result);
  Assert.IsFalse(Result.Contains('Error interno'), AHerramienta + ': ' + Result);
end;

function TTestsMcpPastree.PostConsultar(const ACuerpo: string; out ACodigo: Integer): string;
var
  LPeticion: TPeticionFalsa;
begin
  LPeticion := TPeticionFalsa.Crear('POST', '/pastree/consultar', '', ACuerpo);
  try
    Result := TControladorPastree.ContenidoConsultar(LPeticion, ACodigo);
  finally
    LPeticion.Free;
  end;
end;

procedure TTestsMcpPastree.ElProyectoPedidoPuedeEstarEnUnaSubcarpeta;
var
  LRespuesta: string;
begin
  Escribir(TPath.Combine(Raiz, 'p\cliente\Cliente.dproj'), '<Project/>');
  Escribir(TPath.Combine(Raiz, 'p\uno\Comun.dproj'), '<Project/>');
  Escribir(TPath.Combine(Raiz, 'p\dos\Comun.dproj'), '<Project/>');
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt']);
  LRespuesta := Llamar('pastree_referencias', '{"root":"pt","symbol":"TFoo","proyecto":"Cliente.dproj","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('cliente\\Cliente.dproj'), 'por el nombre, el de la subcarpeta: ' + LRespuesta);
  LRespuesta := Llamar('pastree_referencias', '{"root":"pt","symbol":"TFoo","proyecto":"Comun.dproj","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true') and LRespuesta.Contains('ruta relativa'),
    'un nombre repetido pide la ruta relativa: ' + LRespuesta);
  LRespuesta := Llamar('pastree_referencias', '{"root":"pt","symbol":"TFoo","proyecto":"dos/Comun.dproj","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('dos\\Comun.dproj'), 'con la ruta relativa, ese: ' + LRespuesta);
end;

procedure TTestsMcpPastree.PaginaSinConfiguracionOApagadaLoDice;
var
  LCodigo: Integer;
  LHtml: string;
begin
  QuitarConfiguracion;
  Assert.Contains(TControladorPastree.ContenidoPagina, 'no ha cargado su configuraci');
  Configurar([]);
  LHtml := TControladorPastree.ContenidoPagina;
  Assert.Contains(LHtml, 'plugin pastree está apagado');
  Assert.DoesNotContain(LHtml, '<form', 'apagado no hay formulario');
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt', 'SoloLectura=1']);
  Assert.Contains(TControladorPastree.ContenidoPagina, 'solo lectura', 'en SoloLectura tampoco: pastree escribe su registro');
  LHtml := PostConsultar('trabajo=pt&consulta=referencias&simbolo=TFoo&proyecto=App.dproj', LCodigo);
  Assert.AreEqual(400, LCodigo);
  Assert.IsFalse(TFile.Exists(FMarca), 'sin poder usarlo no lanza nada');
end;

procedure TTestsMcpPastree.PaginaConTodoListoEnsenaElFormulario;
var
  LHtml: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=otro']);
  Assert.Contains(TControladorPastree.ContenidoPagina, 'Ningún trabajo autorizado');
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt', 'PastreeTiempoMaxSeg=77']);
  LHtml := TControladorPastree.ContenidoPagina;
  Assert.Contains(LHtml, 'action="/pastree/consultar"');
  Assert.Contains(LHtml, '<option value="pt"');
  Assert.Contains(LHtml, '<option value="renombrado"');
  Assert.Contains(LHtml, '77 s', 'el tiempo máximo sale de la configuración');
  Assert.IsFalse(TFile.Exists(FMarca), 'enseñar la página no lanza pastree');
end;

procedure TTestsMcpPastree.PaginaReferenciasSaleComoTablaEnlazadaAlVisor;
var
  LCodigo: Integer;
  LHtml: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FReferencias, 'PastreeTrabajos=pt']);
  ResponderReferencias(SalidaReferencias);
  LHtml := PostConsultar('trabajo=pt&consulta=referencias&simbolo=TFoo.Bar&proyecto=App.dproj', LCodigo);
  Assert.AreEqual(200, LCodigo, LHtml);
  Assert.IsTrue(TFile.Exists(FMarca), 'se ejecutó pastree');
  Assert.Contains(LHtml, 'declared at Uno.pas:10');
  Assert.Contains(LHtml, '<td>TFoo.Hacer</td>', 'la rutina de cada uso');
  Assert.Contains(LHtml, '/archivo/ver?id=', 'un archivo del índice enlaza al visor');
  Assert.Contains(LHtml, '&amp;linea=20');
  Assert.Contains(LHtml, 'Dos.Tests.pas', 'uno fuera del índice sale sin enlace');
  Assert.Contains(LHtml, 'Sin resolver');
  Assert.Contains(LHtml, 'Fuera.pas');
  ResponderReferencias(SalidaAmbigua);
  LHtml := PostConsultar('trabajo=pt&consulta=referencias&simbolo=Bar&proyecto=App.dproj', LCodigo);
  Assert.Contains(LHtml, 'is ambiguous', 'un nombre ambiguo enseña lo que dice pastree');
end;

procedure TTestsMcpPastree.PaginaLlamadoresPasaLaProfundidadYAceptaUnaSubcarpeta;
var
  LCodigo: Integer;
  LHtml: string;
begin
  Escribir(TPath.Combine(Raiz, 'p\cliente\Cliente.dproj'), '<Project/>');
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt']);
  LHtml := PostConsultar('trabajo=pt&consulta=llamadores&simbolo=TFoo.Bar&profundidad=3&proyecto=cliente%2FCliente.dproj',
    LCodigo);
  Assert.AreEqual(200, LCodigo, LHtml);
  Assert.Contains(LHtml, 'cliente\Cliente.dproj', 'el proyecto de la subcarpeta');
  Assert.Contains(LHtml, 'callers {&quot;symbol&quot;:&quot;TFoo.Bar&quot;,&quot;depth&quot;:3}', 'herramienta y profundidad');
  LHtml := PostConsultar('trabajo=pt&consulta=renombrado&simbolo=TFoo.Bar&nuevo=Barra&proyecto=App.dproj', LCodigo);
  Assert.AreEqual(200, LCodigo, LHtml);
  Assert.Contains(LHtml, 'rename_plan');
  Assert.Contains(LHtml, 'No se ha escrito nada');
end;

procedure TTestsMcpPastree.PaginaAvisaSiPastreeTomaElCodigoPorBiblioteca;
const
  // Copiadas de pastree-mcp 0.53.0.
  SinFormulario = '%s has no form file of its own - no form file of the group has it or one of its ancestors as its root class';
  Biblioteca = 'rename of TFicha.Uno to Dos refused: "Ficha.pas" is a library source (RTL/VCL or third-party) - its ' +
    'identifiers cannot be renamed from here. - nothing is planned';
var
  LFalso, LHtml: string;
  LCodigo: Integer;
begin
  Escribir(TPath.Combine(Raiz, 'q\App.dproj'), '<Project/>');
  Escribir(TPath.Combine(Raiz, 'q\Ficha.pas'), 'unit Ficha;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TFicha = class(TForm)' + sLineBreak + '  end;' + sLineBreak + '  TAyuda = class' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  Escribir(TPath.Combine(Raiz, 'q\Ficha.dfm'), 'object Ficha: TFicha' + sLineBreak + 'end');
  CrearEIndexar('qt', TPath.Combine(Raiz, 'q'), ['pas', 'dfm']);
  // Como pastree: un error de la herramienta sale con código 1.
  LFalso := TPath.Combine(Raiz, 'falso\pastree-error.bat');
  TFile.WriteAllText(LFalso, '@echo off' + sLineBreak + 'echo === form {}  (5 ms, ~10 tokens, ERROR)' + sLineBreak +
    'type "%~dp0refs.txt"' + sLineBreak + 'exit /b 1' + sLineBreak, TEncoding.ASCII);
  Configurar(['PastreeActivo=1', 'PastreeExe=' + LFalso, 'PastreeTrabajos=qt']);

  ResponderReferencias(Format(SinFormulario, ['TFicha']));
  LHtml := PostConsultar('trabajo=qt&consulta=formulario&simbolo=Ficha.TFicha', LCodigo);
  Assert.Contains(LHtml, 'has no form file of its own', 'lo que dijo pastree no se tapa');
  Assert.Contains(LHtml, 'El formulario sí existe');
  Assert.Contains(LHtml, 'Ficha.dfm</a>');

  ResponderReferencias(Format(SinFormulario, ['TAyuda']));
  LHtml := PostConsultar('trabajo=qt&consulta=formulario&simbolo=TAyuda', LCodigo);
  Assert.IsFalse(LHtml.Contains('Library Path'), 'una clase sin formulario no es ese caso: ' + LHtml);

  ResponderReferencias(Biblioteca);
  LHtml := PostConsultar('trabajo=qt&consulta=renombrado&simbolo=TFicha.Uno&nuevo=Dos', LCodigo);
  Assert.Contains(LHtml, 'no planea renombrarlo');
  LHtml := PostConsultar('trabajo=qt&consulta=referencias&simbolo=TFicha', LCodigo);
  Assert.IsFalse(LHtml.Contains('Library Path'), 'en otra consulta no se dice nada');
end;

procedure TTestsMcpPastree.PaginaFormularioSenalaLoQueNoExiste;
const
  // Copiada de pastree-mcp 0.53.0, con las unidades de estas pruebas.
  Salida = 'form Hija: THija - Uno.dfm; inherits Base.dfm - a row from one of those names its file' + sLineBreak +
    '3 components, 3 events bound, 0 references to components, 1 naming nothing' + sLineBreak +
    '1  Hija: THija' + sLineBreak +
    '3    OnShow -> THija.Mostrar' + sLineBreak +
    '4    Boton: TButton' + sLineBreak +
    '6      OnClick -> THija.BotonClick  (Base.dfm)' + sLineBreak +
    '7      OnEnter -> Nada - no such published method: the form fails to load' + sLineBreak +
    '8    Falta: TButton (no field)  (Base.dfm)' + sLineBreak +
    '... 2 more (raise `limit`)';
var
  LCodigo: Integer;
  LHtml: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FReferencias, 'PastreeTrabajos=pt']);
  ResponderReferencias(Salida);
  LHtml := PostConsultar('trabajo=pt&consulta=formulario&simbolo=THija&proyecto=App.dproj', LCodigo);
  Assert.AreEqual(200, LCodigo, LHtml);
  Assert.Contains(LHtml, 'no existe: 1.');
  Assert.Contains(LHtml, '<li><code>Boton.OnEnter</code> → <code>Nada</code>', 'el componente del que cuelga');
  Assert.Contains(LHtml, '<code>THija.BotonClick</code></td><td><code>Base.dfm</code>', 'lo heredado dice su archivo');
  Assert.Contains(LHtml, 'sin campo en la clase');
  Assert.Contains(LHtml, '2 more', 'lo que no es una fila no se pierde');
  ResponderReferencias('THija has no form file of its own');
  LHtml := PostConsultar('trabajo=pt&consulta=formulario&simbolo=THija&proyecto=App.dproj', LCodigo);
  Assert.Contains(LHtml, 'has no form file', 'sin formulario, lo que dice pastree');
  LHtml := PostConsultar('trabajo=pt&consulta=formulario&simbolo=&proyecto=App.dproj', LCodigo);
  Assert.AreEqual(400, LCodigo, 'el formulario necesita su clase');
end;

procedure TTestsMcpPastree.PaginaRecompilaAdmiteElSimboloVacio;
const
  Puestos = '2 of 5 own units recompile other own units when their interface changes; 3 recompile none:' + sLineBreak +
    'Uno.pas: 12 (App 12) - most through TFoo 9, TBar 4 and 3 more' + sLineBreak +
    'Dos.pas: 1 (App 1) - most through TDos 1 and TTres 1';
var
  LCodigo: Integer;
  LHtml: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt']);
  LHtml := PostConsultar('trabajo=pt&consulta=recompila&simbolo=&proyecto=App.dproj', LCodigo);
  Assert.AreEqual(200, LCodigo, LHtml);
  Assert.Contains(LHtml, 'metrics {&quot;metric&quot;:&quot;recompile&quot;,&quot;limit&quot;:200}');
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FReferencias, 'PastreeTrabajos=pt']);
  ResponderReferencias(Puestos);
  LHtml := PostConsultar('trabajo=pt&consulta=recompila&simbolo=&proyecto=App.dproj', LCodigo);
  Assert.Contains(LHtml, '2 de 5 unidades');
  Assert.Contains(LHtml, '<td>12</td><td><code>TFoo 9, TBar 4 y 3 más</code>');
  Assert.Contains(LHtml, '<code>TDos 1, TTres 1</code>');
  Assert.Contains(LHtml, '/archivo/ver?id=', 'una unidad del índice enlaza al visor');
  ResponderReferencias('a change to TFoo (Uno.pas:5) recompiles 1 own units besides Uno' + sLineBreak + '  Dos.pas - binds TFoo');
  LHtml := PostConsultar('trabajo=pt&consulta=recompila&simbolo=TFoo&proyecto=App.dproj', LCodigo);
  Assert.Contains(LHtml, 'a change to TFoo');
  Assert.Contains(LHtml, 'Dos.pas</code></td><td><code>TFoo</code>');
end;

procedure TTestsMcpPastree.PaginaRechazaSinLanzarNada;
var
  LCodigo: Integer;
  LHtml: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt']);
  LHtml := PostConsultar('trabajo=pt&consulta=referencias&simbolo=a%3Bdel', LCodigo);
  Assert.AreEqual(400, LCodigo);
  Assert.Contains(LHtml, 'nombre de Delphi');
  LHtml := PostConsultar('trabajo=pt&consulta=renombrado&simbolo=TFoo.Bar&nuevo=No.Vale', LCodigo);
  Assert.AreEqual(400, LCodigo);
  Assert.Contains(LHtml, 'nombre nuevo');
  LHtml := PostConsultar('trabajo=otro&consulta=referencias&simbolo=TFoo', LCodigo);
  Assert.AreEqual(400, LCodigo);
  Assert.Contains(LHtml, 'no está autorizado');
  LHtml := PostConsultar('trabajo=pt&consulta=referencias&simbolo=TFoo&proyecto=..%5CFuera.dproj', LCodigo);
  Assert.AreEqual(400, LCodigo);
  Assert.Contains(LHtml, 'uno de los del trabajo');
  Assert.IsFalse(TFile.Exists(FMarca), 'ningún rechazo lanza pastree');
end;

procedure TTestsMcpPastree.SinConfiguracionCargadaLoDice;
begin
  QuitarConfiguracion;
  Assert.IsTrue(Llamar('pastree_referencias', '{"root":"pt","symbol":"TFoo"}').Contains('ha cargado su configuraci'));
end;

procedure TTestsMcpPastree.ApagadoRechazaYExplicaComoActivarlo;
var
  LRespuesta: string;
begin
  Configurar([]);
  LRespuesta := Llamar('pastree_referencias', '{"root":"pt","symbol":"TFoo","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('PastreeActivo=1'), 'dice cómo activarlo: ' + LRespuesta);
  Assert.IsFalse(TFile.Exists(FMarca), 'apagado no lanza nada');
end;

procedure TTestsMcpPastree.SinEjecutableOSinAutorizarSeRechaza;
var
  LRespuesta: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + TPath.Combine(Raiz, 'no-existe.exe'), 'PastreeTrabajos=pt']);
  LRespuesta := Llamar('pastree_impacto', '{"root":"pt","symbol":"TFoo","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('PastreeExe'), 'ejecutable inexistente: ' + LRespuesta);

  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=otro']);
  LRespuesta := Llamar('pastree_impacto', '{"root":"pt","symbol":"TFoo","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('autorizado para'), 'trabajo sin autorizar: ' + LRespuesta);
  Assert.IsFalse(TFile.Exists(FMarca), 'sin autorización no se lanza');
end;

procedure TTestsMcpPastree.SinConfirmarSoloHaceVistaPrevia;
var
  LRespuesta: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt']);
  LRespuesta := Llamar('pastree_referencias', '{"root":"pt","symbol":"TFoo"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('Vista previa'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('confirmar=1'), LRespuesta);
  Assert.IsFalse(TFile.Exists(FMarca), 'la vista previa no ejecuta pastree');
end;

procedure TTestsMcpPastree.ConConfirmarLanzaPastreeYDevuelveSuRespuesta;
var
  LRespuesta: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos= pt ']);
  LRespuesta := Llamar('pastree_referencias', '{"root":"pt","symbol":"TFoo.Bar","limit":50,"confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(TFile.Exists(FMarca), 'se ejecutó pastree');
  Assert.IsTrue(LRespuesta.Contains('pt.groupproj'), 'sobre el grupo de los proyectos del trabajo: ' + LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('references {\"symbol\":\"TFoo.Bar\"'), 'la herramienta y el JSON van en el script: ' + LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('\"limit\":50'), 'el límite entero llega como número: ' + LRespuesta);
end;

procedure TTestsMcpPastree.RenombrarAvisaDeQueNoEscribeNada;
var
  LRespuesta: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt']);
  LRespuesta := Llamar('pastree_renombrar', '{"root":"pt","symbol":"TFoo.Bar","new_name":"Baz","kind":"routine","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('rename_plan {\"symbol\":\"TFoo.Bar\",\"new_name\":\"Baz\"'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('No se ha escrito nada'), 'avisa de que es solo un plan: ' + LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('pastree-aplicar-renombrado.ps1'), 'y de cómo aplicarlo');
  Assert.IsTrue(Llamar('pastree_renombrar', '{"root":"pt","symbol":"TFoo.Bar"}').Contains('new_name'), 'new_name es obligatorio');
end;

procedure TTestsMcpPastree.ConsultarSoloAceptaHerramientasDeLectura;
var
  LRespuesta: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt']);
  LRespuesta := Llamar('pastree_consultar', '{"root":"pt","herramienta":"compile","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('permitida'), LRespuesta);
  Assert.IsFalse(TFile.Exists(FMarca), 'una herramienta no permitida no lanza nada');
  LRespuesta := Llamar('pastree_consultar', '{"root":"pt","herramienta":"callers","argumentos":"no es json","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('objeto JSON'), LRespuesta);
  LRespuesta := Llamar('pastree_consultar', '{"root":"pt","herramienta":"callers","argumentos":"{\"symbol\":\"TFoo\",\"depth\":2}","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('callers {\"symbol\":\"TFoo\",\"depth\":2}'), 'los argumentos JSON pasan tal cual: ' + LRespuesta);
end;

procedure TTestsMcpPastree.ImpactoPideDiffOSimbolos;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt']);
  Assert.IsTrue(Llamar('pastree_impacto', '{"root":"pt","confirmar":"1"}').Contains('Indica diff'));
  Assert.IsTrue(Llamar('pastree_impacto', '{"root":"pt","symbols":"TFoo.A, TFoo.B","depth":2,"confirmar":"1"}')
    .Contains('impact {\"symbols\":[\"TFoo.A\",\"TFoo.B\"]'), 'varios símbolos como lista');
end;

procedure TTestsMcpPastree.ElProyectoPedidoDebeSerUnoDeLaRaiz;
var
  LRespuesta: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FFalso, 'PastreeTrabajos=pt']);
  LRespuesta := Llamar('pastree_referencias', '{"root":"pt","symbol":"TFoo","proyecto":"Otro.dproj","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('Otro.dproj'), 'acepta otro de la raíz: ' + LRespuesta);
  LRespuesta := Llamar('pastree_referencias', '{"root":"pt","symbol":"TFoo","proyecto":"..\\Fuera.dproj","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true') and LRespuesta.Contains('uno de los del trabajo'),
    'una ruta o un archivo ajeno se rechaza: ' + LRespuesta);
end;

procedure TTestsMcpPastree.ElGrupoPastreeEsOpcional;
begin
  Assert.AreEqual('pastree', TCatalogoHerramientas.Grupo('pastree_referencias'));
  Assert.IsTrue(TModulos.Compilado('pastree'), 'las pruebas se compilan con todos los grupos');
  Assert.AreEqual('', TModulos.ErrorConfiguracion('basico,pastree'), 'pastree es un grupo válido de Modulos');
end;

procedure TTestsMcpPastree.LeerReferenciasEntiendeLaSalidaDePastree;
var
  LReferencias: TReferenciasPastree;
begin
  LReferencias := TPastree.LeerReferencias(SalidaReferencias);
  Assert.IsTrue(LReferencias.Correcto, LReferencias.Motivo);
  Assert.StartsWith('TFoo.Bar (procedure) declared at Uno.pas:10', LReferencias.Declaracion);
  Assert.AreEqual(3, Integer(Length(LReferencias.Usos)));
  Assert.AreEqual('Uno.pas', LReferencias.Usos[0].Ruta);
  Assert.AreEqual(20, LReferencias.Usos[0].Linea);
  Assert.AreEqual('Bar;', LReferencias.Usos[0].Texto);
  Assert.AreEqual('TFoo.Hacer', LReferencias.Usos[0].Rutina);
  Assert.AreEqual('sub\Dos.Tests.pas', LReferencias.Usos[2].Ruta);
  Assert.AreEqual('TPrueba.Algo', LReferencias.Usos[2].Rutina, 'la rutina cambia con el archivo');
  Assert.AreEqual(1, Integer(Length(LReferencias.SinResolver)), 'lo de «not counted above» va aparte');
  Assert.AreEqual('otros\Fuera.pas', LReferencias.SinResolver[0].Ruta);
  Assert.AreEqual(3, LReferencias.SinResolver[0].Linea);
  Assert.Contains(LReferencias.Notas, '4 more', 'las líneas que no son usos van a las notas');
end;

procedure TTestsMcpPastree.LeerReferenciasRechazaUnNombreAmbiguo;
var
  LReferencias: TReferenciasPastree;
begin
  LReferencias := TPastree.LeerReferencias(SalidaAmbigua);
  Assert.IsFalse(LReferencias.Correcto);
  Assert.Contains(LReferencias.Motivo, 'TOtra.Bar', 'el motivo es lo que dijo pastree, con las declaraciones');
  Assert.AreEqual(0, Integer(Length(LReferencias.Usos)));
  Assert.IsFalse(TPastree.LeerReferencias('').Correcto);
end;

procedure TTestsMcpPastree.FindUsagesPorDefectoUsaElIndiceSinLanzarPastree;
var
  LRespuesta: string;
begin
  // Aunque pastree esté encendido, con su ejecutable y el trabajo autorizado: sin motor=pastree responde el índice.
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FReferencias, 'PastreeTrabajos=pt']);
  ResponderReferencias(SalidaReferencias);
  LRespuesta := Llamar('find_usages', '{"name":"Uno","root":"pt"}');
  Assert.Contains(LRespuesta, '"motor":"nativo"');
  Assert.Contains(Llamar('find_usages', '{"name":"Uno","root":"pt","motor":"nativo","confirmar":"1"}'), '"motor":"nativo"');
  Assert.IsFalse(TFile.Exists(FMarca), 'el índice no lanza pastree');
end;

procedure TTestsMcpPastree.FindUsagesConPastreeSinConfirmarSoloHaceVistaPrevia;
var
  LRespuesta: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FReferencias, 'PastreeTrabajos=pt']);
  ResponderReferencias(SalidaReferencias);
  LRespuesta := Llamar('find_usages', '{"name":"TFoo.Bar","root":"pt","motor":"pastree"}');
  Assert.Contains(LRespuesta, '"isError":false');
  Assert.Contains(LRespuesta, 'Vista previa');
  Assert.Contains(LRespuesta, 'confirmar=1');
  Assert.Contains(LRespuesta, '"vista_previa":true');
  Assert.Contains(LRespuesta, 'App.dproj', 'dice sobre qué proyecto lo lanzaría: ' + LRespuesta);
  Assert.IsFalse(TFile.Exists(FMarca), 'sin confirmar no se lanza pastree');
end;

procedure TTestsMcpPastree.FindUsagesConPastreeYConfirmarLanzaPastree;
var
  LRespuesta, LP: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FReferencias, 'PastreeTrabajos=pt']);
  // Con dos proyectos en el trabajo, pastree analiza un grupo generado en datos\pastree y da las rutas absolutas (son relativas a la
  // carpeta del grupo, y los archivos están fuera de ella), como el pastree real.
  LP := IncludeTrailingPathDelimiter(TPath.Combine(Raiz, 'p'));
  ResponderReferencias(SalidaReferencias.Replace(sLineBreak + 'Uno.pas', sLineBreak + LP + 'Uno.pas')
    .Replace('sub\Dos.Tests.pas', LP + 'sub\Dos.Tests.pas').Replace('  otros\', '  ' + LP + 'otros\'));
  LRespuesta := Llamar('find_usages', '{"name":"TFoo.Bar","root":"pt","motor":"pastree","confirmar":"1"}');
  Assert.IsTrue(TFile.Exists(FMarca), 'con confirmar=1 se lanza pastree');
  Assert.Contains(LRespuesta, '"isError":false');
  Assert.Contains(LRespuesta, '"motor":"pastree"');
  Assert.Contains(LRespuesta, '"total_archivos":2');
  Assert.Contains(LRespuesta, 'declared at Uno.pas:10');
  Assert.Contains(LRespuesta, TPath.Combine(Raiz, 'p\sub\Dos.Tests.pas').Replace('\', '\\'),
    'rutas absolutas, desde la carpeta del proyecto: ' + LRespuesta);
  Assert.Contains(LRespuesta, '"tipo":"test"', 'el tipo de uso sale igual que con el índice');
  Assert.Contains(LRespuesta, '"sin_resolver":[{', 'lo que pastree no resuelve, aparte');
  Assert.Contains(LRespuesta, 'Fuera.pas');

  LRespuesta := Llamar('find_usages', '{"name":"TFoo.Bar","root":"pt","motor":"pastree","confirmar":"1","limit":1,"offset":1}');
  Assert.Contains(LRespuesta, '"mostrados":1');
  Assert.Contains(LRespuesta, 'Dos.Tests.pas', 'offset y limit paginan los archivos de pastree');
  Assert.DoesNotContain(LRespuesta, 'p\\Uno.pas', 'el primero queda fuera de la página');
end;

procedure TTestsMcpPastree.FindUsagesConPastreeExigeElEjecutableYQueEsteEncendido;
const
  Pedir = '{"name":"TFoo.Bar","root":"pt","motor":"pastree","confirmar":"1"}';
var
  LRespuesta: string;
begin
  // Apagado.
  Configurar(['PastreeExe=' + FReferencias, 'PastreeTrabajos=pt']);
  ResponderReferencias(SalidaReferencias);
  LRespuesta := Llamar('find_usages', Pedir);
  Assert.Contains(LRespuesta, '"isError":true');
  Assert.Contains(LRespuesta, 'apagado', LRespuesta);
  // Encendido, pero sin el ejecutable.
  Configurar(['PastreeActivo=1', 'PastreeExe=' + TPath.Combine(Raiz, 'no-existe.exe'), 'PastreeTrabajos=pt']);
  LRespuesta := Llamar('find_usages', Pedir);
  Assert.Contains(LRespuesta, '"isError":true');
  Assert.Contains(LRespuesta, 'no-existe.exe', 'nombra el ejecutable que falta: ' + LRespuesta);
  Configurar(['PastreeActivo=1', 'PastreeTrabajos=pt']);
  Assert.Contains(Llamar('find_usages', Pedir), 'PastreeExe vac', 'sin PastreeExe lo dice');
  // Sin autorizar el trabajo.
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FReferencias, 'PastreeTrabajos=otro']);
  Assert.Contains(Llamar('find_usages', Pedir), 'autorizado');
  // Argumentos que pastree no admite.
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FReferencias, 'PastreeTrabajos=pt']);
  Assert.Contains(Llamar('find_usages', '{"name":"TFoo.Bar","motor":"pastree","confirmar":"1"}'), 'necesita root');
  Assert.Contains(Llamar('find_usages', '{"name":"TFoo.Bar","root":"pt","folder":"p","motor":"pastree","confirmar":"1"}'),
    'folder solo vale');
  Assert.Contains(Llamar('find_usages', '{"name":"Uno","motor":"auto"}'), 'motor debe ser', 'ya no hay auto');
  Assert.IsFalse(TFile.Exists(FMarca), 'en ningún caso se lanzó pastree');
end;

procedure TTestsMcpPastree.FindUsagesConPastreeDevuelveSuErrorSinCaerAlIndice;
var
  LRespuesta: string;
begin
  Configurar(['PastreeActivo=1', 'PastreeExe=' + FReferencias, 'PastreeTrabajos=pt']);
  ResponderReferencias(SalidaAmbigua);
  LRespuesta := Llamar('find_usages', '{"name":"Bar","root":"pt","motor":"pastree","confirmar":"1"}');
  Assert.IsTrue(TFile.Exists(FMarca), 'se lanzó pastree');
  Assert.Contains(LRespuesta, '"isError":true', 'lo pedido era pastree: no responde el índice en su lugar');
  Assert.Contains(LRespuesta, 'TOtra.Bar', 'el error de pastree llega entero, con las declaraciones: ' + LRespuesta);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMcpPastree);

end.