// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ControladorMcp;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>La puerta de POST /mcp: qué peticiones se rechazan antes de llegar al servidor MCP.</summary>
  [TestFixture]
  TTestsControladorMcp = class
  public
    [Test] procedure UnClienteLocalPasa;
    [Test] procedure UnHostAjenoSeRechaza;
    [Test] procedure UnOrigenAjenoSeRechazaAunqueElHostSeaLocal;
    [Test] procedure UnDominioQueEmpiezaPorLocalhostSeRechaza;
    [Test] procedure UnOrigenNuloSeRechaza;
    [Test] procedure UnCuerpoDemasiadoGrandeSeRechaza;
  end;

implementation

uses
  MiGuguel.Web.Controladores.Mcp;

procedure TTestsControladorMcp.UnClienteLocalPasa;
var
  LEstado: Integer;
  LTexto: string;
begin
  Assert.IsFalse(TControladorMcp.Rechazo('127.0.0.1:8080', '', 100, LEstado, LTexto), 'Claude Code no manda Origin');
  Assert.IsFalse(TControladorMcp.Rechazo('localhost:8080', 'http://localhost:8080', 100, LEstado, LTexto));
  Assert.IsFalse(TControladorMcp.Rechazo('[::1]:8080', '', 100, LEstado, LTexto));
  Assert.AreEqual(200, LEstado);
end;

procedure TTestsControladorMcp.UnHostAjenoSeRechaza;
var
  LEstado: Integer;
  LTexto: string;
begin
  // DNS rebinding: un dominio que resuelve a 127.0.0.1 llega con su propio nombre en Host.
  Assert.IsTrue(TControladorMcp.Rechazo('atacante.example:8080', '', 100, LEstado, LTexto));
  Assert.AreEqual(403, LEstado);
end;

procedure TTestsControladorMcp.UnOrigenAjenoSeRechazaAunqueElHostSeaLocal;
var
  LEstado: Integer;
  LTexto: string;
begin
  // Una página web abierta en el navegador que hace POST a 127.0.0.1.
  Assert.IsTrue(TControladorMcp.Rechazo('127.0.0.1:8080', 'https://atacante.example', 100, LEstado, LTexto));
  Assert.AreEqual(403, LEstado);
end;

procedure TTestsControladorMcp.UnDominioQueEmpiezaPorLocalhostSeRechaza;
var
  LEstado: Integer;
  LTexto: string;
begin
  Assert.IsTrue(TControladorMcp.Rechazo('localhost.atacante.example', '', 100, LEstado, LTexto));
  Assert.IsTrue(TControladorMcp.Rechazo('127.0.0.1', 'http://localhost.atacante.example', 100, LEstado, LTexto));
end;

procedure TTestsControladorMcp.UnOrigenNuloSeRechaza;
var
  LEstado: Integer;
  LTexto: string;
begin
  // Iframes con sandbox y páginas file:// mandan «Origin: null».
  Assert.IsTrue(TControladorMcp.Rechazo('127.0.0.1:8080', 'null', 100, LEstado, LTexto));
  Assert.AreEqual(403, LEstado);
end;

procedure TTestsControladorMcp.UnCuerpoDemasiadoGrandeSeRechaza;
var
  LEstado: Integer;
  LTexto: string;
begin
  Assert.IsFalse(TControladorMcp.Rechazo('127.0.0.1', '', TControladorMcp.MaxCuerpo, LEstado, LTexto), 'el límite justo vale');
  Assert.IsTrue(TControladorMcp.Rechazo('127.0.0.1', '', TControladorMcp.MaxCuerpo + 1, LEstado, LTexto));
  Assert.AreEqual(413, LEstado);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsControladorMcp);

end.