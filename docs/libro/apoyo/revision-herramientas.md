# Revisión de las herramientas poco o nada usadas

Hecha el 2026-10-31 sobre el trabajo `miguguel`. De las 147 herramientas, 54 no se han llamado nunca desde que se mide y unas 40 más se han llamado una o dos veces. Aquí se separa **por qué** no se usan, qué pasó al probarlas y qué hacer con cada una. La conclusión práctica es que casi ninguna sobra: o dependen de un hábito que no existe, o de una segunda sesión o máquina, o se pisan con otra herramienta.

## 1. Lo que ocurrió al probarlas

Se llamó a 16 de las 54, de solo lectura y sobre `miguguel`. Resultado:

| Herramienta | Resultado | Veredicto |
|---|---|---|
| `explicar_error` | **Fallo real**: «List index out of bounds (0)». Reutilizaba un `TFDQuery` con otro número de parámetros (el mismo defecto que tuvo `documentacion_huerfana`). | **Arreglada**, con test (falla sin el arreglo, pasa con él). |
| `notas_de_codigo` | Sin `ruta`, **ignora `root`**: devuelve las notas de todos los trabajos (salieron tres de `proyecto-a` al pedir `miguguel`). Causa: `TNotas.Buscar('', ...)` no recibe el trabajo. | **Arreglada**: sin ruta filtra por la raíz del trabajo. Con test. |
| `antes_de_cambiar` | Con un archivo `.pas` dice «Riesgo: desconocido… puede ser de la RTL», porque busca como identificador el *nombre del archivo*, no lo que define. Los «usos» incluyen el propio archivo. | **Arreglada**: para un `.pas` cuenta las unidades que lo usan (`uses`), no el nombre del archivo como identificador. Con test. |
| `copias_entre_proyectos` | Devolvía una lista plana de 40 rutinas ordenadas por nombre (`Add`, `Abrir`, `AcceptValue`) entre `p:\proyecto-a` y `e:\proyecto-b`, que son copias del mismo proyecto. No tenía `limit`. | **Arreglada**: agrupa por par de archivos, de más a menos rutinas iguales, con `limit` y los primeros nombres. Con test. Tarda unos 40 s en la base real: usa la conexión de lectura para no retener el lock de escritura. |
| `resumen_semanal` | Listaba 200 archivos en plano (se cortaba ahí, aunque el título decía 200) y nada más. | **Arreglada**: hasta 40 archivos se listan; con más se agrupan por carpeta, las 15 con más cambios, y el título avisa si se llegó al tope. Con test (`TCuaderno.ListarArchivos`, que no tenía ninguno). |
| `cambios_juntos`, `capsula_ticket`, `antes_de_cambiar` | **Tiempo agotado de verdad**. `cambios_juntos` emparejaba los archivos de cada indexación con una autounión: en la base real hay una indexación con 4417 archivos, unos diez millones de pares, y la consulta pasaba de 60 s. Mientras seguía en segundo plano retenía el lock y arrastraba a las demás herramientas (hasta `estado_indice` tardó 8,5 s). `capsula_ticket` y `antes_de_cambiar` la usan. | **Arreglada**: se ignoran las indexaciones de más de 200 archivos (cargas iniciales y refactors masivos, que no dicen qué cambia junto). La misma consulta tarda ahora 0,02-0,05 s sobre la base real. Con test. |
| `buscar_por_intencion`, `buscar_firma` | Los tiempos agotados eran consecuencia del bloqueo anterior. Sin él: 1,2-1,9 s y 0,5 s. | Correctas. |
| `reutilizable` | Compara los vectores de todos los trabajos (`/gemelas`); con `proyecto-a` y `proyecto-b` pasa de 60 s. Es caro por diseño. | La descripción lo avisa. Si molesta, convertirla en tarea en segundo plano. |
| `traspaso`, `pedir_revision` | Pasaban la **ruta** de la raíz donde se espera el **nombre** del trabajo: el apartado «Cambios en disco» siempre decía «No hay un trabajo llamado «E:\...»». | **Arreglada**, con test. |
| `puerta_de_commit`, `cambios_pendientes` | Con un trabajo inexistente respondían con texto normal y `isError:false`. | **Arreglada**: son error, como las demás. |
| `buscar_firma` (con `TArray<string>`) | 0 resultados. No es un fallo: el índice de `miguguel` es de las 05:17 y las rutinas con ese tipo se añadieron después. | Correcta; enseña que hay que mirar `estado_indice` antes. |
| `decisiones_de`, `preguntas_revision`, `atajos_busqueda`, `pruebas_de_unidad`, `verificar_esquema`, `resumen_carpeta` | Responden bien. `atajos_busqueda` tiene solo 2 datos; `decisiones_de` y `preguntas_revision` no tienen nada que decir. | Correctas; falta uso. |

Lección para el libro: de cada herramienta que se prueba por primera vez sale algo. Cuatro de las dieciséis probadas tenían un defecto o una debilidad clara. Por eso cada capítulo se escribe **ejecutando** la herramienta.

## 2. Por qué no se usan: cuatro causas

### A. Dependen de un hábito que no existe
`registrar_decision`, `decisiones_de`, `anotar`, `notas_de_codigo`, `cuaderno_sesion`, `resumen_semanal`, `atajos_busqueda`, `cambios_juntos`.
Sin decisiones registradas, `decisiones_de` y el resumen semanal salen vacíos y el hábito de registrar no se crea: círculo vicioso. **Propuesta:** que `puerta_de_commit` termine con «¿registras por qué hiciste esto?» cuando no haya decisión del día, y que `antes_de_cambiar` muestre una decisión antigua si la hay. El libro cuenta esta memoria como el valor a largo plazo del proyecto.

### B. Necesitan una segunda sesión o una segunda máquina
`suscribir`, `desuscribir`, `suscripciones`, `reclamar`, `quien_edita`, y las de parejas: `buscar_en_parejas`, `comparar_parejas`, `riesgo_en_pareja`, `resumen_en_pareja`, `errores_de_pareja`, `reindexar_en_pareja`, `repos_de_pareja`, `avisos_parejas`, `frescura_parejas`, `donde_indexar`, `recibir_repo`, `tarea_rechazar`, `tarea_cancelar`.
Con una sola sesión y una sola pareja (`equipo2`) solo se usaron las de tareas y estado. **Propuesta:** son 12 herramientas para una función. Unificar las que son «haz X en la pareja» en menos herramientas con un parámetro para el destino, que reduce las descripciones que cada sesión carga en contexto, el problema que ya señalaba la hoja de ruta del producto.

### C. Se pisan con otra
- **Búsqueda:** `buscar_por_intencion` (con la semántica apagada solo hace palabras) frente a `search_code`, y `capsula_ticket` que se apoya en ella.
- **Arranque de sesión:** `contexto_inicial`, `proyecto_resumen`, `carnet_proyecto` y `recorrido`.
- **Duplicados:** `unidades_repetidas`, `reutilizable` y `copias_entre_proyectos`.
- **Impacto:** `impact` (ya indexado) frente a `impacto_cambios` (sin indexar); distintas, pero se confunden.
- **Pruebas:** `pruebas_de_unidad` frente a `sin_prueba` y `cobertura_tests`.
- **Revisión:** `auditar_cambios`, `informe_revision` y `preguntas_revision`.

**Propuesta:** no retirar nada todavía. Escribir en el libro «cuándo esta y no la otra» y dejar que `catalogo` las recomiende. Si tras una temporada de uso siguen en cero, fusionarlas.

### D. Son de mantenimiento: se usan una vez cada mucho
`compactar_base`, `reanalizar_codigo`, `verificar_esquema`, `limpiar_historial_resumenes`, `bom_corregir`, `prompts_crear`, `prompts_exportar`, `exportar_conocimiento`, `importar_conocimiento`, `comparar_trabajos`.
Es normal que estén en cero. Van al capítulo de salud del índice o al de mantenimiento, con el momento exacto en que se necesitan.

## 3. Veredicto por herramienta (las 54 sin uso)

**Mantener y explicar bien:** `buscar_firma`, `particionar`, `etiquetas_tecnologia`, `compactar_base`, `reanalizar_codigo`, `verificar_esquema`, `bom_corregir`, `cancelar_comprobacion`, `registrar_pruebas`, `pruebas_de_unidad`, `exportar_conocimiento`, `importar_conocimiento`, `prompts_crear`, `prompts_exportar`, `consulta_lote`, `consulta_lote_grafo`, `anotar`, `registrar_decision`, `decisiones_de`, `resumen_carpeta`, `atajos_busqueda`, `suscribir`, `desuscribir`, `suscripciones`, `reclamar`, `quien_edita`, `pedir_revision`, `preguntas_revision`.

**Arreglar o mejorar antes de escribir su capítulo:** `notas_de_codigo` (ignora el trabajo), `antes_de_cambiar` (riesgo desconocido en archivos Pascal), `copias_entre_proyectos` (ruido), `resumen_semanal` (lista plana), `cambios_juntos`, `reutilizable`, `capsula_ticket`, `buscar_por_intencion` (tiempos; repetir sin carga).

**Decidir tras escribir su capítulo:** `ver_diff` (¿aporta algo que no dé `git diff`?), `contexto_inicial` (frente a `proyecto_resumen`), `auditar_cambios` (depende del modelo local y tarda), `explicar_error` (ya arreglada; ver si se usa), `comparar_trabajos`.

**Agrupar en menos herramientas (propuesta):** las de pareja de la causa B: `comparar_parejas`, `riesgo_en_pareja`, `resumen_en_pareja`, `errores_de_pareja`, `reindexar_en_pareja`, `buscar_en_parejas`.

Ninguna se propone eliminar ya. La regla del plan sigue valiendo: una herramienta se retira solo si, escrita y probada, no se le encuentra un caso.

## 4. Tareas que salen de aquí (todas cerradas)

1. ~~Commitear el arreglo de `explicar_error`.~~ Hecho.
2. ~~Arreglar `notas_de_codigo` para que respete el trabajo.~~ Hecho, con test.
3. ~~Mejorar `antes_de_cambiar` para archivos Pascal.~~ Hecho, con test.
4. ~~Límite y agrupación en `copias_entre_proyectos`.~~ Hecho, con test.
5. ~~Repetir las que dieron tiempo agotado.~~ Hecho: la causa era `cambios_juntos`; arreglada con test. `reutilizable` es lenta por diseño y lo avisa.
6. ~~Que `puerta_de_commit` invite a registrar una decisión.~~ Hecho: un cuarto punto dice si hay una decisión de hoy en el trabajo y, si no, sugiere `registrar_decision`. Con test.
7. ~~Estudiar la fusión de las herramientas de pareja.~~ Estudiado, ver más abajo: **no se fusionan**.

## 5. Estudio: ¿fusionar las herramientas de pareja?

Hay 20 herramientas de pareja y tareas (`*_pareja*`, `buscar_en_parejas`, `recibir_repo`, `donde_indexar`, `tarea_*`, `tareas_pendientes`). Sus descripciones suman unos 2,8 KB de los 27 KB que ocupan las 147: en torno al 10 %, unos 700 tokens por sesión.

Razones para no fusionarlas:

- **Ahorro pequeño.** Fusionar `comparar_parejas`, `riesgo_en_pareja`, `resumen_en_pareja` y `errores_de_pareja` en una sola con un parámetro de destino ahorraría unos centenares de tokens, y la herramienta resultante necesitaría una descripción más larga y un esquema con argumentos opcionales según el destino. Los clientes eligen peor con una herramienta que hace cuatro cosas.
- **Ya hay un interruptor.** La clave `Modulos` de `MiGuguel.ini` deja fuera el grupo `equipo` entero en los ordenadores sin pareja. Es el camino correcto: no cargar las 20 en sesiones que no las usan.
- **Compatibilidad.** Los nombres actuales ya están en manuales, tests, `ejemploremotoini.ini` y en la memoria de los agentes. Renombrar rompe más de lo que ahorra.
- **Su poco uso es de contexto, no de diseño.** Se usan poco porque solo hay una pareja (`equipo2`) y una sola sesión de IA. Las de tareas (`tarea_pedir`, `tarea_estado_pareja`) sí se usaron mucho (25 y 33 veces) en la prueba de Docker.

Qué sí se hace: documentar `Modulos=` en el capítulo de parejas del libro como la forma de pagar solo por lo que se usa, y volver a medir (`uso_herramientas`) cuando haya una segunda pareja.
