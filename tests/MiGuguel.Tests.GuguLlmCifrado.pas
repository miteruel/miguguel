// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.GuguLlmCifrado;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>
  /// El nivel 2 de GuGu-LLM: AES-256-GCM de CNG con los vectores oficiales (GCM casos 13 y 16, los del NIST), HMAC con el RFC 4231
  /// y HKDF con el RFC 5869, comprobados aparte con OpenSSL; pruebas negativas (etiqueta, nonce, datos asociados, cifrado o clave
  /// alterados no descifran); y los sobres cifrados: ida y vuelta, rechazo sin GuguLlmCifrado, rechazo de un sobre alterado, que
  /// el texto no se escape por el resumen ni por el JSON, y un sobre hecho con Python (OpenSSL) solo con la especificación.
  /// </summary>
  [TestFixture]
  TTestsGuguLlmCifrado = class
  public
    [Test] procedure AesGcmCumpleLosVectoresDelNist;
    [Test] procedure HmacYHkdfCumplenSusRfc;
    [Test] procedure CualquierAlteracionImpideDescifrar;
    [Test] procedure LosAleatoriosNoSeRepiten;
    [Test] procedure UnSobreCifradoVaYVuelve;
    [Test] procedure SinGuguLlmCifradoUnSobreCifradoSeRechaza;
    [Test] procedure UnSobreCifradoAlteradoSeRechaza;
    [Test] procedure ElTextoNoSaleNiPorElResumenNiPorElJson;
    [Test] procedure UnSobreCifradoConPythonSeValidaYSeDescifra;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.GuguLlmCifrado,
  MiGuguel.Nucleo.GuguLlmSobre,
  MiGuguel.Nucleo.GuguLlmValidador;

const
  ClaveSesion = '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff';
  // Hecho con scratchpad\sobre-cifrado-referencia.py (Python, cryptography/OpenSSL) siguiendo GUGU_PROTOCOLO.md, con esa clave.
  SobrePython =
    '{"protocol":"GuguLlm/1","metadata":{"envelopeId":"env_abababababababababababababababab","sessionId":' +
    '"ses_cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd","sequenceNumber":7,"unixMs":1793235338663,"sender":"claude-a","recipient":' +
    '"codex-b","intent":"QUERY","priority":"normal"},"security":{"cipher":"AES-256-GCM","payloadHash":' +
    '"3a40fc453b47fdc16801d025e7cd7e490f82d65c988e28c30d992bf457af9af2","signature":' +
    '"8f40a53afcbaaef7d877625d06e855ba0d1e54b360c0c4606fd0bb2e5b22703b"},"payload":{"contentType":"text","nonce":' +
    '"0102030405060708090a0b0c","ciphertext":"TWfzsadUcUdwZ6l50diNfe/qF7akbMwH4MpNjhE55vp78h37juzyzUVTDDyoF1M43KV7cLQJUTsMr' +
    'qDb7wYCZeIvkefVU6tGRc75OzJbyE7qOg==","tag":"d675db5a2731aeaedeeab7b81339b00d"}}';
  UnixMsPython = 1793235338663;

function Hex(const ATexto: string): TBytes;
begin
  Assert.IsTrue(TCifradoGuguLlm.DeHex(ATexto, Result), 'hexadecimal de la prueba: ' + ATexto);
end;

function SobreDePrueba: TSobreGuguLlm;
begin
  Result := Default(TSobreGuguLlm);
  Result.IdSobre := TSobresGuguLlm.NuevoIdSobre;
  Result.IdSesion := 'ses_' + StringOfChar('e', 32);
  Result.Secuencia := 1;
  Result.UnixMs := 1793235338663;
  Result.Emisor := 'claude-a';
  Result.Receptor := 'codex-b';
  Result.Intencion := 'QUERY';
  Result.Prioridad := 'normal';
  Result.TipoContenido := TSobresGuguLlm.TipoTexto;
  Result.Texto := 'El secreto: la cuenta 1234 y «comillas».';
end;

procedure TTestsGuguLlmCifrado.AesGcmCumpleLosVectoresDelNist;
var
  LCifrado, LEtiqueta, LClaro: TBytes;
begin
  // Caso 16: AES-256, IV de 96 bits, con datos asociados.
  TCifradoGuguLlm.CifrarAesGcm(Hex('feffe9928665731c6d6a8f9467308308feffe9928665731c6d6a8f9467308308'),
    Hex('cafebabefacedbaddecaf888'),
    Hex('d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39'),
    Hex('feedfacedeadbeeffeedfacedeadbeefabaddad2'), LCifrado, LEtiqueta);
  Assert.AreEqual('522dc1f099567d07f47f37a32a84427d643a8cdcbfe5c0c97598a2bd2555d1aa8cb08e48590dbb3da7b08b1056828838c5f61e6393ba7a0abcc9f662',
    TCifradoGuguLlm.AHex(LCifrado));
  Assert.AreEqual('76fc6ece0f4e1768cddf8853bb2d551b', TCifradoGuguLlm.AHex(LEtiqueta));
  Assert.IsTrue(TCifradoGuguLlm.DescifrarAesGcm(Hex('feffe9928665731c6d6a8f9467308308feffe9928665731c6d6a8f9467308308'),
    Hex('cafebabefacedbaddecaf888'), LCifrado, Hex('feedfacedeadbeeffeedfacedeadbeefabaddad2'), LEtiqueta, LClaro));
  Assert.AreEqual('d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39',
    TCifradoGuguLlm.AHex(LClaro));
  // Caso 13: clave, IV y texto vacíos o a cero; solo etiqueta.
  TCifradoGuguLlm.CifrarAesGcm(Hex(StringOfChar('0', 64)), Hex(StringOfChar('0', 24)), nil, nil, LCifrado, LEtiqueta);
  Assert.AreEqual(0, Integer(Length(LCifrado)));
  Assert.AreEqual('530f8afbc74536b9a963b4f1c4cb738b', TCifradoGuguLlm.AHex(LEtiqueta));
end;

procedure TTestsGuguLlmCifrado.HmacYHkdfCumplenSusRfc;
var
  LClave: TBytes;
begin
  SetLength(LClave, 20);
  FillChar(LClave[0], 20, $0b);
  Assert.AreEqual('b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7',
    TCifradoGuguLlm.AHex(TCifradoGuguLlm.HmacSha256(LClave, TEncoding.ASCII.GetBytes('Hi There'))), 'RFC 4231, caso 1');
  Assert.AreEqual('5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843',
    TCifradoGuguLlm.AHex(TCifradoGuguLlm.HmacSha256(TEncoding.ASCII.GetBytes('Jefe'),
    TEncoding.ASCII.GetBytes('what do ya want for nothing?'))), 'RFC 4231, caso 2');
  SetLength(LClave, 22);
  FillChar(LClave[0], 22, $0b);
  Assert.AreEqual('3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865',
    TCifradoGuguLlm.AHex(TCifradoGuguLlm.Hkdf(LClave, Hex('000102030405060708090a0b0c'), Hex('f0f1f2f3f4f5f6f7f8f9'), 42)),
    'RFC 5869, caso 1');
  // La clave de cifrado de una sesión, la misma que deriva Python (sobre-cifrado-referencia.py).
  Assert.IsTrue(TCifradoGuguLlm.ClaveDeSesion(ClaveSesion, LClave));
  Assert.AreEqual('16d22b3753dc26d6325f6ca70cf401dee75f6fda88d4a9e0d6e2544e03aa3d08', TCifradoGuguLlm.AHex(LClave));
  Assert.IsFalse(TCifradoGuguLlm.ClaveDeSesion('corta', LClave), 'una clave que no son 64 hexadecimales');
  Assert.IsFalse(TCifradoGuguLlm.ClaveDeSesion(StringOfChar('z', 64), LClave));
end;

procedure TTestsGuguLlmCifrado.CualquierAlteracionImpideDescifrar;
var
  LClave, LNonce, LAad, LCifrado, LEtiqueta, LClaro, LOtro: TBytes;
begin
  LClave := TCifradoGuguLlm.Aleatorios(32);
  LNonce := TCifradoGuguLlm.Aleatorios(12);
  LAad := TEncoding.UTF8.GetBytes('cabecera');
  TCifradoGuguLlm.CifrarAesGcm(LClave, LNonce, TEncoding.UTF8.GetBytes('texto secreto'), LAad, LCifrado, LEtiqueta);
  Assert.IsTrue(TCifradoGuguLlm.DescifrarAesGcm(LClave, LNonce, LCifrado, LAad, LEtiqueta, LClaro));
  Assert.AreEqual('texto secreto', TEncoding.UTF8.GetString(LClaro));

  LOtro := Copy(LEtiqueta);
  LOtro[0] := LOtro[0] xor 1;
  Assert.IsFalse(TCifradoGuguLlm.DescifrarAesGcm(LClave, LNonce, LCifrado, LAad, LOtro, LClaro), 'etiqueta alterada');
  Assert.AreEqual(0, Integer(Length(LClaro)), 'sin autenticar no sale nada');
  LOtro := Copy(LCifrado);
  LOtro[3] := LOtro[3] xor $80;
  Assert.IsFalse(TCifradoGuguLlm.DescifrarAesGcm(LClave, LNonce, LOtro, LAad, LEtiqueta, LClaro), 'un byte del cifrado');
  Assert.IsFalse(TCifradoGuguLlm.DescifrarAesGcm(LClave, LNonce, LCifrado, TEncoding.UTF8.GetBytes('cabecerA'), LEtiqueta,
    LClaro), 'datos asociados distintos');
  LOtro := Copy(LNonce);
  LOtro[11] := LOtro[11] xor 1;
  Assert.IsFalse(TCifradoGuguLlm.DescifrarAesGcm(LClave, LOtro, LCifrado, LAad, LEtiqueta, LClaro), 'otro nonce');
  Assert.IsFalse(TCifradoGuguLlm.DescifrarAesGcm(TCifradoGuguLlm.Aleatorios(32), LNonce, LCifrado, LAad, LEtiqueta, LClaro),
    'otra clave');
  Assert.IsFalse(TCifradoGuguLlm.DescifrarAesGcm(LClave, LNonce, LCifrado, LAad, Copy(LEtiqueta, 0, 12), LClaro),
    'una etiqueta recortada no se acepta');
  Assert.WillRaise(
    procedure
    var
      LC, LE: TBytes;
    begin
      TCifradoGuguLlm.CifrarAesGcm(Copy(LClave, 0, 16), LNonce, nil, nil, LC, LE);
    end, ECifradoGuguLlm, 'solo AES-256: una clave de 16 bytes no');
end;

procedure TTestsGuguLlmCifrado.LosAleatoriosNoSeRepiten;
var
  LUno, LDos: TBytes;
begin
  LUno := TCifradoGuguLlm.Aleatorios(32);
  LDos := TCifradoGuguLlm.Aleatorios(32);
  Assert.AreEqual(32, Integer(Length(LUno)));
  Assert.AreNotEqual(TCifradoGuguLlm.AHex(LUno), TCifradoGuguLlm.AHex(LDos));
end;

procedure TTestsGuguLlmCifrado.UnSobreCifradoVaYVuelve;
var
  LSobre, LLeido, LOtraVez: TSobreGuguLlm;
  LError: string;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := SobreDePrueba;
  TSobresGuguLlm.SellarCon(LSobre, ClaveSesion, True);
  Assert.AreEqual(TSobresGuguLlm.CifradoAes, LSobre.Cifrado);
  Assert.AreEqual('', LSobre.Texto, 'el registro queda como lo que viaja: sin el texto en claro');
  Assert.IsTrue(TSobresGuguLlm.DesdeJson(TSobresGuguLlm.ComoJson(LSobre), LLeido, LError), LError);
  LResultado := TValidadorGuguLlm.Validar(LLeido, ClaveSesion, 0, LLeido.UnixMs, TValidadorGuguLlm.ToleranciaMsDefecto, True);
  Assert.IsTrue(LResultado.Valido, LResultado.ErroresEnTexto);
  Assert.IsTrue(TSobresGuguLlm.Descifrar(LLeido, ClaveSesion, LError), LError);
  Assert.AreEqual('El secreto: la cuenta 1234 y «comillas».', LLeido.Texto);
  // Datos estructurados, también.
  LSobre := SobreDePrueba;
  LSobre.TipoContenido := TSobresGuguLlm.TipoDatos;
  LSobre.Texto := '';
  LSobre.EsquemaUri := 'urn:prueba';
  LSobre.DatosJson := '{"b":2,"a":[1,"x"]}';
  TSobresGuguLlm.SellarCon(LSobre, ClaveSesion, True);
  Assert.IsTrue(TSobresGuguLlm.DesdeJson(TSobresGuguLlm.ComoJson(LSobre), LLeido, LError));
  Assert.IsTrue(TValidadorGuguLlm.Validar(LLeido, ClaveSesion, 0, LLeido.UnixMs, TValidadorGuguLlm.ToleranciaMsDefecto,
    True).Valido);
  Assert.IsTrue(TSobresGuguLlm.Descifrar(LLeido, ClaveSesion, LError), LError);
  Assert.AreEqual('urn:prueba', LLeido.EsquemaUri);
  Assert.Contains(LLeido.DatosJson, '"x"');
  // Cada sellado usa un nonce nuevo: el mismo sobre sellado dos veces no se parece.
  LOtraVez := SobreDePrueba;
  LSobre := SobreDePrueba;
  TSobresGuguLlm.SellarCon(LSobre, ClaveSesion, True);
  TSobresGuguLlm.SellarCon(LOtraVez, ClaveSesion, True);
  Assert.AreNotEqual(LSobre.Nonce, LOtraVez.Nonce);
  Assert.AreNotEqual(LSobre.CifradoBase64, LOtraVez.CifradoBase64);
end;

procedure TTestsGuguLlmCifrado.SinGuguLlmCifradoUnSobreCifradoSeRechaza;
var
  LSobre: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
begin
  LSobre := SobreDePrueba;
  TSobresGuguLlm.SellarCon(LSobre, ClaveSesion, True);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClaveSesion, 0, LSobre.UnixMs);
  Assert.IsFalse(LResultado.Valido);
  Assert.Contains(LResultado.ErroresEnTexto, 'GuguLlmCifrado=1');
  // Y un cifrado desconocido no pasa nunca.
  LSobre.Cifrado := 'XOR';
  Assert.Contains(TValidadorGuguLlm.Validar(LSobre, ClaveSesion, 0, LSobre.UnixMs, TValidadorGuguLlm.ToleranciaMsDefecto,
    True).ErroresEnTexto, 'desconocido');
end;

procedure TTestsGuguLlmCifrado.UnSobreCifradoAlteradoSeRechaza;
var
  LSobre, LAlterado: TSobreGuguLlm;
  LResultado: TResultadoValidacionGuguLlm;
  LBytes: TBytes;
  LCaracter: Char;
begin
  LSobre := SobreDePrueba;
  TSobresGuguLlm.SellarCon(LSobre, ClaveSesion, True);
  // La cabecera: la firma lo detecta.
  LAlterado := LSobre;
  LAlterado.Intencion := 'RESPONSE';
  LResultado := TValidadorGuguLlm.Validar(LAlterado, ClaveSesion, 0, LAlterado.UnixMs, TValidadorGuguLlm.ToleranciaMsDefecto, True);
  Assert.IsFalse(LResultado.FirmaValida, 'cabecera alterada');
  // Un carácter del cifrado: el hash lo detecta.
  LAlterado := LSobre;
  LCaracter := LAlterado.CifradoBase64[5];
  if LCaracter = 'A' then
    LAlterado.CifradoBase64[5] := 'B'
  else
    LAlterado.CifradoBase64[5] := 'A';
  LResultado := TValidadorGuguLlm.Validar(LAlterado, ClaveSesion, 0, LAlterado.UnixMs, TValidadorGuguLlm.ToleranciaMsDefecto, True);
  Assert.IsFalse(LResultado.Valido, 'cifrado alterado');
  Assert.IsFalse(LResultado.HashValido);
  // Alguien con la clave que vuelve a firmar un cifrado alterado (un fallo, no un ataque): la etiqueta GCM lo frena igual.
  LAlterado.HashContenido := TSobresGuguLlm.HashDe(LAlterado);
  LAlterado.Firma := TSobresGuguLlm.FirmaDe(LAlterado, ClaveSesion);
  LResultado := TValidadorGuguLlm.Validar(LAlterado, ClaveSesion, 0, LAlterado.UnixMs, TValidadorGuguLlm.ToleranciaMsDefecto, True);
  Assert.IsTrue(LResultado.FirmaValida and LResultado.HashValido, 'la firma y el hash cuadran');
  Assert.IsFalse(LResultado.Valido, 'pero no descifra');
  Assert.Contains(LResultado.ErroresEnTexto, 'etiqueta');
  // Con otra clave: ni firma ni descifrado.
  Assert.IsFalse(TValidadorGuguLlm.Validar(LSobre, StringOfChar('f', 64), 0, LSobre.UnixMs,
    TValidadorGuguLlm.ToleranciaMsDefecto, True).Valido, 'otra clave');
  // Un sobre cifrado que además lleva el texto en claro es sospechoso: se rechaza.
  LAlterado := LSobre;
  LAlterado.Texto := 'en claro';
  Assert.Contains(TValidadorGuguLlm.Validar(LAlterado, ClaveSesion, 0, LAlterado.UnixMs, TValidadorGuguLlm.ToleranciaMsDefecto,
    True).ErroresEnTexto, 'en claro');
  LBytes := nil;
end;

procedure TTestsGuguLlmCifrado.ElTextoNoSaleNiPorElResumenNiPorElJson;
var
  LSobre: TSobreGuguLlm;
  LJson: string;
begin
  LSobre := SobreDePrueba;
  TSobresGuguLlm.SellarCon(LSobre, ClaveSesion, True);
  LJson := TSobresGuguLlm.ComoJson(LSobre);
  // «secreto» no aparece por azar en un base64 de unos 100 caracteres; una cifra corta sí podría, por eso no se busca.
  Assert.DoesNotContain(LJson, 'secreto');
  Assert.DoesNotContain(LJson, '"text":', 'el payload no lleva el campo text (contentType sí dice "text")');
  Assert.AreEqual('(cifrado con AES-256-GCM)', TSobresGuguLlm.Resumen(LSobre, 200));
  // El hash es el del cifrado, no el del texto: no deja comprobar si dos sobres dicen lo mismo.
  Assert.AreNotEqual(TSobresGuguLlm.HashDe(SobreDePrueba), LSobre.HashContenido);
end;

procedure TTestsGuguLlmCifrado.UnSobreCifradoConPythonSeValidaYSeDescifra;
var
  LSobre: TSobreGuguLlm;
  LError: string;
  LResultado: TResultadoValidacionGuguLlm;
begin
  Assert.IsTrue(TSobresGuguLlm.DesdeJson(SobrePython, LSobre, LError), LError);
  LResultado := TValidadorGuguLlm.Validar(LSobre, ClaveSesion, 0, UnixMsPython, TValidadorGuguLlm.ToleranciaMsDefecto, True);
  Assert.IsTrue(LResultado.Valido, 'el sobre de Python: ' + LResultado.ErroresEnTexto);
  Assert.IsTrue(TSobresGuguLlm.Descifrar(LSobre, ClaveSesion, LError), LError);
  Assert.AreEqual('Hola desde Python: ñ, «comillas» y "escapes".', LSobre.Texto);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsGuguLlmCifrado);

end.
