// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.TareasGugu;

// Tareas que las parejas piden a este ordenador. Solo se ejecutan órdenes fijas de esta unidad, sobre un repositorio
// recibido en CarpetaRecepcion. Las reglas (lista blanca, permiso y carpeta) son funciones puras, para poder probarlas.

interface

uses
  System.SysUtils;

type
  TTareasGuguNucleo = class sealed
  public const
    DockerVersion = 'docker-version';
    DockerBuild = 'docker-build';
    WinePrueba = 'wine-prueba';
    DockerUp = 'docker-up';
    DockerDown = 'docker-down';
    // Solo lista la carpeta del repositorio recibido (sin rutas de la pareja): sirve para ver qué llegó.
    RepoListar = 'repo-listar';
    // Solo lectura: qué contenedores y imágenes hay, y los últimos logs del servicio completo.
    DockerEstado = 'docker-estado';
    DockerLogs = 'docker-logs';
    // Copia: se borra la carpeta del repositorio y se vuelve a descargar de la pareja antes de listarla.
    RepoActualizar = 'repo-actualizar';
    DockerReiniciar = 'docker-reiniciar';
    // Destructiva: borra también el volumen de datos de MiGuguel (los trabajos indexados). Solo si la pareja lo aprueba.
    DockerLimpiar = 'docker-limpiar';
    // Ollama en un contenedor propio (miguguel-ollama, con sus modelos en el volumen ollama, el de la instalación anterior). Actualizar descarga la
    // imagen y solo después sustituye el contenedor: los modelos se conservan. Solo escucha en 127.0.0.1. No usa compose, así
    // que ni docker-down ni docker-limpiar tocan ese volumen.
    OllamaActualizar = 'ollama-actualizar';
    OllamaActualizarCpu = 'ollama-actualizar-cpu';
    // Solo lectura: contenedor, versión de Ollama, modelos descargados y GPU que ve el contenedor.
    OllamaEstado = 'ollama-estado';
    // Compila el perfil básico y ejecuta los tests: necesitan RAD Studio en la pareja.
    CompilarBasico = 'compilar-basico';
    ProbarTests = 'probar';
    TiempoMaximoMs = 3600000;
  public
    /// <summary>True si el nombre es una de las tareas que existen.</summary>
    class function Conocida(const ANombre: string): Boolean; static;
    /// <summary>Motivo por el que no se puede pedir la tarea, o vacío si se puede. Pura: no toca disco ni base.</summary>
    class function Motivo(const ATarea, ARepo, ACarpetaRecepcion: string; APermitirEjecucion: Boolean;
      const AListaBlanca: TArray<string>): string; static;
    /// <summary>Orden de consola de la tarea sobre la carpeta del repositorio. Solo lleva órdenes fijas.</summary>
    class function Comando(const ATarea, ARutaRepo, ACodigoDir: string): string; static;
    /// <summary>Nombres de todas las tareas que existen, en el orden del panel.</summary>
    class function Todas: TArray<string>; static;
    /// <summary>True si ARuta está dentro de ACarpeta (comparación sin distinguir mayúsculas).</summary>
    class function EstaDentro(const ARuta, ACarpeta: string): Boolean; static;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils;

const
  Compose = 'docker compose -f docker\docker-compose.yml';
  // Los dos servicios del compose tienen perfil: sin activarlos, build y down no tocan ninguno.
  Perfiles = ' --profile completo --profile mcp';
  ContenedorOllama = 'miguguel-ollama';
  // Volumen de la instalación anterior de Ollama en Docker: así siguen visibles los modelos ya descargados.
  VolumenOllama = 'ollama';
  // Primero se descarga la imagen: si falla, el contenedor que funciona no se toca. Después se sustituye solo el contenedor (los
  // modelos están en el volumen) y se espera unos segundos para preguntarle la versión. El puerto solo se publica en 127.0.0.1.
  OllamaReemplazo = 'docker pull ollama/ollama:latest && (docker rm -f ' + ContenedorOllama + ' 2>nul & docker run -d %s' +
    '--restart unless-stopped -v ' + VolumenOllama + ':/root/.ollama -p 127.0.0.1:11434:11434 --name ' + ContenedorOllama +
    ' ollama/ollama:latest) && ping -n 8 127.0.0.1 >nul && docker exec ' + ContenedorOllama + ' ollama --version';

class function TTareasGuguNucleo.Conocida(const ANombre: string): Boolean;
begin
  Result := (ANombre = DockerVersion) or (ANombre = DockerBuild) or (ANombre = WinePrueba) or
    (ANombre = DockerUp) or (ANombre = DockerDown) or (ANombre = RepoListar) or (ANombre = DockerEstado) or
    (ANombre = DockerLogs) or (ANombre = RepoActualizar) or (ANombre = DockerReiniciar) or (ANombre = DockerLimpiar) or
    (ANombre = CompilarBasico) or (ANombre = ProbarTests) or (ANombre = OllamaActualizar) or
    (ANombre = OllamaActualizarCpu) or (ANombre = OllamaEstado);
end;

class function TTareasGuguNucleo.Todas: TArray<string>;
begin
  Result := TArray<string>.Create(DockerVersion, DockerBuild, WinePrueba, DockerUp, DockerDown, RepoListar,
    DockerEstado, DockerLogs, RepoActualizar, DockerReiniciar, DockerLimpiar, CompilarBasico, ProbarTests, OllamaActualizar,
    OllamaActualizarCpu, OllamaEstado);
end;

class function TTareasGuguNucleo.EstaDentro(const ARuta, ACarpeta: string): Boolean;
var
  LRuta, LCarpeta: string;
begin
  LRuta := IncludeTrailingPathDelimiter(TPath.GetFullPath(ARuta));
  LCarpeta := IncludeTrailingPathDelimiter(TPath.GetFullPath(ACarpeta));
  Result := StartsText(LCarpeta, LRuta);
end;

class function TTareasGuguNucleo.Motivo(const ATarea, ARepo, ACarpetaRecepcion: string; APermitirEjecucion: Boolean;
  const AListaBlanca: TArray<string>): string;
var
  LTarea: string;
  LPermitida: Boolean;
begin
  if not APermitirEjecucion then
    Exit('Esta máquina no permite ejecutar tareas (PermitirEjecucion=0).');
  if not Conocida(ATarea) then
    Exit('No existe la tarea «' + ATarea + '».');
  LPermitida := False;
  for LTarea in AListaBlanca do
    if SameText(LTarea, ATarea) then
      LPermitida := True;
  if not LPermitida then
    Exit('La tarea «' + ATarea + '» no está en TareasGugu de esta máquina.');
  if ACarpetaRecepcion = '' then
    Exit('Esta máquina no tiene CarpetaRecepcion: no hay dónde buscar el repositorio.');
  if (ARepo = '') or (ARepo.Contains('..')) or (ARepo.Contains('\')) or (ARepo.Contains('/')) then
    Exit('El repositorio debe ser el nombre de una carpeta recibida, sin rutas.');
  Result := '';
end;

class function TTareasGuguNucleo.Comando(const ATarea, ARutaRepo, ACodigoDir: string): string;
var
  LEntorno: string;
begin
  // Todas las órdenes de compose necesitan CODIGO_DIR (el compose lo exige aunque no se use).
  LEntorno := 'set "CODIGO_DIR=' + ACodigoDir + '" && ';
  if ATarea = DockerVersion then
    Result := 'docker --version && docker compose version'
  else if ATarea = DockerBuild then
    Result := LEntorno + Compose + Perfiles + ' build'
  else if ATarea = WinePrueba then
    // wine (no wine64): el paquete wine es el que deja el comando en el PATH de la imagen.
    Result := LEntorno + Compose + ' run --rm --entrypoint wine mcp --version'
  else if ATarea = DockerUp then
    Result := LEntorno + Compose + ' --profile completo up -d'
  else if ATarea = DockerDown then
    Result := LEntorno + Compose + Perfiles + ' down'
  else if ATarea = RepoListar then
    // La orden se ejecuta dentro de la carpeta del repositorio (Aprobar hace cd): no admite argumentos.
    Result := 'dir /a /b && echo --- docker && dir /a /b docker'
  else if ATarea = DockerEstado then
    Result := 'docker ps -a && echo --- && docker images'
  else if ATarea = DockerLogs then
    // Los logs del servicio completo: el perfil va explícito para que compose lo vea.
    Result := LEntorno + Compose + ' --profile completo logs --tail 100 completo'
  else if ATarea = RepoActualizar then
    // La descarga ya se hizo al aprobar: la orden solo deja el listado en el log.
    Result := 'dir /a /b'
  else if ATarea = DockerReiniciar then
    Result := LEntorno + Compose + ' --profile completo restart completo'
  else if ATarea = DockerLimpiar then
    Result := LEntorno + Compose + Perfiles + ' down -v'
  else if ATarea = OllamaActualizar then
    // Versión con GPU NVIDIA: --gpus=all necesita el NVIDIA Container Toolkit (o Docker Desktop con WSL2 y el controlador).
    Result := Format(OllamaReemplazo, ['--gpus=all '])
  else if ATarea = OllamaActualizarCpu then
    Result := Format(OllamaReemplazo, [''])
  else if ATarea = OllamaEstado then
    // Informe: cada parte va con «&» para que un fallo (sin contenedor, sin GPU) no oculte las demás.
    Result := 'docker ps -a --filter name=' + ContenedorOllama + ' & docker exec ' + ContenedorOllama + ' ollama --version & ' +
      'docker exec ' + ContenedorOllama + ' ollama list & docker exec ' + ContenedorOllama +
      ' nvidia-smi --query-gpu=name,driver_version,memory.used,memory.total --format=csv & echo --- fin'
  else if ATarea = CompilarBasico then
    // construir.cmd compila dentro de la carpeta del repositorio, en salida-basico (no toca MiGuguel.exe).
    Result := 'call construir.cmd salida-basico basico'
  else if ATarea = ProbarTests then
    Result := 'call probar.cmd'
  else
    Result := '';
end;

end.
