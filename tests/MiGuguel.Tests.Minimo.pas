// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Minimo;

// Maquetación de la web mínima de TuGuguel: escape de texto, navegación marcada, hojas de estilo y tarjetas.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsWebMinima = class
  public
    [Test] procedure EscapaLosCaracteresPeligrosos;
    [Test] procedure LaPaginaEnlazaSusHojasYMarcaLaActiva;
    [Test] procedure LaTarjetaTieneEnlaceSoloSiLoHay;
    [Test] procedure LaInsigniaLlevaSuClase;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Web.Custom.Pagina;

procedure TTestsWebMinima.EscapaLosCaracteresPeligrosos;
begin
  Assert.AreEqual('&lt;b&gt;&quot;x&quot; &amp; &#39;y&#39;&lt;/b&gt;', EscaparHtml('<b>"x" & ''y''</b>'));
end;

procedure TTestsWebMinima.LaPaginaEnlazaSusHojasYMarcaLaActiva;
var
  LPagina: string;
begin
  LPagina := PaginaMinima('Estado', '<p>hola</p>', '/estado');
  Assert.IsTrue(Pos('href="/estaticos/minimo.css"', LPagina) > 0, 'enlaza minimo.css');
  Assert.IsTrue(Pos('href="/estaticos/app.css"', LPagina) > 0, 'enlaza app.css');
  Assert.IsTrue(Pos('<a href="/estado" aria-current="page">Estado</a>', LPagina) > 0, 'la página activa va marcada');
  Assert.IsTrue(Pos('<a href="/">Inicio</a>', LPagina) > 0, 'las demás no van marcadas');
  Assert.IsTrue(Pos('<h1>Estado</h1><p>hola</p>', LPagina) > 0, 'el contenido va dentro de main');
  // Las pruebas de MiGuguel no enlazan las páginas custom: la navegación no enlaza páginas que el proyecto no tiene.
  Assert.IsTrue(Pos('href="/utilidades"', LPagina) = 0, 'sin /utilidades registrada no hay enlace');
end;

procedure TTestsWebMinima.LaTarjetaTieneEnlaceSoloSiLoHay;
begin
  Assert.IsTrue(Pos('class="tarjeta-enlace"', Tarjeta('Buscar', 'texto', '/buscar')) > 0);
  Assert.IsTrue(Pos('class="tarjeta-enlace"', Tarjeta('Buscar', 'texto', '')) = 0);
end;

procedure TTestsWebMinima.LaInsigniaLlevaSuClase;
begin
  Assert.AreEqual('<span class="insignia-minima insignia-error">Error &amp; fallo</span>',
    Insignia('Error & fallo', 'error'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsWebMinima);

end.
