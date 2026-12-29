// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ModeloChat;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsModeloChat = class
  public
    [Test] procedure FijarModeloCambiaElNombre;
    [Test] procedure ConChatDesactivadoNoHaceMasQueLanzar;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.OllamaChat;

procedure TTestsModeloChat.FijarModeloCambiaElNombre;
var
  LChat: TProveedorOllamaChat;
begin
  LChat := TProveedorOllamaChat.Create('http://127.0.0.1:1', 'llama3.2', False);
  try
    Assert.AreEqual('llama3.2', LChat.NombreModelo);
    LChat.FijarModelo('qwen2.5');
    Assert.AreEqual('qwen2.5', LChat.NombreModelo, 'el cambio se ve al instante');
  finally
    LChat.Free;
  end;
end;

procedure TTestsModeloChat.ConChatDesactivadoNoHaceMasQueLanzar;
var
  LChat: IProveedorChat;
  LLanzo: Boolean;
begin
  // Con SemanticaActiva=0 no debe haber ninguna petición: solo el error de desactivado.
  LChat := TProveedorOllamaChat.Create('http://127.0.0.1:1', 'llama3.2', False);
  LLanzo := False;
  try
    LChat.Responder('s', 'p');
  except
    on EProveedorDesactivado do
      LLanzo := True;
  end;
  Assert.IsTrue(LLanzo, 'lanza EProveedorDesactivado sin llamar a la red');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsModeloChat);

end.