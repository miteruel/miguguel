# MiGuguel en Docker (Linux + Wine)

El contenedor ejecuta el `MiGuguel.exe` de `paquete\` bajo Wine. La compilación se hace en Windows con RAD Studio; el contenedor solo lo ejecuta.

**Estado:** probado en una pareja (`equipo2`): `docker-build` y `docker-up` terminan bien y el contenedor arranca con el puerto 8082 publicado. Falta comprobar `wine-prueba` con la imagen nueva (la primera vez fallaba porque `wine64` no estaba en el PATH) y la indexación de `/codigo`.

## Requisitos

- Docker Desktop con WSL 2 (o Docker en Linux).
- `paquete\` generado con `distribuir.cmd` en Windows (incluye `MiGuguel.exe`, `MiguguelPuente.exe` y `sqlite3.dll`).

## Construir

Desde la raíz del proyecto:

    docker compose -f docker/docker-compose.yml build

## A) Servidor completo (panel web + MCP)

    set CODIGO_DIR=E:/claudecode/googleme/MiGuguel/src
    docker compose -f docker/docker-compose.yml --profile completo up

- Panel: http://127.0.0.1:8082 (solo desde esta máquina). El 8080 se deja para el MiGuguel del propio ordenador.
- Para indexar, crea un trabajo cuya raíz sea `Z:\codigo` (la carpeta montada). Los datos quedan en el volumen `miguguel-datos`.
- Para conectar un cliente MCP por HTTP: `http://127.0.0.1:8082/mcp`.

## B) MCP por stdio (sin panel)

El cliente lanza el contenedor y habla con él por stdin/stdout:

    docker compose -f docker/docker-compose.yml run --rm -T mcp

Para Claude Desktop, la configuración sería un `command` con `docker` y `args` con esos parámetros. Tiene que ser `-T` (sin pseudo-terminal) y el contenedor debe tener `stdin_open`, que ya está en el compose.

## Notas

- **Rutas:** dentro de Wine, `Z:\` es la raíz de Linux. El código está en `Z:\codigo` y los datos en `Z:\data`.
- **Solo lectura:** el código se monta con `:ro`, así que las herramientas que escriben en el código (por ejemplo `bom_corregir`) fallarán. Es intencionado.
- **Sin Ollama ni MakerAI:** `SemanticaActiva=0`. Para usar la búsqueda semántica, Ollama va aparte: las tareas entre parejas `ollama-actualizar` (con GPU NVIDIA) y `ollama-actualizar-cpu` crean un contenedor `miguguel-ollama` con sus modelos en el volumen `ollama` (el de la instalación anterior de Docker), publicado solo en `127.0.0.1:11434` de la máquina, y `ollama-estado` informa de su versión, sus modelos y la GPU. Habría que apuntar `OllamaUrl` a él.
- **Sin bandeja:** `Bandeja=0`. El servidor se detiene si se cierra stdin; por eso el script mantiene la entrada abierta.
- **Puerto:** el servidor escucha en 127.0.0.1 dentro del contenedor; `socat` lo expone en el 8081 del contenedor, que el compose publica en el 8082 del host, solo en 127.0.0.1.
