// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Configuracion;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsConfiguracion = class
  strict private
    FCarpeta: string;
    FIni: string;
    procedure EscribirIni(const ALineas: TArray<string>);
  public
    [Setup]
    procedure Preparar;
    [Test]
    procedure TuGuguelCarpetaVaciaUsaLaDeSiempreYSiNoLaDelIni;
    [Test]
    procedure PythonExeVacioPorDefectoYRelativoAlIni;
    [TearDown]
    procedure Limpiar;

    [Test]
    procedure CreaIniConValoresPorDefectoSiNoExiste;
    [Test]
    procedure LeeLosValoresDelIni;
    [Test]
    procedure RechazaUnPuertoFueraDeRango;
    [Test]
    procedure RafagasVienenApagadasYSeValidan;
    [Test]
    procedure PastreeVieneApagadoYAutorizaPorNombre;
    [Test]
    procedure RegistroMcpVieneApagadoYSeValida;
    [Test]
    procedure SeparaLasExclusionesIgnorandoVacios;
    [Test]
    procedure GuardarClavesConservaComentariosYSangria;
    [Test]
    procedure GuardarClavesConservaElBom;
    [Test]
    procedure SiNoSePuedeGuardarElIniQuedaComoEstaba;
    [Test]
    procedure ReposRecepcionYTareasSeLeen;
    [Test]
    procedure ReposMalFormadosSeRechazan;
    [Test]
    procedure DecisionVieneApagadaYSeValida;
    [Test]
    procedure McpHerramientasAnunciaLasEsencialesPorDefectoYSeValida;
    [Test]
    procedure LosEncargosVienenApagados;
    [Test]
    procedure BitacoraDiasValeNoventaPorDefectoYTieneRango;
    [Test]
    procedure McpMaxCaracteresVieneApagadoYSeValida;
    [Test]
    procedure IdiomaVieneEnEspanolYSeValida;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Nucleo.EscrituraSegura,
  MiGuguel.Nucleo.TuGuguel;

procedure TTestsConfiguracion.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-cfg-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  FIni := TPath.Combine(FCarpeta, TConfiguracion.NombreArchivoIni);
end;

procedure TTestsConfiguracion.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsConfiguracion.EscribirIni(const ALineas: TArray<string>);
begin
  TFile.WriteAllLines(FIni, ALineas, TEncoding.UTF8);
end;

procedure TTestsConfiguracion.GuardarClavesConservaComentariosYSangria;
var
  LBytes: TBytes;
  LLineas: TArray<string>;
begin
  // Sin BOM, como el MiGuguel.ini del repositorio.
  TFile.WriteAllBytes(FIni, TEncoding.UTF8.GetBytes(
    '; Configuración de prueba' + sLineBreak +
    '[General]' + sLineBreak +
    '; Puerto HTTP' + sLineBreak +
    'Puerto=9090' + sLineBreak +
    ' ResumenesActivos = 0' + sLineBreak +
    sLineBreak +
    '[Otra]' + sLineBreak +
    'X=1' + sLineBreak));

  TConfiguracion.GuardarClaves(FIni, ['ResumenesActivos', 'ProveedorChat'], ['1', 'makerai']);

  LBytes := TFile.ReadAllBytes(FIni);
  Assert.IsFalse((Length(LBytes) >= 3) and (LBytes[0] = $EF), 'no añade BOM si no lo tenía');
  LLineas := TFile.ReadAllLines(FIni, TEncoding.UTF8);
  Assert.AreEqual('; Configuración de prueba', LLineas[0], 'conserva el comentario de cabecera');
  Assert.AreEqual('; Puerto HTTP', LLineas[2], 'conserva los comentarios de la sección');
  Assert.AreEqual('Puerto=9090', LLineas[3], 'no toca las demás claves');
  Assert.AreEqual(' ResumenesActivos = 1', LLineas[4], 'cambia solo el valor y respeta la sangría');
  Assert.AreEqual('ProveedorChat=makerai', LLineas[5], 'la clave nueva va al final de [General]');
  Assert.AreEqual('[Otra]', LLineas[7], 'las demás secciones siguen igual');
  Assert.AreEqual('X=1', LLineas[8]);
end;

procedure TTestsConfiguracion.GuardarClavesConservaElBom;
var
  LBytes: TBytes;
begin
  TFile.WriteAllText(FIni, '[General]' + sLineBreak + 'Puerto=9090' + sLineBreak, TEncoding.UTF8);
  TConfiguracion.GuardarClaves(FIni, ['Puerto'], ['9191']);
  LBytes := TFile.ReadAllBytes(FIni);
  Assert.IsTrue((LBytes[0] = $EF) and (LBytes[1] = $BB) and (LBytes[2] = $BF), 'conserva el BOM');
  Assert.IsFalse(LBytes[3] = $EF, 'sin un segundo BOM');
  Assert.AreEqual('Puerto=9191', TFile.ReadAllLines(FIni, TEncoding.UTF8)[1]);
end;

procedure TTestsConfiguracion.SiNoSePuedeGuardarElIniQuedaComoEstaba;
var
  LAbierto: TFileStream;
  LTemporal: string;
begin
  LTemporal := FIni + TEscrituraSegura.Sufijo;
  EscribirIni(['[General]', 'Puerto=9090']);
  // Un temporal de un corte anterior no estorba.
  TFile.WriteAllText(LTemporal, 'a medias');
  TConfiguracion.GuardarClaves(FIni, ['Puerto'], ['9191']);
  Assert.AreEqual('Puerto=9191', TFile.ReadAllLines(FIni, TEncoding.UTF8)[1]);
  Assert.IsFalse(TFile.Exists(LTemporal), 'no deja el temporal');

  LAbierto := TFileStream.Create(FIni, fmOpenRead or fmShareDenyWrite);
  try
    Assert.WillRaise(
      procedure
      begin
        TConfiguracion.GuardarClaves(FIni, ['Puerto'], ['9292']);
      end, EInOutError);
  finally
    LAbierto.Free;
  end;
  Assert.AreEqual('Puerto=9191', TFile.ReadAllLines(FIni, TEncoding.UTF8)[1], 'queda el de antes');
  Assert.IsFalse(TFile.Exists(LTemporal), 'tampoco al fallar');
end;

procedure TTestsConfiguracion.CreaIniConValoresPorDefectoSiNoExiste;
var
  LConfig: TConfiguracion;
begin
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.IsTrue(TFile.Exists(FIni), 'Debe crear MiGuguel.ini');
    Assert.AreEqual(8080, LConfig.Puerto);
    Assert.AreEqual(2, LConfig.MaxTrabajosSimultaneos);
    Assert.AreEqual(2, LConfig.TamanoMaximoMB);
    Assert.AreEqual(Int64(2097152), LConfig.TamanoMaximoBytes);
    Assert.AreEqual(8, Integer(Length(LConfig.ExclusionesPorDefecto)));
    // Una petición a la vez: con 2, la segunda esperaba en la cola de Ollama y agotaba el tiempo de respuesta.
    Assert.AreEqual(1, LConfig.OllamaSimultaneas, 'por defecto, una llamada a Ollama a la vez');
  finally
    LConfig.Free;
  end;
end;

procedure TTestsConfiguracion.PythonExeVacioPorDefectoYRelativoAlIni;
var
  LConfig: TConfiguracion;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual('', LConfig.PythonExe, 'por defecto vacía: el python.exe del PATH');
  finally
    LConfig.Free;
  end;
  EscribirIni(['[General]', 'PythonExe=py\python.exe']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual(TPath.GetFullPath(TPath.Combine(FCarpeta, 'py\python.exe')), LConfig.PythonExe);
  finally
    LConfig.Free;
  end;
end;

procedure TTestsConfiguracion.TuGuguelCarpetaVaciaUsaLaDeSiempreYSiNoLaDelIni;
var
  LConfig: TConfiguracion;
  LAnterior: TConfiguracion;
  LFijada: string;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual('', LConfig.TuGuguelCarpeta, 'por defecto vacía');
  finally
    LConfig.Free;
  end;
  // Relativa al .ini, y TTuGuguel la usa si nadie fijó otra a mano.
  EscribirIni(['[General]', 'TuGuguelCarpeta=proyectos']);
  LConfig := TConfiguracion.Create(FIni);
  LAnterior := TEntorno.Configuracion;
  LFijada := '';
  try
    Assert.AreEqual(TPath.GetFullPath(TPath.Combine(FCarpeta, 'proyectos')), LConfig.TuGuguelCarpeta);
    TEntorno.FijarConfiguracion(LConfig);
    TTuGuguel.FijarCarpeta('');
    Assert.AreEqual(LConfig.TuGuguelCarpeta, TTuGuguel.Carpeta, 'sin carpeta fijada, la del .ini');
    TEntorno.FijarConfiguracion(nil);
    Assert.AreEqual('E:\proyectos-tuguguel', TTuGuguel.Carpeta, 'sin configuración, la de siempre');
  finally
    TEntorno.FijarConfiguracion(LAnterior);
    LConfig.Free;
  end;
end;

procedure TTestsConfiguracion.LeeLosValoresDelIni;
var
  LConfig: TConfiguracion;
begin
  EscribirIni([
    '[General]',
    'Puerto=9090',
    'RutaBaseDatos=datos\prueba.db',
    'MaxTrabajosSimultaneos=4',
    'TamanoMaximoMB=5',
    'Exclusiones=bin, obj ,,lib',
    'RutaSQLite=C:\dll\sqlite3.dll']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual(9090, LConfig.Puerto);
    Assert.AreEqual(TPath.GetFullPath(TPath.Combine(FCarpeta, 'datos\prueba.db')), LConfig.RutaBaseDatos);
    Assert.AreEqual(4, LConfig.MaxTrabajosSimultaneos);
    Assert.AreEqual(5, LConfig.TamanoMaximoMB);
    Assert.AreEqual(Int64(5 * 1024 * 1024), LConfig.TamanoMaximoBytes);
    Assert.AreEqual('C:\dll\sqlite3.dll', LConfig.RutaSQLite, 'Una ruta absoluta se respeta tal cual');
  finally
    LConfig.Free;
  end;
end;

procedure TTestsConfiguracion.RechazaUnPuertoFueraDeRango;
var
  LConfig: TConfiguracion;
  LRechazado: Boolean;
begin
  EscribirIni(['[General]', 'Puerto=70000']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'Un puerto 70000 debe rechazarse con EConfiguracionInvalida');
end;

procedure TTestsConfiguracion.RegistroMcpVieneApagadoYSeValida;
var
  LConfig: TConfiguracion;
  LRechazado: Boolean;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.IsFalse(LConfig.McpRegistro, 'por defecto no se guarda nada');
    Assert.AreEqual(30, LConfig.McpRegistroDias);
    Assert.AreEqual(20000, LConfig.McpRegistroMaxCaracteres);
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'McpRegistro=1', 'McpRegistroDias=7', 'McpRegistroMaxCaracteres=500']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.IsTrue(LConfig.McpRegistro);
    Assert.AreEqual(7, LConfig.McpRegistroDias);
    Assert.AreEqual(500, LConfig.McpRegistroMaxCaracteres);
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'McpRegistroDias=0']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'McpRegistroDias=0 está fuera de rango');
end;

procedure TTestsConfiguracion.ReposRecepcionYTareasSeLeen;
var
  LConfig: TConfiguracion;
begin
  EscribirIni([
    '[General]',
    'CarpetaRecepcion=E:\recibidos',
    'ReposGugu=miproyecto=E:\proy\a; otro = E:\proy\b;',
    'TareasGugu=docker-build,wine-prueba',
    'TareasAutomaticas=0']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual('E:\recibidos', LConfig.CarpetaRecepcion);
    Assert.AreEqual(2, Integer(Length(LConfig.ReposGugu)), 'los vacíos entre ; se ignoran');
    Assert.AreEqual('miproyecto', LConfig.ReposGugu[0].Nombre);
    Assert.AreEqual('E:\proy\b', LConfig.ReposGugu[1].Ruta, 'se recortan los espacios');
    Assert.AreEqual(2, Integer(Length(LConfig.TareasGugu)));
    Assert.IsFalse(LConfig.TareasAutomaticas, 'por defecto se aprueban las tareas');
  finally
    LConfig.Free;
  end;
end;

procedure TTestsConfiguracion.McpMaxCaracteresVieneApagadoYSeValida;
var
  LConfig: TConfiguracion;
  LRechazado: Boolean;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual(0, LConfig.McpMaxCaracteres, 'sin la clave no se recorta nada');
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'McpMaxCaracteres=25000']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual(25000, LConfig.McpMaxCaracteres);
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'McpMaxCaracteres=-1']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'un valor negativo se rechaza');
end;

procedure TTestsConfiguracion.LosEncargosVienenApagados;
var
  LConfig: TConfiguracion;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual('', LConfig.EncargosTrabajos, 'sin decirlo la persona, no se guarda ningún diálogo');
    Assert.AreEqual(365, LConfig.EncargosDias);
    Assert.AreEqual(0, LConfig.EncargosFotosDias, 'ni el contenido de ningún archivo');
    Assert.AreEqual('', LConfig.ProyectosWebCarpeta, 'sin carpeta, no se pregunta nada a GitHub');
    Assert.AreEqual('', LConfig.PreciosTokens, 'sin precios no se estima ningún coste');
  finally
    LConfig.Free;
  end;
end;

procedure TTestsConfiguracion.BitacoraDiasValeNoventaPorDefectoYTieneRango;
var
  LConfig: TConfiguracion;
  LRechazado: Boolean;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual(90, LConfig.BitacoraDias);
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'BitacoraDias=0']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'con 0 la bitácora no se purgaría nunca: el mínimo es 1');
end;

procedure TTestsConfiguracion.McpHerramientasAnunciaLasEsencialesPorDefectoYSeValida;
var
  LConfig: TConfiguracion;
  LRechazado: Boolean;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual('esenciales', LConfig.McpHerramientas,
      'sin la clave se anuncian las esenciales: la lista completa cuesta un 20 % más de tokens por sesión');
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'McpHerramientas=Todas']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual('todas', LConfig.McpHerramientas);
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'McpHerramientas=pocas']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'un valor que no es todas ni esenciales se rechaza');
end;

procedure TTestsConfiguracion.ReposMalFormadosSeRechazan;
var
  LConfig: TConfiguracion;
begin
  EscribirIni(['[General]', 'ReposGugu=sin-igual']);
  Assert.WillRaise(procedure begin LConfig := TConfiguracion.Create(FIni); LConfig.Free; end, EConfiguracionInvalida, 'sin =');
  EscribirIni(['[General]', 'ReposGugu=Nombre Malo=E:\x']);
  Assert.WillRaise(procedure begin LConfig := TConfiguracion.Create(FIni); LConfig.Free; end, EConfiguracionInvalida, 'nombre con espacios');
  EscribirIni(['[General]', 'ReposGugu=bien=relativa\ruta']);
  Assert.WillRaise(procedure begin LConfig := TConfiguracion.Create(FIni); LConfig.Free; end, EConfiguracionInvalida, 'ruta relativa');
  EscribirIni(['[General]', 'PreciosTokens=claude-x=4/20']);
  Assert.WillRaise(procedure begin LConfig := TConfiguracion.Create(FIni); LConfig.Free; end, EConfiguracionInvalida, 'faltan precios');
  EscribirIni(['[General]', 'CarpetaRecepcion=recibidos']);
  Assert.WillRaise(procedure begin LConfig := TConfiguracion.Create(FIni); LConfig.Free; end, EConfiguracionInvalida, 'recepción relativa');
end;

procedure TTestsConfiguracion.RafagasVienenApagadasYSeValidan;
var
  LConfig: TConfiguracion;
  LRechazado: Boolean;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.IsFalse(LConfig.ResumenesDocumentos, 'los documentos no se resumen por defecto');
    Assert.AreEqual('', LConfig.ComprobacionTrabajos, 'la comprobación desde MCP está apagada por defecto');
    Assert.AreEqual(20, LConfig.ComprobacionMinutosMax);
    Assert.AreEqual(60, LConfig.ComprobacionEnfriamientoSeg);
    Assert.IsFalse(LConfig.ScriptsDesdeWeb, 'la web no lanza scripts por defecto');
    Assert.IsFalse(LConfig.TrabajoAutorizadoParaComprobar('miguguel'), 'sin ComprobacionTrabajos no se autoriza ninguno');
    Assert.AreEqual(0, LConfig.ResumenesRafaga, 'sin ráfagas por defecto');
    Assert.IsFalse(LConfig.ResumenesPorTramos, 'sin tramos por defecto');
    Assert.AreEqual(8, LConfig.ResumenesMaxTramos);
    Assert.AreEqual(2500, LConfig.ResumenesTamanoTramo);
    Assert.AreEqual(400, LConfig.ResumenesMaxCaracteres, 'los resúmenes caben en 400 por defecto');
    Assert.AreEqual(30, LConfig.ResumenesDescansoSeg);
    Assert.AreEqual(0, LConfig.EmbeddingsRafaga);
    Assert.AreEqual(30, LConfig.EmbeddingsDescansoSeg);
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'ResumenesRafaga=10', 'ResumenesDescansoSeg=30', 'EmbeddingsRafaga=100',
    'EmbeddingsDescansoSeg=45']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual(10, LConfig.ResumenesRafaga);
    Assert.AreEqual(30, LConfig.ResumenesDescansoSeg);
    Assert.AreEqual(100, LConfig.EmbeddingsRafaga);
    Assert.AreEqual(45, LConfig.EmbeddingsDescansoSeg);
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'EmbeddingsDescansoSeg=0']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'un descanso de 0 segundos está fuera de rango');

  EscribirIni(['[General]', 'ComprobacionTrabajos= miguguel , otro ', 'ComprobacionMinutosMax=45',
    'ComprobacionEnfriamientoSeg=0', 'ScriptsDesdeWeb=1']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual('miguguel , otro', LConfig.ComprobacionTrabajos, 'se recorta; la separación en nombres es de quien lo usa');
    Assert.IsTrue(LConfig.ScriptsDesdeWeb);
    Assert.IsTrue(LConfig.TrabajoAutorizadoParaComprobar('MiGuguel'), 'sin distinguir mayúsculas');
    Assert.IsTrue(LConfig.TrabajoAutorizadoParaComprobar('otro'), 'los nombres se recortan');
    Assert.IsFalse(LConfig.TrabajoAutorizadoParaComprobar('migu'), 'el nombre tiene que ser entero');
    Assert.IsFalse(LConfig.TrabajoAutorizadoParaComprobar(''), 'un nombre vacío no autoriza nada');
    Assert.AreEqual(45, LConfig.ComprobacionMinutosMax);
    Assert.AreEqual(0, LConfig.ComprobacionEnfriamientoSeg, 'sin enfriamiento es válido');
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'ResumenesPorTramos=1', 'ResumenesMaxTramos=3', 'ResumenesTamanoTramo=1500']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.IsTrue(LConfig.ResumenesPorTramos);
    Assert.AreEqual(3, LConfig.ResumenesMaxTramos);
    Assert.AreEqual(1500, LConfig.ResumenesTamanoTramo);
  finally
    LConfig.Free;
  end;
  EscribirIni(['[General]', 'ResumenesMaxCaracteres=700']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual(700, LConfig.ResumenesMaxCaracteres);
  finally
    LConfig.Free;
  end;
  EscribirIni(['[General]', 'ResumenesMaxCaracteres=100']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'un resumen de menos de 200 caracteres no vale');
  EscribirIni(['[General]', 'ResumenesMaxTramos=1']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'un máximo de un tramo no vale: el mínimo es 2');
  EscribirIni(['[General]', 'ComprobacionMinutosMax=0']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'un límite de 0 minutos está fuera de rango');
end;

procedure TTestsConfiguracion.SeparaLasExclusionesIgnorandoVacios;
var
  LConfig: TConfiguracion;
begin
  EscribirIni(['[General]', 'Exclusiones=bin, obj ,,lib']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual(3, Integer(Length(LConfig.ExclusionesPorDefecto)));
    Assert.AreEqual('bin', LConfig.ExclusionesPorDefecto[0]);
    Assert.AreEqual('obj', LConfig.ExclusionesPorDefecto[1]);
    Assert.AreEqual('lib', LConfig.ExclusionesPorDefecto[2]);
  finally
    LConfig.Free;
  end;
end;

procedure TTestsConfiguracion.DecisionVieneApagadaYSeValida;
var
  LConfig: TConfiguracion;
  LRechazado: Boolean;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.IsFalse(LConfig.DecisionActiva, 'los modelos de decisión vienen apagados');
    Assert.AreEqual('d1:3b', LConfig.DecisionModelo);
    Assert.AreEqual(55, LConfig.DecisionConfianzaMinima);
  finally
    LConfig.Free;
  end;
  EscribirIni(['[General]', 'DecisionActiva=1', 'DecisionModelo=  tev1:0.8b ', 'DecisionConfianzaMinima=70']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.IsTrue(LConfig.DecisionActiva);
    Assert.AreEqual('tev1:0.8b', LConfig.DecisionModelo, 'se recorta');
    Assert.AreEqual(70, LConfig.DecisionConfianzaMinima);
  finally
    LConfig.Free;
  end;
  EscribirIni(['[General]', 'DecisionModelo=']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual('d1:3b', LConfig.DecisionModelo, 'vacío vuelve al de por defecto');
  finally
    LConfig.Free;
  end;
  EscribirIni(['[General]', 'DecisionConfianzaMinima=101']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'la confianza mínima es un porcentaje');
end;

procedure TTestsConfiguracion.PastreeVieneApagadoYAutorizaPorNombre;
var
  LConfig: TConfiguracion;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.IsFalse(LConfig.PastreeActivo, 'el plugin pastree está apagado por defecto');
    Assert.AreEqual('', LConfig.PastreeExe);
    Assert.AreEqual('', LConfig.PastreeTrabajos);
    Assert.AreEqual(120, LConfig.PastreeTiempoMaxSeg);
    Assert.AreEqual(10, LConfig.PastreeVivoMin, 'pastree sigue abierto 10 minutos sin uso por defecto');
    Assert.IsFalse(LConfig.GuguLlmCifrado, 'el cifrado de GuGu-LLM está apagado por defecto');
    Assert.IsFalse(LConfig.TrabajoAutorizadoParaPastree('miguguel'), 'sin PastreeTrabajos no se autoriza ninguno');
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'PastreeActivo=1', 'PastreeExe= C:\herramientas\pastree-mcp.exe ', 'PastreeTrabajos= miguguel , otro ',
    'PastreeTiempoMaxSeg=30', 'PastreeVivoMin=0', 'GuguLlmCifrado=1']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.IsTrue(LConfig.PastreeActivo);
    Assert.AreEqual(0, LConfig.PastreeVivoMin, '0: un proceso por llamada');
    Assert.IsTrue(LConfig.GuguLlmCifrado);
    Assert.AreEqual('C:\herramientas\pastree-mcp.exe', LConfig.PastreeExe, 'la ruta se recorta');
    Assert.AreEqual(30, LConfig.PastreeTiempoMaxSeg);
    Assert.IsTrue(LConfig.TrabajoAutorizadoParaPastree('MiGuguel'), 'sin distinguir mayúsculas');
    Assert.IsTrue(LConfig.TrabajoAutorizadoParaPastree('otro'), 'los nombres se recortan');
    Assert.IsFalse(LConfig.TrabajoAutorizadoParaPastree('migu'), 'el nombre tiene que ser entero');
    Assert.IsFalse(LConfig.TrabajoAutorizadoParaPastree(''), 'un nombre vacío no autoriza nada');
  finally
    LConfig.Free;
  end;

  EscribirIni(['[General]', 'PastreeVivoMin=121']);
  Assert.WillRaise(
    procedure
    begin
      TConfiguracion.Create(FIni).Free;
    end, EConfiguracionInvalida, 'más de 120 minutos se rechaza');
end;
procedure TTestsConfiguracion.IdiomaVieneEnEspanolYSeValida;
var
  LConfig: TConfiguracion;
  LRechazado: Boolean;
begin
  EscribirIni(['[General]']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual('es', LConfig.Idioma, 'sin la clave, en español');
  finally
    LConfig.Free;
  end;
  EscribirIni(['[General]', 'Idioma=EN']);
  LConfig := TConfiguracion.Create(FIni);
  try
    Assert.AreEqual('en', LConfig.Idioma, 'se pasa a minúsculas');
  finally
    LConfig.Free;
  end;
  EscribirIni(['[General]', 'Idioma=..\en']);
  LRechazado := False;
  try
    LConfig := TConfiguracion.Create(FIni);
    LConfig.Free;
  except
    on EConfiguracionInvalida do
      LRechazado := True;
  end;
  Assert.IsTrue(LRechazado, 'un valor que no es un código se rechaza');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsConfiguracion);

end.
