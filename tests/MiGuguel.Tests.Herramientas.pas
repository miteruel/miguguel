// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Herramientas;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsSeguridadYEditor = class
  public
    [Test] procedure SinOriginSeAcepta;
    [Test] procedure UnOriginDeOtroSitioSeRechaza;
    [Test] procedure ElOriginDebeCoincidirConElHost;
    [Test] procedure UnHostQueNoEsLocalSeRechazaAunqueCoincida;
    [Test] procedure ElOriginNullSeRechaza;
    [Test] procedure ElPuertoDeParejasSoloAtiendeSusRutas;
    [Test] procedure EditorConEjecutableEntreComillas;
    [Test] procedure EditorSinMarcadorDeRutaLaAnade;
    [Test] procedure EditorRechazaPlantillasYRutasInvalidas;
    [Test] procedure EditorNoSustituyeMarcadoresEnElEjecutable;
    [Test] procedure EditorSustituyeArchivoYLineaSoloSiLaPlantillaLosTiene;
    [Test] procedure SinEditorUnArchivoDeDelphiSeAbreEnDelphi;
    [Test] procedure ConBdsLauncherElArchivoVaPorDdeYNoEnLaLineaDeComandos;
    [Test] procedure EditorRutaConEspaciosEntreComillasNoInyectaOpciones;
    [Test] procedure EditorLineaValidaSoloEnterosDeUnoANueveMillones;
    [Test] procedure ElAnalizadorDeProyectoLeeDprYDproj;
  end;

  [TestFixture]
  TTestsHerramientas = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    function Crear(const ANombre: string; const AExtensiones: TArray<string>; ATamanoMax: Int64 = 1048576): Integer;
    procedure Indexar(AId: Integer);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LasEtiquetasSeNormalizan;
    [Test] procedure UnaNotaSeGuardaYSeBorra;
    [Test] procedure UnaNotaVaciaSeRechaza;
    [Test] procedure LasNotasSeFiltranPorTextoYEtiqueta;
    [Test] procedure LasNotasSobrevivenAVaciarYReindexar;
    [Test] procedure LosResultadosIndicanCuantasNotasTienen;
    [Test] procedure DetectaRutinasSinUsos;
    [Test] procedure SinUsosNoMezclaHomonimas;
    [Test]
    procedure SinUsosDistingueMetodosHomonimosPorElTipo;
    [Test] procedure SinUsosCuentaLosManejadoresEnganchadosEnUnFormulario;
    [Test] procedure RegistraLosArchivosIgnorados;
    [Test] procedure RegistraLosCambiosDeLaUltimaIndexacion;
    [Test] procedure ResuelveLosMiembrosDeUnProyectoYLasHuerfanas;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Informes,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Notas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Nucleo.Editor,
  MiGuguel.Parsers.Interfaz,
  MiGuguel.Parsers.Proyecto,
  MiGuguel.Web.Seguridad;

const
  RutaDllRelativa = '..\sqlite3.dll';

{ TTestsSeguridadYEditor }

procedure TTestsSeguridadYEditor.SinOriginSeAcepta;
begin
  Assert.IsTrue(TSeguridadWeb.OrigenPermitido('127.0.0.1:8080', ''), 'curl y scripts no mandan Origin');
  Assert.IsTrue(TSeguridadWeb.OrigenPermitido('127.0.0.1:8080', 'http://127.0.0.1:8080'));
  Assert.IsTrue(TSeguridadWeb.OrigenPermitido('LOCALHOST:8080', 'http://localhost:8080'), 'sin distinguir mayúsculas');
end;

procedure TTestsSeguridadYEditor.UnOriginDeOtroSitioSeRechaza;
begin
  Assert.IsFalse(TSeguridadWeb.OrigenPermitido('127.0.0.1:8080', 'http://evil.com'));
  Assert.IsFalse(TSeguridadWeb.OrigenPermitido('127.0.0.1:8080', 'https://evil.com:8080'));
  Assert.IsFalse(TSeguridadWeb.OrigenPermitido('127.0.0.1:8080', 'http://127.0.0.1.evil.com:8080'));
end;

procedure TTestsSeguridadYEditor.ElOriginDebeCoincidirConElHost;
begin
  Assert.IsFalse(TSeguridadWeb.OrigenPermitido('localhost:3000', 'http://localhost:8080'), 'otro puerto local es otro sitio');
  Assert.IsFalse(TSeguridadWeb.OrigenPermitido('127.0.0.1:8080', 'http://localhost:8080'), 'otro nombre es otro sitio');
end;

procedure TTestsSeguridadYEditor.UnHostQueNoEsLocalSeRechazaAunqueCoincida;
begin
  // DNS rebinding: un dominio del atacante que resuelve a 127.0.0.1 manda Host y Origin iguales.
  Assert.IsFalse(TSeguridadWeb.OrigenPermitido('evil.com:8080', 'http://evil.com:8080'));
  Assert.IsFalse(TSeguridadWeb.OrigenPermitido('evil.com', ''));
end;

procedure TTestsSeguridadYEditor.ElOriginNullSeRechaza;
begin
  Assert.IsFalse(TSeguridadWeb.OrigenPermitido('127.0.0.1:8080', 'null'));
end;

procedure TTestsSeguridadYEditor.ElPuertoDeParejasSoloAtiendeSusRutas;
begin
  Assert.IsTrue(TSeguridadWeb.RutaDeParejas('/gugu/consulta'));
  Assert.IsTrue(TSeguridadWeb.RutaDeParejas('/revision/abc123'));
  Assert.IsFalse(TSeguridadWeb.RutaDeParejas('/estado'), 'el panel no se sirve en el puerto de parejas');
  Assert.IsFalse(TSeguridadWeb.RutaDeParejas('/mcp'), 'el MCP tampoco');
  Assert.IsFalse(TSeguridadWeb.RutaDeParejas('/'));
  Assert.IsFalse(TSeguridadWeb.RutaDeParejas('/gugu/../estado'), 'sin subir de carpeta');
  Assert.IsFalse(TSeguridadWeb.RutaDeParejas('/gugu/..\estado'));
  Assert.IsFalse(TSeguridadWeb.RutaDeParejas('/GUGU/consulta'), 'distingue mayúsculas, como el enrutador');
end;

procedure TTestsSeguridadYEditor.EditorConEjecutableEntreComillas;
var
  LExe, LArgs: string;
begin
  Assert.IsTrue(TEditorExterno.Preparar('"C:\Program Files\Code\Code.exe" --goto "{ruta}:{linea}"', 'C:\x\a.pas', 12,
    LExe, LArgs));
  Assert.AreEqual('C:\Program Files\Code\Code.exe', LExe);
  Assert.AreEqual('--goto "C:\x\a.pas:12"', LArgs);
end;

procedure TTestsSeguridadYEditor.EditorSinMarcadorDeRutaLaAnade;
var
  LExe, LArgs: string;
begin
  Assert.IsTrue(TEditorExterno.Preparar('notepad', 'C:\x\a b.pas', 1, LExe, LArgs));
  Assert.AreEqual('notepad', LExe);
  Assert.AreEqual('"C:\x\a b.pas"', LArgs);
  Assert.IsTrue(TEditorExterno.Preparar('code -g', 'C:\x\a.pas', 0, LExe, LArgs));
  Assert.AreEqual('-g "C:\x\a.pas"', LArgs);
end;

procedure TTestsSeguridadYEditor.EditorRechazaPlantillasYRutasInvalidas;
var
  LExe, LArgs: string;
begin
  Assert.IsFalse(TEditorExterno.Preparar('', 'C:\x\a.pas', 1, LExe, LArgs), 'sin plantilla');
  Assert.IsFalse(TEditorExterno.Preparar('   ', 'C:\x\a.pas', 1, LExe, LArgs));
  Assert.IsFalse(TEditorExterno.Preparar('"sin cerrar', 'C:\x\a.pas', 1, LExe, LArgs));
  Assert.IsFalse(TEditorExterno.Preparar('notepad', 'C:\x\a"b.pas', 1, LExe, LArgs), 'comillas en la ruta');
  Assert.IsFalse(TEditorExterno.Preparar('notepad', '', 1, LExe, LArgs));
end;

procedure TTestsSeguridadYEditor.EditorNoSustituyeMarcadoresEnElEjecutable;
var
  LExe, LArgs: string;
begin
  Assert.IsTrue(TEditorExterno.Preparar('{ruta}.exe {linea}', 'C:\x\a.pas', 5, LExe, LArgs));
  Assert.AreEqual('{ruta}.exe', LExe, 'el ejecutable sale de la plantilla, no de la ruta');
  Assert.AreEqual('5 "C:\x\a.pas"', LArgs);
end;

procedure TTestsSeguridadYEditor.SinEditorUnArchivoDeDelphiSeAbreEnDelphi;
const
  Bds = 'C:\RAD\bin\bds.exe';
var
  LPlantilla, LEjecutable, LArgumentos: string;
begin
  // Sin EditorComando, un archivo de Delphi se abre con el bds.exe instalado.
  LPlantilla := TEditorExterno.PlantillaCon('', 'C:\p\Unidad.pas', Bds);
  Assert.IsTrue(TEditorExterno.Preparar(LPlantilla, 'C:\p\Unidad.pas', 1, LEjecutable, LArgumentos));
  Assert.AreEqual(Bds, LEjecutable);
  Assert.AreEqual('-pDelphi "C:\p\Unidad.pas"', LArgumentos);
  Assert.IsTrue(TEditorExterno.AbreDelphi(LPlantilla));
  Assert.IsTrue(TEditorExterno.EsDeDelphi('x.DFM'));
  Assert.IsTrue(TEditorExterno.EsDeDelphi('Proyecto.dproj'));
  // Un archivo que no es de Delphi, o sin Delphi instalado, no tiene con qué abrirse.
  Assert.AreEqual('', TEditorExterno.PlantillaCon('', 'C:\p\notas.md', Bds));
  Assert.AreEqual('', TEditorExterno.PlantillaCon('', 'C:\p\Unidad.pas', ''));
  Assert.AreEqual('', TEditorExterno.Plantilla('', 'C:\p\notas.md'));
  // EditorComando manda siempre, también para los archivos de Delphi.
  Assert.AreEqual('code.exe --goto "{archivo}:{linea}"',
    TEditorExterno.PlantillaCon('  code.exe --goto "{archivo}:{linea}" ', 'C:\p\Unidad.pas', Bds));
  Assert.IsFalse(TEditorExterno.AbreDelphi('code.exe "{archivo}"'));
  Assert.IsTrue(TEditorExterno.AbreDelphi('"C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\BDS.EXE" -ns "{archivo}"'));
  // Una ruta de bds.exe con comillas no se mete en la plantilla.
  Assert.AreEqual('', TEditorExterno.PlantillaCon('', 'C:\p\Unidad.pas', 'C:\"x\bds.exe'));
  Assert.IsFalse(TEditorExterno.UsaLanzador(LPlantilla));
end;

procedure TTestsSeguridadYEditor.ConBdsLauncherElArchivoVaPorDdeYNoEnLaLineaDeComandos;
const
  Bds = 'C:\RAD\bin\bds.exe';
  Lanzador = 'C:\RAD\bin\BDSLauncher.exe';
var
  LPlantilla: string;
begin
  // Con BDSLauncher, la plantilla es la que registra RAD Studio para los .pas: el archivo no va en ella, se pide por DDE
  // y así se abre en el Delphi que ya esté abierto.
  LPlantilla := TEditorExterno.PlantillaCon('', 'C:\p\Unidad.pas', Bds, Lanzador);
  Assert.AreEqual('"' + Lanzador + '" "' + Bds + '" /np', LPlantilla);
  Assert.IsTrue(TEditorExterno.UsaLanzador(LPlantilla));
  Assert.IsTrue(TEditorExterno.AbreDelphi(LPlantilla));
  // Un EditorComando con BDSLauncher y marcadores es una línea de comandos normal: no se usa DDE.
  Assert.IsFalse(TEditorExterno.UsaLanzador('"' + Lanzador + '" "{archivo}"'));
  Assert.IsTrue(TEditorExterno.UsaLanzador('"' + Lanzador + '" "' + Bds + '" /np'));
  // Un lanzador con comillas en la ruta no se usa: queda bds.exe.
  Assert.AreEqual('"' + Bds + '" -pDelphi "{archivo}"', TEditorExterno.PlantillaCon('', 'C:\p\Unidad.pas', Bds, 'C:\"x\BDSLauncher.exe'));
  // EditorComando sigue mandando.
  Assert.AreEqual('code.exe "{archivo}"', TEditorExterno.PlantillaCon('code.exe "{archivo}"', 'C:\p\Unidad.pas', Bds, Lanzador));
  Assert.AreEqual('', TEditorExterno.LanzadorDe(''));
  Assert.AreEqual('', TEditorExterno.LanzadorDe('C:\no-existe-en-ningun-sitio\bds.exe'));
end;

procedure TTestsSeguridadYEditor.EditorSustituyeArchivoYLineaSoloSiLaPlantillaLosTiene;
var
  LExe, LArgs: string;
begin
  Assert.IsTrue(TEditorExterno.Preparar('code -g "{archivo}:{linea}"', 'C:\x\a.pas', 7, LExe, LArgs));
  Assert.AreEqual('code', LExe);
  Assert.AreEqual('-g "C:\x\a.pas:7"', LArgs, 'con {linea} la línea entra en el comando');
  Assert.IsTrue(TEditorExterno.Preparar('bds.exe -ns "{archivo}"', 'C:\x\a.pas', 7, LExe, LArgs));
  Assert.AreEqual('-ns "C:\x\a.pas"', LArgs, 'sin {linea} el comando no cambia: la línea se ignora');
end;

procedure TTestsSeguridadYEditor.EditorRutaConEspaciosEntreComillasNoInyectaOpciones;
var
  LExe, LArgs: string;
begin
  Assert.IsTrue(TEditorExterno.Preparar('bds -ns "{archivo}"', 'C:\mis cosas\a b.pas', 1, LExe, LArgs));
  Assert.AreEqual('-ns "C:\mis cosas\a b.pas"', LArgs, 'la ruta con espacios va como un solo argumento');
  Assert.IsFalse(TEditorExterno.Preparar('bds -ns "{archivo}"', 'C:\x\a" -evil.pas', 1, LExe, LArgs),
    'unas comillas en la ruta podrían cerrar el argumento: se rechaza');
  Assert.IsFalse(TEditorExterno.Preparar('bds -ns "{archivo}"', 'C:\x\a.pas" &calc', 1, LExe, LArgs));
end;

procedure TTestsSeguridadYEditor.EditorLineaValidaSoloEnterosDeUnoANueveMillones;
var
  LLinea: Integer;
  LExe, LArgs: string;
begin
  Assert.IsTrue(TEditorExterno.LineaValida('1', LLinea));
  Assert.AreEqual(1, LLinea);
  Assert.IsTrue(TEditorExterno.LineaValida('9999999', LLinea));
  Assert.AreEqual(9999999, LLinea);
  Assert.IsTrue(TEditorExterno.LineaValida('0123', LLinea), 'ceros a la izquierda se aceptan');
  Assert.AreEqual(123, LLinea);
  Assert.IsFalse(TEditorExterno.LineaValida('10000000', LLinea), 'fuera de rango');
  Assert.IsFalse(TEditorExterno.LineaValida('0', LLinea));
  Assert.IsFalse(TEditorExterno.LineaValida('-3', LLinea));
  Assert.IsFalse(TEditorExterno.LineaValida('+3', LLinea));
  Assert.IsFalse(TEditorExterno.LineaValida('3a', LLinea));
  Assert.IsFalse(TEditorExterno.LineaValida(' 5', LLinea));
  Assert.IsFalse(TEditorExterno.LineaValida('', LLinea));
  Assert.IsFalse(TEditorExterno.LineaValida('1 -evil', LLinea));
  // Preparar acota a 1..9999999 aunque reciba otro valor (el controlador ya lo rechaza antes).
  Assert.IsTrue(TEditorExterno.Preparar('code -l {linea}', 'C:\x\a.pas', 99999999, LExe, LArgs));
  Assert.AreEqual('-l 9999999 "C:\x\a.pas"', LArgs);
end;

procedure TTestsSeguridadYEditor.ElAnalizadorDeProyectoLeeDprYDproj;
var
  LRegistro: TRegistroAnalizadores;
  LAnalisis: TResultadoAnalisis;
begin
  LRegistro := CrearRegistroPorDefecto;
  try
    Assert.IsTrue(LRegistro.TieneAnalizador('dproj'));
    LAnalisis := LRegistro.Obtener('dpr').Analizar('program App;' + sLineBreak +
      'uses System.SysUtils, Unidad1 in ''src\u1.pas'', Otra.Unidad in ''lib/otra.pas'';' + sLineBreak + 'begin end.');
    Assert.AreEqual(3, Integer(Length(LAnalisis.Dependencias)));
    Assert.AreEqual(2, Integer(Length(LAnalisis.Miembros)), 'solo las unidades con ruta son miembros');
    Assert.AreEqual('src\u1.pas', LAnalisis.Miembros[0].Ruta);
    Assert.AreEqual('lib\otra.pas', LAnalisis.Miembros[1].Ruta, 'las barras normales se pasan a barras de Windows');

    LAnalisis := LRegistro.Obtener('dproj').Analizar('<Project><ItemGroup>' + sLineBreak +
      '<DCCReference Include="src\u1.pas"><Form>F</Form></DCCReference>' + sLineBreak +
      '<dccreference include="src\u2.pas"/></ItemGroup></Project>');
    Assert.AreEqual(2, Integer(Length(LAnalisis.Miembros)));
    Assert.AreEqual('src\u2.pas', LAnalisis.Miembros[1].Ruta);
    LAnalisis := LRegistro.Obtener('groupproj').Analizar('<Projects Include="a\a.dproj"/>');
    Assert.AreEqual('a\a.dproj', LAnalisis.Miembros[0].Ruta);
  finally
    LRegistro.Free;
  end;
end;

{ TTestsHerramientas }

procedure TTestsHerramientas.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-her-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsHerramientas.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsHerramientas.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsHerramientas.Crear(const ANombre: string; const AExtensiones: TArray<string>; ATamanoMax: Int64): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, TPath.Combine(FRaiz, ANombre), AExtensiones, [], ATamanoMax);
end;

procedure TTestsHerramientas.Indexar(AId: Integer);
var
  LMotor: TMotorIndexador;
begin
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, AId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsHerramientas.LasEtiquetasSeNormalizan;
var
  LEtiquetas: TArray<string>;
begin
  LEtiquetas := TNotas.NormalizarEtiquetas('Revisar, URGENTE  delphi;revisar  con espacios!  ');
  Assert.AreEqual(5, Integer(Length(LEtiquetas)));
  Assert.AreEqual('revisar', LEtiquetas[0]);
  Assert.AreEqual('urgente', LEtiquetas[1]);
  Assert.AreEqual('con', LEtiquetas[3], 'sin repetidos y en minúsculas');
  Assert.AreEqual('espacios', LEtiquetas[4], 'se quitan los caracteres raros');
  Assert.AreEqual(TNotas.MaxEtiquetas, Integer(Length(TNotas.NormalizarEtiquetas('a b c d e f g h i j k l m'))));
  Assert.AreEqual(TNotas.MaxLongitudEtiqueta, Length(TNotas.NormalizarEtiquetas(StringOfChar('x', 200))[0]));
  Assert.AreEqual(0, Integer(Length(TNotas.NormalizarEtiquetas('  , ; !!! '))));
end;

procedure TTestsHerramientas.UnaNotaSeGuardaYSeBorra;
var
  LId: Integer;
  LNotas: TArray<TNota>;
begin
  LId := TNotas.Agregar('C:\x\Facturas.pas', 'TFactura.Calcular', 'Revisar el redondeo', 'Revisar, iva');
  LNotas := TNotas.DeArchivo('c:\x\facturas.pas');
  Assert.AreEqual(1, Integer(Length(LNotas)), 'la ruta no distingue mayúsculas');
  Assert.AreEqual(LId, LNotas[0].Id);
  Assert.AreEqual('TFactura.Calcular', LNotas[0].Simbolo);
  Assert.AreEqual(2, Integer(Length(LNotas[0].Etiquetas)));
  Assert.AreEqual('C:\x\Facturas.pas', LNotas[0].Ruta, 'se conserva la ruta con sus mayúsculas');
  TNotas.Eliminar(LId);
  Assert.AreEqual(0, Integer(Length(TNotas.DeArchivo('C:\x\Facturas.pas'))));
end;

procedure TTestsHerramientas.UnaNotaVaciaSeRechaza;
begin
  Assert.WillRaise(
    procedure
    begin
      TNotas.Agregar('C:\x\a.pas', '', '   ', 'x');
    end, EArgumentException);
end;

procedure TTestsHerramientas.LasNotasSeFiltranPorTextoYEtiqueta;
var
  LTotal: Integer;
  LEtiquetas: TArray<TEtiquetaUso>;
begin
  TNotas.Agregar('C:\x\a.pas', '', 'Pendiente de revisar el IVA', 'revisar, iva');
  TNotas.Agregar('C:\x\b.pas', '', 'Copiado de otro proyecto', 'copiado, iva');
  TNotas.Agregar('C:\x\c.pas', '', '100% seguro_', 'seguro');

  Assert.AreEqual(3, Integer(Length(TNotas.Buscar('', '', 1, LTotal))));
  Assert.AreEqual(3, LTotal);
  TNotas.Buscar('iva', '', 1, LTotal);
  Assert.AreEqual(1, LTotal, 'por texto');
  TNotas.Buscar('', 'IVA', 1, LTotal);
  Assert.AreEqual(2, LTotal, 'por etiqueta, sin distinguir mayúsculas');
  TNotas.Buscar('copiado', 'iva', 1, LTotal);
  Assert.AreEqual(1, LTotal, 'las dos condiciones a la vez');
  TNotas.Buscar('100%', '', 1, LTotal);
  Assert.AreEqual(1, LTotal, 'el % del texto no es un comodín');
  TNotas.Buscar('%', '', 1, LTotal);
  Assert.AreEqual(1, LTotal, 'solo la nota que contiene un %');
  TNotas.Buscar('', 'rev', 1, LTotal);
  Assert.AreEqual(0, LTotal, 'la etiqueta es exacta, no un prefijo');

  LEtiquetas := TNotas.Etiquetas;
  Assert.AreEqual('iva', LEtiquetas[0].Nombre, 'la más usada primero');
  Assert.AreEqual(2, LEtiquetas[0].Usos);
end;

procedure TTestsHerramientas.LasNotasSobrevivenAVaciarYReindexar;
var
  LId: Integer;
  LRuta: string;
begin
  Escribir(TPath.Combine(FRaiz, 'a\u.pas'), 'unit u; interface implementation end.');
  LId := Crear('a', ['pas']);
  Indexar(LId);
  LRuta := TPath.Combine(TPath.Combine(FRaiz, 'a'), 'u.pas');
  TNotas.Agregar(LRuta, '', 'Una nota que debe durar', 'duradera');
  TRepositorioTrabajos.Vaciar(FConexion, LId);
  Indexar(LId);
  Assert.AreEqual(1, Integer(Length(TNotas.DeArchivo(LRuta))), 'las notas se anclan a la ruta, no al id del archivo');
  Assert.IsTrue(TNotas.IdArchivo(LRuta) > 0, 'y se vuelven a enlazar con el archivo reindexado');
end;

procedure TTestsHerramientas.LosResultadosIndicanCuantasNotasTienen;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
  LRuta: string;
begin
  Escribir(TPath.Combine(FRaiz, 'a\u.pas'), 'unit u; interface implementation procedure Marcadorunico; begin end; end.');
  Indexar(Crear('a', ['pas']));
  LRuta := TPath.Combine(TPath.Combine(FRaiz, 'a'), 'u.pas');
  TNotas.Agregar(LRuta, '', 'primera', '');
  TNotas.Agregar(LRuta, '', 'segunda', '');
  LArchivos := TBuscador.Contenido(TParserConsulta.Analizar('marcadorunico'), 1, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual(2, LArchivos[0].NumNotas);
end;

procedure TTestsHerramientas.DetectaRutinasSinUsos;
var
  LRutinas: TArray<TRutinaSinUsos>;
  LRutina: TRutinaSinUsos;
  LTotal: Integer;
  LNombres: string;
begin
  Escribir(TPath.Combine(FRaiz, 'a\u.pas'),
    'unit U;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak + '  TAlfa = class' + sLineBreak +
    '    procedure Usada;' + sLineBreak + '    procedure Sobrante;' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure TAlfa.Usada;' + sLineBreak + 'begin' + sLineBreak + '  Writeln(1);' +
    sLineBreak + 'end;' + sLineBreak + 'procedure TAlfa.Sobrante;' + sLineBreak + 'begin' + sLineBreak + '  Writeln(2);' +
    sLineBreak + '  Writeln(3);' + sLineBreak + 'end;' + sLineBreak + 'procedure Principal;' + sLineBreak +
    'var A: TAlfa;' + sLineBreak + 'begin' + sLineBreak + '  A.Usada;' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Indexar(Crear('a', ['pas']));

  LRutinas := TInformes.SinUsos('', '', 1, LTotal);
  LNombres := '';
  for LRutina in LRutinas do
    LNombres := LNombres + LRutina.Nombre + ';';
  Assert.IsTrue(LNombres.Contains('TAlfa.Sobrante;'), 'nadie la llama: ' + LNombres);
  Assert.IsFalse(LNombres.Contains('TAlfa.Usada;'), 'Principal la llama: ' + LNombres);
  Assert.AreEqual('TAlfa.Sobrante', LRutinas[0].Nombre, 'la más larga primero');
  Assert.AreEqual(0, Integer(Length(TArray<TRutinaSinUsos>(TInformes.SinUsos('otra', '', 1, LTotal)))), 'el ámbito se aplica');
end;

procedure TTestsHerramientas.SinUsosNoMezclaHomonimas;
var
  LRutina: TRutinaSinUsos;
  LTotal: Integer;
  LSinUsos: string;
begin
  // Dos rutinas sueltas «Repetida» en dos unidades; solo la de Dos tiene una llamada (desde Tres, que usa Dos).
  Escribir(TPath.Combine(FRaiz, 'a\uno.pas'), 'unit Uno;' + sLineBreak + 'interface' + sLineBreak +
    'procedure Repetida;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Repetida;' + sLineBreak +
    'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'a\dos.pas'), 'unit Dos;' + sLineBreak + 'interface' + sLineBreak +
    'procedure Repetida;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Repetida;' + sLineBreak +
    'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'a\tres.pas'), 'unit Tres;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'uses Dos;' + sLineBreak + 'procedure Llama;' + sLineBreak + 'begin' + sLineBreak +
    '  Repetida;' + sLineBreak + 'end;' + sLineBreak + 'end.');
  // «Solitaria» no se llama en su trabajo; la llamada a un nombre igual de otro trabajo no cuenta.
  Escribir(TPath.Combine(FRaiz, 'a\cuatro.pas'), 'unit Cuatro;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Solitaria;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
    'end.');
  Escribir(TPath.Combine(FRaiz, 'b\otro.pas'), 'unit Otro;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Usa;' + sLineBreak + 'begin' + sLineBreak + '  Solitaria;' + sLineBreak +
    'end;' + sLineBreak + 'end.');
  // Un override lo llama la clase base, fuera del índice: no es una rutina sin usos.
  Escribir(TPath.Combine(FRaiz, 'a\cinco.pas'), 'unit Cinco;' + sLineBreak + 'interface' + sLineBreak +
    'uses System.Classes;' + sLineBreak + 'type' + sLineBreak + '  THilo = class(TThread)' + sLineBreak +
    '    procedure Execute; override;' + sLineBreak + '    procedure Sobra;' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure THilo.Execute;' + sLineBreak + 'begin' + sLineBreak + 'end;' +
    sLineBreak + 'procedure THilo.Sobra;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Indexar(Crear('a', ['pas']));
  Indexar(Crear('b', ['pas']));

  LSinUsos := '';
  for LRutina in TInformes.SinUsos('a', '', 1, LTotal) do
    LSinUsos := LSinUsos + ExtractFileName(LRutina.Ruta) + ':' + LRutina.Nombre + ';';
  Assert.IsTrue(LSinUsos.Contains('uno.pas:Repetida;'), 'la de Uno no la llama nadie: ' + LSinUsos);
  Assert.IsFalse(LSinUsos.Contains('dos.pas:Repetida;'), 'la de Dos la llama Tres: ' + LSinUsos);
  Assert.IsTrue(LSinUsos.Contains('cuatro.pas:Solitaria;'), 'la llamada de otro trabajo no cuenta: ' + LSinUsos);
  Assert.IsFalse(LSinUsos.Contains('THilo.Execute;'), 'un override no es una rutina sin usos: ' + LSinUsos);
  Assert.IsTrue(LSinUsos.Contains('cinco.pas:THilo.Sobra;'), 'el otro método de la clase sí: ' + LSinUsos);
end;

procedure TTestsHerramientas.SinUsosDistingueMetodosHomonimosPorElTipo;
var
  LRutina: TRutinaSinUsos;
  LTotal: Integer;
  LSinUsos: string;
begin
  // TA.Leer y TB.Leer en dos unidades; Usa ve las dos, pero solo llama a la de TA (por una variable de tipo TA). TC hereda de TA
  // y redefine Leer: una llamada por TA puede ejecutarla, así que tampoco es una rutina sin usos. TD.Leer solo se llama por una
  // variable de un tipo que no es del trabajo (TStringList): no se sabe y cuenta, como antes.
  Escribir(TPath.Combine(TPath.Combine(FRaiz, 'h'), 'ua.pas'), 'unit UA;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TA = class' + sLineBreak + '    procedure Leer; virtual;' + sLineBreak + '  end;' + sLineBreak +
    '  TC = class(TA)' + sLineBreak + '    procedure Leer; override;' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure TA.Leer;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
    'procedure TC.Leer;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(TPath.Combine(TPath.Combine(FRaiz, 'h'), 'ub.pas'), 'unit UB;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TB = class' + sLineBreak + '    procedure Leer;' + sLineBreak + '  end;' + sLineBreak +
    '  TD = class' + sLineBreak + '    procedure Cargar;' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure TB.Leer;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
    'procedure TD.Cargar;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(TPath.Combine(TPath.Combine(FRaiz, 'h'), 'usa.pas'), 'unit Usa;' + sLineBreak + 'interface' + sLineBreak + 'implementation' +
    sLineBreak + 'uses UA, UB, System.Classes;' + sLineBreak + 'procedure Principal;' + sLineBreak + 'var' + sLineBreak +
    '  LA: TA;' + sLineBreak + '  LLista: TStringList;' + sLineBreak + 'begin' + sLineBreak + '  LA.Leer;' + sLineBreak +
    '  LLista.Cargar;' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Indexar(Crear('h', ['pas']));

  LSinUsos := '';
  for LRutina in TInformes.SinUsos('h', '', 1, LTotal) do
    LSinUsos := LSinUsos + LRutina.Nombre + ';';
  Assert.IsTrue(LSinUsos.Contains('TB.Leer;'), 'TB.Leer no la llama nadie: la llamada es por una variable de tipo TA: ' + LSinUsos);
  Assert.IsFalse(LSinUsos.Contains('TA.Leer;'), 'TA.Leer sí: ' + LSinUsos);
  Assert.IsFalse(LSinUsos.Contains('TC.Leer;'), 'TC.Leer redefine la de TA: una llamada por TA puede ejecutarla: ' + LSinUsos);
  Assert.IsFalse(LSinUsos.Contains('TD.Cargar;'), 'un tipo de fuera del trabajo no se sabe: cuenta como antes: ' + LSinUsos);
end;

procedure TTestsHerramientas.SinUsosCuentaLosManejadoresEnganchadosEnUnFormulario;
const
  Unidad = 'unit %0:s;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak + '  %1:s = class(TForm)' +
    sLineBreak + '    procedure Boton1Click(Sender: TObject);' + sLineBreak + '    procedure FormCreate(Sender: TObject);' +
    sLineBreak + '    procedure SinEnganchar(Sender: TObject);' + sLineBreak + '  end;' + sLineBreak + 'implementation' +
    sLineBreak + 'procedure %1:s.Boton1Click(Sender: TObject);' + sLineBreak + 'begin' + sLineBreak + '  Tag := 1;' +
    sLineBreak + 'end;' + sLineBreak + 'procedure %1:s.FormCreate(Sender: TObject);' + sLineBreak + 'begin' +
    sLineBreak + '  Tag := 2;' + sLineBreak + 'end;' + sLineBreak + 'procedure %1:s.SinEnganchar(Sender: TObject);' +
    sLineBreak + 'begin' + sLineBreak + '  Tag := 3;' + sLineBreak + 'end;' + sLineBreak + 'end.';
  Formulario = 'object %0:s: %1:s' + sLineBreak + '  OnCreate = FormCreate' + sLineBreak + '  object Boton1: TButton' +
    sLineBreak + '    Caption = ''Boton1''' + sLineBreak + '    OnClick = Boton1Click' + sLineBreak + '  end' + sLineBreak +
    'end';
var
  LRutina: TRutinaSinUsos;
  LTotal: Integer;
  LSinUsos: string;
begin
  // Un manejador enganchado solo en el .dfm (VCL) o en el .fmx (FireMonkey) se usa aunque ningún .pas lo nombre. El
  // analizador de formularios anota el enganche como «procedure» y como referencia en la misma línea: antes contaba como
  // una declaración más, anulaba la referencia y el manejador salía como rutina sin usos.
  Escribir(TPath.Combine(FRaiz, 'f\uvcl.pas'), Format(Unidad, ['UVcl', 'TFormVcl']));
  Escribir(TPath.Combine(FRaiz, 'f\uvcl.dfm'), Format(Formulario, ['FormVcl', 'TFormVcl']));
  Escribir(TPath.Combine(FRaiz, 'f\ufmx.pas'), Format(Unidad, ['UFmx', 'TFormFmx']));
  Escribir(TPath.Combine(FRaiz, 'f\ufmx.fmx'), Format(Formulario, ['FormFmx', 'TFormFmx']));
  Indexar(Crear('f', ['pas', 'dfm', 'fmx']));

  LSinUsos := '';
  for LRutina in TInformes.SinUsos('f', '', 1, LTotal) do
    LSinUsos := LSinUsos + LRutina.Nombre + ';';
  Assert.IsFalse(LSinUsos.Contains('TFormVcl.Boton1Click;'), 'enganchado en el .dfm: ' + LSinUsos);
  Assert.IsFalse(LSinUsos.Contains('TFormVcl.FormCreate;'), 'enganchado en el .dfm: ' + LSinUsos);
  Assert.IsFalse(LSinUsos.Contains('TFormFmx.Boton1Click;'), 'enganchado en el .fmx: ' + LSinUsos);
  Assert.IsFalse(LSinUsos.Contains('TFormFmx.FormCreate;'), 'enganchado en el .fmx: ' + LSinUsos);
  Assert.IsTrue(LSinUsos.Contains('TFormVcl.SinEnganchar;'), 'no lo engancha nadie: ' + LSinUsos);
  Assert.IsTrue(LSinUsos.Contains('TFormFmx.SinEnganchar;'), 'no lo engancha nadie: ' + LSinUsos);
end;

procedure TTestsHerramientas.RegistraLosArchivosIgnorados;
var
  LResumen: TArray<TResumenIgnorados>;
  LIgnorados: TArray<TArchivoIgnorado>;
  LTotal: Integer;
  LBytes: TBytes;
  I: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'a\peque.pas'), 'unit p;');
  Escribir(TPath.Combine(FRaiz, 'a\grande.pas'), 'unit grande; // ' + StringOfChar('x', 500));
  SetLength(LBytes, 50);
  for I := 0 to 49 do
    LBytes[I] := 0;
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'a'));
  TFile.WriteAllBytes(TPath.Combine(FRaiz, 'a\binario.pas'), LBytes);
  Indexar(Crear('a', ['pas'], 200));

  LResumen := TInformes.ResumenDeIgnorados('');
  Assert.AreEqual(2, Integer(Length(LResumen)), 'un motivo por grupo');
  LIgnorados := TInformes.Ignorados('', 'demasiado_grande', 1, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.IsTrue(LIgnorados[0].Ruta.EndsWith('grande.pas'));
  Assert.IsTrue(LIgnorados[0].Detalle.Contains('bytes'));
  TInformes.Ignorados('', 'binario', 1, LTotal);
  Assert.AreEqual(1, LTotal);

  // Reindexar sin los archivos ignorados deja la lista como estaba, sin duplicados.
  Indexar(TRepositorioTrabajos.Listar(FConexion)[0].Id);
  TInformes.Ignorados('', '', 1, LTotal);
  Assert.AreEqual(2, LTotal, 'la lista es la de la última ejecución');
end;

procedure TTestsHerramientas.RegistraLosCambiosDeLaUltimaIndexacion;
var
  LId, LTotal: Integer;
  LResumen: TArray<TResumenCambios>;
  LItem: TResumenCambios;
  LCambios: TArray<TCambio>;
  LTipos: string;
begin
  Escribir(TPath.Combine(FRaiz, 'a\uno.pas'), 'unit uno; interface implementation end.');
  Escribir(TPath.Combine(FRaiz, 'a\dos.pas'), 'unit dos; interface implementation end.');
  LId := Crear('a', ['pas']);
  Indexar(LId);
  TInformes.Cambios('', 'nuevo', 1, LTotal);
  Assert.AreEqual(2, LTotal, 'la primera indexación: dos archivos nuevos');

  TFile.WriteAllText(TPath.Combine(FRaiz, 'a\uno.pas'), 'unit uno; interface implementation procedure Mas; begin end; end.',
    TEncoding.UTF8);
  TFile.Delete(TPath.Combine(FRaiz, 'a\dos.pas'));
  Escribir(TPath.Combine(FRaiz, 'a\tres.pas'), 'unit tres; interface implementation end.');
  Indexar(LId);

  LResumen := TInformes.ResumenDeCambios('');
  LTipos := '';
  for LItem in LResumen do
    LTipos := LTipos + LItem.Tipo + '=' + IntToStr(LItem.Cantidad) + ';';
  Assert.AreEqual('eliminado=1;modificado=1;nuevo=1;', LTipos, 'solo los cambios de la última ejecución');
  LCambios := TInformes.Cambios('', 'eliminado', 1, LTotal);
  Assert.IsTrue(LCambios[0].Ruta.EndsWith('dos.pas'));
  Assert.AreEqual(0, LCambios[0].ArchivoId, 'un archivo eliminado ya no tiene enlace');
  LCambios := TInformes.Cambios('', 'modificado', 1, LTotal);
  Assert.IsTrue(LCambios[0].ArchivoId > 0);
end;

procedure TTestsHerramientas.ResuelveLosMiembrosDeUnProyectoYLasHuerfanas;
var
  LProyectos: TArray<TArchivoProyecto>;
  LMiembros: TArray<TMiembroResuelto>;
  LHuerfanas: TArray<TUnidadHuerfana>;
  LProyecto: TArchivoProyecto;
  LHuerfana: TUnidadHuerfana;
  LNombres: string;
begin
  Escribir(TPath.Combine(FRaiz, 'a\src\u1.pas'), 'unit U1; interface implementation end.');
  Escribir(TPath.Combine(FRaiz, 'a\src\u2.pas'), 'unit U2; interface implementation end.');
  Escribir(TPath.Combine(FRaiz, 'a\src\u3.pas'), 'unit U3; interface implementation end.');
  Escribir(TPath.Combine(FRaiz, 'a\app.dpr'), 'program App;' + sLineBreak + 'uses U1 in ''src\u1.pas'', U3 in ''src\u3.pas'';' +
    sLineBreak + 'begin end.');
  Escribir(TPath.Combine(FRaiz, 'a\app.dproj'), '<Project><ItemGroup><DCCReference Include="src\u1.pas"/>' +
    '<DCCReference Include="src\noexiste.pas"/></ItemGroup></Project>');
  Indexar(Crear('a', ['pas', 'dpr', 'dproj']));

  Assert.IsTrue(TInformes.HayProyectos);
  LProyectos := TInformes.Proyectos('', '');
  Assert.AreEqual(2, Integer(Length(LProyectos)), 'el .dpr y el .dproj');
  for LProyecto in LProyectos do
    if LProyecto.Nombre = 'app.dproj' then
    begin
      LMiembros := TInformes.Miembros(LProyecto.ArchivoId);
      Assert.AreEqual(2, Integer(Length(LMiembros)));
      Assert.AreEqual('src\noexiste.pas', LMiembros[0].Ruta);
      Assert.AreEqual(0, LMiembros[0].ArchivoId, 'la unidad no está en el índice');
      Assert.IsTrue(LMiembros[1].ArchivoId > 0, 'u1.pas sí');
    end;

  LHuerfanas := TInformes.Huerfanas('', '');
  LNombres := '';
  for LHuerfana in LHuerfanas do
    LNombres := LNombres + ExtractFileName(LHuerfana.Ruta) + ';';
  Assert.AreEqual('u2.pas;', LNombres, 'u1 y u3 están en un proyecto; u2 no está en ninguno ni la usa nadie');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsSeguridadYEditor);
  TDUnitX.RegisterTestFixture(TTestsHerramientas);

end.
