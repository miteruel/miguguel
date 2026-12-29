// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.McpGrupos;

// Pruebas de las herramientas MCP de los grupos Coordinacion, Documentacion, Revision, Equipo y Utilidades, a traves del
// servidor (tools/call). Los textos de respuesta salen escapados en JSON, asi que las comprobaciones usan fragmentos ASCII.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsMcpGrupos = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    function Llamar(const AHerramienta, AArgumentos: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure RegistrarSesionApareceEnParticipantes;
    [Test] procedure RegistrarSesionSinNombreEsError;
    [Test] procedure EnviarSinMensajeEsError;
    [Test] procedure EnviarAUnBuzonDesconocidoPideCrear;
    [Test] procedure EnviarYLeerBuzonEntregaElMensajeUnaSolaVez;
    [Test] procedure LeerBuzonSinNombreEsError;
    [Test] procedure ReclamarYQuienEditaSeVen;
    [Test] procedure QuienEditaUnaRutaSinReclamar;

    [Test] procedure ErroresRecientesSinErroresLoDice;
    [Test] procedure ResumenDeUnaCarpetaInexistenteEsError;
    [Test] procedure LasHerramientasDeDocumentacionRespondenPorTrabajo;

    [Test] procedure LasHerramientasDeUnTrabajoRechazanUnoQueNoExiste;
    [Test] procedure LasHerramientasDeLecturaRespondenSinErrorInterno;

    [Test] procedure ExplicarErrorDiceLaRutinaDeLaLinea;
    [Test] procedure ExplicarErrorSinArchivoConLineaEsError;
    [Test] procedure ExplicarErrorAdmiteElFormatoDeDcc64YElDelIde;

    [Test] procedure ParejasSinConfigurarRespondeSinError;
    [Test] procedure UnaParejaDesconocidaEsErrorDeHerramienta;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Web.Mcp,
  MiGuguel.Web.Mcp.Comun;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Fuente =
    'unit u;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak + '  TAlfa = class' + sLineBreak +
    '    procedure Hacer;' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure TAlfa.Hacer;' + sLineBreak + 'begin' + sLineBreak +
    'end;' + sLineBreak + 'end.';

  // Herramientas de solo lectura que reciben root: con un trabajo inexistente deben decirlo, no fallar.
  HerramientasConTrabajo: array[0..3] of string = (
    'documentacion_huerfana', 'documentacion_arquitectura', 'puerta_de_commit', 'cambios_pendientes');

  // Otras de solo lectura, sin efectos fuera de la base temporal: con un trabajo real no deben dar error interno.
  HerramientasDeLectura: array[0..10] of string = (
    'documentacion_huerfana', 'documentacion_arquitectura', 'cambios_pendientes', 'capas',
    'mapa_capas', 'carnet_proyecto', 'glosario', 'contexto_inicial', 'bom_revisar', 'unidades_repetidas',
    'impacto_cambios');

procedure TTestsMcpGrupos.Preparar;
var
  LId: Integer;
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-mcpgrupos-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices\a');
  TDirectory.CreateDirectory(FRaiz);
  TFile.WriteAllText(TPath.Combine(FRaiz, 'u.pas'), Fuente, TEncoding.UTF8);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  LId := TRepositorioTrabajos.Crear(FConexion, 'a', FRaiz, ['pas'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsMcpGrupos.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsMcpGrupos.Llamar(const AHerramienta, AArgumentos: string): string;
var
  LEstado: Integer;
begin
  Result := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"' + AHerramienta +
    '","arguments":' + AArgumentos + '}}', LEstado);
  Assert.AreEqual(200, LEstado, AHerramienta + ': ' + Result);
end;

{ Coordinacion }

procedure TTestsMcpGrupos.RegistrarSesionApareceEnParticipantes;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('registrar_sesion', '{"name":"claude-prueba","tipo":"claude","proyecto":"prueba"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('registrada'), LRespuesta);
  LRespuesta := Llamar('participantes', '{}');
  Assert.IsTrue(LRespuesta.Contains('claude-prueba'), LRespuesta);
end;

procedure TTestsMcpGrupos.RegistrarSesionSinNombreEsError;
begin
  Assert.IsTrue(Llamar('registrar_sesion', '{}').Contains('"isError":true'));
end;

procedure TTestsMcpGrupos.EnviarSinMensajeEsError;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('enviar', '{"from":"a1","to":"b1"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('message'), LRespuesta);
end;

procedure TTestsMcpGrupos.EnviarAUnBuzonDesconocidoPideCrear;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('enviar', '{"from":"emisor","to":"fantasma","message":"hola"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('crear=true'), LRespuesta);
  LRespuesta := Llamar('enviar', '{"from":"emisor","to":"fantasma","message":"hola","crear":"true"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('Mensaje enviado'), LRespuesta);
end;

procedure TTestsMcpGrupos.EnviarYLeerBuzonEntregaElMensajeUnaSolaVez;
var
  LRespuesta: string;
begin
  Llamar('enviar', '{"from":"emisor","to":"receptor","message":"texto de prueba 123","crear":"true"}');
  LRespuesta := Llamar('leer_buzon', '{"name":"receptor"}');
  Assert.IsTrue(LRespuesta.Contains('texto de prueba 123'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('emisor'), 'dice quien lo envio');
  LRespuesta := Llamar('leer_buzon', '{"name":"receptor"}');
  Assert.IsFalse(LRespuesta.Contains('texto de prueba 123'), 'ya leido: no vuelve a salir');
  Assert.IsTrue(LRespuesta.Contains('No hay mensajes nuevos'), LRespuesta);
  LRespuesta := Llamar('leer_buzon', '{"name":"receptor","all":"true"}');
  Assert.IsTrue(LRespuesta.Contains('texto de prueba 123'), 'all=true incluye los leidos');
end;

procedure TTestsMcpGrupos.LeerBuzonSinNombreEsError;
begin
  Assert.IsTrue(Llamar('leer_buzon', '{}').Contains('"isError":true'));
end;

procedure TTestsMcpGrupos.ReclamarYQuienEditaSeVen;
var
  LRespuesta: string;
begin
  Assert.IsTrue(Llamar('reclamar', '{"name":"editor","path":"src\\a.pas"}').Contains('"isError":false'));
  LRespuesta := Llamar('quien_edita', '{"path":"src\\a.pas"}');
  Assert.IsTrue(LRespuesta.Contains('editor'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('reclamado hace'), LRespuesta);
end;

procedure TTestsMcpGrupos.QuienEditaUnaRutaSinReclamar;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('quien_edita', '{"path":"src\\nadie.pas"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('Ninguna sesi'), LRespuesta);
  Assert.IsTrue(Llamar('quien_edita', '{}').Contains('"isError":true'), 'falta la ruta');
end;

{ Documentacion }

procedure TTestsMcpGrupos.ErroresRecientesSinErroresLoDice;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('errores_recientes', '{}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('No hay errores registrados'), LRespuesta);
end;

procedure TTestsMcpGrupos.ResumenDeUnaCarpetaInexistenteEsError;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('resumen_carpeta', '{"root":"a","carpeta":"no\\existe"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('No hay ninguna carpeta'), LRespuesta);
end;

procedure TTestsMcpGrupos.LasHerramientasDeDocumentacionRespondenPorTrabajo;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('documentacion_arquitectura', '{"root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
  Assert.IsFalse(LRespuesta.Contains('Error interno'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('guardado en'), 'el documento entero va a un archivo: ' + LRespuesta);
  LRespuesta := Llamar('documentacion_arquitectura', '{"root":"a","capa":"NoExiste"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), 'una capa que no existe da error: ' + LRespuesta);
  LRespuesta := Llamar('documentacion_huerfana', '{"root":"a"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":false'), LRespuesta);
end;

{ Revision y Utilidades }

procedure TTestsMcpGrupos.LasHerramientasDeUnTrabajoRechazanUnoQueNoExiste;
var
  LHerramienta, LRespuesta: string;
begin
  for LHerramienta in HerramientasConTrabajo do
  begin
    LRespuesta := Llamar(LHerramienta, '{"root":"noexiste"}');
    // Todas contestan con isError y nombran el trabajo que no existe, sin fallar.
    Assert.IsFalse(LRespuesta.Contains('Error interno'), LHerramienta + ': ' + LRespuesta);
    Assert.IsTrue(LRespuesta.Contains('"isError":true'), LHerramienta + ' debe ser error: ' + LRespuesta);
    Assert.IsTrue(LRespuesta.Contains('noexiste'), 'nombra el trabajo que no existe: ' + LHerramienta + ': ' + LRespuesta);
  end;
end;

procedure TTestsMcpGrupos.LasHerramientasDeLecturaRespondenSinErrorInterno;
var
  LHerramienta, LRespuesta: string;
begin
  for LHerramienta in HerramientasDeLectura do
  begin
    LRespuesta := Llamar(LHerramienta, '{"root":"a"}');
    Assert.IsFalse(LRespuesta.Contains('Error interno'), LHerramienta + ': ' + LRespuesta);
    Assert.IsTrue(LRespuesta.Contains('"result"'), LHerramienta + ': ' + LRespuesta);
  end;
end;

procedure TTestsMcpGrupos.ExplicarErrorDiceLaRutinaDeLaLinea;
var
  LRespuesta, LRuta: string;
begin
  // La linea 9 de la fuente de prueba (begin) esta dentro de TAlfa.Hacer.
  LRuta := TPath.Combine(FRaiz, 'u.pas').Replace('\', '\\');
  LRespuesta := Llamar('explicar_error', '{"texto":"' + LRuta + '(9): error E2003: Undeclared identifier"}');
  Assert.IsFalse(LRespuesta.Contains('Error interno'), LRespuesta);
  Assert.IsTrue(LRespuesta.Contains('TAlfa.Hacer'), 'dice la rutina: ' + LRespuesta);
end;

procedure TTestsMcpGrupos.ExplicarErrorAdmiteElFormatoDeDcc64YElDelIde;
var
  LRespuesta, LRuta: string;
begin
  LRuta := TPath.Combine(FRaiz, 'u.pas').Replace('\', '\\');
  // dcc64 en línea de órdenes (también el compilar_proyecto del MCP del IDE): «ruta.pas(9) Error: E2003 ...».
  LRespuesta := Llamar('explicar_error', '{"texto":"' + LRuta + '(9) Error: E2003 Undeclared identifier: ''x''"}');
  Assert.IsTrue(LRespuesta.Contains('TAlfa.Hacer'), 'dcc64: ' + LRespuesta);
  // El IDE y MSBuild añaden la columna: «ruta.pas(9,5): error E2003: ...».
  LRespuesta := Llamar('explicar_error', '{"texto":"' + LRuta + '(9,5): error E2003: Undeclared identifier: ''x''"}');
  Assert.IsTrue(LRespuesta.Contains('TAlfa.Hacer'), 'con columna: ' + LRespuesta);
  Assert.IsTrue(LRespuesta.Contains(':9.'), 'la línea es la 9, no la columna: ' + LRespuesta);
end;

procedure TTestsMcpGrupos.ExplicarErrorSinArchivoConLineaEsError;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('explicar_error', '{"texto":"esto no es una salida del compilador"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
end;

{ Equipo }

procedure TTestsMcpGrupos.ParejasSinConfigurarRespondeSinError;
var
  LHerramienta, LRespuesta: string;
begin
  for LHerramienta in ['parejas', 'tareas_pendientes'] do
  begin
    LRespuesta := Llamar(LHerramienta, '{}');
    Assert.IsFalse(LRespuesta.Contains('Error interno'), LHerramienta + ': ' + LRespuesta);
    Assert.IsTrue(LRespuesta.Contains('"result"'), LHerramienta + ': ' + LRespuesta);
  end;
end;

procedure TTestsMcpGrupos.UnaParejaDesconocidaEsErrorDeHerramienta;
var
  LRespuesta: string;
begin
  LRespuesta := Llamar('estado_pareja', '{"pareja":"nadie"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
  LRespuesta := Llamar('tarea_pedir', '{"pareja":"nadie","tarea":"reindexar"}');
  Assert.IsTrue(LRespuesta.Contains('"isError":true'), LRespuesta);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMcpGrupos);

end.
