// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.AyudaDelphi;

// La ayuda de Delphi (nombres, limpieza del HTML, enlaces) y el libro en la web. Con la ayuda de verdad se prueba en
// tools\probar-ayuda-delphi.ps1.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsAyudaDelphi = class
  public
    [Test] procedure ElPuntoAntesDeColSeEscribeConGuion;
    [Test] procedure SoloSePartenLosIdsConocidos;
    [Test] procedure AlBuscarGanaElNombreExacto;
    [Test] procedure UnaUnidadSinAmbitoSePruebaConCadaUno;
    [Test] procedure LosEnlacesVanALaPropiaAyuda;
    [Test] procedure LaPaginaQuedaSinGuionesNiEstilosNiCpp;
    [Test] procedure DeLaPaginaSalenTituloDeclaracionYResumen;
    [Test] procedure UnHtmlRotoSaleCerrado;
    [Test] procedure LoDeDelanteDelPuntoYSuTipo;
    [Test] procedure LoQueNoSeSabeNoSeAdivina;
    [Test] procedure DeUnaDeclaracionSaleSuTipo;
    [Test] procedure SinAyudaInstaladaNoFalla;
    [Test] procedure CadaCapituloDelLibroTieneTituloYParte;
    [Test] procedure LasImagenesDelLibroExistenYNoSeSaleDeSuCarpeta;
    [Test] procedure LaNegritaPuedeLlevarCodigo;
    [Test] procedure LaCursivaNoConfundeLosAsteriscosSueltos;
    [Test] procedure UnaCitaConservaSusParrafos;
  end;

implementation

uses
  System.IOUtils,
  System.RegularExpressions,
  System.SysUtils,
  MiGuguel.Busqueda.AyudaDelphi,
  MiGuguel.Nucleo.AyudaDelphi,
  MiGuguel.Nucleo.Chm,
  MiGuguel.Nucleo.Libro,
  MiGuguel.Parsers.Pascal.Cadena,
  MiGuguel.Web.Controladores.Manual,
  MiGuguel.Web.Markdown;

procedure TTestsAyudaDelphi.ElPuntoAntesDeColSeEscribeConGuion;
begin
  Assert.AreEqual('System.Generics-Collections.TList.htm', TNombresAyuda.PaginaDe('System.Generics.Collections.TList'));
  Assert.AreEqual('Vcl.Graphics-ColorToRGB.htm', TNombresAyuda.PaginaDe('Vcl.Graphics.ColorToRGB'));
  Assert.AreEqual('System.Classes.TStringList.htm', TNombresAyuda.PaginaDe('System.Classes.TStringList'));
  Assert.AreEqual('System.Generics.Collections.TList',
    TNombresAyuda.NombreDe('system', 'System.Generics-Collections.TList.htm'));
  Assert.AreEqual('String Types (Delphi)', TNombresAyuda.NombreDe('topics', 'String_Types_(Delphi).htm'));
end;

procedure TTestsAyudaDelphi.SoloSePartenLosIdsConocidos;
var
  LLibro, LPagina: string;
begin
  Assert.IsTrue(TNombresAyuda.Partir('system:System.TObject.htm', LLibro, LPagina));
  Assert.AreEqual('system', LLibro);
  Assert.AreEqual('System.TObject.htm', LPagina);
  Assert.IsTrue(TNombresAyuda.Partir('topics:a.png', LLibro, LPagina));
  Assert.IsFalse(TNombresAyuda.Partir('otro:a.htm', LLibro, LPagina), 'libro desconocido');
  Assert.IsFalse(TNombresAyuda.Partir('a.htm', LLibro, LPagina), 'sin libro');
  Assert.IsFalse(TNombresAyuda.Partir('system:..\a.htm', LLibro, LPagina), 'con carpeta');
  Assert.IsFalse(TNombresAyuda.Partir('system:a/b.htm', LLibro, LPagina), 'con carpeta');
  Assert.IsFalse(TNombresAyuda.Partir('system:script.js', LLibro, LPagina), 'otra extensión');
  Assert.IsFalse(TNombresAyuda.Partir('system:a'#0'.htm', LLibro, LPagina), 'carácter de control');
end;

procedure TTestsAyudaDelphi.AlBuscarGanaElNombreExacto;
var
  LExacta, LEmpieza, LContiene: Integer;
begin
  LExacta := TNombresAyuda.Puntos('System.Classes.TStringList', 'tstringlist');
  LEmpieza := TNombresAyuda.Puntos('System.Classes.TStringListEnumerator', 'tstringlist');
  LContiene := TNombresAyuda.Puntos('Data.DBXCommon.TDictionaryStringList', 'stringlist');
  Assert.IsTrue(LExacta > LEmpieza);
  Assert.IsTrue(LEmpieza > LContiene);
  Assert.IsTrue(LContiene > 0);
  Assert.IsTrue(TNombresAyuda.Puntos('System.Classes.TStringList.Sort', 'TStringList.Sort') > LEmpieza);
  Assert.IsTrue(TNombresAyuda.Puntos('String Types (Delphi)', 'delphi types') > 0, 'las palabras, en cualquier orden');
  Assert.AreEqual(0, TNombresAyuda.Puntos('System.Classes.TStringList', 'tstringlist nada'));
  Assert.AreEqual(0, TNombresAyuda.Puntos('System.Classes.TStringList', '  '));
  Assert.IsFalse(TNombresAyuda.SeBusca('System.Classes.TStringList_Methods.htm'));
  Assert.IsFalse(TNombresAyuda.SeBusca('TStringListAdd_(C++).htm'));
  Assert.IsTrue(LExacta > TNombresAyuda.Puntos('TStringList', 'tstringlist'), 'la clase, antes que un tema');
  Assert.IsFalse(TNombresAyuda.SeBusca('#TOPICS'));
  Assert.IsTrue(TNombresAyuda.SeBusca('System.Classes.TStringList.htm'));
end;

procedure TTestsAyudaDelphi.UnaUnidadSinAmbitoSePruebaConCadaUno;
begin
  Assert.AreEqual(1, Integer(Length(TNombresAyuda.ConAmbito('System.Classes'))));
  Assert.IsTrue(string.Join(',', TNombresAyuda.ConAmbito('Forms')).StartsWith('Forms,System.Forms,Vcl.Forms,'));
end;

procedure TTestsAyudaDelphi.LosEnlacesVanALaPropiaAyuda;
begin
  Assert.AreEqual('/ayuda-delphi?pagina=system%3ASystem.TObject.htm#Description',
    TPaginasAyuda.Direccion('System.TObject.htm#Description', 'system').Replace('system:', 'system%3A'));
  Assert.IsTrue(TPaginasAyuda.Direccion('ms-its:topics.chm::/List_Controls.htm', 'system').Contains('topics'));
  Assert.IsTrue(TPaginasAyuda.Direccion('a.png', 'system').StartsWith('/ayuda-delphi/imagen?pagina='));
  Assert.AreEqual('#aqui', TPaginasAyuda.Direccion('#aqui', 'system'));
  Assert.AreEqual('https://ejemplo.com/a', TPaginasAyuda.Direccion('https://ejemplo.com/a', 'system'));
  Assert.AreEqual('', TPaginasAyuda.Direccion('javascript:alert(1)', 'system'));
  Assert.AreEqual('', TPaginasAyuda.Direccion('mailto:a@b.c', 'system'));
  Assert.AreEqual('', TPaginasAyuda.Direccion('ms-its:ajeno.chm::/a.htm', 'system'));
end;

const
  PaginaDePrueba = '<html><head><title>System.TCosa</title><script>malo()</script></head><body><div id="menu">fuera</div>' +
    '<div id="mw-content-text" lang="en"><ul id="childlinks"><li><a href="System.htm" onclick="malo()">Up</a></li></ul>' +
    '<div class="delphi sig"><p><span class="lang">Delphi</span></p><pre><span class="n">TCosa</span> = ' +
    '<span>class</span>(TObject)</pre></div><div class="cpp sig"><div><pre>class TCosa</pre></div></div>' +
    '<!-- nota --><h2><span class="mw-headline" id="Description">Description</span></h2><p>A &lt;thing&gt; &amp; <b>more</b>.' +
    '</p><p onmouseover="malo()" style="color:red">Two</p><img src="TCosa.png" onerror="malo()"></div>' +
    '<div id="catlinks">pie</div></body></html>';

procedure TTestsAyudaDelphi.LaPaginaQuedaSinGuionesNiEstilosNiCpp;
var
  LHtml: string;
begin
  LHtml := TPaginasAyuda.Leer(PaginaDePrueba, 'system').Html;
  Assert.IsFalse(LHtml.Contains('malo'), LHtml);
  Assert.IsFalse(LHtml.Contains('style'), LHtml);
  Assert.IsFalse(LHtml.Contains('class TCosa'), 'lo de C++ no sale: ' + LHtml);
  Assert.IsFalse(LHtml.Contains('fuera') or LHtml.Contains('pie') or LHtml.Contains('nota'), LHtml);
  Assert.IsTrue(LHtml.Contains('A &lt;thing&gt; &amp; <b>more</b>.'), 'el texto sigue escapado: ' + LHtml);
  Assert.IsTrue(LHtml.Contains('id="Description"'), LHtml);
  Assert.IsTrue(LHtml.Contains('<img src="/ayuda-delphi/imagen?pagina='), LHtml);
end;

procedure TTestsAyudaDelphi.DeLaPaginaSalenTituloDeclaracionYResumen;
var
  LPagina: TPaginaAyuda;
begin
  LPagina := TPaginasAyuda.Leer(PaginaDePrueba, 'system');
  Assert.AreEqual('System.TCosa', LPagina.Titulo);
  Assert.AreEqual('TCosa = class(TObject)', LPagina.Declaracion);
  Assert.AreEqual('A <thing> & more.', LPagina.Resumen);
  Assert.AreEqual('', TPaginasAyuda.Leer(PaginaDePrueba, 'topics').Declaracion, 'un tema no tiene declaración');
end;

procedure TTestsAyudaDelphi.UnHtmlRotoSaleCerrado;
begin
  Assert.AreEqual('<ul><li>uno<li>dos</li></li></ul>',
    TPaginasAyuda.Leer('<body></div><ul><li>uno<li>dos</ul></td>', 'system').Html);
  Assert.AreEqual('a &lt; b', TPaginasAyuda.Leer('<body>a < b', 'system').Html);
  Assert.AreEqual('', TPaginasAyuda.Leer('', 'system').Html);
  Assert.AreEqual('x', TPaginasAyuda.Leer('<body>x<!-- sin cerrar', 'system').Html);
  Assert.AreEqual('x', TPaginasAyuda.Leer('<body>x<a href="sin cerrar', 'system').Html.Replace('<a></a>', ''));
end;

const
  // El número de línea va en el comentario.
  FuenteCadenas: array[0..34] of string = (
    'unit U;',                                             // 1
    'interface',                                           // 2
    'type',                                                // 3
    '  TVentana = class(TForm)',                           // 4
    '    Memo1: TMemo;',                                   // 5
    '    FLista: TObjectList<TCosa>;',                     // 6
    '    procedure Mia;',                                  // 7
    '  end;',                                              // 8
    '  EMio = class(Exception);',                          // 9
    'implementation',                                      // 10
    'function TVentana.Leer(const AFlujo: TStream): TBitmap;',      // 11
    'var',                                                 // 12
    '  LMatriz: array of TStream;',                        // 13
    '  LTextos: TStringList;',                             // 14
    'begin',                                               // 15
    '  Memo1.Lines.Add(LTextos.Text); // Memo1.Lines.Text',// 16
    '  AFlujo.Read(Self.Caption, FLista.Count);',          // 17
    '  Result.Canvas.Pen.Color := Canvas.Pen.Color;',      // 18
    '  TButton(Sender).Click;',                            // 19
    '  (Sender as TEdit).Clear;',                          // 20
    '  LTextos[0].Trim;',                                  // 21
    '  LMatriz[0].Free;',                                  // 22
    '  TList<string>.Create.Add('''');',                   // 23
    '  Menu.Items[2].Caption := '''';',                    // 24
    '  try',                                               // 25
    '  except on E: EMio do E.Message := ''''; end;',      // 26
    '  with LTextos do',                                   // 27
    '    Memo1.Clear;',                                    // 28
    '  for var LUno in LTextos do LUno.Trim;',             // 29
    '  Hacer(procedure(ACliente: TSocket) var LB: TBrush; begin ACliente.Close; LB.Free; end);', // 30
    '  LTextos.Add(LTextos.Add(''Add''));',                // 31
    '  P^.Color := 1;',                                    // 32
    '  Clear;',                                            // 33
    'end;',                                                // 34
    'end.');                                               // 35

/// <summary>«tipo|clase|paso,paso[]|texto», o «-» si no se sabe.</summary>
function Cadena(const ANombre: string; ALinea: Integer; AVez: Integer = 0): string;
var
  LCadena: TCadenaPunto;
  LPaso: TPasoCadena;
  LPasos: string;
begin
  LCadena := TCadenaPascal.Delante(string.Join(#13#10, FuenteCadenas), ANombre, ALinea, AVez);
  if not LCadena.Valida then
    Exit('-');
  for LPaso in LCadena.Pasos do
  begin
    if LPasos <> '' then
      LPasos := LPasos + ',';
    LPasos := LPasos + LPaso.Nombre;
    if LPaso.Indice and (LPaso.Nombre <> TCadenaPascal.Elemento) then
      LPasos := LPasos + '[]';
  end;
  Result := LCadena.Tipo + '|' + LCadena.Clase + '|' + LPasos + '|' + LCadena.Texto;
end;

procedure TTestsAyudaDelphi.LoDeDelanteDelPuntoYSuTipo;
begin
  Assert.AreEqual('tmemo||Lines|Memo1.Lines', Cadena('Add', 16));
  Assert.AreEqual('tstringlist|||LTextos', Cadena('Text', 16), 'variable local');
  Assert.AreEqual('tstream|||AFlujo', Cadena('Read', 17), 'parámetro');
  Assert.AreEqual('tventana|||Self', Cadena('Caption', 17));
  Assert.AreEqual('tobjectlist<|||FLista', Cadena('Count', 17), 'campo genérico');
  Assert.AreEqual('tbitmap||Canvas,Pen|Result.Canvas.Pen', Cadena('Color', 18));
  Assert.AreEqual('|tventana|Canvas,Pen|Canvas.Pen', Cadena('Color', 18, 1), 'heredado de la clase');
  Assert.AreEqual('tbutton|||TButton(…)', Cadena('Click', 19));
  Assert.AreEqual('tedit|||(… as TEdit)', Cadena('Clear', 20));
  Assert.AreEqual('tstringlist||[]|LTextos[…]', Cadena('Trim', 21));
  Assert.AreEqual('tlist<||Create|TList<…>.Create', Cadena('Add', 23));
  Assert.AreEqual('|tventana|Menu,Items[]|Menu.Items[…]', Cadena('Caption', 24));
  Assert.AreEqual('emio|||E', Cadena('Message', 26));
  Assert.AreEqual('tsocket|||ACliente', Cadena('Close', 30), 'parámetro de un método anónimo');
  Assert.AreEqual('tbrush|||LB', Cadena('Free', 30), 'variable de un método anónimo');
  Assert.AreEqual('tstringlist|||LTextos', Cadena('Add', 31, 1), 'la segunda de la línea');
end;

procedure TTestsAyudaDelphi.LoQueNoSeSabeNoSeAdivina;
begin
  Assert.AreEqual('-', Cadena('Free', 22), 'elemento de una matriz');
  Assert.AreEqual('-', Cadena('Clear', 28), 'dentro de un with');
  Assert.AreEqual('-', Cadena('Trim', 29), 'variable en línea sin tipo');
  Assert.AreEqual('-', Cadena('Color', 32), 'puntero');
  Assert.AreEqual('-', Cadena('Clear', 33), 'sin punto');
  Assert.AreEqual('-', Cadena('Add', 31, 2), 'la tercera está en una cadena');
  Assert.AreEqual('-', Cadena('Add', 999));
end;

procedure TTestsAyudaDelphi.DeUnaDeclaracionSaleSuTipo;
var
  LTipos: TArray<TTipoLocal>;
begin
  Assert.AreEqual('tstrings', TCadenaPascal.LeerDeclaracion('property Lines: TStrings read F write S;').Tipo);
  Assert.AreEqual('tfield', TCadenaPascal.LeerDeclaracion('function FieldByName(const F: string): TField;').Tipo);
  Assert.AreEqual('tapplication', TCadenaPascal.LeerDeclaracion('Application: TApplication;').Tipo);
  Assert.AreEqual('string', TCadenaPascal.LeerDeclaracion('TCaption = type string;').Tipo);
  Assert.AreEqual('', TCadenaPascal.LeerDeclaracion('function A: Integer; overload;'#10'function A(B: C): string; overload;').Tipo,
    'versiones que devuelven cosas distintas');
  Assert.IsTrue(TCadenaPascal.LeerDeclaracion('constructor Create; overload;').EsConstructor);
  Assert.IsTrue(TCadenaPascal.LeerDeclaracion('TList<T> = class(TEnumerable<T>)').Generica);
  Assert.IsTrue(TCadenaPascal.LeerDeclaracion('property Items[I: Integer]: TField read G; default;').PorDefecto);
  Assert.IsFalse(TCadenaPascal.LeerDeclaracion('property Color: TColor read G default 0;').PorDefecto);

  LTipos := TCadenaPascal.TiposDe(string.Join(#13#10, FuenteCadenas));
  Assert.AreEqual(2, Integer(Length(LTipos)));
  Assert.AreEqual('TVentana,tform', LTipos[0].Nombre + ',' + LTipos[0].Antecesor);
  Assert.IsTrue(string.Join(',', LTipos[0].Nombres).Contains('mia'));
  Assert.AreEqual('EMio,exception,0', LTipos[1].Nombre + ',' + LTipos[1].Antecesor + ',' + IntToStr(Length(LTipos[1].Nombres)));
end;

procedure TTestsAyudaDelphi.SinAyudaInstaladaNoFalla;
var
  LPagina: TPaginaAyuda;
  LTotal: Integer;
  LArchivo: string;
begin
  Assert.IsFalse(TAyudaDelphi.Leer('', 'system:System.TObject.htm', LPagina));
  Assert.AreEqual(0, Integer(Length(TAyudaDelphi.Buscar('C:\no-existe', 'TObject', 10, LTotal))));
  Assert.AreEqual(0, LTotal);
  Assert.AreEqual(0, Integer(Length(TAyudaDelphi.DeNombre('', 'TObject', ['System.Classes'], False))));
  Assert.IsTrue(TAyudaDelphi.DeMiembro('', string.Join(#13#10, FuenteCadenas), 'Add', 16, 0, ['Vcl.Forms']).Estado <> emHallado);
  LArchivo := TPath.GetTempFileName;
  try
    TFile.WriteAllText(LArchivo, 'esto no es un chm');
    Assert.WillRaise(
      procedure
      begin
        TArchivoChm.Create(LArchivo).Free;
      end, EChm);
  finally
    TFile.Delete(LArchivo);
  end;
end;

function CarpetaLibro: string;
begin
  Result := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\docs\libro'));
end;

procedure TTestsAyudaDelphi.CadaCapituloDelLibroTieneTituloYParte;
var
  LCapitulos: TArray<TCapituloLibro>;
  LCapitulo: TCapituloLibro;
begin
  LCapitulos := TLibro.Capitulos(CarpetaLibro);
  // LIBRO.md es el índice de trabajo: no es un capítulo. Un capítulo sin parte se perdería sin avisar.
  Assert.AreEqual(Integer(Length(TDirectory.GetFiles(CarpetaLibro, '*.md'))) - 1, Integer(Length(LCapitulos)));
  for LCapitulo in LCapitulos do
    Assert.IsTrue((LCapitulo.Titulo <> '') and (LCapitulo.Parte <> ''), LCapitulo.Nombre);
  Assert.AreEqual('01-el-problema', LCapitulos[0].Nombre);
  Assert.AreEqual('1. El problema', LCapitulos[0].Titulo);
  Assert.AreEqual('Apéndices', LCapitulos[High(LCapitulos)].Parte);
  Assert.AreEqual('Parte 2. Encontrar', TLibro.ParteDe('04-x'));
  Assert.AreEqual('', TLibro.ParteDe('LIBRO'));
  Assert.AreEqual(0, Integer(Length(TLibro.Capitulos('C:\no-existe'))));
end;

procedure TTestsAyudaDelphi.LasImagenesDelLibroExistenYNoSeSaleDeSuCarpeta;
var
  LCapitulo: TCapituloLibro;
  LHallado: TMatch;
  LCuantas: Integer;
begin
  LCuantas := 0;
  for LCapitulo in TLibro.Capitulos(CarpetaLibro) do
    for LHallado in TRegEx.Matches(TControladorManual.TextoParaPanel(TFile.ReadAllText(LCapitulo.Ruta, TEncoding.UTF8)),
      '!\[[^\]]*\]\(([^)]*)\)') do
    begin
      Inc(LCuantas);
      Assert.IsTrue(LHallado.Groups[1].Value.StartsWith('/manual/imagen/'), LCapitulo.Nombre + ': ' + LHallado.Value);
      Assert.AreNotEqual('', TLibro.Imagen(CarpetaLibro, LHallado.Groups[1].Value.Substring(15)), LHallado.Value);
    end;
  Assert.IsTrue(LCuantas > 30, 'se han mirado: ' + IntToStr(LCuantas));
  Assert.AreEqual('', TLibro.Imagen(CarpetaLibro, '..\LIBRO.md'));
  Assert.AreEqual('', TLibro.Imagen(CarpetaLibro, 'no-existe.png'));
end;

procedure TTestsAyudaDelphi.LaNegritaPuedeLlevarCodigo;
begin
  Assert.AreEqual('<p><strong><code>a*b</code> y más</strong>: <a href="/x"><code>c</code></a></p>',
    MarkdownAHtml('**`a*b` y más**: [`c`](/x)'));
end;

procedure TTestsAyudaDelphi.LaCursivaNoConfundeLosAsteriscosSueltos;
begin
  Assert.IsTrue(MarkdownAHtml('| a |'#10'|---|'#10'| `x\|y` |').Contains('<td><code>x|y</code></td></tr>'), 'barra en celda');
  Assert.AreEqual('<p><em>Tu código</em>, y <em>la</em>.</p>', MarkdownAHtml('*Tu código*, y *la*.'));
  Assert.AreEqual('<p>2 * 3 * 4 y src/*.pas o X-*, *.dfm</p>', MarkdownAHtml('2 * 3 * 4 y src/*.pas o X-*, *.dfm'));
end;

procedure TTestsAyudaDelphi.UnaCitaConservaSusParrafos;
begin
  Assert.AreEqual('<blockquote><p><strong>Sin:</strong> uno sigue</p><p>dos</p></blockquote><hr>',
    MarkdownAHtml('> **Sin:** uno'#10'> sigue'#10'>'#10'> dos'#10#10'---'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAyudaDelphi);

end.
