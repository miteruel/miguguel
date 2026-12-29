# Diseño: comprobación completa desde MCP

Estado: **implementado** (opción (a) para la documentación; 20 minutos y 60 s; página `/comprobaciones` incluida). Fecha: 2026-10-26.

## Para qué
Hoy un agente (Claude o Codex) puede editar código y consultar el índice, pero no puede saber si el proyecto sigue compilando y pasando pruebas sin que una persona ejecute `tools\comprobar-todo.ps1`. `puerta_de_commit` solo mira el código y el índice. Este diseño añade la parte que falta: lanzar la comprobación real, seguirla y leer el resultado, con las mismas garantías que el resto de MiGuguel (nada irreversible, nada fuera del proyecto, nada con rutas que mande el cliente).

## Qué hace `comprobar-todo.ps1` (hechos del script actual)
Seis pasos: pruebas (`probar.cmd`), compilación sin avisos en perfil completo y básico (`construir.cmd` a una carpeta temporal), BOM, rutas web, documentación MCP y ciclos. Tarda minutos. Tiene dos efectos secundarios que el diseño debe tratar:
- el paso 5 **reescribe `docs\HERRAMIENTAS_MCP.md`** si estaba desactualizado;
- al pasar, escribe la marca `dcu\comprobar-todo.ok` (la usa el hook `Stop`).

Además compila en `tests\` y `dcu\`: si la persona está compilando en el IDE a la vez, se pisan.

## Herramientas nuevas (grupo `calidad`)
| Herramienta | Argumentos | Escribe | Qué hace |
|---|---|---|---|
| `comprobar_proyecto` | `root`, `confirmar` | sí | Sin `confirmar=1`: dice qué ejecutaría, cuánto suele tardar y si hay algo que lo impida. Con `confirmar=1`: lanza la comprobación y devuelve un `id` al momento |
| `estado_comprobacion` | `id` (opcional) | no | Paso actual (n/6), si sigue en marcha, tiempo, y al terminar: PASA / NO PASA con los fallos (archivo:línea) |
| `cancelar_comprobacion` | `id` | sí | Para el proceso y sus hijos |

Es asíncrona porque `McpTiempoMaximoSeg` (60 s por defecto) cortaría una llamada de minutos. El agente lanza, hace otra cosa y consulta; la salida completa queda en `datos\comprobaciones\<id>.log`.

## Seguridad (lo que hace que sea aceptable)
1. **Desactivada por defecto.** Clave nueva `ComprobacionTrabajos=` en `MiGuguel.ini` (lista de nombres de trabajo, vacía = apagado). La activa la persona; yo no toco ese fichero.
2. **El comando es fijo.** Solo se ejecuta `powershell -NoProfile -ExecutionPolicy Bypass -File <raíz del trabajo>\tools\comprobar-todo.ps1 -Raiz <raíz>`. El cliente manda el nombre del trabajo; la ruta sale de la base. Nunca se acepta una ruta, un comando ni argumentos del cliente.
3. **Solo trabajos de la lista**, y solo si el script existe dentro de la raíz del trabajo (se comprueba que la ruta resuelta no sale de la raíz).
4. **Una a la vez.** Si hay una en marcha, la segunda se rechaza con el `id` de la primera.
5. **Respeta `SoloLectura`:** bloqueada en ese modo (compila y escribe).
6. **No pisa el programa en marcha.** El script ya compila a carpetas temporales y a `tests\`; no toca el `MiGuguel.exe` en ejecución. Aun así se rechaza si hay una indexación activa o si existe un fichero de bloqueo `dcu\comprobando.lock` (lo crea esta herramienta y también puede crearlo quien compile en el IDE).
7. **Límite de tiempo:** 20 minutos; al pasarlo se mata el árbol de procesos y se marca «agotada».
8. **Entorno limpio:** se pasa solo `PATH`, `TEMP` y lo que necesite RAD Studio (`BDS`); nada de claves.
9. **Salida acotada:** el log se corta a 2 MB; las respuestas MCP devuelven lo esencial, no el log entero.
10. **Registrado:** cada lanzamiento queda en el registro de comunicaciones MCP (si está activo) y en el log con el agente que lo pidió.

## El efecto sobre `HERRAMIENTAS_MCP.md`
Hay que decidirlo (ver preguntas). Opciones: (a) añadir un parámetro `-SoloVerificar` al script para que el paso 5 compare sin escribir; (b) dejar que regenere, porque es un fichero generado y se revisa en el commit; (c) saltar ese paso en las ejecuciones desde MCP. Recomendación: **(a)**, así una comprobación por MCP no cambia ficheros del proyecto, y el fallo dice «regenera con el script».

## Resultado estructurado
`estado_comprobacion` devuelve, además del texto:
- `estado`: `en_marcha`, `paso`, `pasos_totales`, `ok`, `fallo`, `cancelada`, `agotada`;
- `fallos`: lista de `{paso, resumen, detalle[]}` a partir de las líneas «FALLA» del script;
- `pruebas`: encontradas / pasadas / falladas (se leen del resumen de DUnitX);
- `duracion_seg`.

Para el agente, el contrato es: **«PASA» solo si el script salió con código 0 y el resumen de pruebas no tiene fallos**. Si no se pudo leer algo, no hay veredicto, y lo dice.

## Integraciones
- `puerta_de_commit` añade una línea: «Última comprobación completa: PASA hace 12 min (sin cambios desde entonces)» o «No hay comprobación completa desde los últimos cambios». Se compara con la marca de tiempo del `.ok` y los ficheros cambiados.
- Al terminar, aviso opcional al buzón de la sesión que la lanzó (`comprobacion_terminada`), sin contenido de código.
- Página `/comprobaciones` en la web: historial, estado, log. Solo lectura, con botón de cancelar.
- Esquema/despacho: la ficha en `MiGuguel.Nucleo.Herramientas` (grupo `calidad`, rasgos `rhEscribe`), los tres descriptores y la rama de despacho, y la prueba de coherencia del catálogo ya existente.

## Pruebas
- Unidad de ejecución con un script falso (un `.ps1` de prueba que imprime pasos, falla en el 3.º, duerme largo para probar la cancelación y el tiempo agotado).
- Rechazos: trabajo no autorizado, script fuera de la raíz, modo `SoloLectura`, segunda ejecución simultánea, `confirmar` ausente.
- Interpretación de la salida con ejemplos reales: todo bien, fallo de pruebas, aviso de compilación, doc desactualizada.
- No se ejecuta nunca el `comprobar-todo.ps1` real desde las pruebas.

## Esfuerzo y fases
1. **Núcleo de ejecución** (lanzar, seguir, cancelar, límites, log): M.
2. **Herramientas MCP y configuración:** S.
3. **Interpretación del resultado + `-SoloVerificar`:** S.
4. **Integración con `puerta_de_commit` y página web:** S/M.

## Riesgos
- Un agente que lance comprobaciones en bucle: lo frena el «una a la vez» y se puede añadir un enfriamiento (p. ej. 60 s entre lanzamientos).
- Competencia con el IDE de la persona (mismo `dcu\`): mitigado por el fichero de bloqueo, pero no eliminado. Conviene que el script use una carpeta de salida propia.
- La comprobación tarda y ocupa CPU: puede ralentizar el servidor; se lanza con prioridad baja.

## Preguntas para decidir
1. ¿Activas esto en `miguguel` solamente o también en otros proyectos con su propio script?
2. ¿Opción (a), (b) o (c) para el paso de la documentación?
3. ¿Aceptas el enfriamiento de 60 s y el límite de 20 minutos?
4. ¿Quieres la página `/comprobaciones` en la primera versión o después?

---

Copyright: Antonio Alcazar Ruiz 2026
