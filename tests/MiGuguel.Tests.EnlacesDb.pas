// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.EnlacesDb;

// Base de enlaces útiles: la siembra una sola vez, guardar, editar y quitar; las reglas de direcciones permitidas, y la
// extracción de título, descripción y texto de una página. Usa una base temporal.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsEnlacesDb = class
  strict private
    FCarpeta: string;
    FRutaDb: string;
    function TotalSembrado: Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LaPrimeraVezSiembraLosEnlacesDeMiGuguel;
    [Test] procedure ReabrirNoVuelveASembrarYRespetaLoBorrado;
    [Test] procedure SembrarEnInglesGuardaLaSemillaEnEspanol;
    [Test] procedure LoQueUsaMiGuguelSalePrimero;
    [Test] procedure UnEnlaceRetiradoSeQuitaSalvoQueLoCambiaras;
    [Test] procedure GuardarCreaYEditaUnEnlace;
    [Test] procedure UnaDireccionNoSeRepite;
    [Test] procedure QuitarUnEnlace;
    [Test] procedure SinTituloUsaLaDireccion;
    [Test] procedure SoloSeAceptanDireccionesHttpPublicas;
    [Test] procedure ExtraeTituloDescripcionYTextoSinScripts;
    [Test] procedure ExtraeLasInstruccionesDeLaSeccionDeInstalacion;
    [Test] procedure NoLeeInstruccionesDentroDeUnScript;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.IndexadorEnlaces,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Enlaces,
  MiGuguel.Nucleo.Enlaces,
  MiGuguel.Nucleo.Idioma;

const
  RutaDllRelativa = '..\sqlite3.dll';

function TTestsEnlacesDb.TotalSembrado: Integer;
var
  LTema: string;
  LSeccion: TSeccionEnlaces;
begin
  Result := 0;
  for LTema in TEnlaces.Temas do
    for LSeccion in TEnlaces.Secciones(LTema) do
      Inc(Result, Length(LSeccion.Enlaces));
end;

procedure TTestsEnlacesDb.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-enlaces-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  // La fábrica de conexiones carga el driver SQLite; la base de enlaces usa su propia conexión.
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FRutaDb := TPath.Combine(FCarpeta, 'datos\enlaces.db');
  TEnlacesDb.Abrir(FRutaDb);
end;

procedure TTestsEnlacesDb.Limpiar;
begin
  TEnlacesDb.Cerrar;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsEnlacesDb.LaPrimeraVezSiembraLosEnlacesDeMiGuguel;
begin
  Assert.AreEqual(TotalSembrado, TEnlacesDb.Cuantos, 'todos los enlaces de la semilla estan en la base');
  Assert.IsTrue(Length(TEnlacesDb.Secciones('delphi')) > 0, 'el tema delphi tiene secciones');
end;

procedure TTestsEnlacesDb.ReabrirNoVuelveASembrarYRespetaLoBorrado;
var
  LSecciones: TArray<TSeccionDb>;
  LId: Integer;
  LError: string;
  LEnlace: TEnlaceDb;
begin
  LSecciones := TEnlacesDb.Secciones('delphi');
  LId := LSecciones[0].Enlaces[0].Id;
  Assert.IsTrue(TEnlacesDb.Borrar(LId));
  TEnlacesDb.Cerrar;
  TEnlacesDb.Abrir(FRutaDb);
  Assert.AreEqual(TotalSembrado - 1, TEnlacesDb.Cuantos, 'al reabrir no vuelve a sembrar lo que quitaste');
  Assert.IsFalse(TEnlacesDb.Buscar(LId, LEnlace), 'el enlace quitado sigue quitado');
  Assert.AreEqual(0, TEnlacesDb.Guardar(0, 'delphi', 'Pruebas', LSecciones[0].Enlaces[1].Url, 'Repetido', '', '', '',
    'manual', LError), 'la direccion sigue existiendo');
  Assert.IsTrue(LError <> '', 'con el motivo');
end;

procedure TTestsEnlacesDb.SembrarEnInglesGuardaLaSemillaEnEspanol;
var
  LSeccion: TSeccionDb;
  LTitulos: string;
begin
  // La sección se busca por su título al sembrar: una base sembrada con el servidor en inglés tiene que guardar los
  // mismos títulos que una en español, o la siguiente siembra en otro idioma los duplicaría.
  TEnlacesDb.Cerrar;
  TIdioma.FijarCarpeta(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\idioma')));
  TIdioma.FijarHilo('en');
  try
    TEnlacesDb.Abrir(TPath.Combine(FCarpeta, 'datos\enlaces-en.db'));
    Assert.AreEqual(TotalSembrado, TEnlacesDb.Cuantos, 'la semilla entera');
    LTitulos := '';
    for LSeccion in TEnlacesDb.Secciones('herramientas') do
      LTitulos := LTitulos + LSeccion.Titulo + '|';
    Assert.IsTrue(ContainsText(LTitulos, 'Contenedores y despliegue|'), 'en español en la base: ' + LTitulos);
    Assert.AreNotEqual('Contenedores y despliegue', TIdioma.Traducir('Contenedores y despliegue'),
      'y con traducción para mostrarla');
    Assert.AreNotEqual('Herramientas y plataformas', TEnlaces.TituloTema('herramientas'), 'el tema sale en inglés');
  finally
    TIdioma.FijarHilo('');
    TIdioma.FijarCarpeta('');
  end;
end;

procedure TTestsEnlacesDb.LoQueUsaMiGuguelSalePrimero;
begin
  Assert.AreEqual('Lo que usa MiGuguel', TEnlacesDb.Secciones('delphi')[0].Titulo);
end;

procedure TTestsEnlacesDb.UnEnlaceRetiradoSeQuitaSalvoQueLoCambiaras;
var
  LRetirado: TEnlace;
  LId: Integer;
  LError: string;
  LEnlace: TEnlaceDb;
begin
  LRetirado := TEnlaces.Retirados[0];
  LId := TEnlacesDb.Guardar(0, 'delphi', 'Entorno y documentación', LRetirado.Url, LRetirado.Titulo, LRetirado.Descripcion,
    '', '', 'semilla', LError);
  TEnlacesDb.Cerrar;
  TEnlacesDb.Abrir(FRutaDb);
  Assert.IsFalse(TEnlacesDb.Buscar(LId, LEnlace), 'tal como se sembró, se quita');

  LId := TEnlacesDb.Guardar(0, 'delphi', 'Entorno y documentación', LRetirado.Url, LRetirado.Titulo, 'Lo quiero así',
    '', '', 'semilla', LError);
  TEnlacesDb.Cerrar;
  TEnlacesDb.Abrir(FRutaDb);
  Assert.IsTrue(TEnlacesDb.Buscar(LId, LEnlace), 'cambiado, se queda');
end;

procedure TTestsEnlacesDb.GuardarCreaYEditaUnEnlace;
var
  LId: Integer;
  LError: string;
  LEnlace: TEnlaceDb;
  LAntes: Integer;
begin
  LAntes := TEnlacesDb.Cuantos;
  LId := TEnlacesDb.Guardar(0, 'ia', 'Mis enlaces', 'https://example.org/herramienta', 'Herramienta de prueba', 'Una descripcion',
    'Pasos para usarla', 'Resumen corto', 'manual', LError);
  Assert.IsTrue(LId > 0, 'se crea: ' + LError);
  Assert.AreEqual(LAntes + 1, TEnlacesDb.Cuantos);
  Assert.IsTrue(TEnlacesDb.Buscar(LId, LEnlace));
  Assert.AreEqual('ia', LEnlace.Tema);
  Assert.AreEqual('Mis enlaces', LEnlace.Seccion);
  Assert.AreEqual('Pasos para usarla', LEnlace.Instrucciones);

  Assert.AreEqual(LId, TEnlacesDb.Guardar(LId, 'ia', 'Mis enlaces', 'https://example.org/herramienta', 'Otro titulo', '', '', '',
    'manual', LError), 'editar devuelve el mismo id');
  Assert.IsTrue(TEnlacesDb.Buscar(LId, LEnlace));
  Assert.AreEqual('Otro titulo', LEnlace.Titulo, 'el titulo cambio');
  Assert.AreEqual(LAntes + 1, TEnlacesDb.Cuantos, 'editar no crea otro');
end;

procedure TTestsEnlacesDb.UnaDireccionNoSeRepite;
var
  LError: string;
  LId: Integer;
begin
  LId := TEnlacesDb.Guardar(0, 'herramientas', '', 'https://example.org/unica', 'Una', '', '', '', 'manual', LError);
  Assert.IsTrue(LId > 0);
  Assert.AreEqual(0, TEnlacesDb.Guardar(0, 'delphi', '', 'https://example.org/unica', 'Otra', '', '', '', 'manual', LError));
  Assert.IsTrue(ContainsText(LError, 'Ya hay'), LError);
end;

procedure TTestsEnlacesDb.QuitarUnEnlace;
var
  LError: string;
  LId: Integer;
begin
  LId := TEnlacesDb.Guardar(0, 'herramientas', '', 'https://example.org/quitar', 'Quitar', '', '', '', 'manual', LError);
  Assert.IsTrue(TEnlacesDb.Borrar(LId));
  Assert.IsFalse(TEnlacesDb.Borrar(LId), 'una segunda vez no existe');
end;

procedure TTestsEnlacesDb.SinTituloUsaLaDireccion;
var
  LError: string;
  LId: Integer;
  LEnlace: TEnlaceDb;
begin
  LId := TEnlacesDb.Guardar(0, 'herramientas', '', 'https://example.org/sin-titulo', '', '', '', '', 'manual', LError);
  Assert.IsTrue(TEnlacesDb.Buscar(LId, LEnlace));
  Assert.AreEqual('https://example.org/sin-titulo', LEnlace.Titulo);
  Assert.AreEqual('Añadidos', LEnlace.Seccion, 'sin seccion va a Añadidos');
end;

procedure TTestsEnlacesDb.SoloSeAceptanDireccionesHttpPublicas;
begin
  Assert.IsTrue(TEnlaces.UrlPermitida('https://www.anthropic.com/'));
  Assert.IsTrue(TEnlaces.UrlPermitida('http://ejemplo.org/a?b=c#d'));
  Assert.IsFalse(TEnlaces.UrlPermitida('ftp://ejemplo.org/'), 'solo http y https');
  Assert.IsFalse(TEnlaces.UrlPermitida('file:///C:/Windows/win.ini'), 'nada de archivos locales');
  Assert.IsFalse(TEnlaces.UrlPermitida('http://localhost:8080/'), 'localhost no');
  Assert.IsFalse(TEnlaces.UrlPermitida('http://127.0.0.1/'), 'bucle local no');
  Assert.IsFalse(TEnlaces.UrlPermitida('http://192.168.1.10/panel'), 'red privada no');
  Assert.IsFalse(TEnlaces.UrlPermitida('http://10.0.0.5/'), 'red privada no');
  Assert.IsFalse(TEnlaces.UrlPermitida('http://169.254.169.254/latest'), 'enlace local no');
  Assert.IsFalse(TEnlaces.UrlPermitida('https://usuario:clave@ejemplo.org/'), 'con credenciales no');
  Assert.IsFalse(TEnlaces.UrlPermitida('https://'), 'sin maquina no');
  Assert.IsFalse(TEnlaces.UrlPermitida('https://a b.com/'), 'con espacios no');
end;

procedure TTestsEnlacesDb.ExtraeTituloDescripcionYTextoSinScripts;
var
  LTitulo, LDescripcion, LTexto: string;
begin
  TIndexadorEnlaces.ExtraerDatos(
    '<html><head><title>Herramienta &amp; co</title>' +
    '<meta name="description" content="Describe la herramienta">' +
    '<style>p {color:red}</style></head>' +
    '<body><script>var x = 1;</script><p>Hola <b>mundo</b></p><!-- oculto --></body></html>',
    LTitulo, LDescripcion, LTexto);
  Assert.AreEqual('Herramienta & co', LTitulo, 'el titulo, sin etiquetas y con entidades');
  Assert.AreEqual('Describe la herramienta', LDescripcion);
  Assert.AreEqual('Herramienta & co Hola mundo', LTexto, 'el texto sin scripts, estilos ni comentarios');
end;

procedure TTestsEnlacesDb.ExtraeLasInstruccionesDeLaSeccionDeInstalacion;
var
  LInstrucciones: string;
begin
  LInstrucciones := TIndexadorEnlaces.ExtraerInstrucciones(
    '<html><body><h1>Herramienta</h1><h2>Instalación</h2><p>Ejecuta el comando:</p><pre>npm install herramienta</pre>' +
    '<ul><li>Luego abre el navegador</li></ul><h2>Licencia</h2><p>MIT</p></body></html>');
  Assert.IsTrue(ContainsText(LInstrucciones, 'npm install herramienta'), 'el comando del bloque de codigo');
  Assert.IsTrue(ContainsText(LInstrucciones, 'Luego abre el navegador'), 'los elementos de la lista');
  Assert.IsFalse(ContainsText(LInstrucciones, 'MIT'), 'la seccion de licencia no es de instalacion');
  Assert.AreEqual('', TIndexadorEnlaces.ExtraerInstrucciones('<h2>Licencia</h2><p>MIT</p>'), 'sin seccion de instalacion, vacio');
end;

procedure TTestsEnlacesDb.NoLeeInstruccionesDentroDeUnScript;
begin
  Assert.AreEqual('', TIndexadorEnlaces.ExtraerInstrucciones(
    '<html><body><script>var t = "<h2>Instalacion</h2><pre>npm install falso</pre>";</script>' +
    '<h2>Licencia</h2><p>MIT</p></body></html>'), 'un encabezado dentro de un script no cuenta');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEnlacesDb);

end.
