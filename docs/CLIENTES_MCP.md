# Conectar clientes MCP con MiGuguel

MiGuguel expone su índice como servidor MCP en `http://127.0.0.1:8080/mcp` (el puerto es el de `Puerto` en `MiGuguel.ini`). Hay dos formas de conectarlo:

- **Por HTTP**, directamente: Claude Code.
- **Por stdio**, a través del puente `puente\MiguguelPuente.exe`: Claude Desktop y Codex, que necesitan un programa que hable stdio.

Antes de conectar cualquier cliente, el servidor de MiGuguel debe estar en marcha. Si no lo está, las herramientas fallan.

Las herramientas (171) están listadas en `docs\HERRAMIENTAS_MCP.md`.

**Idioma de las respuestas.** Las descripciones de las herramientas y el texto de sus respuestas salen en el idioma de la clave `Idioma` de `MiGuguel.ini` (`es` o `en`). Con `Idioma=auto`, cada petición elige por su cabecera `Accept-Language`, y un cliente que no la manda recibe español. Los nombres de las herramientas y de sus parámetros son los mismos en todos los idiomas.

En inglés: [docs/en/CLIENTES_MCP.md](en/CLIENTES_MCP.md).

## Claude Code

Hay dos formas. Las dos apuntan a la misma URL.

**1. Con el fichero `.mcp.json` del proyecto.** Ya está incluido en la raíz de MiGuguel:

```json
{
  "mcpServers": {
    "miguguel": {
      "type": "http",
      "url": "http://127.0.0.1:8080/mcp"
    }
  }
}
```

**2. Con la orden `claude mcp add`** (sirve para cualquier carpeta):

```
claude mcp add --transport http miguguel http://127.0.0.1:8080/mcp
```

Si cambias el `Puerto` de `MiGuguel.ini`, cambia también la URL.

**Carga perezosa: solo las esenciales.** La lista completa ocupa unos 178 000 caracteres. Por defecto (clave `McpHerramientas=esenciales`, o `?herramientas=esenciales` en la URL de un cliente), el servidor anuncia 23: las de buscar y leer, las de antes y después de un cambio, el buzón, `registrar_accion` (la bitácora de lo hecho) y cuatro de entrada. Una de ellas, `perfil_de_trabajo`, da la receta de herramientas para lo que se esté haciendo (inspeccionar un proyecto ajeno, refactorizar código heredado, depurar, revisar, auditar o coordinarse). Las otras siguen existiendo: `catalogo` dice cuáles sirven para una tarea, `ayuda_herramienta` devuelve los parámetros, el riesgo y un ejemplo de cualquiera, y `usar` la ejecuta con las mismas reglas (módulos, confirmación, solo lectura y auditoría a nombre de la herramienta real). Las instrucciones que el servidor da al conectarse explican ese flujo. `?herramientas=todas` anuncia la lista completa a un cliente (y `McpHerramientas=todas`, a todos). Se puede combinar con `?modulos=`:

```
http://127.0.0.1:8080/mcp?herramientas=esenciales
```

**Solo las que leen.** Con `?herramientas=lectura`, ese cliente solo puede leer: el servidor le anuncia las herramientas que no escriben ni ejecutan procesos (121 con todos los grupos), y le rechaza cualquier otra aunque la pida por su nombre o con `usar`. El rechazo queda en `auditoria_mcp`. A diferencia de `esenciales` y `todas`, no cambia solo lo que se anuncia. Sirve para conectar un programa tuyo que no debe tocar nada. La lista va entera, en una sola página, porque algunos clientes no piden la siguiente. No es un permiso: quien pueda cambiar la URL del cliente puede quitarlo; para todo el servidor está la clave `SoloLectura`.

```
http://127.0.0.1:8080/mcp?herramientas=lectura
```

**Menos herramientas para un cliente.** Cada herramienta que anuncia el servidor son tokens de contexto en cada sesión. Con `?modulos=` en la URL, ese cliente solo ve los grupos que pidas (`basico` siempre está): `http://127.0.0.1:8080/mcp?modulos=basico,calidad,revision`. Solo restringe: un grupo apagado en la clave `Modulos` del servidor sigue apagado aunque el cliente lo pida, y una herramienta de un grupo que no pediste se rechaza si se intenta llamar. El `.mcp.json` de este proyecto pide `basico,calidad,revision,equipo,coordinacion` y se deja fuera `ia`, `documentacion` y `gugullm` (13 herramientas de las 160). Los grupos son `basico`, `revision`, `calidad`, `equipo`, `coordinacion`, `ia`, `documentacion` y `gugullm`.

## Claude Desktop

Claude Desktop se conecta a MiGuguel a través del puente stdio. Añade el servidor en `claude_desktop_config.json` (en `%APPDATA%\Claude\`):

```json
{
  "mcpServers": {
    "miguguel": {
      "command": "E:\\claudecode\\googleme\\MiGuguel\\puente\\MiguguelPuente.exe",
      "args": ["http://127.0.0.1:8080/mcp", "3660"]
    }
  }
}
```

Reinicia Claude Desktop después de guardar el fichero.

## Codex

Codex lee su configuración de `~/.codex/config.toml` (en Windows, `%USERPROFILE%\.codex\config.toml`). Añade este bloque:

```toml
[mcp_servers.miguguel]
command = 'E:\claudecode\googleme\MiGuguel\puente\MiguguelPuente.exe'
args = ["http://127.0.0.1:8080/mcp", "3660"]
startup_timeout_sec = 20
tool_timeout_sec = 3660
```

### Por qué importa `tool_timeout_sec`

Codex corta una llamada a una herramienta MCP a los 60 segundos por defecto. Algunas herramientas de MiGuguel tardan más (por ejemplo, las que consultan al modelo de chat o recorren un índice grande). Con el valor por defecto, Codex daría error aunque MiGuguel siga trabajando.

`tool_timeout_sec = 3660` coincide con el tiempo de espera del puente (el segundo valor de `args`, 3660 segundos). Así el puente no se corta antes que Codex.

Hay un segundo límite en el lado de MiGuguel: la clave `McpTiempoMaximoSeg` de `MiGuguel.ini` (60 segundos por defecto, 0 = sin límite, máximo 3600). Si una herramienta supera ese tiempo, MiGuguel responde con error aunque el cliente espere más. Para que una herramienta lenta llegue a responder, sube también `McpTiempoMaximoSeg`.

## Registro de las comunicaciones

Con `McpRegistro=1` en `MiGuguel.ini`, MiGuguel guarda cada mensaje que le llega por `/mcp` y la respuesta que devuelve (también los rechazados, como un `Origin` no permitido). Va a `datos\mcp\mcp-AAAAMMDD.jsonl`, un archivo por día y una línea JSON por intercambio, con `t`, `cliente`, `metodo`, `herramienta`, `estado`, `ms`, `entrada` y `salida`. No guarda cabeceras. Como pasan por aquí tanto Claude Code como el puente stdio, quedan todos los clientes. Está apagado por defecto porque los mensajes pueden llevar código y rutas; `McpRegistroDias` (30) y `McpRegistroMaxCaracteres` (20000) limitan lo que se conserva. Quita los tokens, claves y firmas que reconoce, pero es una red de seguridad, no una garantía.

Aparte de ese registro, hay una **auditoría siempre activa** de cada llamada (`mcp_auditoria`, `McpAuditoriaDias`, 90 por defecto): herramienta, riesgo, resultado, tiempo, cliente, trabajo y un resumen redactado de los argumentos, sin la respuesta. Se consulta con la herramienta `auditoria_mcp`.

## Flujo SSE (prototipo, opcional)

Por defecto `/mcp` responde un JSON por petición y `GET /mcp` da 405. Hay un prototipo del transporte «Streamable HTTP»
con SSE (`MiGuguel.Web.Mcp.Flujo`). Solo se usa si el cliente pide `/mcp?sse=1` **y** manda `Accept: text/event-stream`.
Claude Code ya manda ese `Accept`, pero sin `?sse=1` sigue recibiendo el JSON de siempre. Para probarlo, cambia la URL del
cliente a `http://127.0.0.1:8080/mcp?sse=1`.

- **POST:** la respuesta llega como un evento `message` de un flujo `text/event-stream`. Si la petición trae
  `params._meta.progressToken`, mientras la herramienta trabaja llega `notifications/progress` con su **avance real**
  (`progress` de `total` = 1 000 000, que nunca retrocede, y un `message` como «referencias: archivo 150 de 874 (70 %)»),
  como mucho una vez por segundo y solo cuando cambia. Lo informan `auditoria_completa` (un tramo por apartado) y todo lo
  que pasa por el recuento de usos visibles (`codigo_dificil`, `muertas_confianza`...). Una herramienta que no informa
  manda cada 5 s los segundos que lleva, como antes. Sin `progressToken`, un comentario cada 5 s para que la conexión no
  caduque. El límite de `McpTiempoMaximoSeg` sigue igual.
- **Cancelar:** `notifications/cancelled` con el `requestId` de una llamada en marcha la cancela, por `?sse=1` o sin él,
  si viene del mismo cliente (la misma IP y el mismo User-Agent). La herramienta lo nota en su siguiente paso y responde
  «Cancelada a petición del cliente»; las que no comprueban la cancelación terminan igual.
- **GET:** abre un flujo largo con un latido cada 15 s, por donde el servidor puede avisar (`TFlujoMcp.Publicar`). Como
  mucho hay 4 flujos abiertos a la vez y el quinto recibe 503. Al pararse el servidor, los flujos se cierran en menos de
  un segundo.
- **Lista de herramientas:** `initialize` por `?sse=1` anuncia `capabilities.tools.listChanged`; sin `?sse=1` no se
  anuncia, porque ese cliente no tiene por dónde recibir el aviso. Al encender o apagar pastree o Atlas en `/estado`,
  sus herramientas cambian de descripción (mientras están apagadas llevan «AHORA ESTÁ APAGADO») y por los GET abiertos
  llega `notifications/tools/list_changed`, para que el cliente vuelva a pedir `tools/list`.
- Las mismas defensas que el JSON: `Host` y `Origin` locales (403 si no) y la misma auditoría y registro.

Prueba en vivo sobre una copia aislada: `tools\probar-mcp-sse.ps1 -Ejecutable <MiGuguel.exe compilado aparte>`.

## Listas paginadas y recursos

`tools/list` devuelve 50 herramientas por página. Si la respuesta trae `nextCursor`, quedan más: vuelve a pedir la lista con `params.cursor` igual al valor recibido, hasta que ya no venga `nextCursor`. Un cliente que no siga el cursor solo verá las primeras 50 herramientas.

El servidor expone dos recursos de solo lectura, con `resources/list` y `resources/read`:

- `miguguel://docs/herramientas-mcp`: la tabla de herramientas (`docs/HERRAMIENTAS_MCP.md`).
- `miguguel://docs/manual-usuario`: el manual de usuario (`docs/MANUAL_USUARIO.md`, o su traducción `docs/en/MANUAL_USUARIO.md` si la petición es en inglés).

Solo se leen esos dos documentos: el cliente no indica rutas de fichero.

## Programas hechos con MakerAI

El cliente MCP de MakerAI (`TMCPClientHttp`) se conecta directamente, sin puente:

```pascal
Cliente.URL := 'http://127.0.0.1:8080/mcp?herramientas=lectura';
Cliente.Params.Values['URL'] := Cliente.URL;
Cliente.Params.Values['RpcEndpointSuffix'] := '';
Cliente.Params.Values['Timeout'] := '20000';
```

- **Pide `lectura`.** Ese cliente no pide la página siguiente de `tools/list`: con `todas` solo vería las 50 primeras.
- **`RpcEndpointSuffix` vacío**, porque MiGuguel atiende en `/mcp`, sin nada detrás.
- **Una primera receta útil**, la revisión del día: `bitacora` (`horas=24`), `diff_semantico`, `cobertura_de_cambio`, `hallazgos` (`severidad=grave`) y `puerta_de_commit`, todas con `root` y el nombre del trabajo. La misma está ya hecha en el panel, en `/recetas`.

Se comprueba con `tools\probar-recetas.ps1 -MakerAi`.

## Junto a un MCP del IDE

Un cliente puede tener a la vez MiGuguel y un servidor MCP del IDE de Delphi: en el equipo de desarrollo hay uno (`mcpcore`) con `compilar_proyecto` (dcc64 con la Library path del IDE, sobre una lista blanca de proyectos), sesiones de scripts Pascal y búsqueda de DLL, además de las skills de depuración de RAD Studio. No se pisan; cada uno hace lo suyo:

| Para | Usa | Por qué |
|---|---|---|
| Buscar, leer, ver usos, impacto, riesgo y pruebas de una unidad | MiGuguel | Es el índice: el IDE no lo tiene |
| Compilar los proyectos del IDE (los de su lista blanca), con su Library path | el MCP del IDE | Conoce las rutas y paquetes del IDE |
| Compilar MiGuguel o una unidad suelta, sin tocar el ejecutable en marcha | MiGuguel (`compilar_unidad`, `comprobar_proyecto`) | Compila en `dcu\compilar-unidad` y en carpetas temporales |
| Depurar paso a paso, puntos de ruptura, inspeccionar variables | las skills de depuración del IDE | MiGuguel no ejecuta el depurador |
| Entender un error del compilador | MiGuguel (`explicar_error`), con la salida del compilador que sea | Dice la rutina de la línea y los casos parecidos registrados |

`explicar_error` acepta la salida de dcc64 venga de donde venga, también la del `compilar_proyecto` del IDE (`ruta.pas(123) Error: E2003 …`), y el formato con columna del IDE y MSBuild (`ruta.pas(123,5): error E2003: …`). El archivo tiene que estar en un trabajo indexado; si no, lo dice y pide reindexar.

Hay una diferencia que conviene tener presente: las herramientas de MiGuguel que ejecutan algo piden `confirmar=1` y quedan en su auditoría (`auditoria_mcp`); las del MCP del IDE siguen sus propias reglas y no pasan por esa auditoría.

## Sin MCP: la orden de consola

`consola\mg.exe` consulta el índice desde una consola. Sirve a una persona, a un script y a un agente que no puede usar MCP: lo ejecuta como cualquier otra orden. Necesita MiGuguel en marcha y solo lee.

| Orden | Qué da |
|---|---|
| `mg buscar <texto>` | Líneas de código, con la misma sintaxis que la página Buscar |
| `mg usos <nombre>` | Dónde se usa un identificador |
| `mg dependencias <unidad>` | Qué unidades usa y cuáles la usan |
| `mg rutina <nombre>` | El código de una rutina |
| `mg unidad <nombre>` | La ficha de una unidad |
| `mg trabajos` | Los trabajos indexados y su carpeta |

- **El trabajo es el de la carpeta en la que estás.** Si no está en ninguno, `buscar`, `usos` y `dependencias` miran en todos, y las demás piden `--trabajo <nombre>`. Con `--todos` se mira en todos.
- **Otro puerto:** `--url http://127.0.0.1:8090`, o la variable de entorno `MIGUGUEL_URL`.
- **Código de salida:** 0 bien, 1 MiGuguel contestó con un error, 2 la orden está mal escrita, 3 MiGuguel no responde. Los avisos y los errores van por la salida de error.
- **Acentos:** redirigida, la salida es UTF-8. En Windows PowerShell 5.1, para guardarla en una variable, ejecuta antes `[Console]::OutputEncoding = [Text.Encoding]::UTF8`.
- **Queda en la auditoría** como `mg-consola`.

Viene en el paquete; con el código fuente, se compila con `consola\construir.cmd`. Para que un agente la use en un proyecto, pon esto en su `AGENTS.md` o `CLAUDE.md`, con la ruta de tu `mg.exe`:

```
Para buscar en el código Delphi usa `mg` antes que grep: `mg usos <nombre>` dice quién usa un identificador,
`mg rutina <nombre>` da el código de una rutina y `mg dependencias <unidad>` qué unidades la usan. `mg ayuda` lo enseña todo.
Si sale con 3, MiGuguel está parado: usa grep y dilo.
```

El MCP sigue siendo la vía completa: tiene todas las herramientas, sus permisos y los argumentos comprobados.

## Resumen de la configuración

| Cliente | Cómo se conecta | Dónde se configura |
|---|---|---|
| Claude Code | HTTP directo | `.mcp.json` del proyecto o `claude mcp add` |
| Claude Desktop | Puente stdio (`MiguguelPuente.exe`) | `claude_desktop_config.json` |
| Codex | Puente stdio (`MiguguelPuente.exe`) | `~/.codex/config.toml` |
| Sin MCP | `mg.exe`, desde la consola | Nada, o `MIGUGUEL_URL` |
| Programas con MakerAI | HTTP directo, con `?herramientas=lectura` | En el propio programa (`TMCPClientHttp`) |

El puente acepta dos argumentos opcionales: la URL del servidor y los segundos de espera. Sin argumentos usa `http://127.0.0.1:8080/mcp` y 3660 segundos.

---

Copyright: Antonio Alcazar Ruiz 2026
