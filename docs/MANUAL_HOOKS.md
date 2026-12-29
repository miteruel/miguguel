# Manual de hooks: Claude Code y Codex

Un **hook** es un comando que dejas apuntado en un archivo de configuración para que Claude Code o Codex lo ejecuten cuando pasa algo: al enviar tu petición, antes de un comando, después de una edición, al terminar. Lo lanza el programa, no el modelo.

Los datos salen de la documentación oficial, leída el 2026-12-23: [hooks de Claude Code](https://code.claude.com/docs/en/hooks) y [hooks de Codex](https://learn.chatgpt.com/docs/hooks). Los dos cambian a menudo: algunos eventos solo existen en versiones recientes.

## 1. Para qué: que la persona tenga el control

Un agente hace en minutos lo que cuesta horas revisar. Si lo único que sabes es lo que él te cuenta, dependes de que lo cuente bien y de que no se deje nada. Los hooks te dan otra fuente: **lo que pasó, anotado por el programa y no por el modelo.**

El control tiene tres partes, y cada una pide un hook distinto:

| Quieres | Cómo | En MiGuguel |
|---|---|---|
| **Saber** qué se hizo y por qué | Un hook que registra y calla | `hook-encargo.ps1`, `hook-bitacora.ps1` |
| **Impedir** lo que nunca debe pasar | Un `PreToolUse` que sale con `2` | `hook-freno.ps1` y `hook-ini.ps1` |
| **Enterarte** a tiempo | Un `Notification` o un `Stop` que avisa | `hook-aviso.ps1` |

Lo que decide sigue siendo la persona. Un registro que nadie mira no controla nada: empieza el día en `/atencion`, que reúne lo que pide algo de ti; mira `/encargos` al acabar una tarea y `/bitacora` cuando algo no cuadre. El encargo es lo que pediste y qué salió de ahí; la bitácora, cada paso que dio el agente. Si no recuerdas dónde quedó algo, `/buscar-todo` busca en los dos y también en commits, decisiones, diálogos y código.

### 1.1. Hook o MCP

Los dos conectan un agente con MiGuguel, pero en sentidos distintos. El **MCP es una puerta**: el agente entra a preguntar o a pedir algo. El **hook es un testigo**: el programa cuenta lo que ocurre, lo quiera el agente o no.

| | Hook | Herramienta MCP |
|---|---|---|
| Quién lo lanza | El programa, siempre que ocurre el evento | El modelo, si le parece oportuno |
| ¿Se le puede olvidar? | No, si está puesto y aceptado | Sí |
| ¿Gasta contexto? | Solo si contesta algo que llegue al modelo | Sí: descripciones y respuestas |
| ¿Puede impedir una acción? | Sí, en algunos eventos | Solo puede negarse a hacer lo suyo |
| Sirve para | Registrar, avisar, impedir | Consultar y hacer cosas a petición |
| A quién sirve sobre todo | A la persona | Al agente |

**Para elegir:** si tiene que pasar **siempre**, un hook. Si depende de lo que el agente **necesite** en cada momento, MCP. Pedir en `CLAUDE.md` «registra siempre lo que hagas» no equivale a un hook: es una petición, y a veces no se cumple.

### 1.2. Los dos juntos

Juntos dan algo que ninguno da solo: comparar lo que el agente dice con lo que se vio.

1. El agente lanza las pruebas y fallan. El **hook** lo anota: *observado, falló*.
2. El agente escribe por **MCP**, con `registrar_accion`: *las pruebas pasan*.
3. En `/bitacora` sale esa afirmación como **contradicha**.

Y aunque no lo declare por MCP: si lo dice en su respuesta final, el encargo la compara igual en «Lo que dijo y lo que se vio», y el aviso sale también en `/atencion`.

También puede salir «respaldada» o «sin respaldo», que no significa mentira: solo que ningún hook lo vio. Los pasos para poner los dos están en el apartado 7.

## 2. Cómo funciona

1. Ocurre un **evento**, por ejemplo `PostToolUse` (acaba de usarse una herramienta).
2. El programa mira el **filtro** (`matcher`): `Edit|Write` solo salta con esas dos herramientas. Sin filtro, salta siempre.
3. Lanza tu **comando** y le pasa por la entrada estándar un JSON con lo ocurrido: `session_id`, `cwd`, `hook_event_name` y, según el evento, `tool_name`, `tool_input`, `prompt`…
4. Tu comando contesta con su **código de salida** y, si quiere, con texto o JSON.

| Código de salida | Efecto |
|---|---|
| `0` | Todo bien. En algunos eventos, lo que escribas llega al modelo como contexto |
| `2` | Impide la acción, en los eventos que lo permiten. El motivo va por la salida de error |
| Otro | En Claude Code, fallo del hook: la acción sigue. Codex no lo documenta para casi ningún evento |

**Si solo quieres registrar, sal siempre con 0 y sin escribir nada.** Así no gastas contexto ni frenas al agente.

## 3. Activarlos en Claude Code

1. Escribe el hook en uno de los sitios del apartado 4; lo normal es `.claude\settings.json`, en la carpeta del proyecto.
2. Abre Claude Code en esa carpeta y acepta el aviso de confianza. Hasta entonces no corre ninguno. Con `claude -p` no hay aviso: la carpeta se da por buena.
3. En la terminal, `/hooks` enseña los que hay y de qué archivo vienen. Es solo para mirar.

Los cambios del archivo se recogen normalmente sin reiniciar. Funcionan en la terminal, la aplicación de escritorio, las extensiones del editor y las sesiones en la nube; estas últimas no leen los de tu carpeta de usuario.

**Quitarlos:** borra la entrada. Para apagarlos todos, `"disableAllHooks": true`. No se puede apagar uno suelto sin borrarlo.

Ejemplo: un pitido cuando Claude te necesita.

```json
{
  "hooks": {
    "Notification": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "powershell -NoProfile -Command \"[console]::beep(800,300)\"",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

Si el archivo ya tiene un bloque `hooks`, añade el evento dentro; no pongas dos.

## 4. Sitios de Claude Code donde conectar hooks

### 4.1. En qué archivo

| Sitio | Vale para | ¿Se comparte? |
|---|---|---|
| `%USERPROFILE%\.claude\settings.json` | Todos tus proyectos | No |
| `<proyecto>\.claude\settings.json` | Ese proyecto | Sí, va en git |
| `<proyecto>\.claude\settings.local.json` | Ese proyecto, solo para ti | No |
| Política de la organización | Toda la organización | La pone el administrador |
| `hooks\hooks.json` de un plugin | Mientras el plugin esté activo | Sí, con el plugin |
| Cabecera de una skill | Desde que se usa hasta `/clear` o salir de la conversación | Sí, con la skill |
| Cabecera de un subagente | Mientras corre ese subagente | Sí, con el subagente |

Se **suman**: el proyecto no sustituye a los tuyos. El mismo hook repetido en varios `settings` corre una sola vez.

### 4.2. En qué momento

Son 35 eventos. «Impide» dice si salir con `2` detiene algo.

**Sesión**

| Evento | Cuándo | Filtro | Impide |
|---|---|---|---|
| `SessionStart` | Empieza o se reanuda una sesión | `startup`, `resume`, `clear`, `compact`, `fork` | No |
| `Setup` | Con `--init-only`, o `-p` con `--init` o `--maintenance` | `init`, `maintenance` | No |
| `SessionEnd` | Termina la sesión | `clear`, `resume`, `logout`, `prompt_input_exit`, `other` | No |

**Tu petición y la respuesta**

| Evento | Cuándo | Filtro | Impide |
|---|---|---|---|
| `UserPromptSubmit` | Envías una petición, antes de procesarla | — | Sí, la petición |
| `UserPromptExpansion` | Un comando `/algo` se convierte en petición | Nombre del comando | Sí |
| `MessageDisplay` | Se va mostrando la respuesta | — | No |
| `Stop` | Claude termina de responder | — | Sí: le hace seguir |
| `StopFailure` | El turno acaba por un error de la API | Tipo de error | No |
| `Interrupt` | Se interrumpe el turno | `user`, `session`, `system` | No |

**Herramientas**

| Evento | Cuándo | Filtro | Impide |
|---|---|---|---|
| `PreToolUse` | Antes de usar una herramienta | Nombre: `Bash`, `Edit\|Write`, `mcp__.*` | Sí, la acción |
| `PermissionRequest` | Se va a pedir permiso | Nombre | Con `2` no; sí con su respuesta JSON |
| `PermissionDenied` | El modo automático deniega una acción | Nombre | No |
| `PostToolUse` | La herramienta acabó bien | Nombre | No: ya está hecho. Claude lee el aviso |
| `PostToolUseFailure` | La herramienta falló | Nombre | No. Claude lee el aviso |
| `PostToolBatch` | Acaba un grupo de herramientas lanzadas a la vez | — | Sí, el paso siguiente |
| `PreSkillShellCommand` | Antes de un comando incluido en una skill | `Bash`, `PowerShell` | Sí |

**Subagentes, equipos y tareas**

| Evento | Cuándo | Filtro | Impide |
|---|---|---|---|
| `SubagentStart` | Arranca un subagente | Tipo de agente | No |
| `SubagentStop` | Termina un subagente | Tipo de agente | Sí: le hace seguir |
| `TaskCreated` | Se crea una tarea | — | Sí |
| `TaskCompleted` | Se da por terminada una tarea | — | Sí: sigue abierta |
| `TeammateIdle` | Un compañero de equipo se queda sin trabajo | — | Sí: le hace seguir |

**Contexto y modelo**

| Evento | Cuándo | Filtro | Impide |
|---|---|---|---|
| `InstructionsLoaded` | Se carga un `CLAUDE.md` o una regla | Motivo de la carga | No |
| `PreCompact` | Antes de resumir la conversación | `manual`, `auto` | Sí |
| `PostCompact` | Después de resumirla | `manual`, `auto` | No |
| `PreModelSwitch` | Antes de cambiar de modelo | Nombre del modelo | Sí |
| `PostModelSwitch` | Después de cambiar | Nombre del modelo | No |

**Archivos y carpetas**

| Evento | Cuándo | Filtro | Impide |
|---|---|---|---|
| `FileChanged` | Cambia en disco un archivo vigilado | Nombres: `.env\|.envrc` | No |
| `CwdChanged` | Cambia la carpeta de trabajo | — | No |
| `DirectoryAdded` | Se añade una carpeta a la sesión | `slash_command`, `register_repo_root` | No |
| `ConfigChange` | Cambia un archivo de configuración | De dónde es: `project_settings`… | Sí, salvo la política |
| `WorktreeCreate` | Se crea una copia de trabajo de git | — | Sí |
| `WorktreeRemove` | Se quita la que creó un hook | — | Sí, si la carpeta sigue ahí |

**Avisos y formularios**

| Evento | Cuándo | Filtro | Impide |
|---|---|---|---|
| `Notification` | Claude Code te avisa de algo | `permission_prompt`, `idle_prompt`… | No |
| `Elicitation` | Un servidor MCP te pide datos | Nombre del servidor | Sí |
| `ElicitationResult` | Has contestado a ese servidor | Nombre del servidor | Sí |

### 4.3. Qué se puede ejecutar

| `type` | Qué hace |
|---|---|
| `command` | Lanza un comando. Es lo que usa MiGuguel |
| `http` | Manda el JSON a una dirección |
| `mcp_tool` | Llama a una herramienta de un servidor MCP conectado |
| `prompt` | Pregunta a un modelo si se sigue o no. Gasta |
| `agent` | Lo mismo con un subagente que puede leer archivos (experimental). Gasta más |

No todos los eventos admiten todos los tipos. Campos útiles: `timeout` (segundos), `async: true` (en segundo plano: no espera ni puede impedir nada) y `statusMessage` (lo que ves mientras corre).

## 5. Activarlos en Codex

1. **Escríbelos** en uno de los sitios de la tabla.
2. **Acéptalos.** Codex no ejecuta un hook hasta que lo revisas. En la aplicación de escritorio, en Settings > Hooks o con el botón **Review hooks**, junto a donde escribes; en la terminal, con `/hooks`.
3. Si el hook cambia, hay que volver a aceptarlo. Mientras tanto, se salta.

| Sitio | Vale para |
|---|---|
| `%USERPROFILE%\.codex\hooks.json` | Todos tus proyectos |
| `<proyecto>\.codex\hooks.json` | Ese proyecto, si le has dado confianza |
| `[hooks]` en un `config.toml` de Codex | Lo mismo que su carpeta. No uses las dos formas en la misma |
| `%ProgramData%\OpenAI\Codex\hooks.json` | Todo el equipo |
| `hooks\hooks.json` de un plugin | Quien tenga el plugin |

**Quitarlos:** uno suelto, desde el mismo sitio donde se aceptan. Todos, con `hooks = false` en `[features]` de `config.toml`.

Sus eventos son 14: `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `PreToolUse`, `PermissionRequest`, `PostToolUse`, `PreModelRequest`, `PostModelRequest`, `PreCompact`, `PostCompact`, `SubagentStart`, `SubagentStop`, `Stop` e `Interrupt`.

## 6. En qué se diferencian

| | Claude Code | Codex |
|---|---|---|
| Archivo del proyecto | `.claude\settings.json` | `.codex\hooks.json` |
| Aceptación | La carpeta, una vez | La carpeta y cada hook, y otra vez si cambia |
| `/hooks` | Solo enseña | Revisa, acepta y apaga |
| Eventos | 35 | 14 |
| Editar un archivo | `Edit`, `Write`… con su ruta | `apply_patch`, con el parche entero |
| Un comando que falla | `PostToolUseFailure` | `PostToolUse`, sin el código de salida: solo está en el archivo de la sesión (`transcript_path`) |
| Identificar la petición | `prompt_id` | `turn_id` |
| Salida de `Stop` | Texto o JSON | Vacía o JSON; el texto suelto no vale |
| `prompt` y `agent` | Sí | Los lee, pero no los ejecuta |
| El mismo hook en dos archivos | Corre una vez | Puede correr dos |

La documentación de Codex no dice si funcionan en `codex exec` ni en la extensión del editor.

## 7. Integrar MiGuguel: MCP y hooks

### 7.1. Paso a paso

1. **Arranca MiGuguel** e indexa tu proyecto en `/trabajos`.
2. **Conecta el MCP**, para que el agente consulte tu código. En Claude Code, `claude mcp add --transport http miguguel http://127.0.0.1:8080/mcp`. En Codex, lo explica `docs\CLIENTES_MCP.md`.
3. **Pon los hooks**, para saber tú qué hace. Los de cada programa, en 7.2; para otro proyecto con Claude Code, en 7.3.
4. **Decide qué se guarda.** Pon en `EncargosTrabajos`, en `MiGuguel.ini`, los trabajos cuyas peticiones quieras conservar, y reinicia. Vacío, no se guarda ninguna. La bitácora no necesita nada. Con `EncargosFotosDias` se guarda además cómo estaban los archivos antes y después, para ver qué pasaría si se deshace.
5. **Compruébalo.** Pide algo pequeño que edite un archivo y lance un comando que falle. Mira que salgan en `/encargos` y en `/bitacora`, y que el encargo esté por revisar en `/atencion`.

| Si pones | Tienes | Te falta |
|---|---|---|
| Solo el MCP | Un agente que consulta tu código, y `/uso-mcp` | Saber qué hace fuera de MiGuguel: solo consta lo que él declare |
| Solo los hooks | El registro de lo que pasa | Que el agente use el índice |
| Los dos | Las dos cosas, y el contraste entre lo dicho y lo visto | Revisarlo: eso es tuyo |

**Qué sigue en tu mano:** cuánto se conserva (`EncargosDias`, `BitacoraDias`), borrar un encargo, archivarlo en GuGu, qué herramientas ve cada agente (`Modulos`, `McpHerramientas`) y quitar los hooks cuando quieras. Ninguna herramienta MCP entrega a un agente tus peticiones ni las respuestas guardadas; la bitácora sí la puede consultar.

### 7.2. Los que hay

**Claude Code: ya están puestos.** Abre la sesión en la carpeta de MiGuguel. Si la abres en la carpeta de encima (`googleme`), vale el `.claude\settings.json` de allí: un hook nuevo hay que ponerlo en los dos.

| Evento | Script de `tools\` | Para qué |
|---|---|---|
| `SessionStart` | `hook-contexto.ps1` | Entrega el contexto del proyecto |
| `UserPromptSubmit` | `hook-encargo.ps1` | Guarda tu petición |
| `PreToolUse` | `hook-ini.ps1` | Impide editar `MiGuguel.ini` |
| `PreToolUse` | `hook-freno.ps1` | Impide `git push`, `git reset --hard`, `git clean` y parar el 8080 |
| `Notification` | `hook-aviso.ps1` | Te avisa cuando Claude te espera |
| `PostToolUse` | `hook-bom.ps1`, `hook-sugerencias.ps1`, `hook-grep.ps1` | Avisan a Claude |
| `PostToolUse` y `PostToolUseFailure` | `hook-bitacora.ps1` | Anota ediciones y comandos |
| `Stop` | `hook-encargo.ps1` | Guarda la respuesta y cuenta los tokens |
| `Stop` | `hook-memoria.ps1`, `hook-recordatorio.ps1`, `hook-reindexar.ps1` | Diario, recordatorio y reindexado |

**Si el freno salta,** Claude te dice qué quería hacer y por qué; si estás de acuerdo, lo lanzas tú desde tu terminal. Las reglas de git valen solo en el repositorio de MiGuguel. Mira las órdenes, no el texto: un mensaje de commit que nombre `git push` no salta. No es una barrera completa: no ve lo que haga un script por dentro, ni un alias, ni una orden metida en una variable; y si el propio hook falla, deja pasar.

El detalle de cada uno está en el [manual de Claude Code](MANUAL_CLAUDE_CODE.md).

**Codex: hay que instalarlos.** De fábrica solo lleva los dos de registro, `hook-encargo.ps1` y `hook-bitacora.ps1`:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\instalar-hooks-codex.ps1 -Carpeta <tu proyecto>
```

Después, abre Codex en esa carpeta y acéptalos (apartado 5). Con `-Quitar` se quitan. Con una sesión real de Codex (2026-12-27) llegan los encargos y los comandos, también con `async`. Codex no manda al hook el código de salida: `hook-bitacora.ps1` lo busca en el archivo de la sesión (`transcript_path`), en la línea de ese comando, y no guarda nada más de él. Ese formato no está documentado: si cambia, el resultado queda como `desconocido`, nunca como `ok`.

**El freno para Codex es aparte.** Añade `-Freno` a la misma orden:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\instalar-hooks-codex.ps1 -Carpeta <tu proyecto> -Freno
```

Impide `git push`, `git reset --hard` y `git clean` en esa carpeta, y parar el servidor de MiGuguel. Codex no ejecuta un hook nuevo o cambiado hasta que lo aceptas, así que vuelve a revisarlos. Una vez puesto, instalar otra vez sin `-Freno` lo conserva; para quitarlo, `-Quitar` e instala de nuevo. Arranca un PowerShell antes de cada comando, que lo retrasa un poco. Tiene los mismos límites que el de Claude Code, y uno más: Codex no lo vuelve a consultar cuando escribe en una consola que ya tiene abierta. Está probado con eventos de ejemplo, todavía no con una sesión real de Codex.

**Para que guarden algo,** MiGuguel tiene que estar en marcha. Lo que pase con él parado no se registra después.

### 7.3. En otro proyecto con Claude Code

Desde la carpeta de MiGuguel:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\instalar-hooks-claude.ps1 -Carpeta <tu proyecto>
```

Añade los hooks a `.claude\settings.local.json` de ese proyecto, que es tu configuración personal, y conserva lo que ya tenga. Solo registran: no hablan al agente ni le frenan, y anotar cada acción va en segundo plano (`async`), para que no la espere. Si los pusiste antes de que fuera así, vuelve a ejecutar la orden: se sustituyen. Con `-Quitar` se quitan; con `-Compartido` van a `settings.json`, que suele ir en git (lleva una ruta de tu equipo, así que en otro no serviría). Si ya están en el otro archivo del proyecto, no los repite. No mira tu configuración general (`%USERPROFILE%\.claude`): si los tienes ahí, no los pongas también en el proyecto, o algunas acciones podrían anotarse dos veces. Después, abre una sesión nueva.

También se puede desde el panel: en Trabajos, **Registrar agentes**. Dice qué hooks tiene cada carpeta del trabajo en Claude Code y en Codex, si se guardan sus encargos y qué fue lo último que llegó. Con `ScriptsDesdeWeb=1` tiene botones para ponerlos y quitarlos, que enseñan las órdenes y piden confirmación; con `0`, que es como viene, da la orden para copiarla. Ningún agente puede hacerlo por MCP.

`CLAUDE.md` y `AGENTS.md` no sirven para esto: son instrucciones para el modelo, no hooks.

A mano, es este bloque, con la ruta de tu MiGuguel:

```json
{
  "hooks": {
    "UserPromptSubmit": [
      { "hooks": [ { "type": "command", "async": true, "timeout": 15,
        "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"E:/ruta/MiGuguel/tools/hook-encargo.ps1\"" } ] }
    ],
    "Stop": [
      { "hooks": [ { "type": "command", "timeout": 15,
        "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"E:/ruta/MiGuguel/tools/hook-encargo.ps1\"" } ] }
    ],
    "PostToolUse": [
      { "matcher": "Edit|Write|MultiEdit|NotebookEdit|Bash|PowerShell",
        "hooks": [ { "type": "command", "async": true, "timeout": 10,
        "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"E:/ruta/MiGuguel/tools/hook-bitacora.ps1\"" } ] }
    ],
    "PostToolUseFailure": [
      { "matcher": "Edit|Write|MultiEdit|NotebookEdit|Bash|PowerShell",
        "hooks": [ { "type": "command", "async": true, "timeout": 10,
        "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"E:/ruta/MiGuguel/tools/hook-bitacora.ps1\"" } ] }
    ]
  }
}
```

Para guardar los encargos, el proyecto tiene que ser un trabajo de MiGuguel y estar en `EncargosTrabajos`. Si usas otro puerto, añade `-Url http://127.0.0.1:<puerto>` a cada comando.

## 8. Si no funciona

| Qué pasa | Qué mirar |
|---|---|
| No salta nunca | ¿Has aceptado la carpeta (y en Codex, el hook)? ¿Sale en `/hooks` o en Settings > Hooks? |
| Salta en un proyecto y en otro no | La sesión está abierta en otra carpeta |
| No salta con una herramienta | El filtro distingue el nombre exacto: `Bash` no incluye `PowerShell` |
| Claude no termina nunca | Un hook de `Stop` que sale con `2` le obliga a seguir |
| Acentos rotos | Windows PowerShell 5.1: guarda el script en ASCII o en UTF-8 con BOM |
| No sale nada en `/bitacora` | ¿Está MiGuguel en marcha? Si no, el hook calla a propósito |

## 9. Seguridad

- **Un hook corre con tus permisos de Windows:** puede leer, cambiar o borrar lo mismo que tú. Léelo antes de aceptarlo, sobre todo si viene en un repositorio ajeno.
- `claude -p` sobre un repositorio ajeno ejecuta sus hooks sin preguntar. Úsalo con `--settings '{"disableAllHooks": true}'`.
- Los datos que recibe pueden traer secretos: un comando con una contraseña, por ejemplo. No los guardes sin limpiarlos.
- Un hook que impide acciones es una ayuda, no una barrera completa: no todas las herramientas pasan por él.
