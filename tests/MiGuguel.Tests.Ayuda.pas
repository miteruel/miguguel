// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Ayuda;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsAyuda = class
  public
    [Test] procedure LaPaginaIncluyeBuscarYLasRutasGet;
    [Test] procedure CadaRutaGetSinParametrosEstaEnLaLista;
    [Test] procedure ElHtmlDeLasRutasSeEscapa;
    [Test] procedure LasRutasConParametrosNoSonEnlaces;
    [Test] procedure AvisaDeLasRutasSinDescripcion;
    [Test] procedure LaDescripcionDeUnMetodoNoSeConfunde;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Web.Controladores.Ayuda,
  MiGuguel.Web.Enrutador,
  MiGuguel.Web.Rutas;

procedure TTestsAyuda.LaPaginaIncluyeBuscarYLasRutasGet;
var
  LCuerpo: string;
begin
  LCuerpo := TControladorAyuda.Cuerpo(DefinicionesRutas);
  Assert.IsTrue(LCuerpo.Contains('href="/buscar"'), 'la página de búsqueda debe estar listada');
  Assert.IsTrue(LCuerpo.Contains('href="/ayuda"'), 'la propia ayuda debe estar listada');
  Assert.IsTrue(LCuerpo.Contains('Páginas (GET)'));
  Assert.IsTrue(LCuerpo.Contains('Acciones (POST y otros métodos)'));
end;

procedure TTestsAyuda.CadaRutaGetSinParametrosEstaEnLaLista;
var
  LCuerpo: string;
  LDefinicion: TDefinicionRuta;
begin
  LCuerpo := TControladorAyuda.Cuerpo(DefinicionesRutas);
  for LDefinicion in DefinicionesRutas do
    if SameText(LDefinicion.Metodo, 'GET') and (Pos('{', LDefinicion.Patron) = 0) then
      // El camino aparece como texto del enlace o del código: siempre seguido de «<» de cierre.
      Assert.IsTrue(LCuerpo.Contains(LDefinicion.Patron + '<'), 'falta en la ayuda: ' + LDefinicion.Patron);
end;

procedure TTestsAyuda.ElHtmlDeLasRutasSeEscapa;
var
  LCuerpo: string;
  LDefiniciones: TArray<TDefinicionRuta>;
begin
  LDefiniciones := [Definir('GET', '/<b>x', rwAyuda), Definir('POST', '/"malo"&', rwAyuda)];
  LCuerpo := TControladorAyuda.Cuerpo(LDefiniciones);
  Assert.IsFalse(LCuerpo.Contains('<b>x'), 'el camino no puede llegar sin escapar');
  Assert.IsTrue(LCuerpo.Contains('&lt;b&gt;x'));
  Assert.IsTrue(LCuerpo.Contains('&quot;malo&quot;&amp;'));
end;

procedure TTestsAyuda.LasRutasConParametrosNoSonEnlaces;
var
  LCuerpo: string;
begin
  LCuerpo := TControladorAyuda.Cuerpo([Definir('GET', '/trabajos/{id}/editar', rwTrabajoFormularioEditar)]);
  Assert.IsFalse(LCuerpo.Contains('href="/trabajos/{id}/editar"'));
  Assert.IsTrue(LCuerpo.Contains('<code>/trabajos/{id}/editar</code>'));
end;

procedure TTestsAyuda.AvisaDeLasRutasSinDescripcion;
var
  LDefinicion: TDefinicionRuta;
  LFaltan: string;
  LSinDescripcion, LConDescripcion: Integer;
begin
  // Aviso, no fallo: una ruta nueva sin descripción sigue funcionando; solo se anota aquí para completar la tabla.
  LFaltan := '';
  LSinDescripcion := 0;
  LConDescripcion := 0;
  for LDefinicion in DefinicionesRutas do
    if TControladorAyuda.Descripcion(LDefinicion.Metodo, LDefinicion.Patron) = '' then
    begin
      Inc(LSinDescripcion);
      LFaltan := LFaltan + sLineBreak + '  ' + LDefinicion.Metodo + ' ' + LDefinicion.Patron;
    end
    else
      Inc(LConDescripcion);
  if LSinDescripcion > 0 then
    TDUnitX.CurrentRunner.Log(TLogLevel.Warning,
      'rutas sin descripción en la ayuda (' + IntToStr(LSinDescripcion) + '):' + LFaltan);
  Assert.AreEqual(Integer(Length(DefinicionesRutas)), LSinDescripcion + LConDescripcion);
end;

procedure TTestsAyuda.LaDescripcionDeUnMetodoNoSeConfunde;
begin
  Assert.AreEqual('Lista de trabajos en fragmento, para refrescar la página.', TControladorAyuda.Descripcion('GET', '/trabajos/lista'));
  Assert.AreEqual('Crea un trabajo con los datos del formulario.', TControladorAyuda.Descripcion('POST', '/trabajos'));
  Assert.AreEqual('Trabajos: las carpetas indexadas, su estado y sus acciones.', TControladorAyuda.Descripcion('GET', '/trabajos'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAyuda);

end.
