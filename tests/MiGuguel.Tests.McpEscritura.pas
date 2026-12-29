// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.McpEscritura;

// Pruebas, a traves del servidor (tools/call), de herramientas MCP que escriben o mueven cosas (notas, decisiones,
// conocimiento, archivado, BOM, tareas) y de las que miran el impacto de un archivo. Trabajan sobre una base y unas
// carpetas temporales. Los textos de respuesta salen escapados en JSON: las comprobaciones usan fragmentos ASCII.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsMcpEscritura = class
  strict private
    FCarpeta: string;
    FRaizA: string;
    FRaizB: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    function Llamar(const AHerramienta, AArgumentos: string): string;
    function RutaA(const ANombre: string): string;
    procedure IndexarTrabajo(const ANombre, ARaiz: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure AntesDeCambiarUnaUnidadConPuntosDiceQuienLaUsa;
    [Test] procedure AntesDeCambiarUnaUnidadNoIndexadaLoAvisa;
    [Test] procedure AntesDeCambiarCuentaLasPruebasPorSuCarpeta;

    [Test] procedure AnotarYNotasDeCodigoDevuelveLaNota;
    [Test] procedure NotasDeCodigoSoloDevuelveLasDelTrabajo;
    [Test] procedure AnotarSinTextoEsError;
    [Test] procedure AnotarUnaRutaFueraDelIndiceEsError;

    [Test] procedure RegistrarDecisionYDecisionesDeLaDevuelve;
    [Test] procedure RegistrarDecisionDeUnArchivoNoIndexadoEsError;


    [Test] procedure CompactarBaseSinConfirmarSoloInforma;
    [Test] procedure ReanalizarCodigoRespondeSinErrorInterno;

    [Test] procedure ArchivarSinConfirmarNoMueveNada;
    [Test] procedure ArchivarYDesarchivarLaUltimaDevuelveElArchivo;

    [Test] procedure BomCorregirSinConfirmarNoEscribeYConConfirmarPoneElBom;

    [Test] procedure LasTareasInexistentesSeRechazanComoError;
    [Test] procedure TuguguelCompilarSinConfirmarSoloEsVistaPrevia;
    [Test] procedure UnIdDeTareaEnTextoNoSeConvierteEnOtraTarea;
    [Test] procedure EjecutarScriptSinPermisoDelTrabajoSeNiega;
    [Test] procedure ControlarTrabajoRechazaLoQueNoEntiende;
    [Test] procedure ControlarTrabajoCancelarSinConfirmarSoloAvisa;
    [Test] procedure ControlarTrabajoSinIndexadorLoDice;

    [Test] procedure CopiasEntreProyectosAgrupaPorParDeArchivos;
    [Test] procedure PuertaDeCommitPideRegistrarLaDecisionDeHoy;
    [Test] procedure PuertaDeCommitMiraLoQueGitTieneSinCommit;
    [Test] procedure CambiosJuntosIgnoraLasIndexacionesMasivas;
    [Test] procedure TraspasoMuestraLosCambiosPendientesDelTrabajo;
    [Test] procedure AridadDetectaUnaRutinaDeLaInterfaceLlamadaConMenosArgumentos;

    [Test] procedure HallazgosSinAnalizarExplicaQueHacer;
    [Test] procedure AnalizarHallazgosEstaticoLlenaElIndiceYMarcarLoTria;
    [Test] procedure MarcarHallazgoRechazaUnEstadoOUnIdInvalido;
    [Test] procedure AnalizarHallazgosConModeloExigeLaSemantica;
    [Test] procedure AnalizarHallazgosRechazaUnModoDesconocido;
    [Test] procedure LimpiarHistorialSinConfirmarSoloCuenta;
    [Test] procedure EstadoIndiceConEsperarSinIndexadorNoSeQuedaEsperando;
    [Test] procedure EstadoIndiceConUnTrabajoInexistenteEsError;
    [Test] procedure UnClienteConModulosRestringidosSoloVeEsosGrupos;
    [Test] procedure LaListaSeReparteEnPaginasSinPerderNiRepetirHerramientas;
    [Test] procedure UnClienteNoPuedeLlamarAUnaHerramientaFueraDeSusModulos;
  end;

function TodoElListado(const AModulos: string): string;

implementation

uses
  System.IOUtils,
  System.JSON,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.TareasGugu,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Nucleo.Comprobaciones,
  MiGuguel.Nucleo.Git,
  MiGuguel.Web.Mcp;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Nl = sLineBreak;
  FuenteBase =
    'unit Mi.Base;' + Nl + 'interface' + Nl + 'procedure Hola;' + Nl + 'implementation' + Nl + 'procedure Hola;' + Nl +
    'begin' + Nl + 'end;' + Nl + 'end.';
  // Usa a Mi.Base: el nombre de la unidad lleva puntos y no es un identificador.
  FuenteUso =
    'unit Mi.Uso;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'uses Mi.Base;' + Nl + 'procedure Usa;' + Nl +
    'begin' + Nl + '  Hola;' + Nl + 'end;' + Nl + 'end.';
  FuenteSuelta = 'unit Suelta;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'end.';
  // Una rutina de mas de ocho lineas, igual en los dos trabajos: la detecta copias_entre_proyectos.
  FuenteCopia =
    'unit Copia;' + Nl + 'interface' + Nl + 'procedure Repetida;' + Nl + 'implementation' + Nl + 'procedure Repetida;' + Nl +
    'var' + Nl + '  A: Integer;' + Nl + 'begin' + Nl + '  A := 1;' + Nl + '  A := A + 1;' + Nl + '  A := A + 2;' + Nl +
    '  A := A + 3;' + Nl + '  A := A + 4;' + Nl + '  A := A + 5;' + Nl + 'end;' + Nl + 'end.';
  // Una rutina declarada en la interface y definida en la implementation, y una llamada con un argumento de menos.
  FuenteAridad1 =
    'unit Aridad1;' + Nl + 'interface' + Nl + 'function Suma(A, B: Integer): Integer;' + Nl + 'implementation' + Nl +
    'function Suma(A, B: Integer): Integer;' + Nl + 'begin' + Nl + '  Result := A + B;' + Nl + 'end;' + Nl + 'end.';
  FuenteAridad2 =
    'unit Aridad2;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'uses Aridad1;' + Nl + 'procedure Usa;' + Nl +
    'var X: Integer; Otro: TObject;' + Nl + 'begin' + Nl + '  X := Suma(1);' + Nl + '  X := Otro.Suma(1, 2, 3);' + Nl +
    '  Writeln(''Suma ('' + IntToStr(X) + '')'');' + Nl + 'end;' + Nl + 'end.';
  FuenteB = 'unit B;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'end.';
  // Una e con acento: el archivo se escribe en UTF-8 sin BOM para que bom_corregir tenga algo que corregir.
  FuenteAcento = 'unit Acento;' + Nl + 'interface' + Nl + '// ' + #$E9 + 'xito' + Nl + 'implementation' + Nl + 'end.';

function Json(const ATexto: string): string;
begin
  Result := ATexto.Replace('\', '\\').Replace('"', '\"');
end;

procedure TTestsMcpEscritura.IndexarTrabajo(const ANombre, ARaiz: string);
var
  LId: Integer;
  LMotor: TMotorIndexador;
begin
  LId := TRepositorioTrabajos.Crear(FConexion, ANombre, ARaiz, ['pas'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsMcpEscritura.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-mcpescritura-' + TGUID.NewGuid.ToString);
  FRaizA := TPath.Combine(FCarpeta, 'raices\a');
  FRaizB := TPath.Combine(FCarpeta, 'raices\b');
  TDirectory.CreateDirectory(FRaizA);
  TDirectory.CreateDirectory(FRaizB);
  TFile.WriteAllText(RutaA('Mi.Base.pas'), FuenteBase, TEncoding.UTF8);
  TFile.WriteAllText(RutaA('Mi.Uso.pas'), FuenteUso, TEncoding.UTF8);
  TFile.WriteAllText(RutaA('Suelta.pas'), FuenteSuelta, TEncoding.UTF8);
  TFile.WriteAllBytes(RutaA('Acento.pas'), TEncoding.ANSI.GetBytes(FuenteAcento));
  TFile.WriteAllText(RutaA('Aridad1.pas'), FuenteAridad1, TEncoding.UTF8);
  TFile.WriteAllText(RutaA('Aridad2.pas'), FuenteAridad2, TEncoding.UTF8);
  TFile.WriteAllText(RutaA('Copia.pas'), FuenteCopia, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FRaizB, 'Copia.pas'), FuenteCopia, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FRaizB, 'B.pas'), FuenteB, TEncoding.UTF8);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  IndexarTrabajo('a', FRaizA);
  IndexarTrabajo('b', FRaizB);
end;

procedure TTestsMcpEscritura.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsMcpEscritura.RutaA(const ANombre: string): string;
begin
  Result := TPath.Combine(FRaizA, ANombre);
end;

function TTestsMcpEscritura.Llamar(const AHerramienta, AArgumentos: string): string;
var
  LEstado: Integer;
begin
  Result := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"' + AHerramienta +
    '","arguments":' + AArgumentos + '}}', LEstado);
  Assert.AreEqual(200, LEstado, AHerramienta + ': ' + Result);
  Assert.IsFalse(Result.Contains('Error interno'), AHerramienta + ': ' + Result);
end;

{ Impacto de un archivo }

procedure TTestsMcpEscritura.AntesDeCambiarUnaUnidadConPuntosDiceQuienLaUsa;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('antes_de_cambiar', '{"path":"' + Json(RutaA('Mi.Base.pas')) + '"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('Mi.Uso'), 'la usa Mi.Uso: ' + LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('desconocido'), 'el riesgo no es desconocido: ' + LRespuesta);
end;

procedure TTestsMcpEscritura.AntesDeCambiarUnaUnidadNoIndexadaLoAvisa;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('antes_de_cambiar', '{"path":"' + Json(RutaA('NoExiste.pas')) + '"}');
  Assert.IsTrue(LRespuesta.Contains('desconocido'), LRespuesta);
end;

procedure TTestsMcpEscritura.AntesDeCambiarCuentaLasPruebasPorSuCarpeta;
var
  LRaiz, LRespuesta: string;
begin
  // PruebaCaja no lleva «Tests» en el nombre: es una prueba por estar en tests\.
  LRaiz := TPath.Combine(FCarpeta, 'raices\c');
  TDirectory.CreateDirectory(TPath.Combine(LRaiz, 'tests'));
  TFile.WriteAllText(TPath.Combine(LRaiz, 'Caja.pas'), 'unit Caja;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'end.',
    TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(LRaiz, 'tests\PruebaCaja.pas'), 'unit PruebaCaja;' + Nl + 'interface' + Nl + 'uses Caja;' + Nl +
    'implementation' + Nl + 'end.', TEncoding.UTF8);
  IndexarTrabajo('c', LRaiz);
  LRespuesta := Llamar('antes_de_cambiar', '{"path":"' + Json(TPath.Combine(LRaiz, 'Caja.pas')) + '"}');
  Assert.IsTrue(LRespuesta.Contains('0 archivos; en tests: 1'), LRespuesta);
end;

{ Notas }

procedure TTestsMcpEscritura.AnotarYNotasDeCodigoDevuelveLaNota;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('anotar', '{"root":"a","ruta":"Suelta.pas","texto":"revisar esto"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  LRespuesta := Llamar('notas_de_codigo', '{"root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('revisar esto'), LRespuesta);
  LRespuesta := Llamar('notas_de_codigo', '{"root":"a","ruta":"Suelta.pas"}');
  Assert.IsTrue(LRespuesta.Contains('revisar esto'), LRespuesta);
end;

procedure TTestsMcpEscritura.NotasDeCodigoSoloDevuelveLasDelTrabajo;
var
  LRespuesta: string;
begin
  Llamar('anotar', '{"root":"a","ruta":"Suelta.pas","texto":"nota de a"}');
  Llamar('anotar', '{"root":"b","ruta":"B.pas","texto":"nota de b"}');
  LRespuesta := Llamar('notas_de_codigo', '{"root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('nota de a'), LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('nota de b'), 'no mezcla las notas de otro trabajo: ' + LRespuesta);
  LRespuesta := Llamar('notas_de_codigo', '{"root":"b"}');
  Assert.IsTrue(LRespuesta.Contains('nota de b'), LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('nota de a'), LRespuesta);
end;

procedure TTestsMcpEscritura.AnotarSinTextoEsError;
begin
  Assert.IsTrue(Llamar('anotar', '{"root":"a","ruta":"Suelta.pas","texto":""}').Contains('"isError":true'));
end;

procedure TTestsMcpEscritura.AnotarUnaRutaFueraDelIndiceEsError;
begin
  Assert.IsTrue(Llamar('anotar', '{"root":"a","ruta":"nada.pas","texto":"x"}').Contains('"isError":true'));
end;

{ Decisiones }

procedure TTestsMcpEscritura.RegistrarDecisionYDecisionesDeLaDevuelve;
var
  LRespuesta, LRuta: string;
begin
  LRuta := Json(RutaA('Suelta.pas'));
  LRespuesta := Llamar('registrar_decision', '{"path":"' + LRuta + '","text":"se deja asi por compatibilidad"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  LRespuesta := Llamar('decisiones_de', '{"path":"' + LRuta + '"}');
  Assert.IsTrue(LRespuesta.Contains('se deja asi por compatibilidad'), LRespuesta);
  // Y antes_de_cambiar la muestra.
  LRespuesta := Llamar('antes_de_cambiar', '{"path":"' + LRuta + '"}');
  Assert.IsTrue(LRespuesta.Contains('se deja asi por compatibilidad'), LRespuesta);
end;

procedure TTestsMcpEscritura.RegistrarDecisionDeUnArchivoNoIndexadoEsError;
begin
  Assert.IsTrue(Llamar('registrar_decision', '{"path":"' + Json(RutaA('NoExiste.pas')) + '","text":"x"}')
    .Contains('"isError":true'));
end;

{ Conocimiento }

{ Mantenimiento }

procedure TTestsMcpEscritura.CompactarBaseSinConfirmarSoloInforma;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('compactar_base', '{}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
end;

procedure TTestsMcpEscritura.ReanalizarCodigoRespondeSinErrorInterno;
begin
  // Sin gestor de indexacion (aqui no hay servidor) debe decirlo, no fallar.
  Llamar('reanalizar_codigo', '{"root":"a"}');
  Assert.IsTrue(Llamar('reanalizar_codigo', '{"root":"noexiste"}').Contains('"isError":true'));
end;

{ Archivado }

procedure TTestsMcpEscritura.ArchivarSinConfirmarNoMueveNada;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('archivar_archivos', '{"root":"a","archivos":"' + Json(RutaA('Suelta.pas')) + '"}');
  Assert.IsTrue(TFile.Exists(RutaA('Suelta.pas')), 'sin confirmar no se mueve: ' + LRespuesta);
  Assert.IsFalse(TDirectory.Exists(TPath.Combine(FRaizA, '_Archivados')), 'ni se crea la carpeta de archivados');
end;

procedure TTestsMcpEscritura.ArchivarYDesarchivarLaUltimaDevuelveElArchivo;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('archivar_archivos', '{"root":"a","archivos":"' + Json(RutaA('Suelta.pas')) + '","confirmar":"1"}');
  Assert.IsFalse(TFile.Exists(RutaA('Suelta.pas')), 'se movio a _Archivados: ' + LRespuesta);
  Assert.IsTrue(TFile.Exists(TPath.Combine(FRaizA, '_Archivados\Suelta.pas')), LRespuesta);
  LRespuesta := Llamar('desarchivar_archivos', '{"root":"a","ultima":"true","confirmar":"1"}');
  Assert.IsTrue(TFile.Exists(RutaA('Suelta.pas')), 'vuelve a su sitio: ' + LRespuesta);
end;

{ BOM }

procedure TTestsMcpEscritura.BomCorregirSinConfirmarNoEscribeYConConfirmarPoneElBom;
var
  LAntes, LDespues: TBytes;
  LArgumentos, LCopias, LCarpeta: string;
  LPrevias: TArray<string>;
begin
  // bom_corregir deja una copia del original junto al ejecutable de pruebas: se borra la que cree esta prueba.
  LCopias := TPath.Combine(ExtractFilePath(ParamStr(0)), 'datos\copias-bom');
  if TDirectory.Exists(LCopias) then
    LPrevias := TDirectory.GetDirectories(LCopias);
  LArgumentos := '"root":"a","archivos":"' + Json(RutaA('Acento.pas')) + '"';
  LAntes := TFile.ReadAllBytes(RutaA('Acento.pas'));
  Llamar('bom_corregir', '{' + LArgumentos + '}');
  LDespues := TFile.ReadAllBytes(RutaA('Acento.pas'));
  Assert.IsTrue((Length(LDespues) = Length(LAntes)) and CompareMem(@LDespues[0], @LAntes[0], Length(LAntes)),
    'la vista previa no escribe');
  Llamar('bom_corregir', '{' + LArgumentos + ',"confirmar":"1"}');
  LDespues := TFile.ReadAllBytes(RutaA('Acento.pas'));
  Assert.IsTrue((Length(LDespues) > 3) and (LDespues[0] = $EF) and (LDespues[1] = $BB) and (LDespues[2] = $BF),
    'empieza por el BOM UTF-8');
  if TDirectory.Exists(LCopias) then
    for LCarpeta in TDirectory.GetDirectories(LCopias) do
      if not MatchStr(LCarpeta, LPrevias) then
        TDirectory.Delete(LCarpeta, True);
end;

{ Tareas de las parejas }

procedure TTestsMcpEscritura.ControlarTrabajoRechazaLoQueNoEntiende;
begin
  Assert.IsTrue(Llamar('controlar_trabajo', '{"accion":"borrar","root":"a"}').Contains('"isError":true'), 'accion desconocida');
  Assert.IsTrue(Llamar('controlar_trabajo', '{"accion":"pausar"}').Contains('"isError":true'), 'sin trabajo');
  Assert.IsTrue(Llamar('controlar_trabajo', '{"accion":"pausar","root":"inventado"}').Contains('"isError":true'),
    'trabajo inexistente');
end;

procedure TTestsMcpEscritura.ControlarTrabajoCancelarSinConfirmarSoloAvisa;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('controlar_trabajo', '{"accion":"cancelar","root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('confirmar=1'), LRespuesta);
  LRespuesta := Llamar('controlar_trabajo', '{"accion":"parar_vaciado","root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('confirmar=1'), 'parar un vaciado tambien lo pide: ' + LRespuesta);
end;

procedure TTestsMcpEscritura.ControlarTrabajoSinIndexadorLoDice;
var
  LRespuesta: string;
begin
  // Aqui no hay gestor de trabajos (no se arranco la aplicacion): pausar lo dice en vez de fallar.
  LRespuesta := Llamar('controlar_trabajo', '{"accion":"pausar","root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('indexador'), LRespuesta);
  Assert.IsTrue(Llamar('controlar_trabajo', '{"accion":"pausar_todos"}').Contains('indexador'), 'tambien sin trabajo');
end;

procedure TTestsMcpEscritura.EjecutarScriptSinPermisoDelTrabajoSeNiega;
var
  LRespuesta: string;
begin
  // Sin ComprobacionTrabajos (aqui no hay configuracion), ni siquiera lista los scripts ni lanza nada.
  LRespuesta := Llamar('ejecutar_script', '{"root":"a","script":"generar_libro","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('ComprobacionTrabajos'), LRespuesta);
  Assert.IsFalse(TComprobaciones.HayEnMarcha, 'no se lanzo nada');
end;

procedure TTestsMcpEscritura.LasTareasInexistentesSeRechazanComoError;
var
  LHerramienta: string;
begin
  for LHerramienta in ['tarea_aprobar', 'tarea_rechazar', 'tarea_cancelar'] do
    Assert.IsTrue(Llamar(LHerramienta, '{"id":999999,"confirmar":1}').Contains('"isError":true'), LHerramienta);
end;

procedure TTestsMcpEscritura.TuguguelCompilarSinConfirmarSoloEsVistaPrevia;
var
  LRaiz, LRespuesta: string;
begin
  // TuGuguel necesita un trabajo «miguguel» con su MiGuguel.dpr: uno mínimo.
  LRaiz := TPath.Combine(FCarpeta, 'raices\miguguel');
  TDirectory.CreateDirectory(LRaiz);
  TFile.WriteAllText(TPath.Combine(LRaiz, 'MiGuguel.dpr'), 'program MiGuguel;' + Nl + 'begin' + Nl + 'end.', TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(LRaiz, 'Minima.pas'), 'unit Minima;' + Nl + 'interface' + Nl + 'implementation' + Nl +
    'end.', TEncoding.UTF8);
  IndexarTrabajo('miguguel', LRaiz);
  // Lanza dcc64: sin confirmar=1 solo dice qué haría (antes compilaba sin preguntar, deuda de R19).
  LRespuesta := Llamar('tuguguel_compilar', '{"nombre":"no_existe_prueba"}');
  Assert.IsTrue(LRespuesta.Contains('Vista previa'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  LRespuesta := Llamar('tuguguel_compilar', '{"nombre":"no_existe_prueba","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), 'con confirmar intenta compilar, y el proyecto no existe: ' + LRespuesta);
end;

procedure TTestsMcpEscritura.UnIdDeTareaEnTextoNoSeConvierteEnOtraTarea;
var
  LId: Integer;
  LTarea: TTareaGugu;
  LRespuesta: string;
begin
  LId := TTareasGugu.Crear('pareja-prueba', 'docker-version', 'repo');
  // Un id que no existe, en texto: antes se leía como 0, subía al mínimo 1 y rechazaba la primera tarea que hubiera.
  LRespuesta := Llamar('tarea_rechazar', '{"id":"' + IntToStr(LId + 1000) + '"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(TTareasGugu.Obtener(LId, LTarea));
  Assert.AreEqual(TTareasGugu.EstadoPendiente, LTarea.Estado, 'la otra tarea sigue pendiente');
  // Un id que no es un número es un id que falta, no la tarea 1.
  LRespuesta := Llamar('tarea_rechazar', '{"id":"abc"}');
  Assert.IsTrue(LRespuesta.Contains('Falta el argumento'), LRespuesta);
  LRespuesta := Llamar('tarea_estado_pareja', '{"name":"pareja-prueba","id":"abc"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  // El id bueno, en texto, sí vale.
  LRespuesta := Llamar('tarea_rechazar', '{"id":"' + IntToStr(LId) + '"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(TTareasGugu.Obtener(LId, LTarea));
  Assert.AreEqual(TTareasGugu.EstadoRechazada, LTarea.Estado);
end;

procedure TTestsMcpEscritura.CopiasEntreProyectosAgrupaPorParDeArchivos;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('copias_entre_proyectos', '{}');
  Assert.IsTrue(LRespuesta.Contains('Repetida'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('1 rutina igual'), 'una sola rutina compartida: ' + LRespuesta);
  LRespuesta := Llamar('copias_entre_proyectos', '{"limit":1}');
  Assert.IsTrue(LRespuesta.Contains('Copia.pas'), LRespuesta);
end;

procedure TTestsMcpEscritura.PuertaDeCommitPideRegistrarLaDecisionDeHoy;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('puerta_de_commit', '{"root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('registrar_decision'), 'sin decision de hoy la sugiere: ' + LRespuesta);
  Llamar('registrar_decision', '{"path":"' + Json(RutaA('Suelta.pas')) + '","text":"decision de hoy"}');
  LRespuesta := Llamar('puerta_de_commit', '{"root":"a"}');
  Assert.IsFalse(LRespuesta.Contains('registrar_decision'), 'con decision de hoy ya no: ' + LRespuesta);
end;

procedure TTestsMcpEscritura.PuertaDeCommitMiraLoQueGitTieneSinCommit;
var
  LRaiz, LRespuesta: string;
begin
  if not TGit.Disponible then
    Assert.Pass('git no está instalado');
  // Un archivo confirmado, cambiado después y ya reindexado: el índice está al día, pero el cambio no tiene commit.
  // Antes la puerta solo miraba lo cambiado desde la última indexación y daba PASA sin revisar nada.
  LRaiz := TPath.Combine(FCarpeta, 'raices\g');
  TDirectory.CreateDirectory(LRaiz);
  TFile.WriteAllText(TPath.Combine(LRaiz, 'Gitado.pas'), 'unit Gitado;' + Nl + 'interface' + Nl + 'implementation' + Nl +
    'end.', TEncoding.UTF8);
  Assert.IsTrue(TGit.Ejecutar(LRaiz, ['init', '-q']).Correcto, 'git init');
  Assert.IsTrue(TGit.Ejecutar(LRaiz, ['add', '-A']).Correcto, 'git add');
  Assert.IsTrue(TGit.Ejecutar(LRaiz, ['-c', 'user.name=prueba', '-c', 'user.email=prueba@local', 'commit', '-q', '-m',
    'base']).Correcto, 'git commit');
  TFile.WriteAllText(TPath.Combine(LRaiz, 'Gitado.pas'), 'unit Gitado;' + Nl + 'interface' + Nl + 'procedure Nueva;' + Nl +
    'implementation' + Nl + 'procedure Nueva;' + Nl + 'begin' + Nl + 'end;' + Nl + 'end.', TEncoding.UTF8);
  IndexarTrabajo('g', LRaiz);
  LRespuesta := Llamar('puerta_de_commit', '{"root":"g"}');
  Assert.IsTrue(LRespuesta.Contains('sin commit seg'), 'dice lo que git tiene sin commit: ' + LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('git: 1'), 'un archivo: ' + LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('Hallazgos en los 1 archivo(s) revisados'), 'y lo revisa: ' + LRespuesta);
  // Sin git en la raíz, lo dice y se queda con el índice.
  LRespuesta := Llamar('puerta_de_commit', '{"root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('Sin repositorio git'), LRespuesta);
end;

procedure TTestsMcpEscritura.CambiosJuntosIgnoraLasIndexacionesMasivas;
begin
  // Sin historial de cambios, responde sin error (la consulta con la subconsulta nueva es valida).
  Assert.IsTrue(Llamar('cambios_juntos', '{"root":"a"}').Contains('"isError":false'));
end;

procedure TTestsMcpEscritura.TraspasoMuestraLosCambiosPendientesDelTrabajo;
var
  LRespuesta: string;
begin
  // Antes pasaba la ruta de la raiz donde se esperaba el nombre del trabajo, y el apartado decia que no habia trabajo.
  LRespuesta := Llamar('traspaso', '{"root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('Cambios en disco'), LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('No hay un trabajo'), LRespuesta);
end;

procedure TTestsMcpEscritura.AridadDetectaUnaRutinaDeLaInterfaceLlamadaConMenosArgumentos;
var
  LRespuesta: string;
begin
  // Suma sale dos veces en el indice (interface e implementation): antes se descartaba por "no ser unica".
  LRespuesta := Llamar('aridad_llamadas', '{"root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('suma: espera 2, recibe 1'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('Aridad2.pas'), LRespuesta);
  // La llamada calificada (Otro.Suma) puede ser de otra clase: no se cuenta.
  Assert.IsFalse(LRespuesta.Contains('recibe 3'), LRespuesta);
  // Y un texto como 'Suma (' tampoco es una llamada: solo sale la de verdad.
  Assert.AreEqual(2, Integer(Length(LRespuesta.Split(['suma: espera']))), LRespuesta);
end;

procedure TTestsMcpEscritura.HallazgosSinAnalizarExplicaQueHacer;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('hallazgos', '{"root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('analizar_hallazgos'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
end;

procedure TTestsMcpEscritura.AnalizarHallazgosEstaticoLlenaElIndiceYMarcarLoTria;
var
  LRespuesta: string;
  LId: string;
begin
  LRespuesta := Llamar('analizar_hallazgos', '{"root":"a","modo":"estatico"}');
  Assert.IsTrue(LRespuesta.Contains('unidades revisadas'), LRespuesta);
  LRespuesta := Llamar('hallazgos', '{"root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('Aridad2'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('cita:'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('pistas'), 'se presenta como pistas, no como veredicto');
  LRespuesta := Llamar('hallazgos', '{"root":"a","resumen":"1"}');
  Assert.IsTrue(LRespuesta.Contains('Aridad2:'), LRespuesta);
  // Marcar uno como falso positivo lo saca de la lista por defecto.
  LId := TRegEx.Match(Llamar('hallazgos', '{"root":"a","unidad":"Aridad2"}'), '#(\d+) ').Groups[1].Value;
  Assert.IsTrue(LId <> '', 'hay un id');
  LRespuesta := Llamar('marcar_hallazgo', '{"id":"' + LId + '","estado":"falso_positivo","nota":"prueba"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  LRespuesta := Llamar('hallazgos', '{"root":"a","unidad":"Aridad2"}');
  Assert.IsFalse(LRespuesta.Contains('#' + LId + ' '), 'ya no sale entre los pendientes');
  LRespuesta := Llamar('hallazgos', '{"root":"a","unidad":"Aridad2","estado":"falso_positivo"}');
  Assert.IsTrue(LRespuesta.Contains('#' + LId + ' '), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('nota: prueba'), LRespuesta);
end;

procedure TTestsMcpEscritura.MarcarHallazgoRechazaUnEstadoOUnIdInvalido;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('marcar_hallazgo', '{"id":"1","estado":"inventado"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  LRespuesta := Llamar('marcar_hallazgo', '{"id":"999999","estado":"confirmado"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  LRespuesta := Llamar('marcar_hallazgo', '{"estado":"confirmado"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  LRespuesta := Llamar('hallazgos', '{"root":"a","estado":"inventado"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
end;

procedure TTestsMcpEscritura.AnalizarHallazgosConModeloExigeLaSemantica;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('analizar_hallazgos', '{"root":"a","modo":"ia","confirmar":"1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('SemanticaActiva'), LRespuesta);
  Assert.IsTrue(Llamar('analizar_hallazgos', '{"modo":"estado"}').Contains('"isError":false'));
  Assert.IsTrue(Llamar('analizar_hallazgos', '{"modo":"parar"}').Contains('"isError":false'));
end;

procedure TTestsMcpEscritura.AnalizarHallazgosRechazaUnModoDesconocido;
begin
  Assert.IsTrue(Llamar('analizar_hallazgos', '{"root":"a","modo":"magia"}').Contains('"isError":true'));
end;

procedure TTestsMcpEscritura.LimpiarHistorialSinConfirmarSoloCuenta;
begin
  // Antes, un confirmar ausente se leia como 1 y borraba de verdad.
  Assert.IsTrue(Llamar('limpiar_historial_resumenes', '{"root":"a"}').Contains('no se borra nada'));
  Assert.IsTrue(Llamar('limpiar_historial_resumenes', '{"root":"a","confirmar":0}').Contains('no se borra nada'));
end;

procedure TTestsMcpEscritura.EstadoIndiceConEsperarSinIndexadorNoSeQuedaEsperando;
var
  LRespuesta: string;
begin
  // Sin gestor de trabajos (como en las pruebas) no hay nada que esperar: responde al momento.
  LRespuesta := Llamar('estado_indice', '{"esperar":"20"}');
  Assert.IsTrue(LRespuesta.Contains('La indexaci'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
end;

procedure TTestsMcpEscritura.EstadoIndiceConUnTrabajoInexistenteEsError;
begin
  Assert.IsTrue(Llamar('estado_indice', '{"root":"no-existe","esperar":"5"}').Contains('"isError":true'));
end;

/// <summary>Todas las respuestas de tools/list del cliente, siguiendo nextCursor hasta la última página.</summary>
function TodoElListado(const AModulos: string): string;
var
  LEstado, LVueltas: Integer;
  LCursor, LRespuesta: string;
  LObjeto: TJSONValue;
  LResultado: TJSONObject;
begin
  Result := '';
  LCursor := '';
  LVueltas := 0;
  repeat
    Inc(LVueltas);
    if LCursor = '' then
      LRespuesta := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/list"}', AModulos, LEstado)
    else
      LRespuesta := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"cursor":"' + LCursor + '"}}',
        AModulos, LEstado);
    Result := Result + LRespuesta;
    LCursor := '';
    LObjeto := TJSONObject.ParseJSONValue(LRespuesta);
    try
      if (LObjeto is TJSONObject) and (TJSONObject(LObjeto).GetValue('result') is TJSONObject) then
      begin
        LResultado := TJSONObject(TJSONObject(LObjeto).GetValue('result'));
        if LResultado.GetValue('nextCursor') <> nil then
          LCursor := LResultado.GetValue('nextCursor').Value;
      end;
    finally
      LObjeto.Free;
    end;
  until (LCursor = '') or (LVueltas > 20);
end;

function CuentaOcurrencias(const ATexto, AParte: string): Integer;
begin
  Result := Integer(Length(ATexto.Split([AParte]))) - 1;
end;
procedure TTestsMcpEscritura.UnClienteConModulosRestringidosSoloVeEsosGrupos;
var
  LSoloBasico, LConCalidad: string;
begin
  LSoloBasico := TodoElListado('basico');
  LConCalidad := TodoElListado('basico,calidad');
  Assert.IsTrue(LSoloBasico.Contains('"search_code"'), 'lo basico siempre esta');
  Assert.IsFalse(LSoloBasico.Contains('"hallazgos"'), 'calidad queda fuera');
  Assert.IsTrue(LConCalidad.Contains('"hallazgos"'));
  Assert.IsFalse(LConCalidad.Contains('"antes_de_cambiar"'), 'revision no se pidio');
  Assert.IsTrue(Length(LSoloBasico) < Length(LConCalidad));
  Assert.IsTrue(TodoElListado('').Contains('"antes_de_cambiar"'), 'sin modulos, el perfil del servidor');
end;

procedure TTestsMcpEscritura.LaListaSeReparteEnPaginasSinPerderNiRepetirHerramientas;
var
  LLista: TJSONObject;
  LTodo: string;
  LTotal, LEstado: Integer;
begin
  LLista := ListaHerramientas;
  try
    LTotal := (LLista.GetValue('tools') as TJSONArray).Count;
  finally
    LLista.Free;
  end;
  LTodo := TodoElListado('');
  Assert.AreEqual(LTotal, CuentaOcurrencias(LTodo, '"inputSchema"'), 'cada herramienta, una sola vez');
  Assert.IsTrue(LTodo.Contains('"nextCursor"'), 'hay mas de una pagina');
  Assert.IsTrue(TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/list"}', '', LEstado).Contains('"nextCursor"'), 'la primera pagina avisa de la siguiente');
end;

procedure TTestsMcpEscritura.UnClienteNoPuedeLlamarAUnaHerramientaFueraDeSusModulos;
var
  LEstado: Integer;
  LRespuesta: string;
begin
  LRespuesta := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"hallazgos",' +
    '"arguments":{"root":"a"}}}', 'basico', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('no est'), LRespuesta);
  LRespuesta := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"hallazgos",' +
    '"arguments":{"root":"a"}}}', 'basico,calidad', LEstado);
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMcpEscritura);

end.
