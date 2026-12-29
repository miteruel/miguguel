// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Idioma;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsIdioma = class
  strict private
    FCarpeta: string;
    procedure EscribirCatalogo(const AIdioma, AContenido: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ElEspanolEsLaBaseYLoSinTraducirSaleEnEspanol;
    [Test] procedure UnHiloPuedeUsarOtroIdiomaSinCambiarElDelProceso;
    [Test] procedure UnHiloCreadoConConElActualHablaElIdiomaDeQuienLoCrea;
    [Test] procedure TrFFormateaYConMarcadoresMalosUsaElOriginal;
    [Test] procedure LaCabeceraEligeElPrimerIdiomaDisponible;
    [Test] procedure UnCodigoNoValidoNoFormaRutas;
    [Test] procedure LasMarcasDeLasPlantillasSeTraducen;
    [Test] procedure LaPlantillaSeTraduceAlLeerlaYNoLosDatos;
    [Test] procedure UnCatalogoRotoDejaLosTextosEnEspanol;
    [Test] procedure LaClaveIdiomaSeValida;
    [Test] procedure ElVisorSaleEnInglesConElCatalogoDelPrograma;
    [Test] procedure LasPlantillasDelProgramaSalenEnterasEnIngles;
    [Test] procedure LasClavesDeLosJsSeLeenDeSusLlamadas;
    [Test] procedure ElScriptDeIdiomaLlevaSoloLasTraducciones;
    [Test] procedure LosTextosDeLosJsDelProgramaEstanTraducidos;
    [Test] procedure LosErroresTraducidosSeClasificanComoEnEspanol;
    [Test] procedure LaClasificacionSeRehaceAlRecargarLosCatalogos;
    [Test] procedure ElPromptPideElIdiomaDelHilo;
    [Test] procedure UnTextoConDatosSeTraduceSegunSuFormato;
    [Test] procedure UnDocumentoSeLeeTraducidoSiExisteLaTraduccion;
    [Test] procedure ElManualTraducidoSeLimpiaParaElPanel;
    [Test] procedure ElManualDeUsuarioDelProgramaTieneTraduccionAlIngles;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.ClavesIni,
  MiGuguel.Nucleo.ErroresMcp,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Controladores.Idioma,
  MiGuguel.Web.Controladores.Manual,
  MiGuguel.Web.Controladores.Visor,
  MiGuguel.Web.Plantillas;

procedure TTestsIdioma.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-idioma-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TIdioma.FijarCarpeta(FCarpeta);
  EscribirCatalogo('en', '{"idioma": "en", "nombre": "English", "textos": {' +
    '"Archivo no encontrado": "File not found", "%d archivos en %s": "%d files in %s", ' +
    '"Mal formateado %d": "Bad %s %s", "Sin traducir": "", "Buscar": "Search"}}');
end;

procedure TTestsIdioma.LosErroresTraducidosSeClasificanComoEnEspanol;
begin
  EscribirCatalogo('en', '{"idioma": "en", "nombre": "English", "textos": {' +
    '"No existe la sesión %s.": "Session %s does not exist.", ' +
    '"El parámetro «%s» debe ser un entero entre %d y %d.": "Parameter «%s» must be an integer between %d and %d.", ' +
    '"La base de datos está ocupada: %d lectura(s) en curso.": "The database is busy: %d read(s) in progress.", ' +
    '"No existe %s.": "No %s.", "Sin código: %s": "Hello %s"}}');
  TIdioma.Recargar;
  // En español, la traducción no se reconoce: no es una frase del código.
  Assert.AreEqual(ErrorFallo, TErroresMcp.Clasificar('Session ses_1 does not exist.'));

  TIdioma.FijarDefecto('en');
  Assert.AreEqual(ErrorNoEncontrado, TErroresMcp.Clasificar('Session ses_1 does not exist.'));
  Assert.AreEqual(ErrorArgumentoInvalido, TErroresMcp.Clasificar('Error in «x»: Parameter «limit» must be an integer ' +
    'between 1 and 20.'));
  Assert.AreEqual(ErrorOcupado, TErroresMcp.Clasificar('The database is busy: 3 read(s) in progress.'));
  // Un texto en español sigue valiendo, y una traducción cuyo español no da código no cuenta.
  Assert.AreEqual(ErrorNoEncontrado, TErroresMcp.Clasificar('No hay ningún trabajo llamado «x».'));
  Assert.AreEqual(ErrorFallo, TErroresMcp.Clasificar('Hello world'));
  // «No %s.» tiene muy pocas letras fijas: casaría con cualquier texto que empiece por «No» y no se usa de patrón.
  Assert.AreEqual(ErrorFallo, TErroresMcp.Clasificar('No answer from the model.'));

  // El idioma de un hilo (una petición web) también vale, con el del proceso en español.
  TIdioma.FijarDefecto(TIdioma.Base);
  TIdioma.FijarHilo('en');
  Assert.AreEqual(ErrorNoEncontrado, TErroresMcp.Clasificar('Session ses_1 does not exist.'));
end;

procedure TTestsIdioma.LaClasificacionSeRehaceAlRecargarLosCatalogos;
begin
  EscribirCatalogo('en', '{"idioma": "en", "nombre": "English", "textos": {' +
    '"No existe la sesión %s.": "Session %s does not exist."}}');
  TIdioma.Recargar;
  TIdioma.FijarDefecto('en');
  Assert.AreEqual(ErrorNoEncontrado, TErroresMcp.Clasificar('Session ses_1 does not exist.'));
  Assert.AreEqual(ErrorFallo, TErroresMcp.Clasificar('Session ses_1 is gone.'));

  EscribirCatalogo('en', '{"idioma": "en", "nombre": "English", "textos": {' +
    '"No existe la sesión %s.": "Session %s is gone."}}');
  TIdioma.Recargar;
  Assert.AreEqual(ErrorNoEncontrado, TErroresMcp.Clasificar('Session ses_1 is gone.'));
  Assert.AreEqual(ErrorFallo, TErroresMcp.Clasificar('Session ses_1 does not exist.'));
end;

procedure TTestsIdioma.Limpiar;
begin
  TIdioma.FijarHilo('');
  TIdioma.FijarDefecto(TIdioma.Base);
  TIdioma.FijarCarpeta('');
  TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsIdioma.EscribirCatalogo(const AIdioma, AContenido: string);
begin
  TFile.WriteAllText(TPath.Combine(FCarpeta, AIdioma + '.json'), AContenido, TEncoding.UTF8);
  TIdioma.Recargar;
end;

procedure TTestsIdioma.ElEspanolEsLaBaseYLoSinTraducirSaleEnEspanol;
begin
  Assert.AreEqual('es', TIdioma.Actual);
  Assert.AreEqual('Archivo no encontrado', Tr('Archivo no encontrado'), 'en español, el propio texto');
  TIdioma.FijarDefecto('en');
  Assert.AreEqual('File not found', Tr('Archivo no encontrado'));
  Assert.AreEqual('Sin traducir', Tr('Sin traducir'), 'una traducción vacía cuenta como sin traducir');
  Assert.AreEqual('Otro texto', Tr('Otro texto'), 'lo que no está en el catálogo sale en español');
  TIdioma.FijarDefecto('fr');
  Assert.AreEqual('Archivo no encontrado', Tr('Archivo no encontrado'), 'sin catálogo, en español');
  TIdioma.FijarDefecto('auto');
  Assert.AreEqual('es', TIdioma.Defecto, 'auto deja el español para el proceso');
  Assert.AreEqual(2, Integer(Length(TIdioma.Disponibles)), 'es y en');
end;

procedure TTestsIdioma.UnHiloPuedeUsarOtroIdiomaSinCambiarElDelProceso;
var
  LEnOtroHilo: string;
  LHilo: TThread;
begin
  TIdioma.FijarHilo('en');
  Assert.AreEqual('File not found', Tr('Archivo no encontrado'));
  LHilo := TThread.CreateAnonymousThread(
    procedure
    begin
      LEnOtroHilo := Tr('Archivo no encontrado');
    end);
  LHilo.FreeOnTerminate := False;
  try
    LHilo.Start;
    LHilo.WaitFor;
  finally
    LHilo.Free;
  end;
  Assert.AreEqual('Archivo no encontrado', LEnOtroHilo, 'el idioma de una petición no pasa a otros hilos');
  Assert.AreEqual('es', TIdioma.Defecto);
  TIdioma.FijarHilo('');
  Assert.AreEqual('es', TIdioma.Actual, 'vacío vuelve al del proceso');
end;

procedure TTestsIdioma.UnHiloCreadoConConElActualHablaElIdiomaDeQuienLoCrea;
var
  LSinEnvolver, LEnvuelto: string;

  procedure Ejecutar(const AProc: TProc);
  var
    LHilo: TThread;
  begin
    LHilo := TThread.CreateAnonymousThread(AProc);
    LHilo.FreeOnTerminate := False;
    try
      LHilo.Start;
      LHilo.WaitFor;
    finally
      LHilo.Free;
    end;
  end;

begin
  // Así corren las herramientas MCP con límite de tiempo y el flujo SSE: en un hilo nuevo, que sin envolver habla el
  // idioma del proceso y no el de la petición.
  TIdioma.FijarHilo('en');
  Ejecutar(
    procedure
    begin
      LSinEnvolver := Tr('Archivo no encontrado');
    end);
  Ejecutar(TIdioma.ConElActual(
    procedure
    begin
      LEnvuelto := Tr('Archivo no encontrado');
    end));
  Assert.AreEqual('Archivo no encontrado', LSinEnvolver);
  Assert.AreEqual('File not found', LEnvuelto);
end;

procedure TTestsIdioma.TrFFormateaYConMarcadoresMalosUsaElOriginal;
begin
  Assert.AreEqual('3 archivos en C:\x', TrF('%d archivos en %s', [3, 'C:\x']));
  TIdioma.FijarHilo('en');
  Assert.AreEqual('3 files in C:\x', TrF('%d archivos en %s', [3, 'C:\x']));
  Assert.AreEqual('Mal formateado 7', TrF('Mal formateado %d', [7]), 'una traducción que no casa no rompe la página');
end;

procedure TTestsIdioma.LaCabeceraEligeElPrimerIdiomaDisponible;
begin
  Assert.AreEqual('en', TIdioma.DeCabecera('en-US,en;q=0.9,es;q=0.8'));
  Assert.AreEqual('es', TIdioma.DeCabecera('fr-FR,es;q=0.8,en;q=0.5'), 'se salta el que no hay');
  Assert.AreEqual('', TIdioma.DeCabecera('fr,de'), 'ninguno: el del proceso');
  Assert.AreEqual('', TIdioma.DeCabecera(''));
end;

procedure TTestsIdioma.UnCodigoNoValidoNoFormaRutas;
begin
  Assert.IsTrue(TIdioma.CodigoValido('en'));
  Assert.IsTrue(TIdioma.CodigoValido('cat'));
  Assert.IsFalse(TIdioma.CodigoValido('EN'));
  Assert.IsFalse(TIdioma.CodigoValido('e'));
  Assert.IsFalse(TIdioma.CodigoValido('..\en'));
  Assert.IsFalse(TIdioma.Disponible('..\en'));
  TIdioma.FijarHilo('../x');
  Assert.AreEqual('es', TIdioma.Actual, 'un código malo se ignora');
  Assert.AreEqual('Archivo no encontrado', TIdioma.Traducir('Archivo no encontrado', '..\en'));
end;

procedure TTestsIdioma.LasMarcasDeLasPlantillasSeTraducen;
begin
  Assert.AreEqual('<a>Buscar</a> · <b>Trabajos</b>', TIdioma.TraducirMarcas('<a>{{t:Buscar}}</a> · <b>{{t:Trabajos}}</b>'));
  TIdioma.FijarHilo('en');
  Assert.AreEqual('<a>Search</a> · <b>Trabajos</b>', TIdioma.TraducirMarcas('<a>{{t:Buscar}}</a> · <b>{{t:Trabajos}}</b>'));
  Assert.AreEqual('sin marcas', TIdioma.TraducirMarcas('sin marcas'));
  Assert.AreEqual('Search y {{t:sin cerrar', TIdioma.TraducirMarcas('{{t:Buscar}} y {{t:sin cerrar'),
    'una marca sin cerrar se deja tal cual');
end;

procedure TTestsIdioma.LaPlantillaSeTraduceAlLeerlaYNoLosDatos;
begin
  TIdioma.FijarHilo('en');
  Assert.AreEqual('<html lang="en"><a>Search</a>', TPlantillas.PrepararTexto('<html lang="__IDIOMA__"><a>{{t:Buscar}}</a>'));
  TIdioma.FijarHilo('');
  Assert.AreEqual('<html lang="es"><a>Buscar</a>', TPlantillas.PrepararTexto('<html lang="__IDIOMA__"><a>{{t:Buscar}}</a>'));
end;

procedure TTestsIdioma.UnCatalogoRotoDejaLosTextosEnEspanol;
begin
  EscribirCatalogo('en', '{"textos": {"Archivo no encontrado": ');
  TIdioma.FijarHilo('en');
  Assert.AreEqual('Archivo no encontrado', Tr('Archivo no encontrado'));
  EscribirCatalogo('en', '[1, 2]');
  Assert.AreEqual('Archivo no encontrado', Tr('Archivo no encontrado'));
end;

procedure TTestsIdioma.LaClaveIdiomaSeValida;
var
  LClave: TClaveIni;
  LMotivo: string;
begin
  Assert.IsTrue(TClavesIni.Buscar('Idioma', LClave));
  Assert.AreEqual('es', LClave.Defecto);
  Assert.IsTrue(TClavesIni.Valido(LClave, 'en', LMotivo));
  Assert.IsTrue(TClavesIni.Valido(LClave, 'auto', LMotivo));
  Assert.IsFalse(TClavesIni.Valido(LClave, '..\en', LMotivo));
  Assert.IsFalse(TClavesIni.Valido(LClave, 'English', LMotivo));
end;

procedure TTestsIdioma.ElVisorSaleEnInglesConElCatalogoDelPrograma;
var
  LHtml: string;
begin
  // El catálogo de verdad, el que se distribuye (idioma\ en la raíz del proyecto).
  TIdioma.FijarCarpeta(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\idioma')));
  TIdioma.FijarHilo('en');
  LHtml := TControladorVisor.Acciones(42, 'C:\proy\Mi.Unidad.pas', 'todos');
  Assert.IsTrue(Pos('>Show in Explorer</a>', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('>Differences (git)</a>', LHtml) > 0, LHtml);
  Assert.AreEqual(0, Pos('Mostrar', LHtml), LHtml);
end;

procedure TTestsIdioma.LasPlantillasDelProgramaSalenEnterasEnIngles;
var
  LCarpeta, LArchivo, LTexto: string;
  LCuenta: Integer;
begin
  // Las plantillas y el catálogo de verdad: ninguna marca queda sin traducir y el menú sale en inglés.
  LCarpeta := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\plantillas'));
  TIdioma.FijarCarpeta(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\idioma')));
  TIdioma.FijarHilo('en');
  LCuenta := 0;
  for LArchivo in TDirectory.GetFiles(LCarpeta, '*.html', TSearchOption.soAllDirectories) do
  begin
    LTexto := TPlantillas.PrepararTexto(TFile.ReadAllText(LArchivo, TEncoding.UTF8));
    Assert.AreEqual(0, Pos('{{t:', LTexto), LArchivo);
    Assert.AreEqual(0, Pos('__IDIOMA__', LTexto), LArchivo);
    Inc(LCuenta);
  end;
  Assert.IsTrue(LCuenta > 20, 'se han leído las plantillas');
  LTexto := TPlantillas.PrepararTexto(TFile.ReadAllText(TPath.Combine(LCarpeta, 'trabajos.html'), TEncoding.UTF8));
  Assert.IsTrue(Pos('>New job</button>', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('<a href="/buscar">Search</a>', LTexto) > 0, LTexto);
  Assert.AreEqual(0, Pos('Nuevo trabajo', LTexto));
  // En español, la plantilla queda como estaba antes de marcarla.
  TIdioma.FijarHilo('');
  LTexto := TPlantillas.PrepararTexto(TFile.ReadAllText(TPath.Combine(LCarpeta, 'trabajos.html'), TEncoding.UTF8));
  Assert.IsTrue(Pos('>Nuevo trabajo</button>', LTexto) > 0, LTexto);
end;

procedure TTestsIdioma.LasClavesDeLosJsSeLeenDeSusLlamadas;
var
  LClaves: TArray<string>;
begin
  LClaves := TControladorIdioma.ClavesDeJs(
    'aviso(tr(''Ruta copiada''));' + sLineBreak +
    'x = trf(''Guardada como «%s».'', nombre) + tr( ''Ruta copiada'' );' + sLineBreak +
    'obj.tr(''no es la función''); otratr(''tampoco''); $tr(''ni esta'');' + sLineBreak +
    'y = tr(''l\''agua \\ fría'');');
  Assert.AreEqual(3, Integer(Length(LClaves)), string.Join(' | ', LClaves));
  Assert.AreEqual('Ruta copiada', LClaves[0]);
  Assert.AreEqual('Guardada como «%s».', LClaves[1]);
  Assert.AreEqual('l''agua \ fría', LClaves[2], 'las barras de escape se deshacen');
end;

procedure TTestsIdioma.ElScriptDeIdiomaLlevaSoloLasTraducciones;
var
  LScript: string;
begin
  LScript := TControladorIdioma.Script('en', ['Buscar', 'Sin traducir', 'No está']);
  Assert.IsTrue(Pos('var textos = {"Buscar":"Search"};', LScript) > 0, LScript);
  Assert.IsTrue(Pos('window.tr = function', LScript) > 0, LScript);
  Assert.IsTrue(Pos('window.trf = function', LScript) > 0, LScript);
  LScript := TControladorIdioma.Script('es', ['Buscar']);
  Assert.IsTrue(Pos('var textos = {};', LScript) > 0, 'en español no hace falta ninguna: ' + LScript);
end;

procedure TTestsIdioma.LosTextosDeLosJsDelProgramaEstanTraducidos;
var
  LClaves: TArray<string>;
  LClave: string;
begin
  // Los JS y el catálogo de verdad: el servidor encuentra las mismas claves que tools\extraer-textos.py.
  TIdioma.FijarCarpeta(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\idioma')));
  LClaves := TControladorIdioma.ClavesDeCarpeta(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)),
    '..\estaticos')));
  Assert.IsTrue(Length(LClaves) >= 40, IntToStr(Length(LClaves)));
  for LClave in LClaves do
    Assert.AreNotEqual(LClave, TIdioma.Traducir(LClave, 'en'), 'sin traducir: ' + LClave);
end;

procedure TTestsIdioma.UnTextoConDatosSeTraduceSegunSuFormato;
const
  Formatos: array[0..1] of string = ('Llamada a %s con %d argumentos.', 'uses %s (%s): sin usar.');
begin
  EscribirCatalogo('en', '{"idioma": "en", "nombre": "English", "textos": {' +
    '"Llamada a %s con %d argumentos.": "Call to %s with %d arguments.", ' +
    '"uses %s (%s): sin usar.": "%1:s section: uses %0:s is unused (100%%).", "Fijo.": "Fixed."}}');
  TIdioma.Recargar;
  Assert.AreEqual('Llamada a Foo con 3 argumentos.', TIdioma.TraducirSegunFormato('Llamada a Foo con 3 argumentos.',
    Formatos), 'en español, tal cual');
  TIdioma.FijarHilo('en');
  Assert.AreEqual('Call to Foo with 3 arguments.', TIdioma.TraducirSegunFormato('Llamada a Foo con 3 argumentos.',
    Formatos), 'los datos en su sitio');
  Assert.AreEqual('interface section: uses Datos is unused (100%).',
    TIdioma.TraducirSegunFormato('uses Datos (interface): sin usar.', Formatos), 'en el orden que pide la traducción');
  Assert.AreEqual('Fixed.', TIdioma.TraducirSegunFormato('Fijo.', Formatos), 'un texto fijo se traduce entero');
  Assert.AreEqual('Otra cosa', TIdioma.TraducirSegunFormato('Otra cosa', Formatos), 'lo desconocido, tal cual');
end;

procedure TTestsIdioma.ElPromptPideElIdiomaDelHilo;
begin
  Assert.AreEqual('Responde en español.', TIdioma.ParaModelo('Responde en {idioma}.'), 'en español');
  Assert.AreEqual('Sin marca.', TIdioma.ParaModelo('Sin marca.'), 'sin la marca, tal cual');
  TIdioma.FijarHilo('en');
  try
    Assert.AreEqual('Responde en inglés.', TIdioma.ParaModelo('Responde en {idioma}.'), 'en inglés');
    TIdioma.FijarHilo('fr');
    Assert.AreEqual('Responde en francés.', TIdioma.ParaModelo('Responde en {idioma}.'), 'aunque no haya catálogo');
  finally
    TIdioma.FijarHilo('');
  end;
end;

procedure TTestsIdioma.UnDocumentoSeLeeTraducidoSiExisteLaTraduccion;
var
  LOriginal, LIngles: string;
begin
  LOriginal := TPath.Combine(FCarpeta, 'docs\MANUAL.md');
  LIngles := TPath.Combine(FCarpeta, 'docs\en\MANUAL.md');
  TDirectory.CreateDirectory(TPath.GetDirectoryName(LIngles));
  TFile.WriteAllText(LOriginal, '# Manual');
  Assert.AreEqual(LOriginal, TIdioma.ArchivoTraducido(LOriginal, 'en'), 'sin traducción, el original');
  TFile.WriteAllText(LIngles, '# Manual');
  Assert.AreEqual(LIngles, TIdioma.ArchivoTraducido(LOriginal, 'en'), 'con traducción, la traducción');
  Assert.AreEqual(LOriginal, TIdioma.ArchivoTraducido(LOriginal, 'es'), 'en español, el original');
  Assert.AreEqual(LOriginal, TIdioma.ArchivoTraducido(LOriginal, 'fr'), 'otro idioma sin traducción');
  Assert.AreEqual(LOriginal, TIdioma.ArchivoTraducido(LOriginal, '..'), 'un código no válido no forma rutas');
end;

procedure TTestsIdioma.ElManualTraducidoSeLimpiaParaElPanel;
var
  LTexto: string;
begin
  LTexto := TControladorManual.TextoParaPanel('<!-- traduccion-de: docs/MANUAL.md huella: 0123456789ab -->'#13#10 +
    '# Manual'#13#10 + 'See [the original](../MANUAL.md), [the user manual](MANUAL_USUARIO.md), [Ollama](https://ollama.com),' +
    ' [section 3](#3-configuration), ![a screen](../estaticos/manual/pantallas/a.png) and [MCP](CLIENTES_MCP.md).');
  Assert.IsTrue(LTexto.StartsWith('# Manual'), 'sin la línea de la huella: ' + LTexto);
  Assert.IsTrue(LTexto.EndsWith('See the original, [the user manual](/manual/usuario), [Ollama](https://ollama.com),' +
    ' [section 3](#3-configuration), ![a screen](/estaticos/manual/pantallas/a.png) and MCP.'), LTexto);
  Assert.AreEqual('[hooks](/manual/hooks)', TControladorManual.TextoParaPanel('[hooks](MANUAL_HOOKS.md)'));
  Assert.AreEqual('Sin comentario.', TControladorManual.TextoParaPanel('Sin comentario.'), 'un manual sin huella, igual');
end;

procedure TTestsIdioma.ElManualDeUsuarioDelProgramaTieneTraduccionAlIngles;
var
  LOriginal, LIngles, LTexto: string;
begin
  LOriginal := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\docs\MANUAL_USUARIO.md'));
  LIngles := TIdioma.ArchivoTraducido(LOriginal, 'en');
  Assert.AreNotEqual(LOriginal, LIngles, 'docs\en\MANUAL_USUARIO.md existe');
  LTexto := TControladorManual.TextoParaPanel(TFile.ReadAllText(LIngles, TEncoding.UTF8));
  Assert.IsTrue(LTexto.StartsWith('# MiGuguel: user manual'), Copy(LTexto, 1, 80));
  Assert.AreEqual(0, Pos('.md)', LTexto), 'ningún enlace a un .md que el panel no sirva');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsIdioma);

end.
