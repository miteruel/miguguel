// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ReglasTareas;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsReglasTareas = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SinPermisoOSinListaBlancaNoSePide;
    [Test] procedure SoloRepositoriosRecibidosYSinRutas;
    [Test] procedure LaEstaDentroNoSeDejaEngañar;
    [Test] procedure LosComandosSonOrdenesFijas;
    [Test] procedure LasTareasDeOllamaSonOrdenesFijasQueConservanLosModelos;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Nucleo.TareasGugu;

procedure TTestsReglasTareas.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-reglas-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'miproy'));
end;

procedure TTestsReglasTareas.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsReglasTareas.SinPermisoOSinListaBlancaNoSePide;
var
  LBlanca: TArray<string>;
begin
  LBlanca := ['docker-version'];
  Assert.IsTrue(TTareasGuguNucleo.Motivo('docker-version', 'miproy', FCarpeta, False, LBlanca) <> '',
    'PermitirEjecucion=0 lo bloquea todo');
  Assert.IsTrue(TTareasGuguNucleo.Motivo('docker-build', 'miproy', FCarpeta, True, LBlanca) <> '',
    'una tarea que no está en la lista blanca');
  Assert.IsTrue(TTareasGuguNucleo.Motivo('borrar-todo', 'miproy', FCarpeta, True, LBlanca) <> '',
    'una tarea inventada');
  Assert.AreEqual('', TTareasGuguNucleo.Motivo('docker-version', 'miproy', FCarpeta, True, LBlanca));
end;

procedure TTestsReglasTareas.SoloRepositoriosRecibidosYSinRutas;
var
  LBlanca: TArray<string>;
begin
  LBlanca := ['docker-build'];
  Assert.AreEqual('', TTareasGuguNucleo.Motivo('docker-build', 'no-existe', FCarpeta, True, LBlanca), 'si falta, se descarga al aprobar');
  Assert.IsTrue(TTareasGuguNucleo.Motivo('docker-build', '..\miproy', FCarpeta, True, LBlanca) <> '');
  Assert.IsTrue(TTareasGuguNucleo.Motivo('docker-build', 'E:\miproy', FCarpeta, True, LBlanca) <> '');
  Assert.IsTrue(TTareasGuguNucleo.Motivo('docker-build', '', FCarpeta, True, LBlanca) <> '');
  Assert.AreEqual('', TTareasGuguNucleo.Motivo('docker-build', 'miproy', FCarpeta, True, LBlanca));
end;

procedure TTestsReglasTareas.LaEstaDentroNoSeDejaEngañar;
var
  LCarpeta: string;
begin
  LCarpeta := 'E:\recibidos';
  Assert.IsTrue(TTareasGuguNucleo.EstaDentro('E:\recibidos\miproy', LCarpeta));
  Assert.IsTrue(TTareasGuguNucleo.EstaDentro('e:\RECIBIDOS\miproy', LCarpeta), 'sin distinguir mayúsculas');
  Assert.IsFalse(TTareasGuguNucleo.EstaDentro('E:\recibidos-otro\miproy', LCarpeta), 'prefijo parecido');
  Assert.IsFalse(TTareasGuguNucleo.EstaDentro('E:\recibidos\..\secreto', LCarpeta), 'salir con ..');
end;

procedure TTestsReglasTareas.LosComandosSonOrdenesFijas;
var
  LOrden: string;
begin
  LOrden := TTareasGuguNucleo.Comando(TTareasGuguNucleo.DockerBuild, 'E:\r', 'E:\r');
  Assert.IsTrue(Pos('docker compose -f docker\docker-compose.yml --profile completo --profile mcp build', LOrden) > 0,
    'sin perfiles el build no construye ningún servicio');
  Assert.IsTrue(Pos('CODIGO_DIR=E:\r', LOrden) > 0, 'compose necesita CODIGO_DIR');
  LOrden := TTareasGuguNucleo.Comando(TTareasGuguNucleo.WinePrueba, 'E:\r', 'E:\r');
  Assert.IsTrue(Pos('--entrypoint wine mcp --version', LOrden) > 0);
  Assert.AreEqual('', TTareasGuguNucleo.Comando('no-existe', 'E:\r', 'E:\r'), 'sin tarea conocida no hay orden');
  LOrden := TTareasGuguNucleo.Comando(TTareasGuguNucleo.RepoListar, 'E:\r', 'E:\r');
  Assert.AreEqual('dir /a /b && echo --- docker && dir /a /b docker', LOrden, 'repo-listar solo lista la carpeta del repositorio');
  Assert.IsTrue(TTareasGuguNucleo.Conocida('repo-listar'));
  Assert.AreEqual('docker ps -a && echo --- && docker images', TTareasGuguNucleo.Comando(TTareasGuguNucleo.DockerEstado, 'E:\r', 'E:\r'));
  LOrden := TTareasGuguNucleo.Comando(TTareasGuguNucleo.DockerLogs, 'E:\r', 'E:\r');
  Assert.IsTrue(Pos('--profile completo logs --tail 100 completo', LOrden) > 0, 'logs del servicio completo');
  Assert.IsTrue(Pos('CODIGO_DIR=E:\r', LOrden) > 0, 'compose necesita CODIGO_DIR también para logs');
  Assert.IsTrue(TTareasGuguNucleo.Conocida('docker-logs') and TTareasGuguNucleo.Conocida('docker-estado'));
  Assert.AreEqual(16, Integer(Length(TTareasGuguNucleo.Todas)), 'el formulario lista las dieciseis tareas');
  Assert.AreEqual('dir /a /b', TTareasGuguNucleo.Comando(TTareasGuguNucleo.RepoActualizar, 'E:\r', 'E:\r'));
  LOrden := TTareasGuguNucleo.Comando(TTareasGuguNucleo.DockerReiniciar, 'E:\r', 'E:\r');
  Assert.IsTrue(Pos('--profile completo restart completo', LOrden) > 0);
  LOrden := TTareasGuguNucleo.Comando(TTareasGuguNucleo.DockerLimpiar, 'E:\r', 'E:\r');
  Assert.IsTrue(Pos('--profile completo --profile mcp down -v', LOrden) > 0, 'limpiar borra volúmenes con todos los perfiles');
  Assert.AreEqual('call construir.cmd salida-basico basico', TTareasGuguNucleo.Comando(TTareasGuguNucleo.CompilarBasico, 'E:\r', 'E:\r'));
  Assert.AreEqual('call probar.cmd', TTareasGuguNucleo.Comando(TTareasGuguNucleo.ProbarTests, 'E:\r', 'E:\r'));
  Assert.IsTrue(TTareasGuguNucleo.Conocida('repo-actualizar') and TTareasGuguNucleo.Conocida('docker-reiniciar') and
    TTareasGuguNucleo.Conocida('docker-limpiar') and TTareasGuguNucleo.Conocida('compilar-basico') and
    TTareasGuguNucleo.Conocida('probar'));
end;

procedure TTestsReglasTareas.LasTareasDeOllamaSonOrdenesFijasQueConservanLosModelos;
var
  LGpu, LCpu, LEstado: string;
begin
  Assert.IsTrue(TTareasGuguNucleo.Conocida('ollama-actualizar') and TTareasGuguNucleo.Conocida('ollama-actualizar-cpu') and
    TTareasGuguNucleo.Conocida('ollama-estado'));
  LGpu := TTareasGuguNucleo.Comando(TTareasGuguNucleo.OllamaActualizar, 'E:\r', 'E:\r');
  LCpu := TTareasGuguNucleo.Comando(TTareasGuguNucleo.OllamaActualizarCpu, 'E:\r', 'E:\r');
  LEstado := TTareasGuguNucleo.Comando(TTareasGuguNucleo.OllamaEstado, 'E:\r', 'E:\r');
  Assert.IsTrue(Pos('--gpus=all', LGpu) > 0, 'la principal usa la GPU');
  Assert.IsTrue(Pos('--gpus', LCpu) = 0, 'la variante de CPU no pide GPU');
  Assert.AreEqual(StringReplace(LGpu, '--gpus=all ', '', []), LCpu, 'solo se diferencian en la GPU');
  Assert.IsTrue(Pos('docker pull ollama/ollama:latest', LGpu) = 1, 'primero se descarga la imagen');
  Assert.IsTrue(Pos('docker pull', LGpu) < Pos('docker rm -f miguguel-ollama', LGpu),
    'el contenedor que funciona no se toca si la descarga falla');
  Assert.IsTrue(Pos('-v ollama:/root/.ollama', LGpu) > 0, 'los modelos van en el volumen de la instalación anterior');
  Assert.IsTrue(Pos('-p 127.0.0.1:11434:11434', LGpu) > 0, 'Ollama solo escucha en local');
  Assert.IsTrue(Pos('--restart unless-stopped', LGpu) > 0);
  Assert.IsTrue((Pos(' down', LGpu) = 0) and (Pos('volume rm', LGpu) = 0) and (Pos('prune', LGpu) = 0),
    'nunca borra el volumen de modelos');
  Assert.IsTrue(Pos('compose', LGpu) = 0, 'sin compose: docker-down y docker-limpiar no pueden tocar su volumen');
  Assert.IsTrue((Pos('ollama pull', LGpu) = 0) and (Pos('E:\r', LGpu) = 0), 'nada de la pareja entra en la orden');
  Assert.IsTrue((Pos('docker ps -a --filter name=miguguel-ollama', LEstado) = 1) and (Pos('ollama list', LEstado) > 0) and
    (Pos('nvidia-smi', LEstado) > 0), 'el informe muestra contenedor, modelos y GPU');
  Assert.IsTrue((Pos('rm ', LEstado) = 0) and (Pos('pull', LEstado) = 0) and (Pos('run', LEstado) = 0) and
    (Pos('restart', LEstado) = 0), 'ollama-estado solo lee');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsReglasTareas);

end.
