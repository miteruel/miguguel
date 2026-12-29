# Evaluación de las herramientas MCP (2026-11-21)

Evaluación de las 197 herramientas del servidor MCP de MiGuguel (commit 27de77a más los cambios de E5 y 5.4 sin commit). Cada herramienta se llamó en vivo con argumentos realistas sobre dos copias aisladas, no sobre el servidor en marcha (8080). Es un documento fechado: las cifras son las de ese día.

## 1. Cómo se hizo

- **Banco:** el ejecutable del perfil completo compilado aparte. **Copia A** (puerto 8098): un clon del repositorio indexado como `miguguel` (708 archivos), con Atlas, pastree y GuGu-LLM activos. **Copia B** (8099): `src\Nucleo` (54 archivos) con embeddings de Ollama, para las herramientas de IA. Las dos copias se **emparejaron de verdad** para probar las 21 herramientas de parejas y tareas.
- **Pasada completa:** `tools/call` a las 197 con argumentos de verdad (unidades, rutinas y archivos que existen). Las de riesgo alto o crítico se llamaron sin `confirmar` (vista previa). Después, a mano y con `confirmar=1`: `compilar_unidad`, `pruebas_de`, `fugas_de`, `atlas_revisar`, `pastree_referencias`, `analizar_hallazgos` y `consulta_lote`.
- **Comprobación del resultado:** no basta con que responda. Cada respuesta se contrastó con el código: que la rutina exista, que la llamada esté o no, y que los usos sobrantes que señala Atlas no se usen.
- **Uso real:** `uso_herramientas` del servidor del usuario (1715 llamadas desde el 2026-10-24).
- **Pruebas:** cuántas veces el nombre de la herramienta aparece entre comillas en `tests\` (llamada directa por MCP). Es un mínimo: muchas se prueban por su clase de núcleo, sin nombrarlas.

**Escalas (0-100 %).** **Fiabilidad:** responde, el resultado es correcto al comprobarlo, los errores dicen qué pasa y no rompe nada. **Utilidad:** cuánto sirve en el trabajo real con un proyecto Delphi, medida por el uso y por juicio. **Ahorro:** tokens y pasos que ahorra frente a hacerlo con Read, Grep o un script. Un 0 significa que no ahorra (por ejemplo, `leer_archivo` frente a Read). Fiabilidad y utilidad salen de lo medido; el ahorro es una estimación razonada, no una medida.

## 2. Resultado global

| Medida | Valor |
|---|---|
| Herramientas evaluadas | 197 |
| Respuesta en la pasada completa | 174 correctas; 23 con error: 21 esperados y con un mensaje claro (sin semántica en esa copia, ids que no existen, argumentos que faltan) y 2 «error interno» |
| Fiabilidad media | 81 % (ponderada por uso real: 85 %) |
| Utilidad media | 40 % (ponderada por uso real: 59 %) |
| Ahorro medio | 43 % (ponderado por uso real: 43 %) |
| Veredicto «núcleo» | 20 |
| Veredicto «mantener» | 136 |
| Veredicto «arreglar» | 17 |
| Veredicto «ocultar o retirar» | 24 |
| Sin ninguna llamada real desde que se mide | 73 |
| Sin llamada directa en `tests\` | 97 |
| Tiempo de respuesta | mediana 26 ms; más de 1 s solo en atlas_revisar (48 s), ask_code (15 s), secretos (11 s), explicar_rutina (7 s), tablas_sql (6 s), mensaje_de_commit (4 s), auditoria_completa (3 s) |

**Lectura.** La mayoría de las herramientas funcionan y responden rápido. El valor se concentra en una veintena de herramientas de núcleo (buscar, dependencias, ficha, antes de cambiar, compilar, pruebas y diagnóstico). Ahí la fiabilidad es alta y el ahorro, real: una llamada sustituye a varios grep y lecturas enteras. Lo flojo son los detectores que cuentan por nombre (mezclan rutinas homónimas), las herramientas que redacta llama3.2 y un fallo de cerrojo que afecta a todas, porque vacía el índice.

### Por grupo

| Grupo | Herramientas | Fiabilidad | Utilidad | Ahorro | Llamadas reales |
|---|---|---|---|---|---|
| `basico` | 28 | 81 % | 52 % | 44 % | 1194 |
| `calidad` | 80 | 83 % | 41 % | 50 % | 219 |
| `equipo` | 21 | 76 % | 26 % | 26 % | 101 |
| `revision` | 37 | 79 % | 45 % | 49 % | 90 |
| `coordinacion` | 10 | 91 % | 33 % | 10 % | 67 |
| `gugullm` | 8 | 85 % | 16 % | 11 % | 33 |
| `ia` | 6 | 59 % | 37 % | 35 % | 7 |
| `documentacion` | 2 | 79 % | 38 % | 62 % | 3 |
| `atlas` | 1 | 85 % | 65 % | 70 % | 1 |
| `pastree` | 4 | 82 % | 48 % | 60 % | 0 |

## 3. Fallos encontrados (por gravedad)

1. **[Arreglado, ver §7] Una reindexación con llamadas MCP a la vez pierde carpetas enteras y se da por terminada.** Se reprodujo 3 de 3 veces: se reindexa `miguguel` mientras se hacen llamadas MCP rápidas. Cada vez acaba «terminado» con 703, 654 y 656 de 708 archivos y `último error: Carpeta …\src\Datos: [FireDAC][Phys][SQLite] ERROR: database is locked`. La carpeta entera desaparece del índice (548 → 506 unidades; `ficha_unidad MiGuguel.Datos.Conexion` ya no la encuentra). `cambios_pendientes` dice 0 pendientes, porque no ve lo que falta. Antes había pasado dos veces sin buscarlo, una con el trabajo vacío (0/708). (En una primera versión de este informe se citaba `catalogoprogramas`, «terminado, 498/582», como la misma señal en el servidor real. No lo era: reindexado con el arreglo, sin ningún error, queda en 472/556; el índice tiene los 472 archivos que se recorren, y es el total del progreso el que cuenta de más. La causa no era la rama quitada: el recuento previo seguía las uniones de carpeta y el recorrido no; las 13 de `casino\.claude\skills` sumaban justo los 84 de diferencia. Arreglado: `ContarCandidatos` aplica los mismos cortes que `RecorrerCarpeta`.) Causa probable: la auditoría del MCP escribe cada llamada con una conexión propia (`MiGuguel.Datos.AuditoriaMcp.pas:274`, `CrearConexion`), contra la regla de una sola conexión de escritura. En WAL, la transacción del indexador recibe SQLITE_BUSY sin esperar, y la carpeta se deshace entera (`TParcelas.GuardarCarpeta`). Afecta a todas las herramientas que leen el índice.
2. **[Arreglado, ver §7] Las tareas entre parejas actúan sobre la tarea equivocada.** `tarea_aprobar`, `tarea_rechazar`, `tarea_cancelar` y `tarea_estado_pareja` leen `id` con `ArgumentoEnteroEntre(..., 0, 1, ...)`. Un id que llegue como texto («999») vale 0, se sube al mínimo 1 y se actúa sobre la tarea 1. Se comprobó: `tarea_rechazar id="999"` rechazó la tarea 1. La comprobación `if LId = 0` nunca salta. En `tarea_aprobar` (crítica, ejecuta órdenes en la otra máquina) solo lo frena que `confirmar` en texto tampoco se lee y se queda en vista previa.
3. **[Arreglado, ver §7] Los mensajes de error buenos se convierten en «error interno».** Cuando el núcleo lanza `EArgumentException` con un texto claro, el despacho (`MiGuguel.Web.Mcp.pas:1622`) solo deja pasar tal cual `EBaseOcupada`. Lo demás lo cambia por «error interno (código X)». Casos: `importar_conocimiento` («El formato no es miguguel-conocimiento»), `tarea_estado_pareja` («ha respondido 404») y, en el servidor real, `estado_pareja` («No se puede llegar a equipo2»). El agente no puede corregir lo que no ve.
4. **[Arreglado, ver §7] `buscar_firma` no encuentra genéricos.** Las firmas se guardan como `TArray < string >` y la búsqueda de `TArray<string>`, el ejemplo de su propia descripción, no devuelve nada.
5. **[Arreglado, ver §7] `/buscar` (y probablemente `search_code`) falla con líneas enormes.** En el servidor real: `Variable length column [texto] overflow. Value length 119954, column maximum length 32767`. Lo mismo que la regla de 64 bits, pero con el tamaño de la cadena.
6. **[Arreglado, ver §7] Los detectores que cuentan por nombre mezclan homónimas.** `rastro_rutina` presenta tres rutinas `Texto` distintas como cambios de firma de una sola. `codigo_dificil` y `nombres_mejorables` suman los usos de todas las homónimas («Analizar», 234 usos; «Datos», 774, repetido). `constantes_repetidas` empareja mal las comillas: « then» sale con 1452 apariciones.
7. **[Arreglado, ver §7] `puerta_de_commit` compara con el índice, no con git.** Dio PASA con dos archivos modificados sin commit, porque el índice estaba al día.
8. **[Arreglado, ver §7] Efectos fuera de la copia.** `tuguguel_crear` escribe en `E:\proyectos-tuguguel` (ruta fija) aunque MiGuguel corra aislado. Se borró a mano el proyecto de prueba que creó. `tuguguel_compilar` compila sin pedir confirmación (es deuda conocida, R19).
9. **[Mitigado, ver §7] La IA local (llama3.2) no está a la altura.** `ask_code` cita el archivo correcto, pero inventa el código. `mensaje_de_commit` corta el asunto y repite viñetas. `resumen_de_cambios` es relleno. `consulta_lote` llama variables globales a los tipos y las funciones.
10. **[En parte, ver §7] Menores.** `impact` devuelve las rutas en minúsculas. La línea «Por tipo» de `find_usages` cuenta la página y no el total. `plan_de_cambio` y `donde_va_esto` se equivocaron de unidad y de capa en los casos probados. `catalogo` pone `cambios_juntos` delante de `impact` para «qué se rompe si cambio esta unidad». `muertas_confianza` pone primero métodos `[Test]` que DUnitX llama por RTTI.

Lo que salió bien y merece decirse: `atlas_revisar` encontró **6 usos sobrantes reales** en `MiGuguel.Web.Mcp.Calidad.pas` (comprobados: ningún tipo de esas unidades aparece en el archivo). `pastree_referencias` dio 265 referencias en 2 s. `compilar_unidad`, `pruebas_de` y `fugas_de` funcionan de punta a punta sin tocar el exe en marcha. `verificar_afirmacion` acertó con citas. Las vistas previas de las herramientas peligrosas son claras.

## 4. Las mejores (valor = fiabilidad × utilidad)

| Herramienta | Fiabilidad | Utilidad | Ahorro | Llamadas reales |
|---|---|---|---|---|
| `compilar_unidad` | 90 % | 85 % | 70 % | 0 |
| `pruebas_de` | 88 % | 85 % | 70 % | 0 |
| `unit_dependencies` | 92 % | 80 % | 75 % | 497 |
| `find_usages` | 85 % | 85 % | 60 % | 11 |
| `search_code` | 85 % | 85 % | 35 % | 59 |
| `antes_de_cambiar` | 88 % | 80 % | 75 % | 3 |
| `diagnostico` | 92 % | 75 % | 70 % | 4 |
| `leer_rutina` | 85 % | 75 % | 65 % | 7 |
| `diff_semantico` | 90 % | 70 % | 70 % | 0 |
| `contexto_inicial` | 88 % | 70 % | 60 % | 5 |
| `ayuda_herramienta` | 92 % | 65 % | 40 % | 1 |
| `comprobar_cambio` | 85 % | 70 % | 60 % | 2 |
| `comprobar_proyecto` | 85 % | 70 % | 50 % | 3 |
| `fugas_de` | 85 % | 70 % | 75 % | 0 |
| `ficha_unidad` | 78 % | 75 % | 65 % | 5 |
| `explicar_error` | 88 % | 65 % | 50 % | 3 |
| `estado_indice` | 70 % | 80 % | 50 % | 138 |
| `impact` | 80 % | 70 % | 65 % | 4 |
| `atlas_revisar` | 85 % | 65 % | 70 % | 1 |
| `impacto_cambios` | 85 % | 65 % | 70 % | 2 |

## 5. Qué haría

1. [Hecho, §7] **Una sola conexión de escritura para la auditoría del MCP.** Que pase por `TFabricaConexiones.Bloquear` o que reintente. Y que un lote del indexador que falla deje el trabajo en error, no en «terminado» con el índice vacío. Es lo más grave: cualquier agente que llame al MCP mientras se reindexa puede vaciar el índice.
2. [Hecho, §7] **Leer los enteros también cuando llegan como texto,** y no subir un 0 al mínimo cuando el argumento falta o no se entiende. Afecta a las tareas; conviene revisar los 47 usos de `ArgumentoEnteroEntre`, porque también `confirmar` en texto se ignora.
3. [Hecho, §7] **Dejar pasar los mensajes de `EArgumentException`** en el despacho del MCP y en los de los grupos (una línea por despacho).
4. [Hecho, §7] **Normalizar las firmas** (quitar los espacios alrededor de `<` y `>`) al guardar o al buscar.
5. [Hecho, §7] **Columna `texto` larga:** recortar o leer como memo en la búsqueda.
6. **Ocultar o retirar** las de utilidad muy baja y sin uso (sección 6, veredicto «ocultar o retirar»). Así `catalogo` las encuentra peor y el agente se distrae menos.
7. **Detectores por nombre:** que `rastro_rutina`, `codigo_dificil` y `nombres_mejorables` agrupen por archivo y clase, no solo por nombre.
8. **IA local:** no anunciar `ask_code`, `mensaje_de_commit` ni `resumen_de_cambios` como fiables con llama3.2. Avisarlo en la respuesta, o recomendar un modelo mayor.

## 6. Tabla completa

Ordenada por grupo y nombre. **Uso** son las llamadas reales en el servidor del usuario. **Pruebas** son las menciones directas en `tests\`. **ms** y **car.** son el tiempo y el tamaño de la respuesta en la pasada (vista previa en las que piden confirmar).

| Herramienta | Grupo | Riesgo | Fiab. | Util. | Ahorro | Uso | Pruebas | ms | car. | Veredicto | Nota |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `atlas_revisar` | atlas | high | 85 | 65 | 70 | 1 | 11 | 19 | 351 | núcleo | Probada: 6 usos sobrantes reales en Web.Mcp.Calidad, en 48 s. |
| `ayuda_herramienta` | basico | low | 92 | 65 | 40 | 1 | 3 | 33 | 1739 | núcleo | Ficha completa de hasta 5 herramientas. |
| `bloqueos` | basico | low | 92 | 45 | 60 | 2 | 1 | 24 | 1480 | mantener | Correcta. |
| `buscar_firma` | basico | low | 35 | 45 | 60 | 8 | 0 | 14 | 73 | arreglar | Fallo: guarda «TArray < string >» y no encuentra «TArray<string>», el ejemplo de su propia ayuda. |
| `camino` | basico | low | 92 | 55 | 80 | 15 | 2 | 71 | 68 | mantener | Exacta; sustituye varios grep encadenados. |
| `catalogo` | basico | low | 70 | 70 | 50 | 7 | 2 | 25 | 1824 | mantener | Bien con frases concretas; para «qué se rompe» pone cambios_juntos delante de impact. |
| `compactar_base` | basico | high | 88 | 25 | 30 | 0 | 2 | 6 | 77 | ocultar o retirar | Vista previa correcta. |
| `controlar_trabajo` | basico | high | 85 | 40 | 30 | 0 | 7 | 25 | 50 | mantener | Pausa y reanuda bien. |
| `diagnostico` | basico | low | 92 | 75 | 70 | 4 | 0 | 25 | 4140 | núcleo | Todo en una llamada. |
| `estado_indice` | basico | low | 70 | 80 | 50 | 138 | 6 | 26 | 267 | mantener | Dice «terminado» con 656/708 tras perder una carpeta; el error solo sale en «último error». |
| `ficha_unidad` | basico | low | 78 | 75 | 65 | 5 | 0 | 33 | 12314 | mantener | Muy completa (12 KB). Dio EConvertError en proyecto-b en el servidor real (E126257F). |
| `find_usages` | basico | low | 85 | 85 | 60 | 11 | 3 | 19 | 5847 | núcleo | Correcta. La línea «Por tipo» cuenta la página mostrada, no el total (246 archivos frente a «9 código»). |
| `impact` | basico | low | 80 | 70 | 65 | 4 | 2 | 20 | 2515 | núcleo | Correcta, pero devuelve las rutas en minúsculas. |
| `leer_archivo` | basico | low | 92 | 45 | 5 | 405 | 4 | 31 | 11002 | mantener | Fiable, pero no mejora a Read; solo sirve con un cliente sin acceso al disco. |
| `leer_rutina` | basico | low | 85 | 75 | 65 | 7 | 0 | 19 | 2961 | núcleo | Lee solo la rutina. Con nombres repetidos las devuelve todas. |
| `modulos_activos` | basico | low | 92 | 30 | 30 | 1 | 1 | 4 | 361 | mantener | Correcta. |
| `notas_de_codigo` | basico | low | 90 | 30 | 20 | 1 | 4 | 24 | 176 | mantener | Correcta. |
| `particionar` | basico | low | 40 | 15 | 20 | 0 | 0 | 79 | 401 | arreglar | Un único grupo de 607 unidades: no aporta en este proyecto. |
| `perfil` | basico | low | 90 | 35 | 50 | 2 | 1 | 28 | 2359 | mantener | Correcta. |
| `perfil_de_trabajo` | basico | low | 92 | 55 | 40 | 0 | 1 | 14 | 1861 | mantener | Recetas de herramientas por tarea. |
| `por_que_lento` | basico | low | 90 | 45 | 60 | 0 | 0 | 18 | 810 | mantener | Correcta. |
| `reindexar_trabajo` | basico | medium | 35 | 70 | 30 | 16 | 1 | 7 | 36 | arreglar | Con llamadas MCP a la vez pierde carpetas enteras (3 de 3 en la prueba de estrés) y acaba en «terminado». |
| `search_code` | basico | low | 85 | 85 | 35 | 59 | 7 | 64 | 5182 | núcleo | Correcta; ~5 KB por consulta. En el servidor real /buscar falla con una línea de 120 000 caracteres (overflow FireDAC). |
| `tuguguel_compilar` | basico | high | 80 | 30 | 40 | 1 | 1 | 116 | 63 | mantener | Compila sin confirmar (deuda R19). |
| `tuguguel_crear` | basico | medium | 80 | 30 | 50 | 1 | 1 | 84 | 113 | mantener | Escribe en E:\proyectos-tuguguel aunque MiGuguel corra en una copia aislada. |
| `tuguguel_estado` | basico | low | 85 | 25 | 20 | 7 | 0 | 7 | 20 | mantener | Correcta. |
| `tuguguel_proyectos` | basico | low | 90 | 20 | 20 | 2 | 0 | 13 | 82 | mantener | Correcta. |
| `unit_dependencies` | basico | low | 92 | 80 | 75 | 497 | 0 | 12 | 12478 | núcleo | La más usada (497). Rápida y exacta; 12 KB con las inversas. |
| `usar` | basico | medium | 92 | 60 | 0 | 0 | 4 | 84 | 9318 | mantener | Pasa por la misma gobernanza; probada. |
| `acoplamiento` | calidad | low | 90 | 55 | 70 | 6 | 1 | 63 | 999 | mantener | Exacta. |
| `analizar_estructuras` | calidad | low | 88 | 20 | 50 | 5 | 0 | 6 | 94 | mantener | Solo para CSV/XLSX. |
| `analizar_hallazgos` | calidad | medium | 88 | 55 | 55 | 9 | 6 | 25 | 148 | mantener | Estático en 2 s sobre 548 unidades. |
| `anidamiento` | calidad | low | 85 | 40 | 60 | 2 | 0 | 262 | 12229 | mantener | Correcta; 12 KB. |
| `arbol_clases` | calidad | low | 85 | 50 | 70 | 8 | 0 | 22 | 1976 | mantener | Árbol de herencia exacto desde el índice. |
| `archivar_archivos` | calidad | critical | 80 | 40 | 60 | 20 | 5 | 28 | 445 | mantener | Solo vista previa; 20 usos reales. |
| `aridad_llamadas` | calidad | low | 80 | 40 | 60 | 4 | 1 | 821 | 65 | mantener | Sin casos en MiGuguel; no se pudo ver acertar. |
| `atajos_busqueda` | calidad | low | 88 | 15 | 20 | 1 | 0 | 9 | 45 | mantener | Necesita clics registrados en la web; vacío para un agente. |
| `auditar_sesion` | calidad | low | 88 | 45 | 55 | 0 | 1 | 24 | 1454 | mantener | Correcta. |
| `auditoria_completa` | calidad | low | 88 | 55 | 75 | 2 | 0 | 2958 | 1637 | mantener | Resumen corto e informe de 48 KB en disco. |
| `auditoria_mcp` | calidad | low | 88 | 45 | 50 | 2 | 5 | 19 | 4638 | mantener | Correcta; la escribe una conexión propia (ver cerrojo). |
| `bloques_comentados` | calidad | low | 85 | 35 | 60 | 4 | 0 | 384 | 54 | mantener | Sin casos. |
| `bom_corregir` | calidad | critical | 85 | 50 | 60 | 0 | 2 | 16 | 347 | mantener | Vista previa clara; no se aplicó. |
| `bom_revisar` | calidad | low | 90 | 60 | 70 | 1 | 1 | 130 | 63 | mantener | Clave en este proyecto (acentos). |
| `cadenas_heredadas` | calidad | low | 75 | 30 | 60 | 1 | 0 | 237 | 1691 | mantener | Encuentra las cadenas de su propio detector como casos. |
| `cancelar_comprobacion` | calidad | medium | 85 | 30 | 10 | 0 | 1 | 14 | 47 | mantener | Error claro con id inexistente. |
| `cobertura_tests` | calidad | low | 85 | 40 | 60 | 4 | 0 | 14 | 213 | mantener | 78 % de rutinas con llamada desde tests. |
| `codificacion_de` | calidad | low | 90 | 55 | 70 | 0 | 0 | 156 | 111 | mantener | Lee bytes reales; 552 archivos. |
| `codigo_dificil` | calidad | low | 60 | 40 | 50 | 4 | 0 | 116 | 4318 | mantener | Cuenta usos por nombre: «Analizar» suma 234 usos de varias rutinas homónimas. |
| `comparar_trabajos` | calidad | low | 88 | 40 | 60 | 1 | 0 | 28 | 2821 | mantener | Correcta. |
| `compilar_unidad` | calidad | high | 90 | 85 | 70 | 0 | 3 | 30 | 220 | núcleo | Probada: PASA en segundos sin tocar el exe. Necesita vendor\MakerAi-13 en la raíz. |
| `comprobar_cambio` | calidad | low | 85 | 70 | 60 | 2 | 0 | 74 | 284 | núcleo | BOM, SQL, capas y registro de un archivo. |
| `comprobar_proyecto` | calidad | high | 85 | 70 | 50 | 3 | 1 | 24 | 387 | núcleo | Solo vista previa (tarda minutos); el script lo usamos en cada commit. |
| `configuracion_trabajo` | calidad | low | 90 | 50 | 50 | 5 | 0 | 15 | 477 | mantener | Correcta. |
| `consenso_revision` | calidad | low | 90 | 35 | 60 | 0 | 0 | 15 | 221 | mantener | Cruce por línea con tolerancia, correcto. |
| `constantes_repetidas` | calidad | low | 35 | 20 | 30 | 2 | 0 | 356 | 1918 | arreglar | Ruido: « then» con 1452 apariciones; empareja mal las comillas. |
| `consulta_lote` | calidad | medium | 78 | 35 | 50 | 0 | 0 | 6 | 60 | mantener | La mecánica funciona; llama3.2 confunde tipos y funciones con variables globales. |
| `consulta_vigencia` | calidad | low | 88 | 25 | 40 | 2 | 0 | 34 | 44 | mantener | Correcta. |
| `copia_aislada` | calidad | critical | 80 | 45 | 50 | 0 | 0 | 6 | 54 | mantener | Solo listado probado. |
| `copias_entre_proyectos` | calidad | low | 85 | 35 | 70 | 1 | 2 | 49 | 8118 | mantener | Detectó la copia nucleo↔miguguel. |
| `desarchivar_archivos` | calidad | critical | 75 | 25 | 50 | 1 | 1 | 6 | 30 | mantener | No probada con un archivado real. |
| `ejecutar_script` | calidad | critical | 88 | 40 | 40 | 0 | 3 | 21 | 2560 | mantener | Lista cerrada; sin nombre lista los scripts. |
| `errores_recientes` | calidad | low | 75 | 55 | 50 | 6 | 1 | 5 | 44 | mantener | No guarda el «database is locked» del indexador hasta más tarde. |
| `esqueleto_tests` | calidad | low | 85 | 45 | 50 | 2 | 0 | 7 | 1205 | mantener | Esqueleto DUnitX con los nombres reales. |
| `estado_comprobacion` | calidad | low | 92 | 60 | 30 | 4 | 0 | 15 | 73 | mantener | Clara: PASA/NO PASA con log. |
| `estado_de_cambios` | calidad | low | 85 | 45 | 50 | 3 | 0 | 5 | 817 | mantener | Correcta (sin git en la copia). |
| `evaluar_modelos` | calidad | medium | 80 | 25 | 40 | 0 | 9 | 7 | 39 | ocultar o retirar | Solo listado. |
| `excepciones_vacias` | calidad | low | 90 | 55 | 65 | 4 | 0 | 181 | 440 | mantener | Dos casos reales en Mcp.Ia. |
| `explicar_error` | calidad | low | 88 | 65 | 50 | 3 | 4 | 20 | 310 | núcleo | Ahora con columna (5.4). Línea fuera de rutina bien explicada. |
| `explicar_rutina` | calidad | low | 62 | 40 | 40 | 0 | 0 | 17 | 63 | mantener | Explicación a grandes rasgos correcta, con confusiones; 7 s. |
| `frescura` | calidad | low | 92 | 55 | 60 | 5 | 0 | 5 | 231 | mantener | Correcta. |
| `fugas_de` | calidad | high | 85 | 70 | 75 | 0 | 0 | 31 | 186 | núcleo | Probada: sin fugas en una fixture. Hay que dar el nombre exacto de la clase. |
| `hallazgos` | calidad | low | 88 | 60 | 50 | 10 | 18 | 6 | 3116 | mantener | 10 hallazgos estáticos, con cita. |
| `impacto_cambios` | calidad | low | 85 | 65 | 70 | 2 | 1 | 120 | 10806 | núcleo | Útil, pero 11 KB para un archivo. |
| `incorporacion` | calidad | low | 85 | 45 | 55 | 0 | 0 | 81 | 2831 | mantener | Útil para un proyecto ajeno. |
| `inventario_migracion` | calidad | low | 85 | 35 | 60 | 0 | 0 | 39 | 1813 | mantener | Bien para migraciones. |
| `limpiar_historial_resumenes` | calidad | critical | 88 | 20 | 20 | 5 | 2 | 21 | 108 | mantener | Vista previa. |
| `marcar_hallazgo` | calidad | medium | 90 | 45 | 20 | 21 | 4 | 8 | 108 | mantener | Funciona; 21 usos reales. |
| `mezcla_indentacion` | calidad | low | 90 | 25 | 60 | 1 | 0 | 178 | 59 | mantener | Sin casos. |
| `modelos_makerai` | calidad | low | 90 | 25 | 30 | 3 | 0 | 319 | 863 | mantener | Correcta. |
| `muertas_confianza` | calidad | low | 50 | 35 | 50 | 6 | 0 | 251 | 11269 | arreglar | 1835 candidatas; encabezan métodos [Test] que DUnitX llama por RTTI. |
| `nombres_mejorables` | calidad | low | 55 | 25 | 40 | 2 | 0 | 97 | 5387 | arreglar | Repite líneas y cuenta usos por nombre («Datos» 774 tres veces). |
| `pantallas` | calidad | low | 88 | 30 | 60 | 1 | 0 | 6 | 55 | mantener | Para proyectos con formularios. |
| `perfiles_afectados` | calidad | low | 88 | 45 | 70 | 0 | 0 | 16 | 238 | mantener | Exacta para los {$IFDEF} de los perfiles. |
| `prever_indexacion` | calidad | low | 90 | 30 | 40 | 2 | 0 | 6 | 100 | mantener | Correcta. |
| `prompts_crear` | calidad | medium | 90 | 25 | 10 | 0 | 0 | 17 | 72 | ocultar o retirar | Correcta. |
| `prompts_exportar` | calidad | medium | 90 | 20 | 10 | 0 | 0 | 40 | 196 | ocultar o retirar | Correcta. |
| `prompts_listar` | calidad | low | 92 | 30 | 20 | 4 | 0 | 16 | 1533 | mantener | Correcta. |
| `pruebas_de` | calidad | high | 88 | 85 | 70 | 0 | 0 | 64 | 2774 | núcleo | Probada: 16/16 en 1 s. No compila: exige el exe de pruebas ya hecho. |
| `pruebas_de_unidad` | calidad | low | 88 | 55 | 60 | 1 | 0 | 36 | 2622 | mantener | Lista por nombre, sin ejecutar. |
| `puntos_entrada` | calidad | low | 80 | 40 | 55 | 1 | 0 | 42 | 3750 | mantener | Útil como pista. |
| `pureza_rutinas` | calidad | medium | 80 | 25 | 40 | 0 | 1 | 9 | 104 | ocultar o retirar | Necesita lanzarla con modelo. |
| `reanalizar_codigo` | calidad | medium | 75 | 30 | 30 | 0 | 2 | 21 | 92 | mantener | Encola reindexación: mismo riesgo. |
| `refactor_seguro` | calidad | critical | 85 | 45 | 60 | 0 | 0 | 78 | 177 | mantener | Rechazó bien un símbolo público; solo renombra privados. |
| `reglas_propias` | calidad | low | 88 | 30 | 50 | 0 | 0 | 48 | 174 | mantener | Necesita reglas-arquitectura.txt. |
| `reproducir_llamada` | calidad | low | 85 | 20 | 20 | 0 | 1 | 3 | 211 | ocultar o retirar | Necesita McpRegistro=1. |
| `resumen_carpeta` | calidad | low | 80 | 30 | 50 | 6 | 1 | 41 | 128 | mantener | Necesita resúmenes. |
| `secretos` | calidad | low | 85 | 50 | 70 | 0 | 0 | 10765 | 1438 | mantener | Detecta claves de prueba en tests; 11 s. |
| `siguiente_paso` | calidad | low | 85 | 40 | 30 | 1 | 0 | 19 | 169 | mantener | Sugerencias correctas pero escuetas. |
| `sin_prueba` | calidad | low | 85 | 55 | 65 | 8 | 1 | 205 | 3485 | mantener | Por nombre; pista útil. |
| `suma_unidades_valorar` | calidad | low | 70 | 20 | 40 | 0 | 0 | 7 | 753 | ocultar o retirar | Pide ids de archivo: difícil de usar desde un agente. |
| `tablas_sql` | calidad | low | 80 | 45 | 65 | 2 | 0 | 5833 | 22008 | mantener | Correcta pero 22 KB y 6 s. |
| `tendencias` | calidad | low | 88 | 30 | 40 | 2 | 4 | 20 | 286 | mantener | Fotografías del índice. |
| `traspaso` | calidad | low | 85 | 45 | 50 | 1 | 1 | 571 | 527 | mantener | Resumen de traspaso coherente. |
| `unidades_dios` | calidad | low | 80 | 45 | 60 | 9 | 1 | 117 | 6023 | mantener | Encabezan unidades de tests; razonable. |
| `unidades_fuera_de_lugar` | calidad | low | 75 | 25 | 40 | 1 | 0 | 12 | 110 | mantener | Necesita resúmenes vectorizados. |
| `unidades_mismos_usos` | calidad | low | 75 | 20 | 30 | 0 | 0 | 67 | 14160 | ocultar o retirar | Agrupa por usos triviales (solo System.SysUtils); 14 KB. |
| `unidades_repetidas` | calidad | low | 90 | 30 | 60 | 1 | 1 | 9 | 74 | mantener | Correcta. |
| `uso_herramientas` | calidad | low | 92 | 45 | 50 | 11 | 4 | 24 | 11745 | mantener | Correcta. |
| `verificar_esquema` | calidad | low | 92 | 40 | 60 | 1 | 0 | 81 | 66 | mantener | Correcta. |
| `desuscribir` | coordinacion | high | 90 | 25 | 10 | 0 | 2 | 26 | 63 | ocultar o retirar | Correcta. |
| `enviar` | coordinacion | critical | 92 | 45 | 10 | 17 | 18 | 7 | 37 | mantener | Correcta. |
| `leer_buzon` | coordinacion | medium | 92 | 45 | 10 | 36 | 11 | 29 | 175 | mantener | Correcta. |
| `participantes` | coordinacion | low | 92 | 35 | 10 | 8 | 4 | 16 | 126 | mantener | Correcta. |
| `pedir_revision` | coordinacion | medium | 88 | 30 | 10 | 0 | 0 | 586 | 40 | mantener | Correcta. |
| `quien_edita` | coordinacion | low | 90 | 30 | 10 | 0 | 3 | 29 | 52 | mantener | Correcta. |
| `reclamar` | coordinacion | medium | 90 | 30 | 10 | 0 | 1 | 23 | 46 | mantener | Correcta. |
| `registrar_sesion` | coordinacion | medium | 92 | 45 | 10 | 6 | 19 | 35 | 122 | mantener | Correcta. |
| `suscribir` | coordinacion | medium | 90 | 25 | 10 | 0 | 2 | 25 | 56 | ocultar o retirar | Correcta. |
| `suscripciones` | coordinacion | low | 90 | 20 | 10 | 0 | 2 | 18 | 25 | ocultar o retirar | Correcta. |
| `documentacion_arquitectura` | documentacion | low | 88 | 45 | 75 | 1 | 4 | 258 | 514 | mantener | Documento de 339 KB en disco y resumen corto. |
| `documentacion_huerfana` | documentacion | low | 70 | 30 | 50 | 2 | 4 | 373 | 8718 | mantener | Muchas citas de clases de ejemplo en comentarios de tests. |
| `avisos_parejas` | equipo | medium | 88 | 25 | 20 | 0 | 1 | 32 | 71 | ocultar o retirar | Correcta. |
| `buscar_en_parejas` | equipo | low | 85 | 40 | 50 | 0 | 0 | 59 | 3377 | mantener | Probada con dos copias emparejadas: resultados de las dos. |
| `comparar_parejas` | equipo | low | 85 | 25 | 40 | 0 | 0 | 184 | 120 | ocultar o retirar | Correcta. |
| `docker_de_pareja` | equipo | low | 90 | 20 | 20 | 4 | 0 | 88 | 55 | mantener | Correcta. |
| `docker_estado` | equipo | low | 90 | 20 | 20 | 3 | 0 | 71 | 43 | mantener | Correcta. |
| `donde_indexar` | equipo | low | 88 | 20 | 20 | 0 | 0 | 11 | 158 | ocultar o retirar | Correcta. |
| `errores_de_pareja` | equipo | low | 88 | 25 | 30 | 0 | 0 | 18 | 72 | ocultar o retirar | Correcta. |
| `estado_pareja` | equipo | low | 75 | 35 | 30 | 10 | 1 | 9 | 127 | mantener | En el servidor real oculta «no se puede llegar» tras «error interno». |
| `frescura_parejas` | equipo | low | 90 | 25 | 30 | 0 | 0 | 22 | 97 | ocultar o retirar | Correcta. |
| `parejas` | equipo | low | 92 | 35 | 20 | 3 | 1 | 6 | 37 | mantener | Correcta. |
| `recibir_repo` | equipo | critical | 75 | 20 | 30 | 0 | 1 | 11 | 92 | ocultar o retirar | Sin CarpetaRecepcion lo dice; no probada a fondo. |
| `reindexar_en_pareja` | equipo | critical | 85 | 20 | 20 | 0 | 1 | 21 | 63 | ocultar o retirar | Mensaje claro de la pareja. |
| `repos_de_pareja` | equipo | low | 90 | 20 | 20 | 3 | 0 | 52 | 49 | mantener | Correcta. |
| `resumen_en_pareja` | equipo | low | 85 | 20 | 30 | 0 | 0 | 21 | 75 | ocultar o retirar | Correcta. |
| `riesgo_en_pareja` | equipo | low | 85 | 20 | 30 | 0 | 0 | 25 | 86 | ocultar o retirar | Correcta. |
| `tarea_aprobar` | equipo | critical | 35 | 30 | 20 | 1 | 1 | 31 | 30 | arreglar | Fallo: un id en texto se convierte en 1 y aprobaría la tarea 1. |
| `tarea_cancelar` | equipo | high | 35 | 25 | 20 | 0 | 1 | 30 | 30 | arreglar | Mismo fallo de id que tarea_aprobar. |
| `tarea_estado_pareja` | equipo | low | 35 | 30 | 20 | 39 | 0 | 25 | 62 | arreglar | Mismo fallo de id; con id inexistente, «error interno». |
| `tarea_pedir` | equipo | critical | 80 | 30 | 30 | 33 | 1 | 27 | 55 | mantener | Funciona; en la primera pasada, sin pareja, dio «error interno». |
| `tarea_rechazar` | equipo | medium | 30 | 30 | 20 | 0 | 1 | 28 | 18 | arreglar | Fallo probado: con id «999» rechazó la tarea 1. |
| `tareas_pendientes` | equipo | low | 90 | 30 | 20 | 5 | 1 | 5 | 43 | mantener | Correcta. |
| `gugu_abrir_sesion` | gugullm | medium | 90 | 20 | 10 | 2 | 6 | 9 | 784 | mantener | Correcta, con token. |
| `gugu_auditoria` | gugullm | low | 92 | 15 | 20 | 3 | 8 | 30 | 356 | mantener | Cadena íntegra. |
| `gugu_cerrar_sesion` | gugullm | medium | 85 | 15 | 10 | 0 | 6 | 5 | 54 | ocultar o retirar | Error claro. |
| `gugu_entregar_sobre` | gugullm | critical | 80 | 15 | 10 | 0 | 6 | 5 | 45 | ocultar o retirar | Ídem. |
| `gugu_enviar_sobre` | gugullm | critical | 80 | 15 | 10 | 2 | 19 | 8 | 54 | mantener | Probados errores claros; el envío real lo cubre prueba-gugullm.ps1. |
| `gugu_recibir_sobres` | gugullm | medium | 80 | 15 | 10 | 10 | 14 | 24 | 54 | mantener | Ídem. |
| `gugu_sesiones` | gugullm | low | 92 | 15 | 10 | 16 | 4 | 15 | 139 | mantener | Correcta. |
| `gugu_validar_sobre` | gugullm | low | 80 | 15 | 10 | 0 | 4 | 7 | 116 | ocultar o retirar | Ídem. |
| `ask_code` | ia | low | 40 | 35 | 30 | 3 | 1 | 14 | 53 | arreglar | Cita el archivo correcto, pero llama3.2 inventó el cuerpo de TRedaccion.Texto. 15 s. |
| `auditar_cambios` | ia | medium | 70 | 35 | 40 | 0 | 0 | 2515 | 1540 | mantener | Sin modelo dice por qué; con modelo no probada. |
| `buscar_por_intencion` | ia | low | 82 | 65 | 50 | 4 | 0 | 68 | 1645 | núcleo | Sin embeddings solo léxica. Con ellos acertó el archivo (Redaccion.pas #1 en los dos criterios). |
| `mensaje_de_commit` | ia | low | 55 | 30 | 30 | 0 | 0 | 5 | 64 | arreglar | Asunto cortado («archi…») y viñetas repetidas. |
| `resumen_de_cambios` | ia | low | 45 | 20 | 20 | 0 | 0 | 49 | 65 | arreglar | Texto de relleno («no se proporcionó contenido confiable»). |
| `triaje_ia` | ia | low | 60 | 35 | 40 | 0 | 0 | 24 | 64 | mantener | No probada con datos: no había hallazgos pendientes en la copia con IA. |
| `pastree_consultar` | pastree | high | 80 | 35 | 50 | 0 | 3 | 8 | 207 | mantener | Solo vista previa. |
| `pastree_impacto` | pastree | high | 80 | 50 | 60 | 0 | 4 | 25 | 127 | mantener | Solo vista previa. |
| `pastree_referencias` | pastree | high | 88 | 60 | 70 | 0 | 7 | 10 | 207 | mantener | Probada: 265 referencias en 81 archivos en 2 s. |
| `pastree_renombrar` | pastree | high | 80 | 45 | 60 | 0 | 2 | 16 | 207 | mantener | Solo vista previa. |
| `anotar` | revision | medium | 88 | 35 | 10 | 0 | 7 | 8 | 57 | mantener | Funciona con ruta relativa. |
| `antes_de_cambiar` | revision | low | 88 | 80 | 75 | 3 | 4 | 64 | 753 | núcleo | Riesgo, usos, tests y decisiones en una llamada. |
| `banco_busqueda` | revision | medium | 85 | 35 | 50 | 0 | 0 | 145 | 1591 | mantener | Mide la búsqueda; varios FALLA sin embeddings. |
| `cambios_juntos` | revision | low | 80 | 40 | 60 | 3 | 1 | 79 | 90 | mantener | Necesita varias indexaciones; sin datos en la copia. |
| `cambios_pendientes` | revision | low | 70 | 60 | 60 | 7 | 2 | 555 | 186 | mantener | No ve las carpetas que faltan en el índice: dijo 0 pendientes con src\Datos fuera. |
| `capas` | revision | low | 78 | 55 | 65 | 4 | 1 | 59 | 2250 | mantener | Orden de capas distinto del de AGENTS.md (sin Aplicacion ni Adaptadores). |
| `capsula_ticket` | revision | low | 75 | 55 | 60 | 2 | 0 | 142 | 3622 | mantener | Lista razonable con motivos; sin embeddings pierde precisión. |
| `carnet_proyecto` | revision | low | 80 | 35 | 40 | 11 | 1 | 33 | 1301 | mantener | Usa fechas de los archivos: en un clon todo parece de ayer. |
| `cobertura_de_cambio` | revision | low | 85 | 55 | 65 | 0 | 0 | 476 | 767 | mantener | Correcta sobre los cambios sin confirmar de git. |
| `contexto_de_sesion` | revision | low | 88 | 60 | 60 | 0 | 0 | 346 | 982 | mantener | Git, cambios y commits recientes. |
| `contexto_inicial` | revision | low | 88 | 70 | 60 | 5 | 1 | 173 | 1644 | núcleo | Buen arranque: arquitectura y vocabulario. |
| `cuaderno_sesion` | revision | low | 75 | 35 | 40 | 2 | 0 | 25 | 4369 | mantener | Tras indexar desde cero cuenta los 708 archivos como cambiados. |
| `decisiones_abiertas` | revision | low | 88 | 30 | 30 | 0 | 0 | 26 | 216 | mantener | Convención [abierta] poco conocida. |
| `decisiones_de` | revision | low | 90 | 40 | 30 | 1 | 1 | 31 | 86 | mantener | Correcta. |
| `diagrama_llamadas` | revision | low | 82 | 45 | 60 | 1 | 0 | 105 | 2086 | mantener | Mermaid correcto; poco legible sin renderizar. |
| `diff_semantico` | revision | low | 90 | 70 | 70 | 0 | 0 | 395 | 670 | núcleo | Exacto: rutinas nuevas y cambiadas frente a HEAD. |
| `donde_va_esto` | revision | low | 55 | 35 | 40 | 0 | 0 | 132 | 939 | arreglar | Propuso la capa tests para una rutina de Datos (la marca como dudosa). |
| `ejemplos_de_uso` | revision | low | 88 | 55 | 55 | 4 | 0 | 28 | 1698 | mantener | Pone primero las llamadas de tests. |
| `enlace_revision` | revision | critical | 85 | 30 | 30 | 1 | 1 | 16 | 313 | mantener | Enlace firmado; deuda R19 sin confirmación. |
| `exportar_conocimiento` | revision | low | 92 | 25 | 30 | 0 | 2 | 17 | 342 | ocultar o retirar | JSON correcto. |
| `falsos_positivos_de` | revision | low | 90 | 30 | 40 | 0 | 0 | 16 | 293 | mantener | Correcta; necesita triaje previo. |
| `glosario` | revision | low | 90 | 50 | 60 | 6 | 2 | 59 | 9308 | mantener | Vocabulario con usos; 9 KB. |
| `importar_conocimiento` | revision | medium | 55 | 25 | 30 | 0 | 2 | 7 | 55 | arreglar | JSON mal formado: «error interno» en vez del mensaje (ya lo tiene la excepción). |
| `informe_revision` | revision | low | 80 | 45 | 55 | 1 | 0 | 315 | 4090 | mantener | Agrega otras; 4 KB. |
| `mapa_capas` | revision | low | 85 | 45 | 60 | 8 | 1 | 63 | 4326 | mantener | Grafo por niveles; 4 KB. |
| `plan_de_cambio` | revision | low | 45 | 45 | 50 | 1 | 0 | 566 | 2542 | arreglar | Para un cambio en TBuscador.Contenido pone primero MiGuguel.Indexador.Motor. |
| `preguntas_revision` | revision | low | 70 | 35 | 40 | 1 | 0 | 25 | 4738 | mantener | Preguntas genéricas («¿puede devolver nil?») por rutina. |
| `proyecto_resumen` | revision | low | 75 | 40 | 40 | 7 | 0 | 79 | 687 | mantener | Solo carpetas del índice; sin git. |
| `puerta_de_commit` | revision | low | 65 | 55 | 40 | 1 | 5 | 717 | 393 | mantener | Mira desde la última indexación, no git: dio PASA con dos archivos modificados sin commit. |
| `rastro_rutina` | revision | low | 50 | 30 | 40 | 4 | 0 | 15 | 1034 | arreglar | Mezcla rutinas homónimas: presenta tres «Texto» distintas como cambios de firma de una sola. |
| `recorrido` | revision | low | 85 | 30 | 30 | 5 | 0 | 118 | 192 | mantener | Recorrido didáctico. |
| `registrar_decision` | revision | medium | 90 | 45 | 20 | 0 | 5 | 8 | 181 | mantener | Funciona con ruta absoluta. |
| `reglas` | revision | low | 75 | 55 | 60 | 4 | 0 | 230 | 9632 | mantener | 4 unidades sin registrar (cierto) y 200 de SQL con + (heurística ruidosa). |
| `resumen_semanal` | revision | low | 75 | 30 | 40 | 1 | 0 | 74 | 885 | mantener | Igual que cuaderno_sesion. |
| `reutilizable` | revision | low | 88 | 35 | 70 | 2 | 0 | 109 | 494 | mantener | Detectó la copia al 100 %. |
| `riesgo_cambio` | revision | low | 85 | 65 | 70 | 5 | 0 | 101 | 141 | núcleo | Coherente con impact. |
| `verificar_afirmacion` | revision | low | 88 | 55 | 60 | 0 | 0 | 36 | 579 | mantener | Veredicto correcto, con citas y límites declarados. |


## 7. Arreglos del 2026-11-21 (fallos 1 a 9 y parcelas)

Hechos el mismo día. Las puntuaciones de la tabla de la sección 6 son las de **antes** de arreglarlos.

**1. Índice que perdía carpetas.** Dos cambios:
- **El escritor de la auditoría** (`MiGuguel.Datos.AuditoriaMcp.pas`) sigue con su conexión propia, pero solo escribe con el cerrojo compartido tomado. Así no hay dos escritores a la vez, que era lo que daba «database is locked». Toma el cerrojo con plazo (`TFabricaConexiones.IntentarBloquear`, nuevo) y reintenta. Al cerrar el programa se rinde en vez de colgar el cierre.
  - Primero se probó a escribir con la conexión compartida. Se descartó: el hilo de la auditoría la creaba a destiempo cuando las pruebas cambian de base. `Tests.Buzon` falló 6 de 12 veces, con un cuelgue y una violación de acceso, frente a 0 de 12 sin el cambio.
- **El indexador** (`MiGuguel.Indexador.Motor.pas`) recuerda las carpetas cuyo recorrido falló a medias. `EliminarNoVistos` ya no borra lo que cuelga de ellas: si algo falla, se conserva lo de la indexación anterior en vez de perderlo.
- **Prueba nueva:** `Tests.Indexador.UnaCarpetaQueFallaNoSeBorraDelIndice`. Un disparador hace fallar una carpeta y la prueba comprueba que sus archivos siguen en el índice.
- **Comprobado en vivo** con la misma prueba de estrés: reanalizar 555 archivos mientras llegan llamadas MCP.
  - Ejecutable de antes: 2 de 3 reindexaciones perdieron una carpeta (648/708 y 662/708).
  - Ejecutable arreglado: 5 de 5 limpias (708/708, 548 unidades, ningún error) y las 370 llamadas quedaron en la auditoría.

**2. Id de tarea en texto.** `ArgumentoEnteroEntre` y `ArgumentoEntero` (`MiGuguel.Web.Mcp.Comun.pas`) leen el número también cuando llega como texto. En `tarea_aprobar`, `tarea_rechazar`, `tarea_cancelar` y `tarea_estado_pareja`, un id que falta o que no es un número da «Falta el argumento «id»» en vez de convertirse en la tarea 1. Prueba nueva: `Tests.McpEscritura.UnIdDeTareaEnTextoNoSeConvierteEnOtraTarea`. Efecto lateral buscado: un `confirmar` que llega como texto se lee igual en las herramientas que usan esa función.

**3. Mensajes de error.** La función nueva `ErrorMcp` (`MiGuguel.Web.Mcp.Comun.pas`) sustituye a `TRegistro.ErrorInterno(E, 'MCP')` en los 19 sitios de las unidades del MCP. Una `EArgumentException` tal cual se devuelve con su mensaje y se anota como aviso. Sus descendientes, como `EArgumentOutOfRangeException`, son fallos internos y siguen saliendo como «error interno (código)». La prueba `ImportarUnJsonInvalidoEsError` comprueba ahora que llega el motivo.

**Verificación:** `tools\comprobar-todo.ps1` correcto, con 1765 pruebas de MiGuguel y 27 de TuGuguel, los dos perfiles sin avisos y BOM, rutas, capas, documentación y manuales al día.

**Nota sobre las pruebas:** la batería completa puede tardar mucho cuando Ollama está ocupado (por ejemplo, con resúmenes del servidor en marcha). `Tests.Cierre.ChatOllamaRealResponde` espera su respuesta; parece colgada, pero no lo está.

**4. `buscar_firma` y los genéricos.** El analizador guarda `TArray < string >` y el texto buscado se comparaba tal cual. `TFirmas.NormalizarFirma` quita los espacios de junto a `<`, `>` y a los dos lados de `,`, y la consulta compara la columna normalizada igual (`REPLACE` en SQL). No hace falta reindexar. Prueba nueva `Tests.Firmas.EncuentraLosGenericosConYSinEspacios`. En una copia aislada sobre el repositorio, `TArray<string>` da 200 resultados (el tope), `TDictionary<string, Integer>` 9 y `TArray<TArchivoEncontrado>` 29; antes, ninguno.

**5. Líneas muy largas.** La columna `texto` de `lineas_fts` (FTS5) no declara tipo y FireDAC la acotaba a `FormatOptions.MaxStringSize`, 32767 caracteres. La conexión lo sube a 16 millones (`TamanoMaximoCadena` en `MiGuguel.Datos.Conexion.pas`). Así queda arreglado en todas las consultas que leen esa columna (`Buscador`, `Gemelas`, `Pendientes` y `Reglas`). Prueba nueva `Tests.Busqueda.UnaLineaMuyLargaNoRompeLaBusqueda` (una línea de 120 000 caracteres): antes daba el «Variable length column overflow». En una copia aislada con esa línea, `/buscar` y `search_code` responden en 150-240 ms y la memoria del servidor se queda entre 35 y 52 MB (pico 127 MB): el tope no reserva memoria por fila. El ejecutable anterior falla en la primera búsqueda.

**En el servidor del usuario (recompilado el 2026-11-21 05:41):** `buscar_firma` encuentra `TArray<TArchivoEncontrado>`; `estado_pareja equipo2` da ahora el motivo real («ha respondido 403: Firma no válida», que apunta a la clave de la pareja) en vez de «error interno»; `miguguel` se reindexó con llamadas MCP a la vez y terminó 775/775 sin errores.

**6. Detectores que mezclaban rutinas homónimas.** `rastro_rutina` da el rastro de cada rutina por separado, por archivo y por orden dentro del archivo (`TInstantaneas.RastroPorSitio`). `codigo_dificil` y `nombres_mejorables` cuentan solo los usos que pueden ver la rutina: mismo trabajo, en su archivo o en archivos que usan su unidad (`TAmbito.UsosVisiblesSql`). `nombres_mejorables` ya no repite líneas. `constantes_repetidas` salta la comilla de cierre (`TCalidad.Literales`). En una copia aislada, antes y después:
- **`rastro_rutina Texto`:** antes, ocho «cambios de firma» en una sola indexación. Ahora, «24 rutinas distintas», cada una con su archivo y sin cambios.
- **`codigo_dificil`:** antes, cinco «Analizar» con 234 usos cada una. Ahora, la de `Parsers.Python` con 29.
- **`nombres_mejorables`:** antes, «Datos» con 764 usos y la misma línea dos veces. Ahora, «Procesar» con 32, sin repetir.
- **`constantes_repetidas`:** antes encabezaban « then» (1452) y «) then» (409). Ahora, `10`, `200`, `'</td><td>'`…

**7. `puerta_de_commit` y git.** Si la raíz es un repositorio, revisa también lo que `git status` da sin commit. En el clon con dos archivos modificados: antes, «cambiados desde la última indexación: 0» sin revisar nada. Ahora, «con cambios sin commit según git: 2» y los dos revisados.

**8. TuGuguel fuera de la copia.** Clave nueva `TuGuguelCarpeta`: vacía, la de siempre (`E:\proyectos-tuguguel`). `copia_aislada` y `tools\copia-en-vivo.ps1` la fijan dentro de la copia. `tuguguel_compilar` pide `confirmar=1`, y la deuda de R19 baja a siete herramientas. En vivo, el proyecto se crea dentro de la copia y nada en `E:\`; `tuguguel_compilar` sin confirmar es una vista previa.

**9. IA local (mitigado, no resuelto: el modelo sigue siendo el mismo).**
- **`mensaje_de_commit`:** el asunto se corta en un espacio, no a media palabra, y se quitan las líneas repetidas.
- **`ask_code`** (y la página «Preguntar»): si más de la mitad de las líneas de código de la respuesta no está en los fragmentos que vio el modelo, se añade un aviso de que puede haberlas inventado.
- **Pruebas:** con el caso real de la evaluación (`TRedaccion.Texto`). No se ha probado en vivo con Ollama.

**Parcelas: grupos de carpetas anidadas.** Por defecto solo debían salir los grupos más altos, pero la comprobación comparaba la firma del padre con la de la propia carpeta, y esas firmas nunca coinciden. Ahora un grupo se oculta si sus carpetas están, cada una, en un padre distinto y esos padres son copias entre sí (`TControladorParcelas.DentroDeCopiasDelPadre`). Con dos copias de `x\viaje\fotos`, antes salían 3 grupos (`a/b`, `viaje` y `fotos`). Ahora sale 1, y con `todas=1` siguen los 3.

**Verificación de estos arreglos:** `comprobar-todo.ps1` correcto, con 1775 pruebas de MiGuguel y 27 de TuGuguel, y comprobación en vivo en una copia aislada frente al ejecutable anterior.

**10. Menores.** Arreglados:
- **`impact`** muestra las rutas con sus mayúsculas y el identificador tal como se pidió.
- **`find_usages`**, cuando la lista no está completa, dice «En los N mostrados: …» en vez de «Por tipo», que parecía el total.
- **`muertas_confianza`** pone en confianza «baja» los métodos de las clases de `tests\`, porque DUnitX llama los `[Test]`, `[Setup]` y `[TearDown]` por RTTI (`TConfianzaMuerta.Nivel` con la ruta). Antes encabezaban la lista con confianza media. Además, la herramienta ordenaba solo la primera página de 50 rutinas, casi todas de pruebas: ahora pide páginas hasta reunir 50 que no sean de confianza baja, con un tope de 20 páginas. En el repositorio empieza por las 7 de confianza media que hay entre las primeras 1000, y tarda 3,8 s.

No se tocan:
- **`plan_de_cambio`:** la evaluación lo juzgó mal. `MiGuguel.Busqueda.Buscador` sí estaba en el plan (puesto 2), y el orden por capas, de abajo arriba, es el previsto para editar; lo que hay es algo de ruido, con unidades poco relacionadas.
- **`donde_va_esto`:** marcó su propia respuesta como «DUDOSA».
- **`catalogo`:** falló con una sola frase.

Las tres tienen bancos de evaluación (`tools\evaluar-plan-de-cambio.ps1`, `evaluar-donde-va-esto.ps1` y `evaluar-catalogo.ps1`). Cambiarlas por un solo caso sería ajustarlas a ese caso: cualquier cambio debe medirse con su banco.

**Código muerto y homónimas (lo que quedaba del fallo 6).** `/muertas`, `muertas_confianza` y la cuenta de rutinas sin usos de `/zombis` comparaban cuántas veces aparecía el nombre, en todos los trabajos, con cuántas rutinas se llamaban así. Una llamada a una homónima, aunque fuera de otro proyecto, ocultaba la rutina muerta. Ahora (`TAmbito.SinUsosSql`) una rutina está sin usos si no tiene ninguna referencia que no sea una declaración en su mismo trabajo y, si es suelta, en su unidad o en las que la usan. A un método le vale cualquier referencia del trabajo, porque se le puede llamar por una clase base de otra unidad, y los `override` no salen, porque los llama la clase base. Medido en una copia aislada con dos trabajos (el repositorio y `E:\comun`):
- **Repositorio:** de 1835 a 1814; salen 21 `override` (como `TRespuestaFalsa.SendRedirect`) y no entra ninguna nueva.
- **`E:\comun`:** entran 4 que una homónima de otro sitio ocultaba, como `SincronizarEtiquetas` de `catalogoprogramas` y `ParseJSONFile` de `serchi`.
- **Tiempo:** la primera página de `/muertas` pasa de 0,26 s a 0,8 s. `muertas_confianza` lee 1000 rutinas de una vez en lugar de hasta 20 páginas con su recuento cada una, y baja de 4,5 s a 0,7 s.

Sigue sin distinguir dos métodos con el mismo nombre en un mismo trabajo.

**Corrección del 2026-11-22: era mucho más lento de lo medido.** Las cifras de arriba son de una copia con dos trabajos pequeños. En el servidor del usuario, con nueve trabajos (`proyecto-d` con 6000 archivos, `proyecto-a`...), `/muertas` tardó **503 s** en una llamada, y además con el cerrojo de escritura tomado, así que paró la web y el indexado mientras duró. La condición era una subconsulta por rutina sobre todo el índice. Se rehízo (`TRutinasMuertas`): por trabajo, se cuentan una vez las referencias y las declaraciones de cada nombre, las rutinas que quedan se comprueban en tres consultas por tandas de 150 archivos (override y visibilidad de las sueltas), todo con la conexión de lectura y soltándola entre tanda y tanda, y el resultado se guarda hasta que el trabajo se reindexa. Mismos resultados que antes en los dos trabajos de la copia pequeña (145 y 1814 rutinas, ninguna diferencia). En una copia grande (el repositorio, `proyecto-d`, IATODO y `proyecto-c`: 4,2 millones de referencias): `proyecto-d` la primera vez 30,7 s (la versión anterior, que solo tenía el cerrojo de lectura, no se midió completa: el repositorio solo ya tardaba 108 s), `/muertas` de todos 8,6 s, una página ya calculada 0,3 s y `/zombis` 0,6 s; durante el cálculo, la peor espera de otra lectura de la web fue de 1,6 s. Lección: medir con el volumen del usuario antes de dar una cifra por buena.

---

Copyright: Antonio Alcazar Ruiz 2026
