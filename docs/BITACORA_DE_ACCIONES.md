# La bitácora de acciones: qué cuenta, qué no y cómo leerla (2026-12-22)

La bitácora guarda **lo que los agentes (Claude Code, Codex…) hacen en tus repositorios y cómo acabó**. Es para ti, no para ellos: no se les enseña al empezar, y solo la leen si la piden. Se abre en `/bitacora` (Herramientas → Qué se ha hecho).

Este documento explica cómo funciona y la juzga con sus propios datos: las 112 acciones que tenía el servidor el 22 de diciembre, de una sola sesión de Claude Code entre las 17:58 y las 21:44. Las opciones de la página están en `MANUAL_USUARIO.md`.

## 1. En pocas palabras

- **Sirve hoy** para ver qué comandos se lanzaron, a qué hora, cuáles dieron error y qué commits salieron.
- **No sirve todavía** para saber si unas pruebas pasaron. Un `ok` significa «el comando no dio error», que no es lo mismo.
- **No dice qué archivos cambiaron** cuando el agente edita por consola. Para eso están los encargos (`/encargos`).
- **Un comando en segundo plano** queda como `desconocido`: se ve empezar, pero no cómo acaba.

## 2. De dónde salen las acciones

| Origen | Quién lo escribe | Cuánto fiarse |
|---|---|---|
| **Observado** | El hook `tools\hook-bitacora.ps1`, después de cada edición y cada comando de Claude Code, sin que el agente haga nada | Vio el comando de verdad. El resultado tiene los límites del apartado 4 |
| **Declarado** | El propio agente, con la herramienta MCP `registrar_accion` | Es su versión. Vale por el porqué, que el hook no puede ver |

Cada acción lleva fecha, sesión, trabajo, tipo (`edicion`, `comando`, `compilacion`, `prueba`, `commit`, `decision`, `error`, `nota`), resultado (`ok`, `fallo`, `parcial`, `cancelado`, `desconocido`) y un resumen. Si los hay, también el detalle, los archivos y el commit.

**El contraste** cruza las dos fuentes. Cuando un agente declara `ok` en una compilación, una prueba o un commit, se busca lo último observado de ese tipo en el mismo trabajo durante las tres horas anteriores:

- **respaldada:** acabó bien;
- **contradicha:** falló;
- **sin respaldo:** no se vio acabar nada de ese tipo.

Comprueba que hubo *algo* de ese tipo, no que fuera *esa misma* acción, y tampoco mira de qué sesión era.

## 3. Lo que ha registrado hasta ahora

| Dato | Acciones |
|---|---|
| Total | 112 |
| Observadas / declaradas | 112 / **0** |
| Comandos / pruebas / commits / compilaciones | 89 / 14 / 8 / 1 |
| Con resultado `fallo` | 4 |
| Con archivos anotados | **0** |
| Sin trabajo asignado | 10 |

**La captura en silencio funciona; pedírselo al agente, no.** El servidor MCP pide a los agentes que usen `registrar_accion` al terminar cada paso, y en toda la sesión no se usó ni una vez. Como el contraste necesita acciones declaradas, tampoco ha llegado a actuar con datos reales.

**El reconocimiento de comandos ha mejorado.** Con la primera versión, leer un script de pruebas contaba como «prueba», y hay cuatro acciones marcadas como «commit» que no lo eran (apuntan a `904d6c8`, un commit anterior). Desde que se instaló la versión que mira qué se ejecuta, y no qué se nombra, las siete compilaciones, pruebas y commits anotados tienen bien el tipo. Las anotaciones antiguas se quedan como estaban.

## 4. Dónde engaña

Casos reales de esa sesión, de más a menos grave.

**De un comando en segundo plano no se sabe cómo acabó.** La última comprobación completa se anotó como «prueba, ok» a las 21:26:44, nada más lanzarla, y terminó varios minutos después. **Corregido el mismo día:** ahora queda como `desconocido`, y no respalda ni contradice lo que declare el agente. Las anotaciones anteriores no cambian, y el resultado final sigue sin constar.

**Un fallo tapado por el comando sale como `ok`.** A las 21:10 un script se rompió al empezar. El comando acababa en `echo "sale $?"`, que siempre termina bien, y quedó como `ok`. Solo hay una excepción: si la salida trae el resumen de pruebas de Delphi con fallos, se corrige a `fallo`.

**De varios commits en un comando solo quedaba el último.** A las 21:36 se hicieron dos, `9530217` y `e67281d`, y solo consta el segundo. Con los tres de las 19:44 pasó igual. **Corregido el mismo día:** constan todos los que dice la salida de git y, si Claude Code dice cuánto duró el comando, también los del registro de git. Si no hubo ninguno nuevo, no se pone el anterior.

**No hay archivos si se edita por consola.** Solo se anotan cuando el agente usa su herramienta de edición. En esta sesión se cambiaron decenas de archivos y no consta ninguno.

**Algunas acciones no tienen trabajo.** Si la sesión se abre en la carpeta que contiene los proyectos y el comando no nombra ninguno, no se sabe a cuál pertenece. No aparecen al filtrar por trabajo.

**Codex necesita su propio hook.** `tools\instalar-hooks-codex.ps1` lo prepara y tú lo aceptas en Codex (Settings > Hooks, o `/hooks` en la terminal). Con una sesión real (2026-12-27) se vio que los comandos llegan, pero sin su código de salida, y todos quedaban como `desconocido`. **Corregido el mismo día:** el hook lo lee del archivo de la sesión de Codex. Si no lo encuentra, sigue siendo `desconocido`. De los demás agentes solo se sabe lo que declaren.

## 5. Privacidad

- Se guarda el comando completo (hasta 4000 caracteres con su salida). No se guarda aparte el contenido de los archivos editados, pero **si el agente los escribe desde la consola, ese texto va dentro del comando**.
- Los secretos se tapan antes de guardar: cabeceras `Authorization`, `token=`, `password=`, `clave=`, `--token valor` y claves con prefijo conocido (`sk-`, `ghp_`…). Es una lista de patrones, así que algo puede escaparse. Desde el 22 de diciembre tapa también `contraseña=valor` y la asignación `Password := 'valor'` de Delphi, pero no una contraseña escrita en una frase («la contraseña es…»).
- Todo queda en la base local. La exportación en JSONL lleva los mismos datos: revísala antes de compartirla.
- Desde la página no se puede cambiar ni borrar nada. Lo antiguo se borra solo a los 90 días (`BitacoraDias`).

## 6. Bitácora o encargos

**El encargo es lo que tú pediste; la bitácora, lo que el agente hizo.** Si pides «arregla el buscador», hay un encargo. Los veinte comandos y ediciones que hicieron falta son veinte acciones de la bitácora, y se ven también dentro de ese encargo.

| | Encargos | Bitácora |
|---|---|---|
| Cada línea es | Una petición tuya | Una acción del agente |
| Archivos cambiados | Todos los que ve git, comparando antes y después | Solo los que edita con su herramienta |
| Dice si algo falló | Cuántas acciones fallaron | Cuál, a qué hora y con qué salida |
| De fábrica | Apagados: `EncargosTrabajos` en `MiGuguel.ini` y reiniciar | Anota en cuanto el hook está puesto |
| Se conserva | 365 días | 90 días |
| La puede leer un agente | No | Sí, con la herramienta `bitacora` |

| Quieres saber | Mira |
|---|---|
| Qué pediste, qué contestó y qué archivos cambiaron | `/encargos` |
| Qué comandos lanzó, en qué orden y cuáles fallaron | `/bitacora` |
| Por qué se tomó una decisión | `/decisiones`, si alguien la registró |
| Dónde se habló de algo, sin saber en cuál de ellos | `/buscar-todo`, que busca en todos a la vez |

Empieza por el encargo y baja a la bitácora cuando algo no cuadre. El desarrollo está en `MANUAL_USUARIO.md`, «Qué se ha hecho».

## 7. Qué mejoraría

Hecho el mismo día: todos los commits de un comando, tapar `contraseña=` y `:=`, y los hooks para Codex. Los de Codex se probaron con una sesión real el 2026-12-27. Queda:

1. **Más señales de fallo en la salida,** además de las pruebas de Delphi. Con cuidado: buscar la palabra «error» daría muchos avisos falsos.

**Lo que no haría:** insistir a los agentes para que declaren más. Les estorba, y los datos dicen que no funciona. Tampoco usaría la bitácora como prueba de que algo está bien: para eso están `comprobar-todo.ps1` y sus resultados.

---

Copyright: Antonio Alcazar Ruiz 2026
