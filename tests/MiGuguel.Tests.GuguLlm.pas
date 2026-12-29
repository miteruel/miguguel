// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.GuguLlm;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  MiGuguel.Nucleo.GuguLlmSobre,
  MiGuguel.Nucleo.TuGuguel;

type
  [TestFixture]
  TTestsGuguLlmSobre = class
  strict private
    function NuevoSobre(const AEmisor, AReceptor: string; ASecuencia: Int64): TSobreGuguLlm;
  public
    [Test] procedure LaFormaCanonicaDelTextoEsFija;
    [Test] procedure UnSobreSelladoPasaLaValidacion;
    [Test] procedure CambiarElTextoRompeElHash;
    [Test] procedure CambiarLaCabeceraRompeLaFirma;
    [Test] procedure OtraClaveRompeLaFirma;
    [Test] procedure UnHashFalsoNoPasa;
    [Test] procedure UnaFirmaFalsaNoPasa;
    [Test] procedure UnaSecuenciaRepetidaSeRechaza;
    [Test] procedure UnaFechaFueraDeVentanaSeRechaza;
    [Test] procedure UnSobreQueDiceIrCifradoSeRechaza;
    [Test] procedure SinClaveNoSeDaPorBueno;
    [Test] procedure LasClavesDeLosDatosSeOrdenan;
    [Test] procedure UnSobreDeDatosPasaYUnJsonRotoNo;
    [Test] procedure ElJsonDeIdaYVueltaConservaLaValidez;
    [Test] procedure UnTextoQueNoEsUnSobreSeDiceClaro;
    [Test] procedure ComparacionConstante;
    [Test] procedure LaHuellaNoRevelaLaClave;
    [Test] procedure ElFormatoDelSobreEstaCongelado;
  end;

  [TestFixture]
  TTestsProteccion = class
  public
    [Test] procedure ProtegerYDesprotegerDevuelveElMismoTexto;
    [Test] procedure UnTextoAlteradoNoSeRecupera;
    [Test] procedure LoProtegidoNoContieneElTexto;
  end;

  [TestFixture]
  TTestsGuguLlmGrupo = class
  public
    [Test] procedure TuGuguelVeElGrupoGuguLlmEnElDprReal;
  end;

  [TestFixture]
  TTestsGuguLlmAlmacen = class
  strict private
    FCarpeta: string;
    function SobreDe(const AIdSesion, AEmisor, AReceptor, AClave: string; ASecuencia: Int64;
      const ATexto: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure LaMigracionCreaLasTresTablas;
    [Test] procedure UnaSesionNuevaGuardaLaClaveProtegida;
    [Test] procedure DosPartesIgualesNoFormanSesion;
    [Test] procedure LosEnviosLlevanSecuenciaCrecienteYSeValidan;
    [Test] procedure UnEnvioDeQuienNoEsParteSeRechaza;
    [Test] procedure UnaSesionCerradaNoEnvia;
    [Test] procedure UnSobreRecibidoValidoSeAcepta;
    [Test] procedure UnaRepeticionNoSeAcepta;
    [Test] procedure UnSobreAlteradoQuedaRechazadoYNoAvanzaLaSecuencia;
    [Test] procedure UnaCopiaAlteradaNoLeQuitaElSitioAlSobreVerdadero;
    [Test] procedure LaAuditoriaSeExportaEnJsonYNdjsonEnOrdenCronologico;
    [Test] procedure LosSobresPuedenLlegarDesordenadosPeroNoRepetidos;
    [Test] procedure LaFechaSeRenuevaParaReintentarUnaEntregaTardia;
    [Test] procedure LosTokensSeGuardanComoHuellaYSeComprueban;
    [Test] procedure UnaParejaQueInundaSeFrenaYNoLlenaLaBase;
    [Test] procedure UnSobreEnormeSeRechazaSinLeerlo;
    [Test] procedure RecibirDeParejaDevuelveUnaRespuestaQueSeInterpreta;
    [Test] procedure UnSobreAceptadoDejaUnAvisoEnElBuzonSinSuContenido;
    [Test] procedure UnEnvioLocalAvisaSoloSiElReceptorEstaRegistrado;
    [Test] procedure UnSobreDeUnaSesionDesconocidaSeRechaza;
    [Test] procedure UnSobreEntreOtrasPartesSeRechaza;
    [Test] procedure LaAuditoriaEncadenaYDetectaManipulacion;
    [Test] procedure ElJsonQueNoEsUnSobreSeAudita;
    [Test] procedure LaClaveGuguLlmNaceApagada;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.GuguLlm,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Nucleo.ClavesIni,
  MiGuguel.Nucleo.GuguLlmValidador,
  MiGuguel.Nucleo.Proteccion;

const
  RutaDllRelativa = '..\sqlite3.dll';
  ClavePrueba = '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff';

{ TTestsGuguLlmSobre }

function TTestsGuguLlmSobre.NuevoSobre(const AEmisor, AReceptor: string; ASecuencia: Int64): TSobreGuguLlm;
begin
  Result := Default(TSobreGuguLlm);
  Result.IdSobre := TSobresGuguLlm.NuevoIdSobre;
  Result.IdSesion := 'ses_prueba0001';
  Result.Secuencia := ASecuencia;
  Result.UnixMs := TSobresGuguLlm.UnixMsDe(Now);
  Result.Emisor := AEmisor;
  Result.Receptor := AReceptor;
  Result.Intencion := 'QUERY';
  Result.Prioridad := 'normal';
  Result.TipoContenido := TSobresGuguLlm.TipoTexto;
  Result.Texto := 'Hola, ' + Chr($BF) + 'qu' + Chr($E9) + ' tal?';
  TSobresGuguLlm.Sellar(Result, ClavePrueba);
end;

procedure TTestsGuguLlmSobre.LaFormaCanonicaDelTextoEsFija;
var
  LSobre: TSobreGuguLlm;
begin
  LSobre := Default(TSobreGuguLlm);
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := 'a"b\c' + #10 + 'd';
  Assert.AreEqual('{"contentType":"text","text":"a\"b\\c\nd"}', TSobresGuguLlm.ContenidoCanonico(LSobre),
    'comillas, barra y salto de linea escapados; el resto, tal cual');
  Assert.AreEqual(64, Length(TSobresGuguLlm.HashDe(LSobre)));
end;

procedure TTestsGuguLlmSobre.UnSobreSelladoPasaLaValidacion;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := NuevoSobre('a', 'b', 1);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs);
  Assert.IsTrue(LResultado.Valido, LResultado.ErroresEnTexto);
  Assert.IsTrue(LResultado.HashValido);
  Assert.IsTrue(LResultado.FirmaValida);
  Assert.AreEqual(TSobresGuguLlm.SinCifrar, LSobre.Cifrado, 'el nivel 1 dice que no cifra');
end;

procedure TTestsGuguLlmSobre.CambiarElTextoRompeElHash;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := NuevoSobre('a', 'b', 1);
  LSobre.Texto := LSobre.Texto + ' (alterado)';
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs);
  Assert.IsFalse(LResultado.Valido);
  Assert.IsFalse(LResultado.HashValido);
end;

procedure TTestsGuguLlmSobre.CambiarLaCabeceraRompeLaFirma;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := NuevoSobre('a', 'b', 1);
  LSobre.Receptor := 'c';
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs);
  Assert.IsFalse(LResultado.Valido);
  Assert.IsTrue(LResultado.HashValido, 'el contenido no cambio');
  Assert.IsFalse(LResultado.FirmaValida, 'la cabecera esta firmada: cambiar el receptor se nota');
end;

procedure TTestsGuguLlmSobre.OtraClaveRompeLaFirma;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := NuevoSobre('a', 'b', 1);
  LResultado := TValidadorGuguLlm.Validar(LSobre, StringOfChar('f', 64), 0, LSobre.UnixMs);
  Assert.IsFalse(LResultado.Valido);
  Assert.IsFalse(LResultado.FirmaValida);
end;

procedure TTestsGuguLlmSobre.UnHashFalsoNoPasa;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  // El prototipo aceptaba cualquier hash de 64 caracteres que no empezara por 0000. Aqui no.
  LSobre := NuevoSobre('a', 'b', 1);
  LSobre.HashContenido := StringOfChar('1', 64);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs);
  Assert.IsFalse(LResultado.Valido);
  Assert.IsFalse(LResultado.HashValido);
end;

procedure TTestsGuguLlmSobre.UnaFirmaFalsaNoPasa;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := NuevoSobre('a', 'b', 1);
  LSobre.Firma := StringOfChar('2', 64);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs);
  Assert.IsFalse(LResultado.Valido);
  Assert.IsFalse(LResultado.FirmaValida, 'una firma de 64 caracteres cualquiera no vale');
end;

procedure TTestsGuguLlmSobre.UnaSecuenciaRepetidaSeRechaza;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := NuevoSobre('a', 'b', 5);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 5, LSobre.UnixMs);
  Assert.IsFalse(LResultado.Valido);
  Assert.IsTrue(Pos('Secuencia', LResultado.ErroresEnTexto) > 0, LResultado.ErroresEnTexto);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 4, LSobre.UnixMs);
  Assert.IsTrue(LResultado.Valido, 'la siguiente a la ultima si vale');
end;

procedure TTestsGuguLlmSobre.UnaFechaFueraDeVentanaSeRechaza;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := NuevoSobre('a', 'b', 1);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs + 301000);
  Assert.IsFalse(LResultado.Valido);
  Assert.AreEqual(Int64(301000), LResultado.DerivaMs);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs - 301000);
  Assert.IsFalse(LResultado.Valido, 'una fecha del futuro tambien');
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs + 299000);
  Assert.IsTrue(LResultado.Valido, 'dentro de la ventana');
end;

procedure TTestsGuguLlmSobre.UnSobreQueDiceIrCifradoSeRechaza;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  // Aunque estuviera bien firmado: este nivel no descifra, y no finge que lo hace.
  LSobre := NuevoSobre('a', 'b', 1);
  LSobre.Cifrado := 'AES-256-GCM';
  LSobre.Firma := TSobresGuguLlm.FirmaDe(LSobre, ClavePrueba);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs);
  Assert.IsFalse(LResultado.Valido);
  Assert.IsTrue(Pos('Cifrado', LResultado.ErroresEnTexto) > 0, LResultado.ErroresEnTexto);
end;

procedure TTestsGuguLlmSobre.SinClaveNoSeDaPorBueno;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := NuevoSobre('a', 'b', 1);
  LResultado := TValidadorGuguLlm.Validar(LSobre, '', 0, LSobre.UnixMs);
  Assert.IsFalse(LResultado.Valido);
  Assert.IsFalse(LResultado.FirmaValida);
end;

procedure TTestsGuguLlmSobre.LasClavesDeLosDatosSeOrdenan;
var
  LUno, LOtro: TSobreGuguLlm;
begin
  LUno := Default(TSobreGuguLlm);
  LUno.TipoContenido := TSobresGuguLlm.TipoDatos;
  LUno.EsquemaUri := 'urn:prueba';
  LUno.DatosJson := '{"b":[1,{"z":true,"y":null}],"a":"x"}';
  LOtro := LUno;
  LOtro.DatosJson := '{ "a": "x", "b": [1, {"y": null, "z": true}] }';
  Assert.AreEqual(TSobresGuguLlm.ContenidoCanonico(LUno), TSobresGuguLlm.ContenidoCanonico(LOtro),
    'el orden de las claves y los espacios no cambian el hash');
  Assert.AreEqual('{"contentType":"structured_data","data":{"a":"x","b":[1,{"y":null,"z":true}]},"schemaUri":"urn:prueba"}',
    TSobresGuguLlm.ContenidoCanonico(LUno));
end;

procedure TTestsGuguLlmSobre.UnSobreDeDatosPasaYUnJsonRotoNo;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSobre := TSobresGuguLlm.NuevoIdSobre;
  LSobre.IdSesion := 'ses_prueba0001';
  LSobre.Secuencia := 1;
  LSobre.UnixMs := TSobresGuguLlm.UnixMsDe(Now);
  LSobre.Emisor := 'a';
  LSobre.Receptor := 'b';
  LSobre.Intencion := 'TOOL_RESULT';
  LSobre.Prioridad := 'high';
  LSobre.TipoContenido := TSobresGuguLlm.TipoDatos;
  LSobre.EsquemaUri := 'urn:prueba';
  LSobre.DatosJson := '{"n":1}';
  TSobresGuguLlm.Sellar(LSobre, ClavePrueba);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs);
  Assert.IsTrue(LResultado.Valido, LResultado.ErroresEnTexto);

  LSobre.DatosJson := '{"n":';
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, LSobre.UnixMs);
  Assert.IsFalse(LResultado.Valido, 'datos que no son JSON');
end;

procedure TTestsGuguLlmSobre.ElJsonDeIdaYVueltaConservaLaValidez;
var
  LSobre, LLeido: TSobreGuguLlm;
  LError: string;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := NuevoSobre('a', 'b', 3);
  Assert.IsTrue(TSobresGuguLlm.DesdeJson(TSobresGuguLlm.ComoJson(LSobre), LLeido, LError), LError);
  Assert.AreEqual(LSobre.IdSobre, LLeido.IdSobre);
  Assert.AreEqual(LSobre.Texto, LLeido.Texto, 'los acentos sobreviven');
  LResultado := TValidadorGuguLlm.Validar(LLeido, ClavePrueba, 2, LSobre.UnixMs);
  Assert.IsTrue(LResultado.Valido, LResultado.ErroresEnTexto);
  Assert.IsTrue(Pos('"valid":true', LResultado.ComoJson) > 0);
end;

procedure TTestsGuguLlmSobre.UnTextoQueNoEsUnSobreSeDiceClaro;
var
  LSobre: TSobreGuguLlm;
  LError: string;
begin
  Assert.IsFalse(TSobresGuguLlm.DesdeJson('esto no es json', LSobre, LError));
  Assert.IsTrue(LError <> '');
  Assert.IsFalse(TSobresGuguLlm.DesdeJson('[1,2]', LSobre, LError));
  Assert.IsTrue(TSobresGuguLlm.DesdeJson('{}', LSobre, LError), 'un objeto vacio se lee; el validador lo rechaza');
  Assert.IsFalse(TValidadorGuguLlm.Validar(LSobre, ClavePrueba, 0, 0).Valido);
end;

procedure TTestsGuguLlmSobre.ComparacionConstante;
begin
  Assert.IsTrue(TSobresGuguLlm.IgualesConstante('abc', 'abc'));
  Assert.IsFalse(TSobresGuguLlm.IgualesConstante('abc', 'abd'));
  Assert.IsFalse(TSobresGuguLlm.IgualesConstante('abc', 'ab'));
  Assert.IsFalse(TSobresGuguLlm.IgualesConstante('', 'a'));
  Assert.IsTrue(TSobresGuguLlm.IgualesConstante('', ''));
end;

procedure TTestsGuguLlmSobre.LaHuellaNoRevelaLaClave;
var
  LHuella: string;
begin
  LHuella := TSobresGuguLlm.Huella(ClavePrueba);
  Assert.IsTrue(LHuella.StartsWith('sha256:'));
  Assert.AreEqual(7 + 16, Length(LHuella));
  Assert.IsTrue(Pos(Copy(ClavePrueba, 1, 16), LHuella) = 0);
end;

procedure TTestsGuguLlmSobre.ElFormatoDelSobreEstaCongelado;
var
  LSobre: TSobreGuguLlm;
begin
  // Vectores calculados aparte, con Python (hashlib y hmac), siguiendo docs\GUGU_PROTOCOLO.md. Si esta prueba falla, el
  // formato del sobre ha cambiado: otra implementacion, o un sobre guardado, dejaria de entenderse. La clave de la firma es
  // el texto hexadecimal de la clave, en UTF-8 (no sus bytes decodificados).
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSobre := 'env_00000000000000000000000000000001';
  LSobre.IdSesion := 'ses_00000000000000000000000000000001';
  LSobre.Secuencia := 7;
  LSobre.UnixMs := 1793235338663;
  LSobre.Emisor := 'claude-miguguel';
  LSobre.Receptor := 'codex-miguguel';
  LSobre.Intencion := 'QUERY';
  LSobre.Prioridad := 'normal';
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := 'Hola, ' + Char($BF) + 'qu' + Char($E9) + ' tal? "x" \ y' + #10 + 'z ' + Char($20AC);
  TSobresGuguLlm.Sellar(LSobre, ClavePrueba);
  Assert.AreEqual('GuguLlm/1', LSobre.Protocolo);
  Assert.AreEqual('PLAINTEXT', LSobre.Cifrado);
  Assert.AreEqual('78cac5cba9cff71d2d0e4177a6eb7d9bc4bea6d9ab6f059ee4812c484b018a38', LSobre.HashContenido, 'hash del texto');
  Assert.AreEqual('1c3be47816a782dc2e49c7b1e59b0ba5c1df71355529c8ea1cf6248e1b6763d0', LSobre.Firma, 'firma del texto');

  // Datos estructurados: claves desordenadas en la entrada, ordenadas en la forma canonica.
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSobre := 'env_00000000000000000000000000000002';
  LSobre.IdSesion := 'ses_00000000000000000000000000000001';
  LSobre.Secuencia := 8;
  LSobre.UnixMs := 1793235338999;
  LSobre.Emisor := 'codex-miguguel';
  LSobre.Receptor := 'claude-miguguel';
  LSobre.Intencion := 'TOOL_RESULT';
  LSobre.Prioridad := 'high';
  LSobre.TipoContenido := TSobresGuguLlm.TipoDatos;
  LSobre.EsquemaUri := 'urn:prueba:v';
  LSobre.DatosJson := '{"n":3.50,"b":[1,{"z":true,"y":null}],"a":"x"}';
  Assert.AreEqual('{"contentType":"structured_data","data":{"a":"x","b":[1,{"y":null,"z":true}],"n":3.50},"schemaUri":"urn:prueba:v"}',
    TSobresGuguLlm.ContenidoCanonico(LSobre), 'forma canonica de los datos');
  TSobresGuguLlm.Sellar(LSobre, ClavePrueba);
  Assert.AreEqual('e30082b46fb74058eb34197ce892d16ae1b8715fd1adbcd4c2ed8cece5a73d8e', LSobre.HashContenido, 'hash de los datos');
  Assert.AreEqual('9c01a0a2cb4deec86dd4de1ba824302392f0234fffc2fb5310e832f19ebc6a47', LSobre.Firma, 'firma de los datos');
end;

{ TTestsGuguLlmGrupo }

procedure TTestsGuguLlmGrupo.TuGuguelVeElGrupoGuguLlmEnElDprReal;
var
  LGrupos: TArray<TGrupoTuGuguel>;
  LGrupo: TGrupoTuGuguel;
  LEncontrado: Boolean;
begin
  // TuGuguel lee los grupos de los bloques SIN_<GRUPO> de MiGuguel.dpr: el de GuGu-LLM no necesita nada mas para
  // poder llevarse a un proyecto generado.
  LGrupos := TTuGuguel.Grupos(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..')));
  LEncontrado := False;
  for LGrupo in LGrupos do
    if LGrupo.Nombre = 'gugullm' then
    begin
      LEncontrado := True;
      Assert.IsTrue(TArray.IndexOf<string>(LGrupo.Unidades, 'miguguel.nucleo.gugullmsobre') >= 0, 'lleva el sobre');
      Assert.IsTrue(TArray.IndexOf<string>(LGrupo.Unidades, 'miguguel.web.mcp.gugullm') >= 0, 'lleva las herramientas MCP');
    end;
  Assert.IsTrue(LEncontrado, 'el grupo gugullm aparece entre los de TuGuguel');
end;

{ TTestsProteccion }

procedure TTestsProteccion.ProtegerYDesprotegerDevuelveElMismoTexto;
var
  LProtegido, LTexto: string;
begin
  LProtegido := TProteccion.Proteger('clave secreta ' + Chr($F1));
  Assert.IsTrue(LProtegido <> '', 'Windows pudo proteger');
  Assert.IsTrue(TProteccion.Desproteger(LProtegido, LTexto));
  Assert.AreEqual('clave secreta ' + Chr($F1), LTexto);
end;

procedure TTestsProteccion.UnTextoAlteradoNoSeRecupera;
var
  LProtegido, LTexto: string;
begin
  LProtegido := TProteccion.Proteger('clave secreta');
  // Se cambia un byte del final (la parte protegida por la firma de DPAPI).
  if LProtegido[Length(LProtegido) - 1] = '0' then
    LProtegido[Length(LProtegido) - 1] := '1'
  else
    LProtegido[Length(LProtegido) - 1] := '0';
  Assert.IsFalse(TProteccion.Desproteger(LProtegido, LTexto));
  Assert.IsFalse(TProteccion.Desproteger('', LTexto));
  Assert.IsFalse(TProteccion.Desproteger('xyz', LTexto), 'no es hexadecimal');
end;

procedure TTestsProteccion.LoProtegidoNoContieneElTexto;
var
  LProtegido: string;
begin
  LProtegido := TProteccion.Proteger(ClavePrueba);
  Assert.IsTrue(Pos(ClavePrueba, LProtegido) = 0);
end;

{ TTestsGuguLlmAlmacen }

procedure TTestsGuguLlmAlmacen.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-gugullm-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

procedure TTestsGuguLlmAlmacen.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsGuguLlmAlmacen.SobreDe(const AIdSesion, AEmisor, AReceptor, AClave: string; ASecuencia: Int64;
  const ATexto: string): string;
var
  LSobre: TSobreGuguLlm;
begin
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSobre := TSobresGuguLlm.NuevoIdSobre;
  LSobre.IdSesion := AIdSesion;
  LSobre.Secuencia := ASecuencia;
  LSobre.UnixMs := TSobresGuguLlm.UnixMsDe(Now);
  LSobre.Emisor := AEmisor;
  LSobre.Receptor := AReceptor;
  LSobre.Intencion := 'RESPONSE';
  LSobre.Prioridad := 'normal';
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := ATexto;
  TSobresGuguLlm.Sellar(LSobre, AClave);
  Result := TSobresGuguLlm.ComoJson(LSobre);
end;

procedure TTestsGuguLlmAlmacen.LaMigracionCreaLasTresTablas;
var
  LNombre: string;
begin
  for LNombre in ['gugu_sesiones', 'gugu_sobres', 'gugu_auditoria'] do
    Assert.AreEqual(1, Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
      'SELECT COUNT(*) FROM sqlite_master WHERE type = ''table'' AND name = ?', [LNombre])), LNombre);
end;

procedure TTestsGuguLlmAlmacen.UnaSesionNuevaGuardaLaClaveProtegida;
var
  LId, LClave, LRecuperada, LGuardada: string;
  LSesion: TSesionGuguLlm;
begin
  LId := TAlmacenGuguLlm.CrearSesion('Revision', 'tema', 'claude', 'codex', LClave);
  Assert.IsTrue(LId.StartsWith('ses_'));
  Assert.AreEqual(64, Length(LClave));
  Assert.IsTrue(TAlmacenGuguLlm.ObtenerSesion(LId, LSesion));
  Assert.AreEqual(TAlmacenGuguLlm.EstadoActiva, LSesion.Estado);
  Assert.AreEqual(TSobresGuguLlm.Huella(LClave), LSesion.Huella);
  Assert.IsTrue(TAlmacenGuguLlm.ClaveDe(LId, LRecuperada));
  Assert.AreEqual(LClave, LRecuperada);
  LGuardada := TFabricaConexiones.Conexion.ExecSQLScalar('SELECT clave_protegida FROM gugu_sesiones WHERE id = ?', [LId]);
  Assert.IsTrue(Pos(LClave, LGuardada) = 0, 'la clave no esta en claro en la base');
end;

procedure TTestsGuguLlmAlmacen.DosPartesIgualesNoFormanSesion;
var
  LClave, LError: string;
begin
  Assert.WillRaise(
    procedure
    begin
      TAlmacenGuguLlm.CrearSesion('t', '', 'a', 'a', LClave);
    end, EArgumentException);
  Assert.IsFalse(TAlmacenGuguLlm.UnirseASesion('ses_sinclave01', 't', '', 'a', 'b', 'corta', LError));
  Assert.IsTrue(LError <> '');
  Assert.IsFalse(TAlmacenGuguLlm.UnirseASesion('malid', 't', '', 'a', 'b', ClavePrueba, LError));
end;

procedure TTestsGuguLlmAlmacen.LosEnviosLlevanSecuenciaCrecienteYSeValidan;
var
  LId, LClave, LError: string;
  LUno, LDos: TSobreGuguLlm;
  LSesion: TSesionGuguLlm;
  LLista: TArray<TSobreAlmacenado>;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LUno := Default(TSobreGuguLlm);
  LUno.IdSesion := LId;
  LUno.Emisor := 'claude';
  LUno.Receptor := 'codex';
  LUno.Intencion := 'QUERY';
  LUno.TipoContenido := TSobresGuguLlm.TipoTexto;
  LUno.Texto := 'primero';
  LDos := LUno;
  LDos.Texto := 'segundo';
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarEnvio(LUno, LError), LError);
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarEnvio(LDos, LError), LError);
  Assert.AreEqual(Int64(1), LUno.Secuencia);
  Assert.AreEqual(Int64(2), LDos.Secuencia);
  Assert.AreNotEqual(LUno.IdSobre, LDos.IdSobre);
  Assert.IsTrue(TValidadorGuguLlm.Validar(LDos, LClave, 1, LDos.UnixMs).Valido, 'el sobre sale ya sellado');
  Assert.IsTrue(TAlmacenGuguLlm.ObtenerSesion(LId, LSesion));
  Assert.AreEqual(Int64(2), LSesion.SecuenciaEnviada);
  LLista := TAlmacenGuguLlm.ListarSobres(LId, TAlmacenGuguLlm.SentidoEnviado, '', False, 10);
  Assert.AreEqual(2, Integer(Length(LLista)));
  Assert.AreEqual(2, Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, '', 'codex', True, 10))),
    'el receptor local ve lo enviado como pendiente de leer');
  Assert.AreEqual(0, Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, '', 'claude', True, 10))), 'y el emisor no');
  TAlmacenGuguLlm.MarcarLeido(LLista[0].Id);
  Assert.AreEqual(1, Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, '', 'codex', True, 10))));
end;

procedure TTestsGuguLlmAlmacen.UnEnvioDeQuienNoEsParteSeRechaza;
var
  LId, LClave, LError: string;
  LSobre: TSobreGuguLlm;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSesion := LId;
  LSobre.Emisor := 'intruso';
  LSobre.Receptor := 'codex';
  LSobre.Intencion := 'QUERY';
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := 'hola';
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarEnvio(LSobre, LError));
  Assert.IsTrue(LError <> '');
  Assert.AreEqual(0, Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, '', '', False, 10))));
end;

procedure TTestsGuguLlmAlmacen.UnaSesionCerradaNoEnvia;
var
  LId, LClave, LError: string;
  LSobre: TSobreGuguLlm;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  Assert.IsTrue(TAlmacenGuguLlm.CerrarSesion(LId));
  Assert.IsFalse(TAlmacenGuguLlm.CerrarSesion(LId), 'cerrar dos veces no hace nada');
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSesion := LId;
  LSobre.Emisor := 'claude';
  LSobre.Receptor := 'codex';
  LSobre.Intencion := 'QUERY';
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := 'hola';
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarEnvio(LSobre, LError));
  Assert.IsTrue(Pos('cerrada', LError) > 0, LError);
end;

procedure TTestsGuguLlmAlmacen.UnSobreRecibidoValidoSeAcepta;
var
  LId, LClave: string;
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
  LSesion: TSesionGuguLlm;
  LLista: TArray<TSobreAlmacenado>;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'codex', 'claude', LClave, 1, 'respuesta'),
    TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado), LResultado.ErroresEnTexto);
  Assert.IsTrue(LResultado.Valido);
  Assert.IsTrue(TAlmacenGuguLlm.ObtenerSesion(LId, LSesion));
  Assert.AreEqual(Int64(1), LSesion.SecuenciaRecibida);
  LLista := TAlmacenGuguLlm.ListarSobres(LId, TAlmacenGuguLlm.SentidoRecibido, '', True, 10);
  Assert.AreEqual(1, Integer(Length(LLista)), 'queda sin leer');
  TAlmacenGuguLlm.MarcarLeido(LLista[0].Id);
  Assert.AreEqual(0, Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, TAlmacenGuguLlm.SentidoRecibido, '', True, 10))));
end;

procedure TTestsGuguLlmAlmacen.UnaRepeticionNoSeAcepta;
var
  LId, LClave, LJson: string;
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LJson := SobreDe(LId, 'codex', 'claude', LClave, 1, 'una vez');
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarRecepcion(LJson, TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado));
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(LJson, TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado),
    'el mismo sobre dos veces');
  Assert.IsTrue(Pos('repetici', LResultado.ErroresEnTexto) > 0, LResultado.ErroresEnTexto);
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'codex', 'claude', LClave, 1, 'otro con la misma secuencia'),
    TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado), 'otro sobre con la misma secuencia');
  Assert.IsTrue(Pos('Secuencia', LResultado.ErroresEnTexto) > 0, LResultado.ErroresEnTexto);
end;

procedure TTestsGuguLlmAlmacen.UnSobreAlteradoQuedaRechazadoYNoAvanzaLaSecuencia;
var
  LId, LClave, LJson: string;
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
  LSesion: TSesionGuguLlm;
  LLista: TArray<TSobreAlmacenado>;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LJson := SobreDe(LId, 'codex', 'claude', LClave, 1, 'transferencia de 10');
  LJson := StringReplace(LJson, 'transferencia de 10', 'transferencia de 99', []);
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(LJson, TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado));
  Assert.IsFalse(LResultado.HashValido);
  Assert.IsTrue(TAlmacenGuguLlm.ObtenerSesion(LId, LSesion));
  Assert.AreEqual(Int64(0), LSesion.SecuenciaRecibida, 'un sobre rechazado no gasta secuencia');
  LLista := TAlmacenGuguLlm.ListarSobres(LId, TAlmacenGuguLlm.SentidoRecibido, '', False, 10);
  Assert.AreEqual(1, Integer(Length(LLista)), 'queda como evidencia');
  Assert.IsFalse(LLista[0].Valido);
  Assert.IsTrue(LLista[0].Errores <> '');
  Assert.AreEqual(0, Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, TAlmacenGuguLlm.SentidoRecibido, '', True, 10))),
    'un rechazado no sale como pendiente de leer');
  // Y el original, sin alterar, todavia se acepta con la misma secuencia.
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'codex', 'claude', LClave, 1, 'transferencia de 10'),
    TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado), LResultado.ErroresEnTexto);
end;

procedure TTestsGuguLlmAlmacen.UnaCopiaAlteradaNoLeQuitaElSitioAlSobreVerdadero;
var
  LId, LClave, LJson, LAlterado: string;
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LJson := SobreDe(LId, 'codex', 'claude', LClave, 1, 'pago de 10');
  LAlterado := StringReplace(LJson, 'pago de 10', 'pago de 99', []);
  // La copia alterada llega primero, con el mismo id que el sobre de verdad.
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(LAlterado, TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado));
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(LAlterado, TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado),
    'la misma copia otra vez tampoco entra');
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarRecepcion(LJson, TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado),
    'el verdadero se acepta: ' + LResultado.ErroresEnTexto);
  Assert.AreEqual(2, Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, TAlmacenGuguLlm.SentidoRecibido, '', False, 10))),
    'uno rechazado (una sola vez) y uno aceptado');
end;

procedure TTestsGuguLlmAlmacen.LaAuditoriaSeExportaEnJsonYNdjsonEnOrdenCronologico;
var
  LId, LClave, LError, LNdjson, LJson: string;
  LSobre: TSobreGuguLlm;
  LLineas: TArray<string>;
  LRaiz: TJSONObject;
  LRegistros: TJSONArray;
  I: Integer;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSesion := LId;
  LSobre.Emisor := 'claude';
  LSobre.Receptor := 'codex';
  LSobre.Intencion := 'QUERY';
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := 'hola';
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarEnvio(LSobre, LError), LError);

  LNdjson := TAlmacenGuguLlm.ExportarAuditoria('', 100, True);
  LLineas := Trim(LNdjson).Split([#10]);
  Assert.AreEqual(2, Integer(Length(LLineas)), 'sesion creada y enviado: un objeto por linea');
  for I := 0 to Integer(High(LLineas)) do
  begin
    LRaiz := TJSONObject.ParseJSONValue(LLineas[I]) as TJSONObject;
    try
      Assert.IsNotNull(LRaiz, 'cada linea es un JSON: ' + LLineas[I]);
      Assert.AreEqual(Int64(I + 1), (LRaiz.GetValue('id') as TJSONNumber).AsInt64, 'del mas antiguo al mas reciente');
      Assert.AreEqual(64, Length(LRaiz.GetValue('hash').Value));
    finally
      LRaiz.Free;
    end;
  end;

  LJson := TAlmacenGuguLlm.ExportarAuditoria(LId, 100, False);
  LRaiz := TJSONObject.ParseJSONValue(LJson) as TJSONObject;
  try
    Assert.IsTrue(LRaiz.GetValue('cadenaIntegra') is TJSONTrue);
    LRegistros := LRaiz.GetValue('registros') as TJSONArray;
    Assert.AreEqual(2, LRegistros.Count);
    Assert.AreEqual('sesion_creada', (LRegistros.Items[0] as TJSONObject).GetValue('evento').Value);
  finally
    LRaiz.Free;
  end;
  Assert.AreEqual('', Trim(TAlmacenGuguLlm.ExportarAuditoria('ses_otra', 100, True)), 'otra sesion: nada');

  // Si se rompe la cadena, la exportacion en JSON lo dice.
  TFabricaConexiones.Conexion.ExecSQL('UPDATE gugu_auditoria SET detalle = ? WHERE id = 1', ['manipulado']);
  LRaiz := TJSONObject.ParseJSONValue(TAlmacenGuguLlm.ExportarAuditoria('', 100, False)) as TJSONObject;
  try
    Assert.IsTrue(LRaiz.GetValue('cadenaIntegra') is TJSONFalse);
    Assert.AreEqual(Int64(1), (LRaiz.GetValue('idRoto') as TJSONNumber).AsInt64);
  finally
    LRaiz.Free;
  end;
end;

procedure TTestsGuguLlmAlmacen.LosSobresPuedenLlegarDesordenadosPeroNoRepetidos;
var
  LId, LClave: string;
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
  LSesion: TSesionGuguLlm;
  Ahora: Int64;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  Ahora := TSobresGuguLlm.UnixMsDe(System.SysUtils.Now);
  // El 1 se quedo atrasado (su entrega fallo) y llega despues del 2: tiene que entrar.
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'codex', 'claude', LClave, 2, 'dos'), Ahora, LSobre, LResultado),
    LResultado.ErroresEnTexto);
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'codex', 'claude', LClave, 1, 'uno'), Ahora, LSobre, LResultado),
    LResultado.ErroresEnTexto);
  // Pero una secuencia que ya se recibio no entra, aunque sea otro sobre.
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'codex', 'claude', LClave, 1, 'otro uno'), Ahora, LSobre, LResultado));
  Assert.IsTrue(Pos('Secuencia', LResultado.ErroresEnTexto) > 0, LResultado.ErroresEnTexto);
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'codex', 'claude', LClave, 0, 'cero'), Ahora, LSobre, LResultado),
    'la secuencia empieza en 1');
  Assert.IsTrue(TAlmacenGuguLlm.ObtenerSesion(LId, LSesion));
  Assert.AreEqual(Int64(2), LSesion.SecuenciaRecibida);
  Assert.AreEqual(Int64(2), LSesion.RecibidosValidos);
  // Se salta el 3 y llega el 4: se nota que falta uno.
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'codex', 'claude', LClave, 4, 'cuatro'), Ahora, LSobre, LResultado));
  Assert.IsTrue(TAlmacenGuguLlm.ObtenerSesion(LId, LSesion));
  Assert.AreEqual(Int64(4), LSesion.SecuenciaRecibida);
  Assert.AreEqual(Int64(3), LSesion.RecibidosValidos, 'faltan por llegar: la mayor secuencia supera a los recibidos');
end;

procedure TTestsGuguLlmAlmacen.LaFechaSeRenuevaParaReintentarUnaEntregaTardia;
var
  LId, LClave, LError, LJson: string;
  LSobre, LNuevo: TSobreGuguLlm;
  LAlmacenado: TSobreAlmacenado;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSesion := LId;
  LSobre.Emisor := 'claude';
  LSobre.Receptor := 'codex';
  LSobre.Intencion := 'QUERY';
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := 'hola';
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarEnvio(LSobre, LError), LError);
  // Pasados 10 minutos, el sobre original ya no cabe en la ventana de fecha del receptor.
  Assert.IsFalse(TValidadorGuguLlm.Validar(LSobre, LClave, 0, LSobre.UnixMs + 600000).Valido, 'fuera de la ventana');
  Sleep(5);
  Assert.IsTrue(TAlmacenGuguLlm.RenovarFecha(LSobre.IdSobre, LNuevo, LError), LError);
  Assert.AreEqual(LSobre.IdSobre, LNuevo.IdSobre, 'mismo sobre');
  Assert.AreEqual(LSobre.Secuencia, LNuevo.Secuencia, 'misma secuencia');
  Assert.AreEqual(LSobre.HashContenido, LNuevo.HashContenido, 'mismo contenido');
  Assert.IsTrue(LNuevo.UnixMs > LSobre.UnixMs, 'fecha nueva');
  Assert.AreNotEqual(LSobre.Firma, LNuevo.Firma, 'firmado otra vez');
  Assert.IsTrue(TValidadorGuguLlm.Validar(LNuevo, LClave, 0, LNuevo.UnixMs + 1000).Valido, 'el renovado vale');
  // Lo guardado es lo renovado, y queda anotado.
  Assert.IsTrue(TAlmacenGuguLlm.ObtenerSobre(LSobre.IdSobre, LAlmacenado));
  LJson := LAlmacenado.SobreJson;
  Assert.IsTrue(TSobresGuguLlm.DesdeJson(LJson, LSobre, LError));
  Assert.AreEqual(LNuevo.UnixMs, LSobre.UnixMs);
  Assert.AreEqual(LNuevo.Firma, LAlmacenado.Firma);
  Assert.IsTrue(TAlmacenGuguLlm.ExportarAuditoria(LId, 100, True).Contains('"evento":"renovado"'));
  Assert.IsFalse(TAlmacenGuguLlm.RenovarFecha('env_noexiste', LNuevo, LError), 'un sobre que no existe');
  Assert.IsTrue(LError <> '');
end;

procedure TTestsGuguLlmAlmacen.LosTokensSeGuardanComoHuellaYSeComprueban;
var
  LId, LClave, LToken, LOtro, LMotivo: string;
  LSesion: TSesionGuguLlm;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  Assert.IsTrue(TAlmacenGuguLlm.ParteAutorizada(LId, 'claude', '', LMotivo), 'sin token la parte esta abierta');
  Assert.IsTrue(TAlmacenGuguLlm.EmitirToken(LId, 'claude', LToken));
  Assert.AreEqual(64, Length(LToken));
  Assert.IsTrue(TAlmacenGuguLlm.ObtenerSesion(LId, LSesion));
  Assert.AreNotEqual(LToken, LSesion.TokenA, 'en la base solo queda su huella');
  Assert.AreEqual(64, Length(LSesion.TokenA));
  Assert.AreEqual('', LSesion.TokenB, 'la otra parte sigue abierta');

  Assert.IsTrue(TAlmacenGuguLlm.ParteAutorizada(LId, 'claude', LToken, LMotivo), LMotivo);
  Assert.IsFalse(TAlmacenGuguLlm.ParteAutorizada(LId, 'claude', '', LMotivo));
  Assert.IsTrue(Pos('token', LMotivo) > 0, LMotivo);
  Assert.IsFalse(TAlmacenGuguLlm.ParteAutorizada(LId, 'claude', StringOfChar('a', 64), LMotivo), 'token equivocado');
  Assert.IsTrue(TAlmacenGuguLlm.ParteAutorizada(LId, 'codex', '', LMotivo), 'codex sigue abierta');
  Assert.IsFalse(TAlmacenGuguLlm.ParteAutorizada(LId, 'intruso', LToken, LMotivo), 'no es parte');
  Assert.IsFalse(TAlmacenGuguLlm.ParteAutorizada('ses_noexiste', 'claude', LToken, LMotivo));
  Assert.IsFalse(TAlmacenGuguLlm.EmitirToken(LId, 'intruso', LOtro), 'no es parte');
  Assert.IsFalse(TAlmacenGuguLlm.EmitirToken('ses_noexiste', 'claude', LOtro));

  // Emitir otro invalida el anterior.
  Assert.IsTrue(TAlmacenGuguLlm.EmitirToken(LId, 'claude', LOtro));
  Assert.AreNotEqual(LToken, LOtro);
  Assert.IsFalse(TAlmacenGuguLlm.ParteAutorizada(LId, 'claude', LToken, LMotivo), 'el viejo ya no vale');
  Assert.IsTrue(TAlmacenGuguLlm.ParteAutorizada(LId, 'claude', LOtro, LMotivo));
  Assert.IsTrue(TAlmacenGuguLlm.ExportarAuditoria(LId, 100, True).Contains('"evento":"token_emitido"'));
  Assert.IsFalse(TAlmacenGuguLlm.ExportarAuditoria(LId, 100, True).Contains(LOtro), 'el token no esta en la auditoria');
end;

procedure TTestsGuguLlmAlmacen.UnaParejaQueInundaSeFrenaYNoLlenaLaBase;
var
  LId, LClave, LJson, LAuditoria: string;
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
  I, LAceptados, LExcesos: Integer;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LExcesos := 0;
  for I := 1 to TAlmacenGuguLlm.MaxRecepcionesPorMinuto + 10 do
  begin
    // Sobres alterados, todos distintos: cada uno se rechaza por su hash.
    LJson := SobreDe(LId, 'codex', 'claude', LClave, I, 'mensaje ' + IntToStr(I));
    LJson := StringReplace(LJson, 'mensaje ' + IntToStr(I), 'mensaje X' + IntToStr(I), []);
    if (not TAlmacenGuguLlm.RegistrarRecepcion(LJson, TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado)) and
      (Pos('Demasiados', LResultado.ErroresEnTexto) > 0) then
      Inc(LExcesos);
  end;
  LAceptados := Integer(Length(TAlmacenGuguLlm.ListarSobres(LId, TAlmacenGuguLlm.SentidoRecibido, '', False, 500)));
  Assert.AreEqual(10, LExcesos, 'los que pasan del tope se rechazan sin mirarlos');
  Assert.IsTrue(LAceptados <= TAlmacenGuguLlm.MaxRecepcionesPorMinuto, 'y no se guardan: hay ' + IntToStr(LAceptados));
  LAuditoria := TAlmacenGuguLlm.ExportarAuditoria(LId, 5000, True);
  Assert.AreEqual(1, Integer(Length(LAuditoria.Split(['"evento":"limite"']))) - 1, 'un solo aviso de limite por minuto');
  Assert.IsTrue(Integer(Length(LAuditoria.Split([#10]))) < TAlmacenGuguLlm.MaxRecepcionesPorMinuto + 10, 'la auditoria tampoco crece sin tope');
end;

procedure TTestsGuguLlmAlmacen.UnSobreEnormeSeRechazaSinLeerlo;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(StringOfChar('a', TAlmacenGuguLlm.MaxCaracteresSobre + 1),
    TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado));
  Assert.IsTrue(Pos('demasiado grande', LResultado.ErroresEnTexto) > 0, LResultado.ErroresEnTexto);
end;

procedure TTestsGuguLlmAlmacen.RecibirDeParejaDevuelveUnaRespuestaQueSeInterpreta;
var
  LId, LClave, LJson, LMotivo, LRespuesta: string;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LJson := SobreDe(LId, 'codex', 'claude', LClave, 1, 'hola');
  LRespuesta := TAlmacenGuguLlm.RecibirDePareja(LJson, TSobresGuguLlm.UnixMsDe(Now));
  // El listener la mete dentro de "resultado", como el resto de tipos de /gugu/consulta.
  Assert.IsTrue(TAlmacenGuguLlm.RespuestaAceptada('{"nombre":"x","resultado":' + LRespuesta + '}', LMotivo), LMotivo);
  LRespuesta := TAlmacenGuguLlm.RecibirDePareja(LJson, TSobresGuguLlm.UnixMsDe(Now));
  Assert.IsFalse(TAlmacenGuguLlm.RespuestaAceptada('{"resultado":' + LRespuesta + '}', LMotivo), 'repetido');
  Assert.IsTrue(Pos('repetici', LMotivo) > 0, LMotivo);
  Assert.IsFalse(TAlmacenGuguLlm.RespuestaAceptada('esto no es json', LMotivo));
  Assert.IsTrue(LMotivo <> '');
  Assert.IsFalse(TAlmacenGuguLlm.RespuestaAceptada('{"resultado":"texto"}', LMotivo), 'no es un objeto de sobre');
  Assert.IsFalse(TAlmacenGuguLlm.RespuestaAceptada('{"resultado":{"aceptado":false,"errores":["a","b"]}}', LMotivo));
  Assert.AreEqual('a; b', LMotivo);
end;

procedure TTestsGuguLlmAlmacen.UnSobreAceptadoDejaUnAvisoEnElBuzonSinSuContenido;
var
  LId, LClave: string;
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
  LMensajes: TArray<TMensajeBuzon>;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'codex', 'claude', LClave, 1, 'contenido privado'),
    TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado));
  LMensajes := TBuzon.Leer('claude', False);
  Assert.AreEqual(1, Integer(Length(LMensajes)));
  Assert.AreEqual(TAlmacenGuguLlm.OrigenAvisos, LMensajes[0].Origen);
  Assert.IsTrue(Pos('gugu_recibir_sobres', LMensajes[0].Cuerpo) > 0);
  Assert.IsTrue(Pos('contenido privado', LMensajes[0].Cuerpo) = 0, 'el aviso no lleva el contenido');
  // Un sobre rechazado no avisa.
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'codex', 'claude', LClave, 1, 'otra vez'),
    TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado));
  Assert.AreEqual(0, Integer(Length(TBuzon.Leer('claude', False))), 'el primero ya se leyo y no hay otro');
end;

procedure TTestsGuguLlmAlmacen.UnEnvioLocalAvisaSoloSiElReceptorEstaRegistrado;
var
  LId, LClave, LError, LToken, LAviso: string;
  LSobre: TSobreGuguLlm;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSesion := LId;
  LSobre.Emisor := 'claude';
  LSobre.Receptor := 'codex';
  LSobre.Intencion := 'QUERY';
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := 'uno';
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarEnvio(LSobre, LError), LError);
  Assert.AreEqual(0, Integer(Length(TBuzon.Leer('codex', False))), 'codex no esta registrado aqui: vive en otro ordenador');
  Assert.IsTrue(TBuzon.Registrar('codex', 'codex', 'p', False, '', LToken, LAviso));
  LSobre.IdSobre := '';
  LSobre.Texto := 'dos';
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarEnvio(LSobre, LError), LError);
  Assert.AreEqual(1, Integer(Length(TBuzon.Leer('codex', False))), 'ahora si');
end;

procedure TTestsGuguLlmAlmacen.UnSobreDeUnaSesionDesconocidaSeRechaza;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe('ses_noexiste01', 'a', 'b', ClavePrueba, 1, 'hola'),
    TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado));
  Assert.IsTrue(Pos('no existe', LResultado.ErroresEnTexto) > 0, LResultado.ErroresEnTexto);
end;

procedure TTestsGuguLlmAlmacen.UnSobreEntreOtrasPartesSeRechaza;
var
  LId, LClave: string;
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  // Bien firmado con la clave de la sesion, pero de alguien que no es parte de ella.
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion(SobreDe(LId, 'intruso', 'claude', LClave, 1, 'hola'),
    TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado));
  Assert.IsTrue(Pos('partes', LResultado.ErroresEnTexto) > 0, LResultado.ErroresEnTexto);
end;

procedure TTestsGuguLlmAlmacen.LaAuditoriaEncadenaYDetectaManipulacion;
var
  LId, LClave, LError: string;
  LSobre: TSobreGuguLlm;
  LRoto: Int64;
  LLista: TArray<TRegistroAuditoriaGuguLlm>;
begin
  Assert.IsTrue(TAlmacenGuguLlm.VerificarAuditoria(LRoto), 'una auditoria vacia es correcta');
  LId := TAlmacenGuguLlm.CrearSesion('t', '', 'claude', 'codex', LClave);
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSesion := LId;
  LSobre.Emisor := 'claude';
  LSobre.Receptor := 'codex';
  LSobre.Intencion := 'QUERY';
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := 'hola';
  Assert.IsTrue(TAlmacenGuguLlm.RegistrarEnvio(LSobre, LError), LError);
  Assert.IsTrue(TAlmacenGuguLlm.CerrarSesion(LId));
  LLista := TAlmacenGuguLlm.ListarAuditoria(LId, 10);
  Assert.AreEqual(3, Integer(Length(LLista)), 'sesion creada, enviado y sesion cerrada');
  Assert.AreEqual(TAlmacenGuguLlm.EventoSesionCerrada, LLista[0].Evento, 'el mas reciente primero');
  Assert.AreEqual(LLista[1].Hash, LLista[0].HashAnterior, 'cada registro apunta al anterior');
  Assert.AreEqual(TAlmacenGuguLlm.HashInicial, LLista[2].HashAnterior);
  Assert.IsTrue(TAlmacenGuguLlm.VerificarAuditoria(LRoto));

  // Alterar el detalle de un registro intermedio se nota.
  TFabricaConexiones.Conexion.ExecSQL('UPDATE gugu_auditoria SET detalle = ? WHERE id = ?', ['otra cosa', LLista[1].Id]);
  Assert.IsFalse(TAlmacenGuguLlm.VerificarAuditoria(LRoto));
  Assert.AreEqual(LLista[1].Id, LRoto, 'dice cual es el primero que no encaja');
  TFabricaConexiones.Conexion.ExecSQL('UPDATE gugu_auditoria SET detalle = ? WHERE id = ?', [LLista[1].Detalle, LLista[1].Id]);
  Assert.IsTrue(TAlmacenGuguLlm.VerificarAuditoria(LRoto), 'restaurado vuelve a cuadrar');

  // Borrar un registro intermedio tambien.
  TFabricaConexiones.Conexion.ExecSQL('DELETE FROM gugu_auditoria WHERE id = ?', [LLista[1].Id]);
  Assert.IsFalse(TAlmacenGuguLlm.VerificarAuditoria(LRoto));
  Assert.AreEqual(LLista[0].Id, LRoto);
end;

procedure TTestsGuguLlmAlmacen.ElJsonQueNoEsUnSobreSeAudita;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
  LLista: TArray<TRegistroAuditoriaGuguLlm>;
begin
  Assert.IsFalse(TAlmacenGuguLlm.RegistrarRecepcion('no es json', TSobresGuguLlm.UnixMsDe(Now), LSobre, LResultado));
  Assert.IsTrue(Length(LResultado.Errores) > 0);
  LLista := TAlmacenGuguLlm.ListarAuditoria('', 10);
  Assert.AreEqual(1, Integer(Length(LLista)));
  Assert.AreEqual(TAlmacenGuguLlm.EventoRechazado, LLista[0].Evento);
end;

procedure TTestsGuguLlmAlmacen.LaClaveGuguLlmNaceApagada;
var
  LClave: TClaveIni;
begin
  Assert.IsTrue(TClavesIni.Buscar('GuguLlm', LClave));
  Assert.AreEqual('0', LClave.Defecto, 'los sobres de GuGu-LLM se activan a proposito');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsGuguLlmSobre);
  TDUnitX.RegisterTestFixture(TTestsProteccion);
  TDUnitX.RegisterTestFixture(TTestsGuguLlmGrupo);
  TDUnitX.RegisterTestFixture(TTestsGuguLlmAlmacen);

end.
