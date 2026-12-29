// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.McpEsenciales;

// Carga perezosa de las herramientas MCP: con «esenciales» tools/list anuncia solo el juego esencial, y el resto se alcanza
// con catalogo, ayuda_herramienta y usar. Se comprueba que usar ejecuta la herramienta real con sus mismas reglas (módulos
// del cliente y auditoría a su nombre) y que no abre ningún atajo.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsMcpEsenciales = class
  strict private
    FCarpeta: string;
    function Llamar(const ACuerpo, AModulos, AHerramientas: string): string;
    function Usar(const AArgumentos: string; const AModulos: string = ''): string;
    function Texto(const ARespuesta: string): string;
    function Nombres(const ARespuesta: string; out AHaySiguiente: Boolean): TArray<string>;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure CadaEsencialEstaEnElCatalogo;
    [Test] procedure ConEsencialesSoloSeAnuncianLasEsenciales;
    [Test] procedure SinPedirloSeAnuncianTodas;
    [Test] procedure UsarEjecutaLaHerramientaRealYLaAuditaASuNombre;
    [Test] procedure UsarAdmiteLosArgumentosComoTextoJson;
    [Test] procedure UsarRechazaLoQueNoEsUnaLlamadaValida;
    [Test] procedure UsarRespetaLosModulosDelCliente;
    [Test] procedure UnaHerramientaDesconocidaPorUsarSigueSiendoDesconocida;
    [Test] procedure LaAyudaDaParametrosRiesgoYEjemplo;
    [Test] procedure LaAyudaDeUnNombreQueNoExisteSugiereParecidas;
    [Test] procedure LasInstruccionesExplicanElFlujoSoloConEsenciales;
    [Test] procedure ElCatalogoNoProponeLoQueElClienteNoPuedeLlamar;
    [Test] procedure LaAyudaAvisaSiElClienteNoPuedeLlamarla;
    [Test] procedure ElCatalogoEncuentraPorFormasDeLaMismaPalabra;
    [Test] procedure ElCatalogoNoAciertaEnMitadDeUnaPalabra;
    [Test] procedure CadaPasoDeCadaPerfilEsUnaHerramientaQueExiste;
    [Test] procedure SinNombreSeListanLosPerfiles;
    [Test] procedure UnPerfilDaSusPasosEnOrdenYMarcaLasEsenciales;
    [Test] procedure UnPerfilQueNoExisteDiceCualesHay;
    [Test] procedure ElPerfilNoProponeLoQueElClienteNoPuedeLlamar;
    [Test] procedure CadaPerfilEsTambienUnPrompt;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.AuditoriaMcp,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.PerfilesTrabajo,
  MiGuguel.Web.Mcp;

const
  RutaDllRelativa = '..\sqlite3.dll';
  PedirLista = '{"jsonrpc":"2.0","id":1,"method":"tools/list"}';

procedure TTestsMcpEsenciales.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-esenciales-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

procedure TTestsMcpEsenciales.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsMcpEsenciales.Llamar(const ACuerpo, AModulos, AHerramientas: string): string;
var
  LEstado: Integer;
begin
  Result := TServidorMcp.Procesar(ACuerpo, AModulos, 'test-cliente', AHerramientas, LEstado);
  Assert.AreEqual(200, LEstado, Result);
end;

function TTestsMcpEsenciales.Usar(const AArgumentos, AModulos: string): string;
begin
  Result := Llamar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"usar","arguments":' + AArgumentos + '}}',
    AModulos, 'esenciales');
end;

function TTestsMcpEsenciales.Texto(const ARespuesta: string): string;
var
  LRaiz: TJSONValue;
begin
  Result := '';
  LRaiz := TJSONObject.ParseJSONValue(ARespuesta);
  try
    if LRaiz <> nil then
      Result := LRaiz.GetValue<string>('result.content[0].text', '');
  finally
    LRaiz.Free;
  end;
end;

function TTestsMcpEsenciales.Nombres(const ARespuesta: string; out AHaySiguiente: Boolean): TArray<string>;
var
  LRaiz, LValor: TJSONValue;
  LLista: TJSONArray;
  I: Integer;
begin
  Result := [];
  AHaySiguiente := False;
  LRaiz := TJSONObject.ParseJSONValue(ARespuesta);
  try
    Assert.IsNotNull(LRaiz, ARespuesta);
    LLista := LRaiz.GetValue<TJSONArray>('result.tools');
    SetLength(Result, LLista.Count);
    for I := 0 to LLista.Count - 1 do
      Result[I] := LLista.Items[I].GetValue<string>('name');
    AHaySiguiente := LRaiz.TryGetValue<TJSONValue>('result.nextCursor', LValor);
  finally
    LRaiz.Free;
  end;
end;

procedure TTestsMcpEsenciales.CadaEsencialEstaEnElCatalogo;
var
  LNombre: string;
  LFicha: TFichaHerramienta;
begin
  for LNombre in TCatalogoHerramientas.Esenciales do
    Assert.IsTrue(TCatalogoHerramientas.Buscar(LNombre, LFicha), LNombre + ' es esencial y no tiene ficha');
  Assert.IsTrue(TCatalogoHerramientas.EsEsencial('usar'));
  Assert.IsFalse(TCatalogoHerramientas.EsEsencial('unidades_dios'));
  for LNombre in TCatalogoHerramientas.DeOperacion do
    Assert.IsTrue(TCatalogoHerramientas.Buscar(LNombre, LFicha), LNombre + ' es de operación y no tiene ficha');
  Assert.IsTrue(TCatalogoHerramientas.EsDeOperacion('compactar_base'));
  Assert.IsFalse(TCatalogoHerramientas.EsDeOperacion('search_code'));
end;

procedure TTestsMcpEsenciales.ConEsencialesSoloSeAnuncianLasEsenciales;
var
  LNombres: TArray<string>;
  LNombre: string;
  LHaySiguiente: Boolean;
begin
  LNombres := Nombres(Llamar(PedirLista, '', 'esenciales'), LHaySiguiente);
  Assert.AreEqual(Integer(Length(TCatalogoHerramientas.Esenciales)), Integer(Length(LNombres)), 'ni una de mas ni una de menos');
  Assert.IsFalse(LHaySiguiente, 'caben en una pagina');
  for LNombre in LNombres do
    Assert.IsTrue(TCatalogoHerramientas.EsEsencial(LNombre), LNombre + ' no es esencial');
  Assert.IsTrue(MatchStr('usar', LNombres) and MatchStr('ayuda_herramienta', LNombres) and MatchStr('catalogo', LNombres),
    'las tres de entrada estan');
end;

procedure TTestsMcpEsenciales.SinPedirloSeAnuncianTodas;
var
  LNombres: TArray<string>;
  LHaySiguiente: Boolean;
begin
  // Sin configuracion cargada (solo en las pruebas; con ella, el valor por defecto es esenciales) se anuncian todas, paginadas.
  LNombres := Nombres(Llamar(PedirLista, '', ''), LHaySiguiente);
  Assert.IsTrue(LHaySiguiente, 'la lista completa no cabe en una pagina');
  Assert.IsTrue(Length(LNombres) > Length(TCatalogoHerramientas.Esenciales));
  // «todas» en la URL manda aunque la clave dijera otra cosa.
  LNombres := Nombres(Llamar(PedirLista, '', 'todas'), LHaySiguiente);
  Assert.IsTrue(LHaySiguiente);
end;

procedure TTestsMcpEsenciales.UsarEjecutaLaHerramientaRealYLaAuditaASuNombre;
var
  LRespuesta: string;
begin
  LRespuesta := Usar('{"herramienta":"modulos_activos"}');
  Assert.IsFalse(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(Pos('basico', Texto(LRespuesta)) > 0, 'es la respuesta de modulos_activos: ' + Texto(LRespuesta));
  Assert.AreEqual(1, Integer(Length(TAuditoriaMcp.Listar('modulos_activos', '', 10))), 'la auditoria nombra la herramienta real');
  Assert.AreEqual(0, Integer(Length(TAuditoriaMcp.Listar('usar', '', 10))), 'y no el envoltorio');
end;

procedure TTestsMcpEsenciales.UsarAdmiteLosArgumentosComoTextoJson;
var
  LTexto: string;
begin
  LTexto := Texto(Usar('{"herramienta":"ayuda_herramienta","argumentos":"{\"nombre\":\"catalogo\"}"}'));
  Assert.IsTrue(Pos('## catalogo', LTexto) > 0, LTexto);
  LTexto := Texto(Usar('{"herramienta":"ayuda_herramienta","argumentos":{"nombre":"catalogo"}}'));
  Assert.IsTrue(Pos('## catalogo', LTexto) > 0, 'y como objeto: ' + LTexto);
end;

procedure TTestsMcpEsenciales.UsarRechazaLoQueNoEsUnaLlamadaValida;
begin
  Assert.IsTrue(Usar('{}').Contains('"isError":true'), 'sin herramienta');
  Assert.IsTrue(Usar('{"herramienta":"usar","argumentos":{"herramienta":"catalogo"}}').Contains('"isError":true'),
    'no se llama a si misma');
  Assert.IsTrue(Usar('{"herramienta":"catalogo","argumentos":"esto no es json"}').Contains('"isError":true'),
    'argumentos que no son un objeto');
  Assert.AreEqual(3, Integer(Length(TAuditoriaMcp.Listar('usar', 'error', 10))), 'los tres intentos quedan anotados');
end;

procedure TTestsMcpEsenciales.UsarRespetaLosModulosDelCliente;
var
  LEventos: TArray<TEventoAuditoria>;
begin
  // enviar es del grupo coordinacion: un cliente que solo pidio calidad tampoco llega a ella por usar.
  Assert.IsTrue(Usar('{"herramienta":"enviar","argumentos":{"from":"a","to":"b","text":"hola"}}', 'calidad')
    .Contains('"isError":true'));
  LEventos := TAuditoriaMcp.Listar('enviar', '', 10);
  Assert.AreEqual(1, Integer(Length(LEventos)));
  Assert.AreEqual('rechazada', LEventos[0].Resultado);
end;

procedure TTestsMcpEsenciales.UnaHerramientaDesconocidaPorUsarSigueSiendoDesconocida;
var
  LRespuesta: string;
begin
  LRespuesta := Usar('{"herramienta":"no_existe_esta"}');
  Assert.IsTrue(LRespuesta.Contains('"error"'), LRespuesta);
  Assert.AreEqual(1, Integer(Length(TAuditoriaMcp.Listar('no_existe_esta', 'desconocida', 10))));
end;

procedure TTestsMcpEsenciales.LaAyudaDaParametrosRiesgoYEjemplo;
var
  LTexto: string;
begin
  LTexto := Texto(Usar('{"herramienta":"ayuda_herramienta","argumentos":{"nombre":"find_usages, compactar_base"}}'));
  Assert.IsTrue(Pos('## find_usages', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('## compactar_base', LTexto) > 0, 'admite varios nombres: ' + LTexto);
  Assert.IsTrue(Pos('Riesgo: low', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('obligatorio', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('Ejemplo con usar: {"herramienta":"find_usages"', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('"confirmar":"1"', LTexto) > 0, 'compactar_base pide confirmar: ' + LTexto);
  Assert.IsTrue(Pos('Es una de las esenciales', LTexto) > 0, LTexto);
end;

procedure TTestsMcpEsenciales.LaAyudaDeUnNombreQueNoExisteSugiereParecidas;
var
  LTexto: string;
begin
  LTexto := Texto(Usar('{"herramienta":"ayuda_herramienta","argumentos":{"nombre":"usages"}}'));
  Assert.IsTrue(Pos('No hay ninguna herramienta', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('find_usages', LTexto) > 0, LTexto);
end;

procedure TTestsMcpEsenciales.LasInstruccionesExplicanElFlujoSoloConEsenciales;
const
  Inicializar = '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}';
begin
  Assert.IsTrue(Pos('ayuda_herramienta', Llamar(Inicializar, '', 'esenciales')) > 0);
  Assert.IsFalse(Pos('ayuda_herramienta', Llamar(Inicializar, '', '')) > 0, 'con todas a la vista no hace falta');
  // Las instrucciones solo nombran lo que el cliente puede llamar: sin calidad ni revision no hay compilar_unidad ni
  // antes_de_cambiar, y sin coordinacion no se le explica el buzon.
  Assert.IsTrue(Pos('compilar_unidad', Llamar(Inicializar, '', 'esenciales')) > 0);
  Assert.IsFalse(Pos('compilar_unidad', Llamar(Inicializar, 'equipo', 'esenciales')) > 0, 'calidad no esta entre sus modulos');
  Assert.IsFalse(Pos('antes_de_cambiar', Llamar(Inicializar, 'equipo', 'esenciales')) > 0);
  Assert.IsTrue(Pos('impact', Llamar(Inicializar, 'equipo', 'esenciales')) > 0, 'impact es basico: siempre esta');
  Assert.IsFalse(Pos('registrar_sesion', Llamar(Inicializar, 'equipo', 'esenciales')) > 0);
  Assert.IsTrue(Pos('registrar_sesion', Llamar(Inicializar, 'coordinacion', '')) > 0);
end;

procedure TTestsMcpEsenciales.ElCatalogoNoProponeLoQueElClienteNoPuedeLlamar;
const
  Pedir = '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"catalogo","arguments":{"tarea":"mandar un mensaje a otra sesion"}}}';
  // Un cliente que intenta ampliar sus modulos con el argumento interno: el servidor lo pisa con los de la URL.
  PedirTrampa = '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"catalogo","arguments":' +
    '{"tarea":"mandar un mensaje a otra sesion","_modulos":"coordinacion"}}}';
begin
  Assert.IsTrue(Pos('- enviar', Texto(Llamar(Pedir, '', ''))) > 0, 'sin restriccion, enviar sale');
  Assert.IsFalse(Pos('- enviar', Texto(Llamar(Pedir, 'calidad', ''))) > 0,
    'enviar es de coordinacion: a un cliente que solo pidio calidad no se le propone');
  Assert.IsFalse(Pos('- enviar', Texto(Llamar(PedirTrampa, 'calidad', ''))) > 0, 'el argumento interno no lo pone el cliente');
end;

procedure TTestsMcpEsenciales.LaAyudaAvisaSiElClienteNoPuedeLlamarla;
const
  Pedir = '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"ayuda_herramienta","arguments":{"nombre":"enviar"}}}';
begin
  Assert.IsFalse(Pos('Aviso:', Texto(Llamar(Pedir, '', ''))) > 0);
  Assert.IsTrue(Pos('Aviso:', Texto(Llamar(Pedir, 'calidad', ''))) > 0, Texto(Llamar(Pedir, 'calidad', '')));
end;

procedure TTestsMcpEsenciales.ElCatalogoEncuentraPorFormasDeLaMismaPalabra;
var
  LTexto: string;
begin
  // «usan» y «uso» no comparten principio de cinco letras, y «usages» esta en ingles en el nombre.
  LTexto := Texto(Llamar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"catalogo","arguments":' +
    '{"tarea":"que herramientas no se usan"}}}', '', ''));
  Assert.IsTrue(Pos('- uso_herramientas', LTexto) > 0, LTexto);
  LTexto := Texto(Llamar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"catalogo","arguments":' +
    '{"tarea":"donde se usa un identificador"}}}', '', ''));
  Assert.IsTrue(Pos('- find_usages', LTexto) > 0, LTexto);
end;

procedure TTestsMcpEsenciales.ElCatalogoNoAciertaEnMitadDeUnaPalabra;
var
  LTexto: string;
begin
  // «git» esta dentro de «digital» o «registrar», y antes puntuaba: una tarea que solo dice eso no debe traer el buzon.
  LTexto := Texto(Llamar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"catalogo","arguments":' +
    '{"tarea":"git"}}}', '', ''));
  Assert.IsFalse(Pos('- registrar_sesion', LTexto) > 0, LTexto);
end;

procedure TTestsMcpEsenciales.CadaPasoDeCadaPerfilEsUnaHerramientaQueExiste;
var
  LPerfil, LOtro: TPerfilTrabajo;
  LPaso: TPasoPerfil;
  LFicha: TFichaHerramienta;
  LVeces: Integer;
begin
  Assert.AreEqual(6, Integer(Length(TPerfilesTrabajo.Todos)));
  for LPerfil in TPerfilesTrabajo.Todos do
  begin
    Assert.AreEqual(LowerCase(LPerfil.Nombre), LPerfil.Nombre, 'el nombre se pide en minusculas');
    Assert.IsTrue((LPerfil.Titulo <> '') and (LPerfil.Cuando <> ''), LPerfil.Nombre + ' sin titulo o sin cuando');
    Assert.IsTrue(Length(LPerfil.Pasos) >= 5, LPerfil.Nombre + ' tiene muy pocos pasos');
    LVeces := 0;
    for LOtro in TPerfilesTrabajo.Todos do
      if LOtro.Nombre = LPerfil.Nombre then
        Inc(LVeces);
    Assert.AreEqual(1, LVeces, LPerfil.Nombre + ' esta repetido');
    for LPaso in LPerfil.Pasos do
    begin
      Assert.IsTrue(TCatalogoHerramientas.Buscar(LPaso.Herramienta, LFicha),
        'el perfil ' + LPerfil.Nombre + ' nombra una herramienta que no existe: ' + LPaso.Herramienta);
      Assert.IsTrue(LPaso.Para <> '', LPaso.Herramienta + ' sin explicacion en ' + LPerfil.Nombre);
    end;
  end;
end;

procedure TTestsMcpEsenciales.SinNombreSeListanLosPerfiles;
var
  LTexto: string;
  LPerfil: TPerfilTrabajo;
begin
  LTexto := Texto(Usar('{"herramienta":"perfil_de_trabajo"}'));
  for LPerfil in TPerfilesTrabajo.Todos do
    Assert.IsTrue(Pos('- ' + LPerfil.Nombre + ':', LTexto) > 0, LPerfil.Nombre + ' no sale: ' + LTexto);
  Assert.IsTrue(TCatalogoHerramientas.EsEsencial('perfil_de_trabajo'), 'tiene que estar a la vista para que se pida');
end;

procedure TTestsMcpEsenciales.UnPerfilDaSusPasosEnOrdenYMarcaLasEsenciales;
var
  LTexto: string;
begin
  LTexto := Texto(Usar('{"herramienta":"perfil_de_trabajo","argumentos":{"nombre":"Depurar"}}'));
  Assert.IsTrue(Pos('1. explicar_error:', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('2. errores_recientes:', LTexto) > Pos('1. explicar_error:', LTexto), 'en el orden de la tabla');
  Assert.IsTrue(Pos('[esencial]', LTexto) > 0, 'explicar_error es esencial');
  Assert.IsTrue(Pos('[pide confirmar=1]', LTexto) > 0, 'compilar_unidad pide confirmar');
  Assert.IsFalse(Pos('No disponibles', LTexto) > 0, 'con todos los grupos no falta ninguna: ' + LTexto);
end;

procedure TTestsMcpEsenciales.UnPerfilQueNoExisteDiceCualesHay;
var
  LRespuesta: string;
begin
  LRespuesta := Usar('{"herramienta":"perfil_de_trabajo","argumentos":{"nombre":"cocinar"}}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'));
  Assert.IsTrue(Pos('legado', Texto(LRespuesta)) > 0, Texto(LRespuesta));
end;

procedure TTestsMcpEsenciales.ElPerfilNoProponeLoQueElClienteNoPuedeLlamar;
var
  LTexto: string;
begin
  // El perfil equipo vive de coordinacion y equipo: a un cliente que solo pidio calidad se le dice que no las tiene.
  LTexto := Texto(Usar('{"herramienta":"perfil_de_trabajo","argumentos":{"nombre":"equipo"}}', 'calidad'));
  Assert.IsFalse(Pos('. enviar:', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('No disponibles', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('enviar (coordinacion)', LTexto) > 0, LTexto);
end;

procedure TTestsMcpEsenciales.CadaPerfilEsTambienUnPrompt;
var
  LLista, LPrompt: string;
  LPerfil: TPerfilTrabajo;
begin
  LLista := Llamar('{"jsonrpc":"2.0","id":1,"method":"prompts/list"}', '', '');
  for LPerfil in TPerfilesTrabajo.Todos do
    Assert.IsTrue(Pos('"perfil_' + LPerfil.Nombre + '"', LLista) > 0, LPerfil.Nombre + ' no esta en prompts/list');
  LPrompt := Llamar('{"jsonrpc":"2.0","id":1,"method":"prompts/get","params":{"name":"perfil_legado","arguments":{"root":"tienda"}}}',
    '', '');
  Assert.IsTrue(Pos('nombre=legado', LPrompt) > 0, LPrompt);
  Assert.IsTrue(Pos('root=tienda', LPrompt) > 0, LPrompt);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMcpEsenciales);

end.
