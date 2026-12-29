// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.MakerAi;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsMakerAi = class
  public
    [Test] procedure ConChatDesactivadoNoHaceNingunaPeticion;
    [Test] procedure SinModeloDaUnErrorClaro;
    [Test] procedure UnDriverDesconocidoDaUnErrorClaro;
    [Test] procedure CadaDriverDelMapaSeCreaSinRed;
    [Test] procedure ElNombreCortoSeTraduceAlDriver;
    // Mensajes de fallo de Ollama: van aquí porque esta unidad ya prueba los proveedores de chat.
    [Test] procedure UnFalloPorTiempoDiceQueAjustar;
    [Test] procedure UnFalloDeConexionLoDiceAsi;
    [Test] procedure SiLosEmbeddingsNoRespondenAconsejaReiniciarOllama;
    [Test] procedure UnaRespuestaCortadaNoSeConfundeConNoConectar;
    [Test] procedure LaUrlDelDriverTerminaSiempreEnBarra;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.MakerAi,
  MiGuguel.Semantica.Ollama;

procedure TTestsMakerAi.ConChatDesactivadoNoHaceNingunaPeticion;
var
  LChat: IProveedorChat;
  LLanzo: Boolean;
begin
  // Con SemanticaActiva=0 solo se lanza el error de desactivado: ni siquiera se intenta conectar.
  LChat := CrearProveedorMakerAi('lmstudio', 'http://127.0.0.1:1/v1/', 'modelo', False);
  LLanzo := False;
  try
    LChat.Responder('s', 'p');
  except
    on EProveedorDesactivado do
      LLanzo := True;
  end;
  Assert.IsTrue(LLanzo, 'lanza EProveedorDesactivado sin llamar a la red');
  Assert.AreEqual('modelo', LChat.NombreModelo);
end;

procedure TTestsMakerAi.SinModeloDaUnErrorClaro;
var
  LChat: IProveedorChat;
  LMensaje: string;
begin
  LChat := CrearProveedorMakerAi('lmstudio', 'http://127.0.0.1:1/v1/', '', True);
  LMensaje := '';
  try
    LChat.Responder('s', 'p');
  except
    on E: EProveedorOllama do
      LMensaje := E.Message;
  end;
  Assert.IsTrue(LMensaje.Contains('MakerAiModeloChat'), 'indica qué clave falta');
end;

procedure TTestsMakerAi.UnDriverDesconocidoDaUnErrorClaro;
var
  LChat: IProveedorChat;
  LMensaje: string;
begin
  LChat := CrearProveedorMakerAi('inventado', '', 'modelo', True);
  LMensaje := '';
  try
    LChat.Responder('s', 'p');
  except
    on E: EProveedorOllama do
      LMensaje := E.Message;
  end;
  Assert.IsTrue(LMensaje.Contains('no existe'), 'avisa de que el driver no existe');
end;

procedure TTestsMakerAi.CadaDriverDelMapaSeCreaSinRed;
var
  LNombres: TArray<string>;
  LNombre: string;
  LChat: IProveedorChat;
begin
  LNombres := TArray<string>.Create('lmstudio', 'ollama', 'openai', 'claude', 'gemini', 'groq', 'mistral',
    'deepseek', 'generic');
  for LNombre in LNombres do
  begin
    // Crear el proveedor registra el driver en su conexión: un nombre sin driver registrado fallaría aquí.
    LChat := CrearProveedorMakerAi(LNombre, '', 'modelo', False);
    Assert.AreEqual('modelo', LChat.NombreModelo, LNombre);
  end;
end;

procedure TTestsMakerAi.ElNombreCortoSeTraduceAlDriver;
begin
  Assert.AreEqual('OpenAi', DriverMakerAi('openai'));
  Assert.AreEqual('LMStudio', DriverMakerAi('LMStudio'));
  Assert.AreEqual('GenericLLM', DriverMakerAi('generic'));
  Assert.AreEqual('', DriverMakerAi('inventado'));
end;

procedure TTestsMakerAi.UnFalloPorTiempoDiceQueAjustar;
var
  LTexto: string;
begin
  // El texto real de WinHTTP que aparecía en /errores como «No se pudo conectar».
  LTexto := MensajeFalloOllama('http://localhost:11434',
    'Error receiving data: (12002) Se superó el tiempo de espera para la operación', 600000, 'OllamaTiempoChatSegundos');
  Assert.IsTrue(LTexto.Contains('no respondió en 600 s'), LTexto);
  Assert.IsTrue(LTexto.Contains('OllamaTiempoChatSegundos'), 'dice qué clave subir');
  Assert.IsTrue(LTexto.Contains('OllamaSimultaneas'), 'avisa de la cola de Ollama');
  Assert.IsFalse(LTexto.Contains('No se pudo conectar'), 'no lo confunde con un fallo de conexión');
end;

procedure TTestsMakerAi.UnFalloDeConexionLoDiceAsi;
var
  LTexto: string;
begin
  LTexto := MensajeFalloOllama('http://localhost:11434', 'Error connecting: (12029)', 600000, 'OllamaTiempoChatSegundos');
  Assert.IsTrue(LTexto.StartsWith('No se pudo conectar con Ollama'), LTexto);
end;

procedure TTestsMakerAi.SiLosEmbeddingsNoRespondenAconsejaReiniciarOllama;
var
  LTexto: string;
begin
  // Sin clave de tiempo (la espera de los embeddings es fija): subir un ajuste o mirar la cola no sirve de nada.
  LTexto := MensajeFalloOllama('http://localhost:11434',
    'Error receiving data: (12002) Se superó el tiempo de espera para la operación', 120000, '');
  Assert.IsTrue(LTexto.Contains('no respondió en 120 s'), LTexto);
  Assert.IsTrue(LTexto.Contains('Reinicia Ollama'), 'dice qué hacer: ' + LTexto);
  Assert.IsTrue(LTexto.Contains('12002'), 'conserva el detalle');
  Assert.IsFalse(LTexto.Contains('OllamaSimultaneas'), 'no manda a un ajuste que no lo arregla');
  Assert.IsFalse(LTexto.Contains('MiGuguel.ini'), 'no hay clave que subir');
end;

procedure TTestsMakerAi.UnaRespuestaCortadaNoSeConfundeConNoConectar;
var
  LTexto: string;
begin
  LTexto := MensajeFalloOllama('http://localhost:11434',
    'Error receiving data: (12152) El servidor devolvió una respuesta no válida o no reconocida', 120000, '');
  Assert.IsTrue(LTexto.Contains('cortó la conexión'), LTexto);
  Assert.IsFalse(LTexto.Contains('No se pudo conectar'), 'sí conectó');
  LTexto := MensajeFalloOllama('http://localhost:11434', 'Error receiving data: (12030)', 600000,
    'OllamaTiempoChatSegundos');
  Assert.IsTrue(LTexto.Contains('cortó la conexión'), LTexto);
end;

procedure TTestsMakerAi.LaUrlDelDriverTerminaSiempreEnBarra;
begin
  // Sin barra, el driver pega «chat/completions» a «v1» y la llamada sale a «.../v1chat/completions».
  Assert.AreEqual('http://127.0.0.1:1234/v1/', UrlConBarraFinal('http://127.0.0.1:1234/v1'));
  Assert.AreEqual('http://127.0.0.1:1234/v1/', UrlConBarraFinal('http://127.0.0.1:1234/v1/'), 'con barra no cambia');
  Assert.AreEqual('http://127.0.0.1:1234/v1/', UrlConBarraFinal('  http://127.0.0.1:1234/v1  '), 'quita los espacios');
  Assert.AreEqual('', UrlConBarraFinal(''), 'vacía sigue vacía: usa la del driver');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMakerAi);

end.