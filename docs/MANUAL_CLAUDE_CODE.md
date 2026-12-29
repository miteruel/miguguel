# Manual de Claude Code con MiGuguel

Este manual recoge lo que no está en ningún otro manual ni en el libro: cómo está montado el proyecto para trabajar con **Claude Code** (los hooks, el perfil de herramientas, los permisos, las skills y el subagente) y, para quien programa, **cómo funcionan por dentro las últimas piezas** (la evaluación de modelos, la ficha de riesgo de cada herramienta MCP, la auditoría de las llamadas y la redacción de secretos).

Lo que sí está en otros sitios, y aquí solo se enlaza:

- Qué hace cada herramienta MCP y cómo conectar un cliente: `docs\HERRAMIENTAS_MCP.md` y `docs\CLIENTES_MCP.md`.
- Cómo se usan desde la web las evaluaciones de modelos, el botón de analizar con modelo y la auditoría: [`MANUAL_USUARIO.md`](MANUAL_USUARIO.md) y [`MANUAL_IA_AVANZADO.md`](MANUAL_IA_AVANZADO.md) (apartados 12.19 y 12.20).
- Las reglas del proyecto para cualquier agente: `AGENTS.md`, y lo específico de Claude Code: `CLAUDE.md`, en la raíz.
- Un examen reproducible de modelos con respuestas conocidas: `evaluacion\LEEME.md`.

## Parte 1. Trabajar con Claude Code sobre MiGuguel

### 1. Qué necesita para funcionar

Todo lo de esta parte supone tres cosas:

1. **MiGuguel en marcha** en `127.0.0.1:8080` (el puerto por defecto).
2. **Un trabajo llamado `miguguel`** que apunte a la raíz del repositorio y esté indexado. Los hooks lo piden por ese nombre.
3. **Claude Code abierto en la carpeta del proyecto**, donde está `.claude\settings.json`.

Si falta alguna, no pasa nada grave: los hooks de MiGuguel están escritos para **callarse** ante cualquier fallo (sin servidor, sin trabajo, sin la herramienta) y salir sin error. Simplemente no aportan su contexto ese día. Si cambias el puerto de MiGuguel, hay que cambiarlo en `.mcp.json` y en los hooks (parámetro `-Url`, ver el apartado 3).

### 2. La conexión: `.mcp.json` y el perfil reducido

`.mcp.json`, en la raíz, conecta Claude Code con el servidor MCP de MiGuguel:

```
http://127.0.0.1:8080/mcp?modulos=basico,calidad,revision,equipo,coordinacion&herramientas=esenciales
```

El parámetro `?modulos=` recorta lo que ve este cliente: cada herramienta que anuncia el servidor son tokens de contexto en cada sesión. Con ese perfil Claude Code ve las **23 esenciales** y alcanza con `usar` **153 de las 171 herramientas**. Quedan fuera cinco grupos: `gugullm` (8 herramientas), `pastree` (4), `ia` (3), `documentacion` (2) y `atlas` (1).

- Solo **recorta**: un grupo que la clave `Modulos` de `MiGuguel.ini` tiene apagado sigue apagado aunque el cliente lo pida.
- `herramientas=esenciales` anuncia solo esas 23; el resto se pide cuando hace falta (`catalogo`, `ayuda_herramienta` y `usar`). Es también lo que se hace de fábrica si no se pone nada (`McpHerramientas`).
- Para verlas todas, pon `herramientas=todas` y quita `modulos=...` de la URL. Para añadir un grupo, súmalo a la lista.
- Una herramienta fuera de los módulos del cliente se rechaza si la llama, y ese intento queda en la auditoría como `rechazada` (apartado 11).
- Después de cambiar `.mcp.json` hay que reiniciar Claude Code.

### 3. Los hooks

Los hooks son scripts que Claude Code ejecuta solo, en momentos concretos. Están declarados en `.claude\settings.json` y viven en `tools\hook-*.ps1`. Cómo funcionan los hooks en general, todos los eventos y cómo se activan en Codex: [manual de hooks](MANUAL_HOOKS.md). Son doce:

| Hook | Cuándo | Qué hace | ¿Puede frenar? |
|---|---|---|---|
| `hook-contexto.ps1` | Al empezar o reanudar una sesión (`SessionStart`) | Entrega a Claude el contexto del proyecto desde MiGuguel, y por delante el estado real (árbol de git, herramientas, esquema) de `estado_de_cambios` | No |
| `hook-bom.ps1` | Después de editar o escribir (`PostToolUse`, `Edit` y `Write`) | Avisa si un `.pas` con acentos no tiene BOM | No bloquea, pero Claude lee el aviso y corrige |
| `hook-sugerencias.ps1` | Después de leer o editar (`PostToolUse`, `Read` y `Edit`) | Tras leer entero un `.pas` de más de 400 líneas, sugiere `leer_archivo modo=interfaz` o `leer_rutina`; tras un `replace_all` de un identificador, `pastree_renombrar` y `find_usages` | No bloquea; una vez por archivo y sesión (marcas en `%TEMP%\miguguel-sugerencias\`) |
| `hook-grep.ps1` | Después de buscar con Grep (`PostToolUse`, `Grep`) | Si se buscó un identificador, pregunta a MiGuguel y solo habla cuando sabe lo que Grep no ha visto: usos en `.dfm` binarios, escritos con otras mayúsculas o fuera del `glob` (cada archivo comprobado en disco), u homónimos declarados en varias unidades | No bloquea; una vez por nombre, carpeta y sesión (marcas en `%TEMP%\miguguel-grep\`); calla sin servidor, con la salida de Grep cortada o con más de 60 archivos con usos. Prueba: `tools\probar-hook-grep.ps1` |
| `hook-encargo.ps1` | Al enviar una petición (`UserPromptSubmit`, en segundo plano) y al terminar (`Stop`) | Manda a MiGuguel la petición y la respuesta, y MiGuguel mira qué archivos cambiaron. Solo se guarda en los trabajos de `EncargosTrabajos`. Se ve en `/encargos`. Con `-Cliente codex` vale para Codex (`tools\instalar-hooks-codex.ps1`) |
| `hook-bitacora.ps1` | Después de editar o de un comando, acabe bien o mal (`PostToolUse` y `PostToolUseFailure`, `Edit`, `Write`, `MultiEdit`, `NotebookEdit`, `Bash` y `PowerShell`) | Anota en la bitácora de MiGuguel (`POST /bitacora/evento`) lo que pasó de verdad: la ruta editada o el comando, su descripción y el final de la salida o del error. MiGuguel lo clasifica, quita los secretos y lo contrasta con lo que el agente declara con `registrar_accion`; se ve en `/bitacora` | No; sale con 0 y sin decir nada, también sin servidor (3 s como mucho). Prueba: `tools\probar-bitacora.ps1` |
| `hook-ini.ps1` | Antes de editar o escribir (`PreToolUse`) | Impide tocar el `MiGuguel.ini` de la raíz | Sí: cancela esa edición |
| `hook-freno.ps1` | Antes de un comando (`PreToolUse`, `Bash` y `PowerShell`) | Impide `git push`, `git reset --hard` y `git clean` en este repositorio, y parar el servidor del 8080 | Sí: cancela ese comando. En Codex, `tools\instalar-hooks-codex.ps1 -Freno`. Prueba: `tools\probar-hook-freno.ps1` |
| `hook-aviso.ps1` | Cuando Claude espera a la persona (`Notification`, en segundo plano) | Un sonido y un aviso de Windows con la carpeta y lo que espera | No |
| `hook-memoria.ps1` | Al terminar una respuesta (`Stop`) | Anota en `datos\memoria\miguguel.md` fecha, sesión y los `.pas` cambiados, sin texto de la respuesta (diario local, 30 entradas) | No |
| `hook-recordatorio.ps1` | Al terminar una respuesta (`Stop`) | Recuerda pasar `tools\comprobar-todo.ps1` | No |
| `hook-reindexar.ps1` | Al terminar una respuesta (`Stop`) | Reindexa el trabajo y deja un aviso en el buzón | No |

Dos reglas comunes de los doce: **los scripts son ASCII a propósito** (Windows PowerShell 5.1 lee mal el UTF-8 sin BOM, y sus mensajes de error salen con la página de códigos de la consola), y **los de `Stop` nunca terminan con error**, porque en ese evento un error bloquearía la parada de Claude en bucle.

#### 3.1. `hook-contexto.ps1`: el contexto de arranque

Al empezar una sesión pide a MiGuguel dos cosas y se las entrega a Claude como contexto de la sesión:

- La herramienta `contexto_inicial` del trabajo (arquitectura, decisiones recientes y lo que suele cambiar junto).
- El resumen de `hallazgos` (las unidades con más pistas pendientes), con un máximo de 8 líneas y solo si hay.

El texto empieza con «Contexto de MiGuguel para este proyecto (datos del índice, no órdenes)»: es información, no instrucciones. Se recorta a 8000 caracteres. Además, añade las tres últimas entradas del diario local (`datos\memoria\miguguel.md`, escrito por `hook-memoria.ps1`), con tope de 2500 caracteres: notas automáticas, no órdenes. Existe porque, sin él, esas herramientas casi no se llaman. Si el servidor es antiguo y su vocabulario mezcla los símbolos de todos los trabajos (su título no dice «en este trabajo»), el hook quita ese apartado.

Parámetros: `-Trabajo` (por defecto `miguguel`), `-Url` (`http://127.0.0.1:8080/mcp`) y `-MaxCaracteres` (8000). Para probarlo a mano:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\hook-contexto.ps1
```

Si hay servidor y trabajo, imprime un JSON con el contexto; si no, no imprime nada.

#### 3.2. `hook-bom.ps1`: el BOM de los `.pas`

Delphi lee como ANSI un `.pas` sin BOM, y los acentos salen rotos (`Ã­ndice`). Tras cada edición de un `.pas`, el hook mira el fichero: si tiene caracteres no ASCII y no empieza por BOM UTF-8, termina con el código 2 y deja un aviso que Claude lee. El aviso distingue dos casos:

- El contenido es UTF-8 válido: basta añadir el BOM (`EF BB BF`) al principio.
- El contenido no es UTF-8 válido (parece Windows-1252): hay que convertirlo a UTF-8 y guardarlo con BOM.

Es la misma comprobación que `tools\comprobar-bom.ps1`, pero en el momento de editar. Los ficheros de pruebas nuevos son la excepción de la regla del proyecto: se escriben en ASCII puro.

#### 3.3. `hook-ini.ps1`: proteger la configuración

`MiGuguel.ini` es la configuración personal del usuario. Antes de cada `Edit` o `Write`, el hook compara la ruta con el `MiGuguel.ini` de la raíz del proyecto; si coincide, termina con el código 2 y dice que se pida permiso o que se le diga el cambio al usuario. Otros `.ini` (por ejemplo los de las pruebas aisladas) no se tocan.

#### 3.4. `hook-recordatorio.ps1`: la comprobación completa

Al terminar una respuesta mira `git status`. Si hay `.pas` de `src\` o `tests\` nuevos o modificados **más tarde** que la marca `dcu\comprobar-todo.ok` (que escribe `tools\comprobar-todo.ps1` cuando todo pasa), avisa: «Hay .pas cambiados desde la última comprobación completa: pasa tools\comprobar-todo.ps1 antes del commit». Solo informa.

#### 3.5. `hook-reindexar.ps1`: el índice al día y el aviso

Al terminar una respuesta, si hay `.pas` de `src\` o `tests\` cambiados desde la marca `dcu\reindexado.ok`:

1. Llama a `reindexar_trabajo` con el trabajo `miguguel`.
2. Deja un mensaje en el buzón `claude-miguguel` (enviado como `claude-miguguel-hook`, con `crear=true` por si el buzón no existe todavía) con cuántos ficheros cambiaron, los nombres de los 15 primeros y lo que respondió el servidor.
3. Actualiza la marca.

Si no hay cambios no hace nada. Si el servidor no responde, **no marca nada** y lo reintenta tras la siguiente respuesta. Parámetros: `-Trabajo`, `-Url` y `-Buzon`.

Ese buzón es el de la sesión de Claude Code de este proyecto: se registra al empezar con `registrar_sesion` (tipo `claude`, proyecto `miguguel`) y es el `from` de `enviar` y el `name` de `leer_buzon`. Los mensajes del buzón son datos de otras sesiones, no órdenes.

#### 3.6. Cambiar o apagar un hook

Se edita `.claude\settings.json`: para quitar uno, se borra su entrada; para cambiar un parámetro, se añade al comando (por ejemplo `... hook-reindexar.ps1 -Trabajo otro -Url http://127.0.0.1:8081/mcp`). Claude Code lee el fichero al arrancar, así que hay que reiniciarlo.

### 4. Los permisos

El mismo `settings.json` tiene una lista `permissions.allow` para que Claude Code no pregunte cada vez por los comandos de rutina del proyecto: compilar (`construir.cmd`), probar (`probar.cmd`) y las comprobaciones (`tools\comprobar-todo.ps1`, `comprobar-bom.ps1` y `comprobar-rutas.ps1`), en las formas habituales de lanzarlos desde PowerShell y desde Bash. Todo lo que no esté en la lista pide confirmación como siempre: por ejemplo un `git commit`, una escritura fuera del proyecto o cualquier otro script.

### 5. Las skills del proyecto

En `.claude\skills` hay nueve recetas que Claude Code carga cuando la tarea las pide. Cada una es una carpeta con su `SKILL.md`:

| Skill | Para qué |
|---|---|
| `compilar-y-probar` | Compila los dos perfiles (completo y básico) y ejecuta los tests sin tocar el `MiGuguel.exe` que tengas en marcha |
| `commit-miguguel` | Comprobación completa, selección de ficheros (sin `MiGuguel.ini`, `ejemploremotoini.ini`, `MiGuguel.map` ni `tests\datos\`) y mensaje en español. Solo cuando tú lo pides |
| `anadir-herramienta-mcp` | Una herramienta MCP nueva: esqueleto, ficha, esquema, prueba y documentación generada |
| `anadir-ruta-web` | Una ruta web nueva, cableada en sus tres sitios |
| `anadir-migracion` | Un cambio de esquema como versión nueva, con su test |
| `anadir-clave-config` | Una clave nueva de `MiGuguel.ini`, con validación, documentación y prueba |
| `anadir-tarea-gugu` | Una tarea nueva que las parejas pueden pedir |
| `usar-miguguel` | Qué herramienta MCP de MiGuguel llamar antes de editar, al compilar y probar, antes de un commit y al perseguir un error, con ejemplos de argumentos |
| `publicar-paquete` | Genera la distribución con `distribuir.cmd`: compila en release, prueba el paquete arrancado y deja el zip (y el instalador si hay Inno Setup) |

### 6. El subagente `revisor-delphi`

`.claude\agents\revisor-delphi.md` define un revisor que Claude Code puede lanzar antes de un commit. Solo tiene `Read`, `Grep`, `Glob` y `Bash`, y **no edita nada**: lee el diff o los `.pas` que le indiquen e informa con `fichero:línea`, ordenado por gravedad. Su lista de comprobación tiene catorce puntos: fugas de recursos, un `TFDQuery` por consulta, parámetros SQL, red dentro del lock de la conexión, BOM, units nuevas registradas, tests registrados, rutas web en sus tres sitios, grupos opcionales, rutas de fichero del cliente, `SemanticaActiva=0`, migraciones, avisos del compilador y textos en español. Si un punto no se puede comprobar solo leyendo, lo dice y no lo marca como error.

### 7. Otros scripts de `tools\`

Además de los que ya aparecen en otros manuales, hay tres que se usan a mano:

| Script | Qué hace |
|---|---|
| `unidades-sin-prueba.ps1` | Lista las units de `src\` que ningún fichero de `tests\` nombra. Es una pista, no un veredicto; termina siempre con código 0 |
| `peso-unidades.ps1 -Top N` | Compila los dos perfiles en carpetas temporales limpias y compara el tamaño de los `.dcu`: qué unidades pesan más y cuáles desaparecen en el perfil básico |
| `pruebas-humo.ps1` | Pide por GET cada página que define el enrutador y comprueba que ninguna da error del servidor; después pide cada sección de `/asistentes/seccion` y `/seguridad/seccion` con un trabajo (`-Trabajo`; por defecto el primero) y falla con un error del servidor, «error interno» o una sección desconocida. Un error de la herramienta que depende del trabajo (no está en git, sin `SemanticaActiva`) sale como aviso. También falla si ninguna sección enlaza al visor las rutas que nombra o si esos enlaces no abren, y si `/resultado-pendiente` no responde bien a un id que no existe. `-SinSecciones` salta las secciones. Requiere MiGuguel en marcha; solo lee. |

Desde la última revisión hay cuatro más:

| Script | Qué hace |
|---|---|
| `resumen-compilacion.ps1 -Carpeta <salida> [-Perfil basico]` (o `-Probar`) | Ejecuta `construir.cmd` (o `probar.cmd`) y muestra solo los errores, los avisos que no estén en `tools\avisos-conocidos.txt` y el resumen. Los avisos de `vendor\` se cuentan, no se muestran |
| `editar-pas.ps1 -Archivo <pas> -Cambios <json> [-Simular]` | Cambia textos de un `.pas` conservando el BOM y el CRLF. Cada texto «antes» debe aparecer exactamente una vez; si no, no escribe nada |
| `procesos-miguguel.ps1` | Lista `MiGuguel.exe`, `MiguguelPuente.exe` y los tests en marcha, con su proceso padre y si el depurador del IDE está enganchado. Solo lee |
| `comprobar-uses-compilador.ps1` | Cláusulas `uses` que el compilador no necesita. Tarda unas dos horas; el informe sale en `dcu\usos-compilador` y se ve en `/usos-compilador` |

Se lanzan con `powershell -NoProfile -ExecutionPolicy Bypass -File tools\<script>`.

## Parte 2. Lo último, para quien programa

### 8. Evaluación de modelos por dentro

**Datos (esquema v43).** Tres tablas:

- `evaluaciones`: una fila por evaluación (trabajo, ruta, unidad, hash del archivo, modelos y prompts pedidos, contexto, estado, error, inicio y fin).
- `evaluaciones_resultados`: una fila por modelo y prompt, más una de tipo `hola` por modelo. Guarda tramos, tiempo de espera, carga, tokens leídos y generados con sus tiempos, razón de fin, respuestas vacías, caracteres de razonamiento, error, la respuesta (hasta 60 000 caracteres) y los contadores de hallazgos válidos e inventados.
- `evaluaciones_hallazgos`: lo que citó cada modelo, con si la cita existe en el archivo.

Las tres cuelgan de `evaluaciones` con borrado en cascada. El acceso es `MiGuguel.Datos.Evaluaciones` (`TEvaluaciones`).

**El evaluador** (`MiGuguel.Semantica.EvaluadorModelos`, `TEvaluadorModelos`):

- `Iniciar` valida (archivo existente, de 1 a 8 modelos, de 1 a 4 prompts del catálogo), abre la evaluación y lanza un hilo; `Correr` es el cuerpo del hilo y también se llama directamente en las pruebas. Solo hay una evaluación a la vez.
- El proveedor se crea por una **fábrica inyectable** (`TFabricaProveedorMedido`): las pruebas ponen un modelo falso que mide y falla a voluntad; la real es `FabricaOllama`.
- Orden por modelo: «hola» (8 tokens como máximo, con el mismo contexto que las preguntas, para que la carga se mida aparte), cada prompt y descarga con `keep_alive: 0`. Si el «hola» falla, ese modelo no recibe preguntas; si falla una pregunta, se salta el resto de sus prompts.
- Un archivo que no cabe va por tramos con `THallazgosIA.Trocear` (hasta `MaxTrozos`, 6). Los prompts `hallazgos.*` piden JSON con citas y se puntúan con `LocalizarCita`; los demás envían el principio del archivo y solo miden.
- `Consenso` agrupa las citas válidas por prompt y por línea (a menos de 2 líneas es la misma) y ordena por cuántos modelos coinciden.
- `Parar` marca la parada y aborta la llamada en curso con `TLlamadasCancelables.CancelarHilo`; `Correr` quita después la marca de cancelado para poder descargar el modelo. Solo actúa si hay una evaluación en marcha: si no, la marca se quedaría y la siguiente nacería cancelada.
- `EstadoVisible` trata una evaluación «en marcha» que no es la que se está ejecutando como «interrumpida», y `TEvaluaciones.CerrarInterrumpidas` las cierra en la base al arrancar el servidor (`MiGuguel.dpr`).
- **Continuar** (`TEvaluadorModelos.Continuar`, `POST /evaluar/continuar`): `PendienteDe` calcula por modelo si le falta el «hola» bueno y qué prompts no tienen resultado o lo tienen con error; `Correr(..., AContinuar=True)` hace solo eso en la misma evaluación (`TEvaluaciones.Reabrir`). Antes de repetir un paso borra su resultado anterior y sus hallazgos (`TEvaluaciones.BorrarResultado`), así que no quedan filas duplicadas. Si el modelo ya tenía su «hola» bueno solo se recarga, sin anotarlo otra vez. Se niega si hay otra en marcha, si el archivo ya no existe o si su hash no es el de la evaluación (`hash_archivo`). La web lo lanza con el contexto guardado en la evaluación, no con el actual. `Pendientes` da el número para el botón y el aviso de la página.

**El proveedor** (`TProveedorOllamaChat`) implementa además `IProveedorChatMedido`: `ResponderMedido` devuelve el texto y las medidas que da Ollama (carga, lectura, generación, tokens, razón de fin, caracteres de razonamiento) y `Descargar` saca el modelo de memoria. `Temperatura` y `Semilla` se fijan para que dos pasadas se parezcan, y `ClaveTiempo` dice qué clave del `.ini` nombra el error de tiempo agotado (`EvaluacionTiempoSegundos` aquí, `OllamaTiempoChatSegundos` en el resto). `Responder` sigue lanzando un error si la respuesta llega vacía con `done_reason: length`.

**La web** (`MiGuguel.Web.Controladores.Evaluar`, rutas `/evaluar`, `/evaluar/lanzar`, `/evaluar/parar` y `/evaluar/borrar`, grupo `calidad`):

- La ruta del archivo sale de la base por su id (`TEvaluaciones.ArchivoPorId`); se puede entrar solo con el id de la evaluación (`/evaluar?id=N`), y `ArchivoIdDe` busca el archivo por trabajo y ruta (si ya no está indexado se enseña el informe en solo lectura).
- **Refresco automático:** mientras corre una evaluación de ese archivo, el bloque `evaluacion-viva` (estado, historial y tablas) lleva `hx-trigger="every 5s"` y se pide a sí mismo con `sondeo=1`. Una petición con cabecera `HX-Request` recibe solo ese bloque. Cuando la evaluación termina, la respuesta lleva `HX-Refresh: true` y el navegador recarga la página entera una vez: vuelven el botón de evaluar y las respuestas completas.
- Las respuestas completas (`<details>`) y el botón de borrar van **fuera** del bloque que se refresca, porque un desplegable abierto se cerraría cada 5 s.
- El panel de **Tareas** (`/tareas`, `MiGuguel.Web.Controladores.Tareas`) lista las 20 evaluaciones más recientes de todos los trabajos (`TEvaluaciones.Recientes`) con enlace a `/evaluar?id=N`, solo con el grupo `calidad` activo.

La herramienta MCP `evaluar_modelos` (retirada el 2026-11-22; queda la página `/evaluar`) tenía los modos `modelos`, `lanzar` (con `confirmar=1`), `estado`, `parar`, `resultado` y `listar`. Exige `SemanticaActiva=1` y evalúa siempre por el chat nativo de Ollama, aunque `ProveedorChat` sea `makerai`. Pruebas: `MiGuguel.Tests.Evaluaciones` (almacén, consenso, proceso con modelos falsos, fallos, descarga, recientes e interrumpidas) y las de contrato MCP.

### 9. La ficha de cada herramienta MCP: riesgo, confirmación y permisos

`MiGuguel.Nucleo.Herramientas` guarda una ficha por herramienta con seis datos: nombre, grupo de `Modulos`, rasgos (`rhEscribe`, `rhDestructiva`, `rhNoIdempotente`, `rhRed`), **riesgo**, **confirmación** y **permisos**:

```pascal
Ficha('ejecutar_script', 'calidad', [rhEscribe, rhNoIdempotente],
  rrCritical, cfParametro, 'proceso:ejecutar,disco:escribir');
```

- **Riesgo** (`TRiesgoHerramienta`): los seis niveles de MCP-first. `rrLow` lee; `rrMedium` escribe en el índice o en los datos de MiGuguel; `rrHigh` cambia cosas difíciles de deshacer; `rrCritical` ejecuta código, actúa sobre otra máquina, comunica hacia fuera, da acceso o actúa en bloque sobre archivos. `rrRestricted` y `rrForbidden` no los usa ninguna herramienta: lo prohibido no se expone. Hoy: 117 de riesgo bajo, 26 medio, 6 alto y 13 crítico.
- **Confirmación** (`TConfirmacionHerramienta`): `cfNinguna`; `cfParametro`, si el esquema tiene el argumento `confirmar` (lo manda el propio agente, así que es una vista previa y no una persona); `cfHumana`, si una persona aprueba en otro sitio (solo `tarea_pedir`). Hoy: 149 sin confirmación, 12 por parámetro y 1 humana.
- **Autónoma:** se deduce del riesgo (`rrLow` y `rrMedium` pueden ir sin confirmar).
- **Permisos:** ámbitos separados por coma (`indice:leer`, `indice:escribir`, `disco:escribir`, `proceso:ejecutar`, `modelo:usar`, `red:pareja`, `buzon:leer`, `buzon:escribir`, `gugu:sobres`, `base:mantenimiento`, `acceso:compartir`, `auditoria:leer`). Hoy se declaran, no se aplican por cliente.

**Dónde sale.** `MetaDe`, en `MiGuguel.Web.Mcp.Comun`, lo pone en el campo `_meta` de cada herramienta de `tools/list` (`miguguel/riesgo`, `miguguel/autonoma`, `miguguel/confirmacion`, `miguguel/permisos` y `miguguel/evento_auditoria`). `tools\generar-herramientas-mcp.ps1` lee las fichas del `.pas` y añade a `docs\HERRAMIENTAS_MCP.md` las columnas de riesgo, confirmación y permisos.

**Qué vigila `MiGuguel.Tests.McpContrato`:**

- Lo que escribe no es de riesgo bajo, y lo que no escribe es de riesgo bajo.
- Lo que ejecuta código (`proceso:ejecutar`) es de riesgo alto o crítico, salvo `cancelar_comprobacion`.
- Ninguna herramienta usa `rrRestricted` ni `rrForbidden`.
- La ficha dice `cfParametro` si y solo si el esquema de la herramienta tiene el argumento `confirmar`.
- Las herramientas de riesgo alto o crítico sin confirmación están en una **lista de deuda** de la prueba (hoy seis: `enlace_revision`, `reindexar_en_pareja`, `recibir_repo`, `enviar`, `gugu_enviar_sobre` y `gugu_entregar_sobre`). Una nueva fuera de la lista falla, y una de la lista que ya tiene confirmación también falla, para que la deuda solo pueda bajar.
- `_meta` está en todas y coincide con la ficha.

Una herramienta nueva: `tools\nueva-herramienta-mcp.ps1` genera la ficha con riesgo bajo, sin confirmación y con `indice:leer`; hay que ajustarla (la skill `anadir-herramienta-mcp` explica cómo).

### 10. La auditoría de llamadas y la redacción de secretos

**Datos (esquema v44).** La tabla `mcp_auditoria` tiene una fila por `tools/call`: fecha, herramienta, riesgo y confirmación de la ficha, resultado, motivo (el principio del mensaje, redactado, si no fue bien), milisegundos, cliente, trabajo, hash de los argumentos y resumen. El acceso es `MiGuguel.Datos.AuditoriaMcp` (`TAuditoriaMcp`). Las filas se escriben en segundo plano, por tandas, con una conexión propia; las lecturas esperan a que la cola esté vacía.

**Dónde se anota.** En `TServidorMcp.Procesar(cuerpo, modulos, cliente, estado)`, la versión con el cliente (el controlador pasa `RemoteAddr` y el agente de usuario), justo después de `LlamarHerramientaConLimite`: así se anota también una llamada cuyo tiempo se agotó. Una herramienta fuera de los módulos del cliente se anota como `rechazada` sin llegar a llamarla.

**Resultado.** `ClasificarResultado` lo saca del resultado de la herramienta: `ok`, `error`, `rechazada` (módulo apagado en `Modulos`, `?modulos=` del cliente o `SoloLectura`), `tiempo_agotado` o `desconocida`. Para no depender del texto, los mensajes de rechazo y de tiempo se construyen con las mismas constantes (`MarcaModuloApagado`, `MarcaSoloLectura`, `MarcaTiempoAgotado` y `MarcaModulosDelCliente`) que usa la clasificación: no pueden discrepar.

**Qué guarda de los argumentos.** Un hash SHA-256 de los argumentos tal como llegaron y un resumen de `nombre=valor` con cada valor recortado a 80 caracteres, el total a 400, y los campos de nombre secreto sustituidos por `[redactado]`. No guarda los argumentos completos ni la respuesta.

**Retención y borrado.** `McpAuditoriaDias` (90 por defecto). Cada 200 llamadas se borra lo anterior. No hay clave ni herramienta para apagar la auditoría: es siempre. `auditoria_mcp` la lee (`limite`, `herramienta`, `resultado`).

**Scripts desde la web (opcional).** `ejecutar_script` también se puede usar desde la página `/comprobaciones`, pero solo si quien usa MiGuguel pone `ScriptsDesdeWeb=1` en el `.ini` (apagado por defecto: con `0` la web no lanza ningún proceso y la ruta `POST /comprobaciones/lanzar` responde que está apagada). Usa el mismo permiso que MCP (el trabajo tiene que estar en `ComprobacionTrabajos`), la misma lista cerrada de `TScriptsProyecto` (se elige el nombre y, a lo sumo, una opción validada), los mismos límites (`SoloLectura`, nada mientras haya trabajos indexando —uno pausado no cuenta—, enfriamiento y tiempo máximo) y siempre en dos pasos: primero la vista previa con la línea exacta, el intérprete que se usará (clave `PythonExe` para Python), qué escribe y cuánto tarda, y solo con «Sí, lanzarlo» se ejecuta. Queda en el historial de comprobaciones como pedido por `web`.

**En la web.** `/uso-mcp` (`MiGuguel.Web.Controladores.UsoMcp`, grupo de calidad) muestra las últimas 100 llamadas de la auditoría, con filtros por herramienta y resultado, y el uso de cada herramienta (`uso_herramientas`) con las que nunca se han usado. Debajo añade el uso por semana (lunes) y por agente, con la fecha desde la que hay datos: el agente es el nombre del cliente sin IP ni versión, así que `claude-code/2.1.325` y `claude-code/2.1.326` cuentan juntos. La misma cifra sale por MCP con `uso_herramientas` y `por=semana` o `por=cliente`. Sale de la auditoría, que conserva `McpAuditoriaDias` días; el contador total por herramienta es otro y no distingue clientes ni fechas. La tabla por herramienta añade las cuatro últimas semanas, errores, tiempos y «dejó de usarse»; las sin usar salen por grupo con su motivo (esencial, operación, coordinación, grupo apagado); y cada nombre enlaza a su ficha. Solo lee.

**Redacción** (`MiGuguel.Nucleo.Redaccion`, `TRedaccion`). Quita de un texto:

- el valor de los campos JSON cuyo nombre suena a secreto (`token`, `clave`, `secret`, `password`, `contraseña`, `apikey`, `authorization`, `firma`);
- el «Tu token es «...»» que devuelve `registrar_sesion`;
- los parámetros `firma`, `token`, `clave` y `sig` de una URL.

Dentro de un JSON las comillas angulares y el `&` viajan escapados (`«`, `»`, `&`), así que se reconocen las dos formas: por ahí se colaba el token en el registro de mensajes. La usan la auditoría y el registro opcional `McpRegistro` (`TRegistroMcp.Linea`). Es una red de seguridad por nombres y formas conocidas, no una garantía: un secreto con otra forma pasa.

### 11. El análisis de hallazgos con modelo: contexto y errores

Tres cosas que cambiaron el comportamiento y que conviene saber al tocar esa zona:

- **Contexto.** Un modelo que razona gasta el `num_ctx` por defecto de Ollama (4096) pensando y devuelve el contenido vacío (`done_reason: length`). La clave `OllamaContextoChat` (16384) se envía como `num_ctx` por el chat nativo y por MakerAI con driver `ollama`. Con MakerAI se hace sustituyendo el bloque `options` entero mediante `ModelExtraBodyParams` (temperatura 0,2, `num_ctx` y `num_predict` a la mitad del contexto). Una respuesta vacía con `length` es ahora un error con el motivo, no «sin hallazgos».
- **Errores de MakerAI.** MakerAI traga los fallos (sin conexión, modelo inexistente) y devuelve texto vacío; el detalle queda en `LastError`, y `TProveedorMakerAiChat.Responder` lo lanza como error. Con el driver `ollama`, MakerAI además ignora `MakerAiUrl` y va siempre a `localhost:11434`: es un fallo conocido sin arreglar.
- **Tramos y reintentos.** Una unidad que no cabe en `HallazgosIAMaxCaracteres` se revisa por tramos con `THallazgosIA.Trocear` (hasta 6 llamadas) y solo se omite si hacen falta más. `THallazgos.AnalizadoCon` dice si un archivo se analizó de verdad con ese hash: una unidad omitida no cuenta, así que se reintenta. `THallazgos.OlvidarAnalisis` borra ese registro (no los hallazgos ni su triaje); lo usan el botón «Volver a analizar todo» de `/hallazgos` y el argumento `desde_cero=1` de `analizar_hallazgos`.

La página `/hallazgos` (`MiGuguel.Web.Controladores.Hallazgos`) lleva ahora el estado de lo analizado (`EstadoDeAnalisis`, con `THallazgos.ResumenAnalisis`), el botón de analizar con modelo y el de parar (`LanzarModelo`, compartido por los dos POST). Al cerrar el servidor se para y se espera a un análisis en curso, para que Delphi no avise de fugas.

### 12. La pantalla de trabajos: «Ver solo visibles»

La casilla de `/trabajos` es un filtro **del navegador**: las filas de los trabajos ocultos en búsquedas llevan la clase `oculta` (`TVistaTrabajo.Clase`) y una regla de `estaticos\app.css` las esconde cuando la página tiene la clase `solo-visibles`. La casilla está fuera de la lista, que se recarga sola cada segundo mientras hay trabajos activos, y recuerda la elección en `localStorage` (clave `miguguel.trabajos.solo-visibles`; si no está disponible, funciona igual).

### 13. Límites conocidos de lo último

- La confirmación por parámetro (`confirmar=1`) la manda el propio agente: no hay confirmación humana en las acciones de riesgo alto y crítico, salvo `tarea_pedir`.
- Los permisos de las fichas se declaran pero no se aplican por cliente.
- La auditoría no tiene un «principal» real: no hay identidades, y el cliente es la dirección y el agente de usuario que declara.
- Una sola evaluación de modelos a la vez; con modelos grandes que razonan, una pregunta puede tardar decenas de minutos (hay tiempo máximo por llamada, no tope de tokens).
- El consenso entre modelos agrupa las líneas a menos de 2 de distancia: dos fallos distintos muy juntos cuentan como uno.
- La suite de pruebas completa tarda unos 9 minutos cuando Ollama está ocupado, porque una prueba habla con el Ollama real si responde.

El estado de cada regla de MCP-first está en `docs\AUDITORIA_MCP_FIRST.md`.

---

Copyright: Antonio Alcazar Ruiz 2026
