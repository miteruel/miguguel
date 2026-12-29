// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.GuguLlmMcp;

// Pruebas, a traves del servidor (tools/call), de las herramientas MCP de GuGu-LLM. Trabajan sobre una base temporal y
// una configuracion falsa con GuguLlm encendido o apagado. Los textos de respuesta salen escapados en JSON: las
// comprobaciones usan fragmentos ASCII.

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Nucleo.Contratos;

type
  /// <summary>Configuracion falsa: solo importa GuguLlm.</summary>
  TConfiguracionGuguLlm = class(TInterfacedObject, IConfiguracion)
  public
    Activo: Boolean;
    ClaveEnMcp: Boolean;
    function Puerto: Integer;
    function GuguPuerto: Integer;
    function SemanticaActiva: Boolean;
    function NombreGugu: string;
    function SoloLectura: Boolean;
    function GuguMensajes: Boolean;
    function GuguLlm: Boolean;
    function GuguLlmClaveEnMcp: Boolean;
  end;

  [TestFixture]
  TTestsGuguLlmMcp = class
  strict private
    FCarpeta: string;
    FConfiguracion: TConfiguracionGuguLlm;
    /// <summary>Token de "claude" (la parte que crea la sesi?n). Llamar lo a?ade a los argumentos si FUsarToken.</summary>
    FToken: string;
    FUsarToken: Boolean;
    function Llamar(const AHerramienta, AArgumentos: string): string;
    function AbrirSesion(out AId, AClave: string): string;
    function LlamarSinToken(const AHerramienta, AArgumentos: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ConGuguLlmApagadoLasHerramientasSeNiegan;
    [Test] procedure SeAbreUnaSesionYLaClaveSoloSaleUnaVez;
    [Test] procedure UnoEnviaYElOtroRecibeUnaSolaVez;
    [Test] procedure QuienNoEsParteNoLeeLosSobres;
    [Test] procedure EnviarSinTextoNiDatosEsError;
    [Test] procedure UnSobreDeDatosSeEnviaYSeRecibe;
    [Test] procedure UnSobreAjenoValidoSeAceptaYUnoAlteradoSeRechaza;
    [Test] procedure ValidarSobreDistingueValidoYAlterado;
    [Test] procedure LaAuditoriaSeVerificaYAvisaSiSeRompe;
    [Test] procedure UnaSesionCerradaYaNoAdmiteSobres;
    [Test] procedure LaEntregaAUnaParejaQueNoExisteDiceElMotivoYElSobreQuedaGuardado;
    [Test] procedure LaClaveNoSaleDelMcpSiNoSeActiva;
    [Test] procedure UnaParteConTokenExigeElTokenEnTodasLasHerramientas;
    [Test] procedure LasHerramientasQueEscribenLlevanSuRasgo;
  end;

implementation

uses
  System.IOUtils,
  System.RegularExpressions,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.GuguLlm,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Nucleo.GuguLlmSobre,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.Servicios,
  MiGuguel.Web.Mcp;

const
  RutaDllRelativa = '..\sqlite3.dll';

function Json(const ATexto: string): string;
begin
  Result := ATexto.Replace('\', '\\').Replace('"', '\"');
end;

{ TConfiguracionGuguLlm }

function TConfiguracionGuguLlm.Puerto: Integer;
begin
  Result := 8080;
end;

function TConfiguracionGuguLlm.GuguPuerto: Integer;
begin
  Result := 0;
end;

function TConfiguracionGuguLlm.SemanticaActiva: Boolean;
begin
  Result := False;
end;

function TConfiguracionGuguLlm.NombreGugu: string;
begin
  Result := 'pruebas';
end;

function TConfiguracionGuguLlm.SoloLectura: Boolean;
begin
  Result := False;
end;

function TConfiguracionGuguLlm.GuguMensajes: Boolean;
begin
  Result := False;
end;

function TConfiguracionGuguLlm.GuguLlm: Boolean;
begin
  Result := Activo;
end;

function TConfiguracionGuguLlm.GuguLlmClaveEnMcp: Boolean;
begin
  Result := ClaveEnMcp;
end;

{ TTestsGuguLlmMcp }

procedure TTestsGuguLlmMcp.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-gugullmmcp-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  FConfiguracion := TConfiguracionGuguLlm.Create;
  FConfiguracion.Activo := True;
  FConfiguracion.ClaveEnMcp := True;
  FToken := '';
  FUsarToken := True;
  TServicios.FijarConfiguracion(FConfiguracion);
end;

procedure TTestsGuguLlmMcp.Limpiar;
begin
  TServicios.FijarConfiguracion(nil);
  FConfiguracion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsGuguLlmMcp.LlamarSinToken(const AHerramienta, AArgumentos: string): string;
var
  LAntes: Boolean;
begin
  LAntes := FUsarToken;
  FUsarToken := False;
  try
    Result := Llamar(AHerramienta, AArgumentos);
  finally
    FUsarToken := LAntes;
  end;
end;

function TTestsGuguLlmMcp.Llamar(const AHerramienta, AArgumentos: string): string;
var
  LEstado: Integer;
  LArgumentos: string;
begin
  LArgumentos := AArgumentos;
  // Casi todas las pruebas act?an como "claude", que tiene token: se le pone solo, salvo que la prueba lo evite.
  if FUsarToken and (FToken <> '') and LArgumentos.StartsWith('{') and (LArgumentos <> '{}') then
    LArgumentos := '{"token":"' + FToken + '",' + Copy(LArgumentos, 2, MaxInt)
  else if FUsarToken and (FToken <> '') and (LArgumentos = '{}') then
    LArgumentos := '{"token":"' + FToken + '"}';
  Result := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"' + AHerramienta +
    '","arguments":' + LArgumentos + '}}', LEstado);
  Assert.AreEqual(200, LEstado, AHerramienta + ': ' + Result);
  Assert.IsFalse(Result.Contains('Error interno'), AHerramienta + ': ' + Result);
end;

function TTestsGuguLlmMcp.AbrirSesion(out AId, AClave: string): string;
begin
  Result := Llamar('gugu_abrir_sesion', '{"yo":"claude","con":"codex","titulo":"prueba"}');
  Assert.IsTrue(Result.Contains('"isError":false'), Result);
  AId := TRegEx.Match(Result, 'ses_[0-9a-f]{32}').Value;
  AClave := TRegEx.Match(Result, 'clave: ([0-9a-f]{64})').Groups[1].Value;
  FToken := TRegEx.Match(Result, 'token de .{1,8}claude.{1,8}: ([0-9a-f]{64})').Groups[1].Value;
  Assert.AreNotEqual('', AId, Result);
  Assert.AreEqual(64, Length(AClave), Result);
  Assert.AreEqual(64, Length(FToken), 'el creador recibe su token: ' + Result);
end;

procedure TTestsGuguLlmMcp.ConGuguLlmApagadoLasHerramientasSeNiegan;
var
  LRespuesta: string;
begin
  FConfiguracion.Activo := False;
  LRespuesta := Llamar('gugu_abrir_sesion', '{"yo":"a","con":"b"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('GuguLlm=0'), LRespuesta);
  Assert.IsTrue(Llamar('gugu_sesiones', '{}').Contains('"isError":true'));
  Assert.IsTrue(Llamar('gugu_auditoria', '{}').Contains('"isError":true'));
  Assert.AreEqual(0, Integer(Length(TAlmacenGuguLlm.ListarSesiones(10))), 'no se creo nada');
end;

procedure TTestsGuguLlmMcp.SeAbreUnaSesionYLaClaveSoloSaleUnaVez;
var
  LId, LClave, LListado: string;
begin
  AbrirSesion(LId, LClave);
  LListado := Llamar('gugu_sesiones', '{}');
  Assert.IsTrue(LListado.Contains(LId), LListado);
  Assert.IsTrue(LListado.Contains(TSobresGuguLlm.Huella(LClave)), 'sale la huella');
  Assert.IsFalse(LListado.Contains(LClave), 'la clave no vuelve a salir');
  Assert.IsTrue(Llamar('gugu_abrir_sesion', '{"yo":"x","con":"x"}').Contains('"isError":true'), 'dos partes iguales');
end;

procedure TTestsGuguLlmMcp.UnoEnviaYElOtroRecibeUnaSolaVez;
var
  LId, LClave, LEnvio, LRecibo: string;
begin
  AbrirSesion(LId, LClave);
  LEnvio := Llamar('gugu_enviar_sobre', '{"sesion":"' + LId + '","de":"claude","a":"codex","intencion":"query",' +
    '"texto":"hola codex"}');
  Assert.IsTrue(LEnvio.Contains('"isError":false'), LEnvio);
  Assert.IsTrue(LEnvio.Contains('guardado como enviado'), LEnvio);
  Assert.IsFalse(LEnvio.Contains(LClave), 'el envio no revela la clave');

  LRecibo := Llamar('gugu_recibir_sobres', '{"sesion":"' + LId + '","yo":"codex"}');
  Assert.IsTrue(LRecibo.Contains('hola codex'), LRecibo);
  Assert.IsTrue(LRecibo.Contains('como orden'), 'lleva el aviso de dato, no orden: ' + LRecibo);
  Assert.IsTrue(LRecibo.Contains('claude -> codex'), LRecibo);

  LRecibo := Llamar('gugu_recibir_sobres', '{"sesion":"' + LId + '","yo":"codex"}');
  Assert.IsTrue(LRecibo.Contains('No hay sobres nuevos'), 'ya estaba leido: ' + LRecibo);
  Assert.IsTrue(Llamar('gugu_recibir_sobres', '{"sesion":"' + LId + '","yo":"claude"}').Contains('No hay sobres nuevos'),
    'el emisor no tiene nada nuevo');
end;

procedure TTestsGuguLlmMcp.QuienNoEsParteNoLeeLosSobres;
var
  LId, LClave, LRespuesta: string;
begin
  AbrirSesion(LId, LClave);
  Llamar('gugu_enviar_sobre', '{"sesion":"' + LId + '","de":"claude","a":"codex","texto":"secreto"}');
  LRespuesta := Llamar('gugu_recibir_sobres', '{"sesion":"' + LId + '","yo":"intruso"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('secreto'), LRespuesta);
  LRespuesta := Llamar('gugu_enviar_sobre', '{"sesion":"' + LId + '","de":"intruso","a":"codex","texto":"x"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
end;

procedure TTestsGuguLlmMcp.EnviarSinTextoNiDatosEsError;
var
  LId, LClave, LBase: string;
begin
  AbrirSesion(LId, LClave);
  LBase := '"sesion":"' + LId + '","de":"claude","a":"codex"';
  Assert.IsTrue(Llamar('gugu_enviar_sobre', '{' + LBase + '}').Contains('"isError":true'), 'ni texto ni datos');
  Assert.IsTrue(Llamar('gugu_enviar_sobre', '{' + LBase + ',"texto":"a","datos":"{}"}').Contains('"isError":true'),
    'las dos cosas');
  Assert.IsTrue(Llamar('gugu_enviar_sobre', '{' + LBase + ',"datos":"{\"n\":1}"}').Contains('"isError":true'),
    'datos sin esquema');
  Assert.IsTrue(Llamar('gugu_enviar_sobre', '{' + LBase + ',"texto":"a","intencion":"INVENTADA"}').Contains('"isError":true'),
    'intencion desconocida');
  Assert.IsTrue(Llamar('gugu_enviar_sobre', '{"sesion":"ses_noexiste","de":"a","a":"b","texto":"x"}').Contains(
    '"isError":true'), 'sesion inexistente');
end;

procedure TTestsGuguLlmMcp.UnSobreDeDatosSeEnviaYSeRecibe;
var
  LId, LClave, LRecibo: string;
begin
  AbrirSesion(LId, LClave);
  Assert.IsTrue(Llamar('gugu_enviar_sobre', '{"sesion":"' + LId + '","de":"codex","a":"claude","intencion":"TOOL_RESULT",' +
    '"datos":{"errores":0,"modulo":"x"},"esquema":"urn:prueba:resultado"}').Contains('"isError":false'),
    'los datos pueden llegar como objeto JSON');
  LRecibo := Llamar('gugu_recibir_sobres', '{"sesion":"' + LId + '","yo":"claude"}');
  Assert.IsTrue(LRecibo.Contains('urn:prueba:resultado'), LRecibo);
  Assert.IsTrue(LRecibo.Contains('modulo'), LRecibo);
end;

procedure TTestsGuguLlmMcp.UnSobreAjenoValidoSeAceptaYUnoAlteradoSeRechaza;
var
  LId, LClave, LRecibo: string;
  LSobre: TSobreGuguLlm;
  LJson, LAlterado: string;
begin
  AbrirSesion(LId, LClave);
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSobre := TSobresGuguLlm.NuevoIdSobre;
  LSobre.IdSesion := LId;
  LSobre.Secuencia := 1;
  LSobre.UnixMs := TSobresGuguLlm.UnixMsDe(Now);
  LSobre.Emisor := 'codex';
  LSobre.Receptor := 'claude';
  LSobre.Intencion := 'RESPONSE';
  LSobre.Prioridad := 'normal';
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := 'pago de 10';
  TSobresGuguLlm.Sellar(LSobre, LClave);
  LJson := TSobresGuguLlm.ComoJson(LSobre);
  LAlterado := LJson.Replace('pago de 10', 'pago de 99');

  LRecibo := Llamar('gugu_recibir_sobres', '{"sesion":"' + LId + '","yo":"claude","sobre":"' + Json(LAlterado) + '"}');
  Assert.IsTrue(LRecibo.Contains('RECHAZADO'), LRecibo);
  Assert.IsFalse(LRecibo.Contains('pago de 99'), 'un sobre rechazado no se muestra como mensaje: ' + LRecibo);

  LRecibo := Llamar('gugu_recibir_sobres', '{"sesion":"' + LId + '","yo":"claude","sobre":"' + Json(LJson) + '"}');
  Assert.IsTrue(LRecibo.Contains('aceptado'), LRecibo);
  Assert.IsTrue(LRecibo.Contains('pago de 10'), LRecibo);
end;

procedure TTestsGuguLlmMcp.ValidarSobreDistingueValidoYAlterado;
var
  LId, LClave, LJson, LRespuesta: string;
begin
  AbrirSesion(LId, LClave);
  Llamar('gugu_enviar_sobre', '{"sesion":"' + LId + '","de":"claude","a":"codex","texto":"hola mundo"}');
  LJson := TAlmacenGuguLlm.ListarSobres(LId, '', '', False, 5)[0].SobreJson;
  LRespuesta := Llamar('gugu_validar_sobre', '{"sobre":"' + Json(LJson) + '"}');
  Assert.IsTrue(LRespuesta.Contains('hash y firma coinciden'), LRespuesta);
  LRespuesta := Llamar('gugu_validar_sobre', '{"sobre":"' + Json(LJson.Replace('hola mundo', 'hola Mundo')) + '"}');
  Assert.IsTrue(LRespuesta.Contains('Sobre NO v'), LRespuesta);
  LRespuesta := Llamar('gugu_validar_sobre', '{"sobre":"esto no es un sobre"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.AreEqual(1, Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, '', '', False, 10))), 'validar no guarda nada');
end;

procedure TTestsGuguLlmMcp.LaAuditoriaSeVerificaYAvisaSiSeRompe;
var
  LId, LClave, LRespuesta: string;
begin
  AbrirSesion(LId, LClave);
  Llamar('gugu_enviar_sobre', '{"sesion":"' + LId + '","de":"claude","a":"codex","texto":"uno"}');
  LRespuesta := Llamar('gugu_auditoria', '{}');
  Assert.IsTrue(LRespuesta.Contains('Cadena de auditor'), LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('ROTA'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('sesion_creada'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('enviado'), LRespuesta);
  LRespuesta := Llamar('gugu_auditoria', '{"formato":"ndjson"}');
  Assert.IsTrue(LRespuesta.Contains('sesionId'), 'formato ndjson: ' + LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('Cadena de auditor'), 'en bruto no lleva el texto legible');
  LRespuesta := Llamar('gugu_auditoria', '{"formato":"json"}');
  Assert.IsTrue(LRespuesta.Contains('cadenaIntegra'), 'formato json: ' + LRespuesta);
  TFabricaConexiones.Conexion.ExecSQL('UPDATE gugu_auditoria SET detalle = ? WHERE evento = ?', ['manipulado', 'sesion_creada']);
  LRespuesta := Llamar('gugu_auditoria', '{"verificar":1}');
  Assert.IsTrue(LRespuesta.Contains('CADENA ROTA'), LRespuesta);
end;

procedure TTestsGuguLlmMcp.UnaSesionCerradaYaNoAdmiteSobres;
var
  LId, LClave, LRespuesta: string;
begin
  AbrirSesion(LId, LClave);
  Assert.IsTrue(Llamar('gugu_cerrar_sesion', '{"sesion":"' + LId + '","yo":"claude"}').Contains('cerrada'));
  LRespuesta := Llamar('gugu_enviar_sobre', '{"sesion":"' + LId + '","de":"claude","a":"codex","texto":"tarde"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(Llamar('gugu_cerrar_sesion', '{"sesion":"' + LId + '","yo":"claude"}').Contains('ya estaba cerrada'));
end;

procedure TTestsGuguLlmMcp.LaEntregaAUnaParejaQueNoExisteDiceElMotivoYElSobreQuedaGuardado;
var
  LId, LClave, LRespuesta, LIdSobre: string;
begin
  AbrirSesion(LId, LClave);
  LRespuesta := Llamar('gugu_enviar_sobre', '{"sesion":"' + LId + '","de":"claude","a":"codex","texto":"hola","pareja":"nadie"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), 'el envio local se hizo: ' + LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('NO se pudo entregar'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('gugu_entregar_sobre'), LRespuesta);
  Assert.AreEqual(1, Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, '', '', False, 10))), 'queda guardado');
  LIdSobre := TAlmacenGuguLlm.ListarSobres(LId, '', '', False, 10)[0].Id;
  LRespuesta := Llamar('gugu_entregar_sobre', '{"id":"' + LIdSobre + '","pareja":"nadie"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  LRespuesta := Llamar('gugu_entregar_sobre', '{"id":"env_noexiste","pareja":"nadie"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(TCatalogoHerramientas.Tiene('gugu_entregar_sobre', rhRed), 'llama a otra maquina');
end;

procedure TTestsGuguLlmMcp.LaClaveNoSaleDelMcpSiNoSeActiva;
var
  LRespuesta, LId, LClave: string;
begin
  FConfiguracion.ClaveEnMcp := False;
  LRespuesta := Llamar('gugu_abrir_sesion', '{"yo":"claude","con":"codex"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  LId := TRegEx.Match(LRespuesta, 'ses_[0-9a-f]{32}').Value;
  Assert.IsTrue(TAlmacenGuguLlm.ClaveDe(LId, LClave), 'la clave existe en la base');
  Assert.IsFalse(LRespuesta.Contains(LClave), 'pero no sale por MCP: ' + LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('clave: '), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('/sobres-gugu/sesion?id=' + LId), 'dice donde la ve una persona: ' + LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('token de'), 'el creador si recibe su token');

  // Unirse con la clave por MCP tampoco: la clave pasaria por el modelo.
  LRespuesta := Llamar('gugu_abrir_sesion', '{"yo":"codex","con":"claude","id":"ses_' + StringOfChar('a', 32) + '","clave":"' +
    LClave + '"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('GuguLlmClaveEnMcp'), LRespuesta);
  Assert.IsFalse(LRespuesta.Contains(LClave), 'no repite la clave que le pasan');
end;

procedure TTestsGuguLlmMcp.UnaParteConTokenExigeElTokenEnTodasLasHerramientas;
var
  LId, LClave, LBase, LToken, LTokenCodex, LRespuesta, LIdSobre: string;
begin
  AbrirSesion(LId, LClave);
  LToken := FToken;
  LBase := '"sesion":"' + LId + '"';

  // Como "claude" (con token): sin token o con uno equivocado, no.
  LRespuesta := LlamarSinToken('gugu_enviar_sobre', '{' + LBase + ',"de":"claude","a":"codex","texto":"uno"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true') and LRespuesta.Contains('tiene token'), LRespuesta);
  LRespuesta := LlamarSinToken('gugu_enviar_sobre', '{' + LBase + ',"de":"claude","a":"codex","texto":"uno","token":"' +
    StringOfChar('0', 64) + '"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true') and LRespuesta.Contains('no es el'), LRespuesta);
  Assert.AreEqual(0, Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, '', '', False, 10))), 'no se envio nada');
  LRespuesta := LlamarSinToken('gugu_enviar_sobre', '{' + LBase + ',"de":"claude","a":"codex","texto":"uno","token":"' +
    LToken + '"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);

  // "codex" no tiene token todavia: esta abierto (como el buzon sin registrar).
  LRespuesta := LlamarSinToken('gugu_recibir_sobres', '{' + LBase + ',"yo":"codex"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false') and LRespuesta.Contains('uno'), LRespuesta);

  // Una persona le emite token a "codex" desde el panel: desde entonces tambien lo pide.
  Assert.IsTrue(TAlmacenGuguLlm.EmitirToken(LId, 'codex', LTokenCodex));
  LRespuesta := LlamarSinToken('gugu_recibir_sobres', '{' + LBase + ',"yo":"codex"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  LRespuesta := LlamarSinToken('gugu_recibir_sobres', '{' + LBase + ',"yo":"codex","token":"' + LToken + '"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), 'el token de claude no vale para codex: ' + LRespuesta);
  LRespuesta := LlamarSinToken('gugu_recibir_sobres', '{' + LBase + ',"yo":"codex","token":"' + LTokenCodex + '"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);

  // Entregar un sobre es actuar como quien lo envio.
  LIdSobre := TAlmacenGuguLlm.ListarSobres(LId, '', '', False, 5)[0].Id;
  LRespuesta := LlamarSinToken('gugu_entregar_sobre', '{"id":"' + LIdSobre + '","pareja":"nadie"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true') and LRespuesta.Contains('tiene token'), LRespuesta);

  // Cerrar: con tokens en la sesion hay que decir quien cierra, y probarlo.
  LRespuesta := LlamarSinToken('gugu_cerrar_sesion', '{' + LBase + '}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), 'sin yo: ' + LRespuesta);
  LRespuesta := LlamarSinToken('gugu_cerrar_sesion', '{' + LBase + ',"yo":"claude"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), 'sin token: ' + LRespuesta);
  LRespuesta := LlamarSinToken('gugu_cerrar_sesion', '{' + LBase + ',"yo":"claude","token":"' + LToken + '"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);

  // Los intentos con token equivocado quedan en la auditoria.
  Assert.IsTrue(TAlmacenGuguLlm.ExportarAuditoria(LId, 100, True).Contains('token_rechazado'));
  // Y emitir otro token invalida el anterior.
  TAlmacenGuguLlm.EmitirToken(LId, 'claude', LRespuesta);
  Assert.IsTrue(LlamarSinToken('gugu_recibir_sobres', '{' + LBase + ',"yo":"claude","token":"' + LToken + '"}').Contains(
    '"isError":true'), 'el token viejo ya no vale');
end;

procedure TTestsGuguLlmMcp.LasHerramientasQueEscribenLlevanSuRasgo;
var
  LNombre: string;
begin
  // SoloLectura las rechaza porque su ficha dice rhEscribe: aqui se comprueba la ficha.
  for LNombre in ['gugu_abrir_sesion', 'gugu_cerrar_sesion', 'gugu_enviar_sobre', 'gugu_recibir_sobres'] do
    Assert.IsTrue(TCatalogoHerramientas.Tiene(LNombre, rhEscribe), LNombre);
  for LNombre in ['gugu_sesiones', 'gugu_validar_sobre', 'gugu_auditoria'] do
    Assert.IsFalse(TCatalogoHerramientas.Tiene(LNombre, rhEscribe), LNombre);
  Assert.IsTrue(TCatalogoHerramientas.Tiene('gugu_enviar_sobre', rhNoIdempotente), 'repetirlo envia otro sobre');
  Assert.AreEqual('gugullm', TCatalogoHerramientas.Grupo('gugu_auditoria'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsGuguLlmMcp);

end.
