// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ControladoresWeb;

// Pruebas de los controladores web con peticiones y respuestas falsas (ver MiGuguel.Tests.WebFalso). Se prueba el HTML
// de los paneles y los cambios que hacen, no las plantillas, que necesitan la aplicación arrancada.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsControladoresWeb = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajoId: Integer;
    procedure Escribir(const ARuta, AContenido: string);
    function Ruta(const ARelativa: string): string;
    function IdDe(const ANombre: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure AjustarRafagasAplicaLosValoresYRechazaLosInvalidos;
    [Test] procedure ElIndicadorDeRafagasDiceCuandoUnaFaseDescansa;
    [Test] procedure ArchivarPideConfirmacionYSoloAlConfirmarMueve;
    [Test] procedure ArchivarRechazaLoQueOtraUnidadUsa;
    [Test] procedure LoArchivadoSeListaYSeRestauraConConfirmacion;
    [Test] procedure RestaurarIgnoraMarcasQueNoSonDeUnaEntradaVigente;
    [Test] procedure DeshacerLaUltimaOperacionDesdeLaWeb;
    [Test] procedure ElPanelDeUnProyectoOfreceArchivarloConSusUnidades;
    [Test] procedure ElPanelOfreceElGrupoCuandoUnGrupoBloqueaAlProyecto;
    [Test] procedure ElDetalleDeUnaUnidadUsadaNombraQuienLaUsa;
    [Test] procedure ElSelectorDeRefrescoEmpiezaEn10SegundosYSePuedeApagar;
    [Test] procedure LasPaginasDeAnalisisMuestranElTrabajo;
    [Test] procedure LasPaginasDeAnalisisOfrecenElegirTrabajo;
    [Test] procedure LaUnidadElegidaNoSeCambiaPorUnaRutinaAjena;
    [Test] procedure LaPlantillaAvisaSiLaRutinaNoExiste;
    [Test] procedure ElDiffColoreaCadaTipoDeLineaYEscapa;
    [Test] procedure UnTrabajoDeSoloLecturaBloqueaLasEscrituras;
    [Test] procedure ElComandoDeEdgeImprimeElHtmlAPdf;
    [Test] procedure LosPanelesDeHerramientasMostrarSuTexto;
    [Test] procedure LasSeccionesDeLosAsistentesLlamanASuHerramienta;
    [Test] procedure LaPaginaGenericaDecideQueSeEjecutaPorLaFicha;
    [Test] procedure LaPaginaGenericaArmaLosArgumentosDelEsquema;
    [Test] procedure UnaSeccionCortadaPorElTiempoRecogeSuResultado;
    [Test] procedure UnaSeccionPendienteSigueEsperandoEnIngles;
    [Test] procedure ElVisorOfreceMostrarElArchivoEnElExplorador;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Nucleo.Rafagas,
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Tests.WebFalso,
  MiGuguel.Web.Controladores.Dependencias,
  MiGuguel.Web.Controladores.Estado,
  MiGuguel.Web.Controladores.Proyecto,
  MiGuguel.Web.Controladores.AnalisisTrabajo,
  MiGuguel.Web.Controladores.Llamadas,
  MiGuguel.Busqueda.PlantillaTest,
  MiGuguel.Web.Controladores.Diff,
  MiGuguel.Web.Controladores.Trabajos,
  MiGuguel.Web.Controladores.InformePdf,
  MiGuguel.Web.Controladores.Paneles,
  MiGuguel.Web.Controladores.Asistentes,
  MiGuguel.Web.Controladores.HerramientaWeb,
  MiGuguel.Web.Controladores.Visor,
  MiGuguel.Nucleo.ResultadosPendientes,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Plantillas;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsControladoresWeb.Preparar;
var
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-web-' + TGUID.NewGuid.ToString);
  FRaiz := TRutas.Normalizar(TPath.Combine(FCarpeta, 'raiz'));
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;

  // Libre no la usa nadie; Usuaria usa a Usada. Proy lleva dos unidades propias; Otro lo nombra un grupo.
  Escribir(Ruta('src\Libre.pas'), 'unit Libre;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\Usada.pas'), 'unit Usada;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\Usuaria.pas'), 'unit Usuaria;' + sLineBreak + 'interface' + sLineBreak + 'uses Usada;' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('proy\P1.pas'), 'unit P1;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('proy\P2.pas'), 'unit P2;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('proy\Proy.dpr'), 'program Proy;' + sLineBreak + 'uses' + sLineBreak + '  P1 in ''P1.pas'',' + sLineBreak +
    '  P2 in ''P2.pas'';' + sLineBreak + 'begin' + sLineBreak + 'end.');
  Escribir(Ruta('proy\Proy.dproj'), '<Project/>');
  Escribir(Ruta('otro\Otro.dpr'), 'program Otro;' + sLineBreak + 'begin' + sLineBreak + 'end.');
  Escribir(Ruta('otro\Otro.dproj'), '<Project/>');
  Escribir(Ruta('grupos\Todo.groupproj'), '<Project><Projects Include="..\otro\Otro.dproj"/>' +
    '<Projects Include="..\otro\Hermano.dproj"/></Project>');

  FTrabajoId := TRepositorioTrabajos.Crear(FConexion, 'web', FRaiz, ['pas', 'dpr', 'dpk', 'groupproj'], [], 1024 * 1024);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajoId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsControladoresWeb.Limpiar;
begin
  TRafagas.Configurar(0, 0, 0, 0);
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsControladoresWeb.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsControladoresWeb.Ruta(const ARelativa: string): string;
begin
  Result := TPath.Combine(FRaiz, ARelativa);
end;

function TTestsControladoresWeb.IdDe(const ANombre: string): Integer;
begin
  Result := Integer(FConexion.ExecSQLScalar('SELECT id FROM archivos WHERE nombre = ?', [ANombre]));
end;

procedure TTestsControladoresWeb.AjustarRafagasAplicaLosValoresYRechazaLosInvalidos;
var
  LPeticion: TPeticionFalsa;
  LRespuesta: TRespuestaFalsa;

  procedure Enviar(const ACuerpo: string);
  begin
    FreeAndNil(LRespuesta);
    FreeAndNil(LPeticion);
    LPeticion := TPeticionFalsa.Crear('POST', '/estado/ajuste', '', ACuerpo);
    LRespuesta := TRespuestaFalsa.Crear(LPeticion);
    TControladorEstado.Ajustar(LPeticion, LRespuesta);
  end;

begin
  LPeticion := nil;
  LRespuesta := nil;
  try
    Enviar('clave=rafagas&chat=5&chatseg=20&emb=50&embseg=15');
    Assert.AreEqual(200, LRespuesta.StatusCode);
    Assert.IsTrue(Pos('Ráfagas aplicadas', LRespuesta.Content) > 0, LRespuesta.Content);
    Assert.AreEqual(5, TRafagas.ChatTamano);
    Assert.AreEqual(20000, TRafagas.ChatDescansoMs, 'los segundos pasan a milisegundos');
    Assert.AreEqual(50, TRafagas.EmbeddingsTamano);
    Assert.AreEqual(15000, TRafagas.EmbeddingsDescansoMs);

    // Valores fuera de rango o que no son números: error 400 y los valores anteriores se conservan.
    Enviar('clave=rafagas&chat=7&chatseg=0&emb=1&embseg=10');
    Assert.AreEqual(400, LRespuesta.StatusCode, 'descanso de 0 segundos');
    Enviar('clave=rafagas&chat=abc&chatseg=10&emb=1&embseg=10');
    Assert.AreEqual(400, LRespuesta.StatusCode, 'no es un número');
    Enviar('clave=rafagas&chat=-1&chatseg=10&emb=1&embseg=10');
    Assert.AreEqual(400, LRespuesta.StatusCode, 'negativo');
    Enviar('clave=rafagas&chat=1&chatseg=4000&emb=1&embseg=10');
    Assert.AreEqual(400, LRespuesta.StatusCode, 'más de una hora');
    Assert.AreEqual(5, TRafagas.ChatTamano, 'lo anterior no se tocó');
    Assert.AreEqual(50, TRafagas.EmbeddingsTamano);

    // 0 apaga las ráfagas.
    Enviar('clave=rafagas&chat=0&chatseg=30&emb=0&embseg=30');
    Assert.AreEqual(200, LRespuesta.StatusCode);
    Assert.AreEqual(0, TRafagas.ChatTamano);
    Assert.IsTrue(Pos('sin ráfagas', LRespuesta.Content) > 0);
  finally
    LRespuesta.Free;
    LPeticion.Free;
  end;
end;

procedure TTestsControladoresWeb.ElIndicadorDeRafagasDiceCuandoUnaFaseDescansa;
var
  LPeticion: TPeticionFalsa;
  LRespuesta: TRespuestaFalsa;
  LRafaga: IRafaga;
  LHilo: TThread;
  I: Integer;
  LTexto: string;
begin
  LPeticion := TPeticionFalsa.Crear('GET', '/estado/rafagas', '', '');
  LRespuesta := TRespuestaFalsa.Crear(LPeticion);
  try
    TControladorEstado.Rafagas(LPeticion, LRespuesta);
    Assert.IsTrue(Pos('Ninguna fase está descansando', LRespuesta.Content) > 0, LRespuesta.Content);

    LRafaga := TRafagas.Nueva(1, 1200, nil, 'de prueba');
    LRafaga.Turno;
    LHilo := TThread.CreateAnonymousThread(
      procedure
      begin
        LRafaga.Turno;
      end);
    LHilo.FreeOnTerminate := False;
    LHilo.Start;
    try
      LTexto := '';
      for I := 1 to 50 do
      begin
        TControladorEstado.Rafagas(LPeticion, LRespuesta);
        LTexto := LRespuesta.Content;
        if Pos('Descansando', LTexto) > 0 then
          Break;
        TThread.Sleep(20);
      end;
      Assert.IsTrue(Pos('Descansando', LTexto) > 0, 'mientras descansa: ' + LTexto);
      Assert.IsTrue(Pos('de prueba', LTexto) > 0, LTexto);
    finally
      LHilo.WaitFor;
      LHilo.Free;
    end;
  finally
    LRespuesta.Free;
    LPeticion.Free;
  end;
end;

procedure TTestsControladoresWeb.ArchivarPideConfirmacionYSoloAlConfirmarMueve;
var
  LPeticion: TPeticionFalsa;
  LHtml: string;
  LId: string;
begin
  LId := IntToStr(IdDe('Libre.pas'));
  LPeticion := TPeticionFalsa.Crear('POST', '/zombis/archivar', '', 'archivo=' + LId);
  try
    LHtml := TControladorProyecto.ContenidoZombisArchivar(LPeticion);
  finally
    LPeticion.Free;
  end;
  Assert.IsTrue(Pos('se archivará', LHtml) > 0, 'vista previa: ' + LHtml);
  Assert.IsTrue(Pos('name="confirmar"', LHtml) > 0, 'ofrece confirmar');
  Assert.IsTrue(TFile.Exists(Ruta('src\Libre.pas')), 'la vista previa no mueve nada');

  LPeticion := TPeticionFalsa.Crear('POST', '/zombis/archivar', '', 'archivo=' + LId + '&confirmar=1');
  try
    LHtml := TControladorProyecto.ContenidoZombisArchivar(LPeticion);
  finally
    LPeticion.Free;
  end;
  Assert.IsTrue(Pos('Archivado en', LHtml) > 0, LHtml);
  Assert.IsFalse(TFile.Exists(Ruta('src\Libre.pas')), 'ya no está en su sitio');
  Assert.IsTrue(TFile.Exists(Ruta('_Archivados\src\Libre.pas')), 'está en _Archivados');
  Assert.IsTrue(TFile.Exists(Ruta('_Archivados\movimientos.txt')), 'y queda anotado');
end;

procedure TTestsControladoresWeb.ArchivarRechazaLoQueOtraUnidadUsa;
var
  LPeticion: TPeticionFalsa;
  LHtml: string;
begin
  LPeticion := TPeticionFalsa.Crear('POST', '/zombis/archivar', '', 'archivo=' + IntToStr(IdDe('Usada.pas')) + '&confirmar=1');
  try
    LHtml := TControladorProyecto.ContenidoZombisArchivar(LPeticion);
  finally
    LPeticion.Free;
  end;
  Assert.IsTrue(Pos('No archivado', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('la usan', LHtml) > 0, 'dice por qué: ' + LHtml);
  Assert.IsTrue(TFile.Exists(Ruta('src\Usada.pas')), 'no se movió');
end;

procedure TTestsControladoresWeb.LoArchivadoSeListaYSeRestauraConConfirmacion;
var
  LPeticion: TPeticionFalsa;
  LHtml, LMarca: string;
begin
  LHtml := TControladorProyecto.ContenidoArchivados;
  Assert.IsTrue(Pos('Todavía no se ha archivado nada', LHtml) > 0, 'al principio no hay nada');

  LPeticion := TPeticionFalsa.Crear('POST', '/zombis/archivar', '', 'archivo=' + IntToStr(IdDe('Libre.pas')) + '&confirmar=1');
  try
    TControladorProyecto.ContenidoZombisArchivar(LPeticion);
  finally
    LPeticion.Free;
  end;

  LMarca := IntToStr(FTrabajoId) + ':1';
  LHtml := TControladorProyecto.ContenidoArchivados;
  Assert.IsTrue(Pos('Libre.pas', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('name="n" value="' + LMarca + '"', LHtml) > 0, 'casilla para restaurar: ' + LHtml);

  // Vista previa: no mueve.
  LPeticion := TPeticionFalsa.Crear('POST', '/archivados/restaurar', '', 'n=' + LMarca);
  try
    LHtml := TControladorProyecto.ContenidoRestaurar(LPeticion);
  finally
    LPeticion.Free;
  end;
  Assert.IsTrue(Pos('se restaurará', LHtml) > 0, LHtml);
  Assert.IsFalse(TFile.Exists(Ruta('src\Libre.pas')), 'la vista previa no mueve nada');

  // Confirmado: vuelve a su sitio.
  LPeticion := TPeticionFalsa.Crear('POST', '/archivados/restaurar', '', 'n=' + LMarca + '&confirmar=1');
  try
    LHtml := TControladorProyecto.ContenidoRestaurar(LPeticion);
  finally
    LPeticion.Free;
  end;
  Assert.IsTrue(Pos('Restaurado en', LHtml) > 0, LHtml);
  Assert.IsTrue(TFile.Exists(Ruta('src\Libre.pas')), 'vuelve a su sitio');
  Assert.IsFalse(TFile.Exists(Ruta('_Archivados\src\Libre.pas')));

  // Ya restaurado: no se puede restaurar otra vez, y el listado lo dice.
  LHtml := TControladorProyecto.ContenidoArchivados;
  Assert.IsTrue(Pos('restaurado', LHtml) > 0);
  Assert.IsFalse(Pos('name="n" value="' + LMarca + '"', LHtml) > 0, 'ya no hay casilla');
end;

procedure TTestsControladoresWeb.DeshacerLaUltimaOperacionDesdeLaWeb;
var
  LPeticion: TPeticionFalsa;
  LHtml: string;
begin
  LPeticion := TPeticionFalsa.Crear('POST', '/zombis/archivar', '', 'archivo=' + IntToStr(IdDe('Libre.pas')) + '&confirmar=1');
  try
    TControladorProyecto.ContenidoZombisArchivar(LPeticion);
  finally
    LPeticion.Free;
  end;
  LHtml := TControladorProyecto.ContenidoArchivados;
  Assert.IsTrue(Pos('Deshacer la última operación', LHtml) > 0, 'ofrece deshacer: ' + LHtml);

  // Solo llega el id del trabajo: vista previa primero, sin mover.
  LPeticion := TPeticionFalsa.Crear('POST', '/archivados/restaurar', '', 'ultima=' + IntToStr(FTrabajoId));
  try
    LHtml := TControladorProyecto.ContenidoRestaurar(LPeticion);
  finally
    LPeticion.Free;
  end;
  Assert.IsTrue(Pos('se restaurará', LHtml) > 0, LHtml);
  Assert.IsFalse(TFile.Exists(Ruta('src\Libre.pas')), 'la vista previa no mueve nada');

  LPeticion := TPeticionFalsa.Crear('POST', '/archivados/restaurar', '', 'ultima=' + IntToStr(FTrabajoId) + '&confirmar=1');
  try
    LHtml := TControladorProyecto.ContenidoRestaurar(LPeticion);
  finally
    LPeticion.Free;
  end;
  Assert.IsTrue(Pos('Restaurado en', LHtml) > 0, LHtml);
  Assert.IsTrue(TFile.Exists(Ruta('src\Libre.pas')), 'vuelve a su sitio');
  Assert.IsFalse(Pos('Deshacer la última operación', TControladorProyecto.ContenidoArchivados) > 0, 'ya no hay nada que deshacer');
end;

procedure TTestsControladoresWeb.RestaurarIgnoraMarcasQueNoSonDeUnaEntradaVigente;
var
  LPeticion: TPeticionFalsa;
  LHtml: string;
begin
  // Sin registro, o con marcas que no existen o que están mal formadas, no se mueve nada ni se acepta ninguna ruta.
  LPeticion := TPeticionFalsa.Crear('POST', '/archivados/restaurar', '',
    'n=' + IntToStr(FTrabajoId) + ':7&n=999:1&n=basura&n=..%5C..%5Cx:1&confirmar=1');
  try
    LHtml := TControladorProyecto.ContenidoRestaurar(LPeticion);
  finally
    LPeticion.Free;
  end;
  Assert.IsTrue(Pos('Nada de lo marcado se puede restaurar', LHtml) > 0, LHtml);
  Assert.IsTrue(TFile.Exists(Ruta('src\Libre.pas')));
end;

procedure TTestsControladoresWeb.ElPanelDeUnProyectoOfreceArchivarloConSusUnidades;
var
  LHtml: string;
begin
  // Sin extensión y con ella: es un proyecto, no una unidad.
  LHtml := TControladorDependencias.ContenidoDetalle('Proy', '');
  Assert.IsTrue(Pos('Archivar el proyecto y sus unidades', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('type="submit"', LHtml) > 0, 'el botón está habilitado');
  Assert.IsTrue(Pos('P1.pas', LHtml) > 0, 'lista sus unidades');
  Assert.IsTrue(Pos('P2.pas', LHtml) > 0);
  Assert.IsTrue(Pos('name="archivo" value="' + IntToStr(IdDe('Proy.dpr')) + '"', LHtml) > 0, 'manda ids, no rutas');
  Assert.IsFalse(Pos(Ruta('proy\Proy.dpr'), StringReplace(
    Copy(LHtml, Pos('<form', LHtml), MaxInt), '<code>', '', [rfReplaceAll])) > 0, 'el formulario no lleva rutas');
  Assert.IsTrue(Pos('Archivar el proyecto y sus unidades', TControladorDependencias.ContenidoDetalle('proy.dpr', '')) > 0);
end;

procedure TTestsControladoresWeb.ElPanelOfreceElGrupoCuandoUnGrupoBloqueaAlProyecto;
var
  LHtml: string;
begin
  LHtml := TControladorDependencias.ContenidoDetalle('Otro', '');
  Assert.IsTrue(Pos('disabled', LHtml) > 0, 'el botón normal está deshabilitado: ' + LHtml);
  Assert.IsTrue(Pos('Todo.groupproj', LHtml) > 0, 'dice qué grupo lo nombra');
  Assert.IsTrue(Pos('Archivar el proyecto, sus unidades y el grupo', LHtml) > 0, 'ofrece archivarlo con el grupo');
  Assert.IsTrue(Pos('name="con_grupos" value="1"', LHtml) > 0, 'con el interruptor, sin rutas');
  Assert.IsTrue(Pos('Hermano.dproj', LHtml) > 0, 'avisa de los otros proyectos del grupo');
end;

procedure TTestsControladoresWeb.ElDetalleDeUnaUnidadUsadaNombraQuienLaUsa;
var
  LHtml: string;
begin
  LHtml := TControladorDependencias.ContenidoDetalle('Usada', '');
  Assert.IsTrue(Pos('No se puede: la usan 1', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('>Usuaria</a>', LHtml) > 0, 'con enlace a quien la usa');

  // Una unidad que nadie usa sí ofrece archivarse.
  LHtml := TControladorDependencias.ContenidoDetalle('Libre', '');
  Assert.IsTrue(Pos('Ninguna unidad lo usa', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('name="archivo" value="' + IntToStr(IdDe('Libre.pas')) + '"', LHtml) > 0);
end;

procedure TTestsControladoresWeb.ElSelectorDeRefrescoEmpiezaEn10SegundosYSePuedeApagar;
var
  LHtml: string;
begin
  LHtml := TPlantillas.SelectorRefresco;
  Assert.IsTrue(Pos('data-refresco-select', LHtml) > 0, 'el selector que lee refresco.js');
  Assert.IsTrue(Pos('<option value="10" selected>', LHtml) > 0, 'por defecto, 10 segundos');
  Assert.IsTrue(Pos('<option value="0">', LHtml) > 0, 'y se puede apagar');
end;
procedure TTestsControladoresWeb.LasPaginasDeAnalisisMuestranElTrabajo;
var
  LTrabajo: TTrabajo;
  LCuerpo: string;
begin
  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, FTrabajoId);
  LCuerpo := TControladorAnalisisTrabajo.ContenidoCalidad(LTrabajo);
  Assert.IsTrue(Pos('Puntos de entrada', LCuerpo) > 0, 'la pestaña de puntos de entrada');
  Assert.IsTrue(Pos('Unidades sin prueba', LCuerpo) > 0, 'la de unidades sin prueba');
  Assert.IsTrue(Pos('Unidades «dios»', LCuerpo) > 0, 'la de unidades dios');
  LCuerpo := TControladorAnalisisTrabajo.ContenidoIncorporacion(LTrabajo);
  Assert.IsTrue(Pos('# Incorporación: web', LCuerpo) > 0, LCuerpo);
  LCuerpo := TControladorAnalisisTrabajo.ContenidoMigracion(LTrabajo);
  Assert.IsTrue(Pos('Inventario de migración: web', LCuerpo) > 0, LCuerpo);
  LCuerpo := TControladorAnalisisTrabajo.ContenidoReglas(LTrabajo);
  Assert.IsTrue(Pos('No hay reglas', LCuerpo) > 0, 'este trabajo no tiene reglas-arquitectura.txt');
end;

procedure TTestsControladoresWeb.LasPaginasDeAnalisisOfrecenElegirTrabajo;
var
  LCuerpo: string;
begin
  LCuerpo := TControladorAnalisisTrabajo.ContenidoSelector('/calidad', 'revisar');
  Assert.IsTrue(Pos('/calidad?trabajo=' + IntToStr(FTrabajoId), LCuerpo) > 0, LCuerpo);
end;

procedure TTestsControladoresWeb.LaUnidadElegidaNoSeCambiaPorUnaRutinaAjena;
var
  LSeleccion: TSeleccionLlamadas;
begin
  // Elegir una unidad en el combo manda aunque la rutina que llega (de otra unidad) no esté en ella.
  LSeleccion := TControladorLlamadas.Seleccionar(FTrabajoId, 'Usada', 'actualizar_estado');
  Assert.AreEqual('Usada', LSeleccion.Unidad, 'la unidad elegida se mantiene');
  Assert.AreEqual('', LSeleccion.Nombre, 'Usada no tiene rutinas en este trabajo');
  // Una unidad que no existe en el trabajo cae en la primera.
  Assert.IsTrue(Length(TControladorLlamadas.Seleccionar(FTrabajoId, '', '').Unidades) > 0, 'el trabajo tiene unidades');
  LSeleccion := TControladorLlamadas.Seleccionar(FTrabajoId, 'NoExiste', '');
  Assert.AreEqual(LSeleccion.Unidades[0], LSeleccion.Unidad);
end;

procedure TTestsControladoresWeb.LaPlantillaAvisaSiLaRutinaNoExiste;
var
  LTrabajo: TTrabajo;
begin
  // Sin la rutina en el índice, no hay plantilla que generar: el mensaje lo dice.
  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, FTrabajoId);
  Assert.IsTrue(Pos('No hay ninguna rutina', TPlantillaTest.Generar(LTrabajo, 'NoExiste')) > 0);
end;

procedure TTestsControladoresWeb.ElDiffColoreaCadaTipoDeLineaYEscapa;
var
  LHtml: string;
begin
  LHtml := TDiffWeb.Html('+nueva <b>' + sLineBreak + '-quitada' + sLineBreak + '@@ -1 +1 @@' + sLineBreak + ' igual' +
    sLineBreak + '+++ b/a.pas');
  Assert.IsTrue(Pos('class="dif-add"', LHtml) > 0, 'añadida');
  Assert.IsTrue(Pos('class="dif-del"', LHtml) > 0, 'quitada');
  Assert.IsTrue(Pos('class="dif-tramo"', LHtml) > 0, 'cabecera de tramo');
  Assert.IsTrue(Pos('class="dif-ctx"', LHtml) > 0, 'línea de contexto');
  Assert.IsTrue(Pos('class="dif-meta"', LHtml) > 0, 'cabecera de archivo');
  Assert.IsTrue(Pos('&lt;b&gt;', LHtml) > 0, 'el código se escapa');
  Assert.IsTrue(Pos('<b>', LHtml) = 0, 'sin HTML sin escapar');
end;

procedure TTestsControladoresWeb.UnTrabajoDeSoloLecturaBloqueaLasEscrituras;
var
  LPeticion: TPeticionFalsa;
begin
  TRepositorioTrabajos.FijarSoloLectura(FConexion, FTrabajoId, True);
  Assert.IsTrue(TRepositorioTrabajos.Obtener(FConexion, FTrabajoId).SoloLectura, 'la marca se guarda');
  LPeticion := TPeticionFalsa.Crear('POST', '/trabajos/' + IntToStr(FTrabajoId) + '/indexar', '', '');
  try
    Assert.IsTrue(TControladorTrabajos.SoloLecturaPeticion(LPeticion), 'escribir sobre el trabajo se bloquea');
  finally
    LPeticion.Free;
  end;
  LPeticion := TPeticionFalsa.Crear('POST', '/trabajos/nuevo', '', '');
  try
    Assert.IsFalse(TControladorTrabajos.SoloLecturaPeticion(LPeticion), 'crear un trabajo nuevo no se bloquea');
  finally
    LPeticion.Free;
  end;
  TRepositorioTrabajos.FijarSoloLectura(FConexion, FTrabajoId, False);
  LPeticion := TPeticionFalsa.Crear('POST', '/trabajos/' + IntToStr(FTrabajoId) + '/indexar', '', '');
  try
    Assert.IsFalse(TControladorTrabajos.SoloLecturaPeticion(LPeticion), 'al desmarcarlo vuelve a permitirse');
  finally
    LPeticion.Free;
  end;
end;

procedure TTestsControladoresWeb.ElComandoDeEdgeImprimeElHtmlAPdf;
var
  LComando: string;
begin
  // Sin ejecutar Edge: solo se comprueba la línea de comando que se le daría.
  LComando := TInformePdf.Comando('C:\Edge\msedge.exe', 'C:\datos\informe.html', 'C:\datos\informe.pdf');
  Assert.IsTrue(Pos('--headless', LComando) > 0, LComando);
  Assert.IsTrue(Pos('--print-to-pdf="C:\datos\informe.pdf"', LComando) > 0, LComando);
  Assert.IsTrue(Pos('"file:///C:/datos/informe.html"', LComando) > 0, 'la ruta del HTML va como URL de archivo');
end;

procedure TTestsControladoresWeb.LosPanelesDeHerramientasMostrarSuTexto;
var
  LHtml: string;
begin
  // Comparar un trabajo consigo mismo: todo es igual, y la página lo dice con el texto de la herramienta.
  LHtml := TControladorPaneles.ContenidoComparar(FTrabajoId, FTrabajoId);
  Assert.IsTrue(Pos('Iguales', LHtml) > 0, LHtml);
  // La pestaña de la herramienta elegida es la activa.
  LHtml := TControladorPaneles.ContenidoEstilo('web', 'usos_sin_usar', FTrabajoId);
  Assert.IsTrue(Pos('pestana activa" href="/estilo?trabajo=' + IntToStr(FTrabajoId) + '&herramienta=usos_sin_usar"', LHtml) > 0, 'pestaña activa');
  // Sin modelo de chat configurado, explicar una rutina lo dice en vez de llamar a nada.
  LHtml := TControladorPaneles.ContenidoExplicar(FTrabajoId, 'TUsa.Calcular');
  Assert.IsTrue(Pos('SemanticaActiva', LHtml) > 0, LHtml);
end;

procedure TTestsControladoresWeb.LasSeccionesDeLosAsistentesLlamanASuHerramienta;

  function Datos(const ATarea, ANombre, AUnidad, ARutina, AAfirmacion: string): TDatosSeccion;
  begin
    Result := Default(TDatosSeccion);
    Result.Raiz := 'web';
    Result.Base := 'HEAD~1';
    Result.Tarea := ATarea;
    Result.Nombre := ANombre;
    Result.Unidad := AUnidad;
    Result.Rutina := ARutina;
    Result.Afirmacion := AAfirmacion;
  end;

  function Herramienta(const ASeccion: string; const ADatos: TDatosSeccion): string;
  var
    LArgumentos: TJSONObject;
  begin
    LArgumentos := TControladorAsistentes.ArgumentosDeSeccion(ASeccion, ADatos, Result);
    try
      if LArgumentos = nil then
        Result := '(nada)';
    finally
      LArgumentos.Free;
    end;
  end;

  function Simple(const ASeccion: string): string;
  begin
    Result := Herramienta(ASeccion, Datos('', '', '', '', ''));
  end;

var
  LArgumentos: TJSONObject;
  LHerramienta: string;
begin
  Assert.AreEqual('puerta_de_commit', Simple('puerta'));
  Assert.AreEqual('diff_semantico', Simple('diff'));
  Assert.AreEqual('cobertura_de_cambio', Simple('cobertura'));
  Assert.AreEqual('preguntas_revision', Simple('preguntas'));
  Assert.AreEqual('mensaje_de_commit', Simple('mensaje'));
  Assert.AreEqual('secretos', Simple('secretos'));
  Assert.AreEqual('bom_revisar', Simple('bom'));
  Assert.AreEqual('pantallas', Simple('pantallas'));
  Assert.AreEqual('tablas_sql', Simple('tablas'));
  Assert.AreEqual('carnet_proyecto', Simple('carnet'));
  Assert.AreEqual('tendencias', Simple('tendencias'));
  Assert.AreEqual('cobertura_tests', Simple('cobertura_tests'));
  Assert.AreEqual('prever_indexacion', Simple('prever'));
  Assert.AreEqual('limpiar_historial_resumenes', Simple('historial'));
  Assert.AreEqual('analizar_estructuras', Simple('estructuras'));
  Assert.AreEqual('pureza_rutinas', Simple('pureza'));
  Assert.AreEqual('copias_entre_proyectos', Simple('copias'));
  Assert.AreEqual('atajos_busqueda', Simple('atajos'));
  Assert.AreEqual('por_que_lento', Simple('lento'));
  // Las que necesitan un texto del cliente no llaman a nada sin él.
  Assert.AreEqual('(nada)', Herramienta('plan', Datos('  ', '', '', '', '')));
  Assert.AreEqual('plan_de_cambio', Herramienta('plan', Datos('exportar a CSV', '', '', '', '')));
  Assert.AreEqual('donde_va_esto', Herramienta('donde', Datos('exportar a CSV', '', '', '', '')));
  Assert.AreEqual('(nada)', Simple('ejemplos'));
  Assert.AreEqual('ejemplos_de_uso', Herramienta('ejemplos', Datos('', 'TUsa.Calcular', '', '', '')));
  Assert.AreEqual('(nada)', Simple('pruebas_unidad'));
  Assert.AreEqual('pruebas_de_unidad', Herramienta('pruebas_unidad', Datos('', '', 'Usada', '', '')));
  Assert.AreEqual('esqueleto_tests', Herramienta('esqueleto', Datos('', '', 'Usada', '', '')));
  Assert.AreEqual('(nada)', Simple('rastro'));
  Assert.AreEqual('rastro_rutina', Herramienta('rastro', Datos('', '', '', 'Calcular', '')));
  Assert.AreEqual('(nada)', Simple('verificar'));
  Assert.AreEqual('verificar_afirmacion', Herramienta('verificar', Datos('', '', '', '', 'A llama a B')));
  // Una sección inventada, o una herramienta que escribe, no se alcanza como sección.
  Assert.AreEqual('(nada)', Simple('bom_corregir'));
  Assert.AreEqual('(nada)', Simple('reanalizar'));
  Assert.AreEqual('(nada)', Simple('../../x'));
  // Los argumentos van con el nombre que espera cada herramienta.
  LArgumentos := TControladorAsistentes.ArgumentosDeSeccion('donde', Datos('exportar', '', '', '', ''), LHerramienta);
  try
    Assert.AreEqual('web', LArgumentos.GetValue<string>('root'));
    Assert.AreEqual('exportar', LArgumentos.GetValue<string>('descripcion'));
  finally
    LArgumentos.Free;
  end;
  LArgumentos := TControladorAsistentes.ArgumentosDeSeccion('esqueleto', Datos('', '', 'Usada', '', ''), LHerramienta);
  try
    Assert.AreEqual('Usada', LArgumentos.GetValue<string>('unit'));
    Assert.IsNull(LArgumentos.GetValue('root'), 'esqueleto_tests no recibe root');
  finally
    LArgumentos.Free;
  end;
  LArgumentos := TControladorAsistentes.ArgumentosDeSeccion('historial', Datos('', '', '', '', ''), LHerramienta);
  try
    Assert.IsNull(LArgumentos.GetValue('confirmar'), 'como sección, el historial solo se cuenta');
  finally
    LArgumentos.Free;
  end;
  LArgumentos := TControladorAsistentes.ArgumentosDeSeccion('diff', Datos('', '', '', '', ''), LHerramienta);
  try
    Assert.AreEqual('HEAD~1', LArgumentos.GetValue<string>('base'));
  finally
    LArgumentos.Free;
  end;
  LArgumentos := TControladorAsistentes.ArgumentosDeSeccion('puerta', Datos('', '', '', '', ''), LHerramienta);
  try
    Assert.IsNull(LArgumentos.GetValue('base'), 'la puerta no recibe base');
  finally
    LArgumentos.Free;
  end;
  Assert.IsTrue(TControladorAsistentes.SeccionSinTrabajo('lento'));
  Assert.IsFalse(TControladorAsistentes.SeccionSinTrabajo('pantallas'));
  // Las acciones que escriben llevan confirmar=1 (salvo reanalizar, que no lo tiene) y nada más.
  LArgumentos := TControladorAsistentes.ArgumentosDeAccion('limpiar_historial', 'web', LHerramienta);
  try
    Assert.AreEqual('limpiar_historial_resumenes', LHerramienta);
    Assert.AreEqual('1', LArgumentos.GetValue<string>('confirmar'));
  finally
    LArgumentos.Free;
  end;
  LArgumentos := TControladorAsistentes.ArgumentosDeAccion('pureza_lanzar', 'web', LHerramienta);
  try
    Assert.AreEqual('lanzar', LArgumentos.GetValue<string>('modo'));
  finally
    LArgumentos.Free;
  end;
  LArgumentos := TControladorAsistentes.ArgumentosDeAccion('reanalizar', 'web', LHerramienta);
  try
    Assert.AreEqual('reanalizar_codigo', LHerramienta);
  finally
    LArgumentos.Free;
  end;
  Assert.IsNull(TControladorAsistentes.ArgumentosDeAccion('bom_corregir', 'web', LHerramienta), 'acción desconocida');
end;

procedure TTestsControladoresWeb.LaPaginaGenericaDecideQueSeEjecutaPorLaFicha;

  function Modo(const ANombre: string): TModoWeb;
  var
    LFicha: TFichaHerramienta;
  begin
    Assert.IsTrue(TCatalogoHerramientas.Buscar(ANombre, LFicha), ANombre);
    Result := TControladorHerramientaWeb.ModoDe(LFicha);
  end;

var
  LFicha: TFichaHerramienta;
  LLeen, LConfirman, LAgente: Integer;
begin
  Assert.AreEqual(Ord(mwLeer), Ord(Modo('search_code')));
  Assert.AreEqual(Ord(mwLeer), Ord(Modo('pantallas')));
  Assert.AreEqual(Ord(mwConfirmar), Ord(Modo('reanalizar_codigo')), 'escribe con riesgo medio');
  Assert.AreEqual(Ord(mwSoloAgente), Ord(Modo('bom_corregir')), 'riesgo crítico');
  Assert.AreEqual(Ord(mwSoloAgente), Ord(Modo('usar')));
  // Ninguna que ejecute procesos ni de riesgo crítico se puede lanzar desde la página.
  LLeen := 0;
  LConfirman := 0;
  LAgente := 0;
  for LFicha in TCatalogoHerramientas.Todas do
  begin
    case TControladorHerramientaWeb.ModoDe(LFicha) of
      mwLeer: Inc(LLeen);
      mwConfirmar: Inc(LConfirman);
    else
      Inc(LAgente);
    end;
    if (LFicha.Riesgo >= rrCritical) or (Pos('proceso:ejecutar', LFicha.Permisos) > 0) then
      Assert.AreEqual(Ord(mwSoloAgente), Ord(TControladorHerramientaWeb.ModoDe(LFicha)), LFicha.Nombre);
    if (TControladorHerramientaWeb.ModoDe(LFicha) = mwLeer) then
      Assert.IsFalse(rhEscribe in LFicha.Rasgos, LFicha.Nombre + ' escribe y se ejecutaría sin confirmar');
  end;
  Assert.IsTrue((LLeen > 0) and (LConfirman > 0) and (LAgente > 0));
end;

procedure TTestsControladoresWeb.LaPaginaGenericaArmaLosArgumentosDelEsquema;
var
  LEsquema, LArgumentos: TJSONObject;
begin
  LEsquema := TJSONObject.ParseJSONValue('{"type":"object","properties":{"root":{"type":"string"},' +
    '"limit":{"type":"integer"},"umbral":{"type":"number"},"detalle":{"type":"boolean"},"vacio":{"type":"string"},' +
    '"raro":{"type":"integer"}}}') as TJSONObject;
  try
    LArgumentos := TControladorHerramientaWeb.Argumentos(LEsquema,
      function(ACampo: string): string
      begin
        if ACampo = 'a_root' then
          Result := ' web '
        else if ACampo = 'a_limit' then
          Result := '15'
        else if ACampo = 'a_umbral' then
          Result := '0.5'
        else if ACampo = 'a_detalle' then
          Result := 'true'
        else if ACampo = 'a_raro' then
          Result := 'diez'
        else
          Result := '';
      end);
    try
      Assert.AreEqual('web', LArgumentos.GetValue<string>('root'));
      Assert.IsTrue(LArgumentos.GetValue('limit') is TJSONNumber, 'integer va como número');
      Assert.AreEqual(15, LArgumentos.GetValue<Integer>('limit'));
      Assert.IsTrue(LArgumentos.GetValue('umbral') is TJSONNumber);
      Assert.IsTrue(LArgumentos.GetValue<Boolean>('detalle'));
      Assert.IsNull(LArgumentos.GetValue('vacio'), 'lo vacío no se manda');
      Assert.AreEqual('diez', LArgumentos.GetValue<string>('raro'), 'lo que no es número va como texto: la herramienta lo dice');
    finally
      LArgumentos.Free;
    end;
  finally
    LEsquema.Free;
  end;
end;

procedure TTestsControladoresWeb.UnaSeccionCortadaPorElTiempoRecogeSuResultado;

  function Pedir(const AConsulta: string): string;
  var
    LPeticion: TPeticionFalsa;
    LRespuesta: TRespuestaFalsa;
  begin
    LPeticion := TPeticionFalsa.Crear('GET', '/resultado-pendiente', AConsulta, '');
    try
      LRespuesta := TRespuestaFalsa.Crear(LPeticion);
      try
        TControladorPaneles.Pendiente(LPeticion, LRespuesta);
        Result := LRespuesta.Content;
      finally
        LRespuesta.Free;
      end;
    finally
      LPeticion.Free;
    end;
  end;

var
  LId: Integer;
  LHtml: string;
begin
  Assert.AreEqual(7, TControladorPaneles.IdPendiente('Sigue en segundo plano: su resultado se guardará al acabar. ' +
    'Pídelo con resultado_pendiente id=7 (se guarda 60 min).'));
  Assert.AreEqual(0, TControladorPaneles.IdPendiente('No hay ningún resultado pendiente con id 7'));

  // Mientras sigue en marcha, la sección se vuelve a pedir sola.
  LId := TResultadosPendientes.Registrar('pantallas', 60);
  LHtml := Pedir('id=' + IntToStr(LId) + '&herramienta=pantallas&estilo=hw');
  Assert.IsTrue(Pos('hx-trigger="every 5s"', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('class="hw-texto"', LHtml) > 0, 'con las clases de la página que lo pidió: ' + LHtml);
  Assert.IsTrue(Pos('estilo=hw', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('sigue en marcha', LHtml) > 0, LHtml);
  // El estilo sale de una lista cerrada: lo que no está en ella no llega al HTML.
  LHtml := Pedir('id=' + IntToStr(LId) + '&herramienta=pantallas&estilo=%22%3E%3Cscript%3E');
  Assert.AreEqual(0, Pos('<script', LHtml), LHtml);
  Assert.IsTrue(Pos('class="asistente-texto"', LHtml) > 0, LHtml);
  Assert.IsTrue(TControladorPaneles.EsperaSiPendiente('... resultado_pendiente id=' + IntToStr(LId) + ' ...', 'x', True,
    'paneles', LHtml), 'el error de tiempo agotado se convierte en espera');
  Assert.IsTrue(Pos('/resultado-pendiente?id=' + IntToStr(LId), LHtml) > 0, LHtml);
  Assert.IsFalse(TControladorPaneles.EsperaSiPendiente('resultado_pendiente id=3', 'x', False, 'paneles', LHtml),
    'solo si es un error');
  // Al acabar, pinta el resultado (escapado) y deja de preguntar.
  TResultadosPendientes.Completar(LId, '{"content":[{"type":"text","text":"listo <b>"}]}');
  LHtml := Pedir('id=' + IntToStr(LId) + '&herramienta=pantallas');
  Assert.IsTrue(Pos('listo &lt;b&gt;', LHtml) > 0, LHtml);
  Assert.AreEqual(0, Pos('hx-trigger', LHtml), 'ya no pregunta más');
  // Se entrega una vez: después, ni resultado ni más preguntas.
  LHtml := Pedir('id=' + IntToStr(LId) + '&herramienta=pantallas');
  Assert.IsTrue(Pos('No hay ningún resultado pendiente', LHtml) > 0, LHtml);
  Assert.AreEqual(0, Pos('hx-trigger', LHtml));
end;

procedure TTestsControladoresWeb.UnaSeccionPendienteSigueEsperandoEnIngles;
var
  LId: Integer;
  LPeticion: TPeticionFalsa;
  LRespuesta: TRespuestaFalsa;
  LHtml: string;
begin
  // El panel sabe que sigue en marcha sin leer el texto de la respuesta: en inglés también se vuelve a pedir solo.
  TIdioma.FijarCarpeta(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\idioma')));
  TIdioma.FijarHilo('en');
  try
    LId := TResultadosPendientes.Registrar('pantallas', 60);
    LPeticion := TPeticionFalsa.Crear('GET', '/resultado-pendiente', 'id=' + IntToStr(LId) + '&herramienta=pantallas', '');
    try
      LRespuesta := TRespuestaFalsa.Crear(LPeticion);
      try
        TControladorPaneles.Pendiente(LPeticion, LRespuesta);
        LHtml := LRespuesta.Content;
      finally
        LRespuesta.Free;
      end;
    finally
      LPeticion.Free;
    end;
    Assert.IsTrue(Pos('is still running', LHtml) > 0, 'la respuesta sale en inglés: ' + LHtml);
    Assert.AreEqual(0, Pos('sigue en marcha', LHtml), LHtml);
    Assert.IsTrue(Pos('hx-trigger="every 5s"', LHtml) > 0, 'y se sigue preguntando: ' + LHtml);
  finally
    TIdioma.FijarHilo('');
    TIdioma.FijarCarpeta('');
    TResultadosPendientes.Vaciar;
  end;
end;

procedure TTestsControladoresWeb.ElVisorOfreceMostrarElArchivoEnElExplorador;
var
  LHtml: string;
begin
  // Por id, nunca por ruta: el servidor la saca de la base (POST /archivo/abrir, con la regla de CSRF de los POST).
  LHtml := TControladorVisor.Acciones(42, 'C:\proy\datos.txt', 'basico');
  Assert.IsTrue(Pos('hx-post="/archivo/abrir?id=42"', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('>Mostrar en el Explorador</a>', LHtml) > 0, LHtml);
  Assert.AreEqual(0, Pos('proy', LHtml), 'la ruta no va en el enlace: ' + LHtml);
  Assert.AreEqual(0, Pos('/dependencias', LHtml), 'sin calidad no hay enlaces de calidad: ' + LHtml);
  Assert.IsTrue(Pos('/diff?id=42', LHtml) > 0, LHtml);
  // Con calidad, una unidad añade sus dependencias, y el Explorador sigue el primero.
  LHtml := TControladorVisor.Acciones(42, 'C:\proy\Mi.Unidad.pas', 'todos');
  Assert.IsTrue(Pos('/dependencias?unidad=Mi.Unidad', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('/archivo/abrir?id=42', LHtml) < Pos('/dependencias', LHtml), LHtml);
  Assert.AreEqual(0, Pos('/archivo/editar', LHtml), 'sin editor no se ofrece abrirlo: ' + LHtml);
  // Con un editor, también por id y con la línea que se está viendo; con bds.exe se llama Delphi.
  LHtml := TControladorVisor.Acciones(42, 'C:\proy\Mi.Unidad.pas', 'basico', '"C:\RAD\bin\bds.exe" -pDelphi "{archivo}"', 17);
  Assert.IsTrue(Pos('hx-post="/archivo/editar?id=42&linea=17"', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('>Abrir en Delphi</a>', LHtml) > 0, LHtml);
  Assert.AreEqual(0, Pos('RAD', LHtml), 'ni la ruta del editor va en el enlace: ' + LHtml);
  LHtml := TControladorVisor.Acciones(42, 'C:\proy\notas.md', 'basico', 'code.exe "{archivo}"');
  Assert.IsTrue(Pos('hx-post="/archivo/editar?id=42"', LHtml) > 0, LHtml);
  Assert.IsTrue(Pos('>Abrir en el IDE</a>', LHtml) > 0, LHtml);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsControladoresWeb);

end.
