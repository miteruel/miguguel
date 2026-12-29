# Evaluación honesta de MiGuguel y de las herramientas que lo rodean (2026-11-22)

Una mirada de conjunto, después de evaluar una a una las herramientas MCP (`EVALUACION_HERRAMIENTAS_MCP.md`) y de arreglar lo que salió. Las cifras son las de la auditoría del MCP y las medidas de estos días; las opiniones van marcadas como tales.

**Estado al escribirla:** 198 herramientas MCP en 10 grupos, 1784 pruebas de MiGuguel y 27 de TuGuguel, 31 documentos en `docs\`.

## 1. Manuales y README

**Lo que está bien.** El README explica bien por qué existe MiGuguel (el MCP como pieza base de una aplicación, no como añadido). Los manuales grandes (usuario, IA avanzado, Claude Code) están al día de esta semana. Las herramientas retiradas aparecen marcadas como retiradas. `tools\comprobar-manuales.ps1` vigila que el total de herramientas cuadre en los manuales.

**Lo que está mal o sobra:**

1. **La tabla de grupos del README estaba desfasada:** decía calidad 86 y revisión 38 (hay 81 y 37) y sus filas sumaban 204. Corregida el 2026-11-22. `comprobar-manuales.ps1` mira el total, no esa tabla: convendría que la comprobara también.
2. **Demasiados documentos que se pisan.** Cuatro hojas de ruta (`HOJA_DE_RUTA`, `HOJA_DE_RUTA_INTEGRACIONES`, `HOJA_DE_RUTA_GUGU`, `HOJA_DE_RUTA_LIBRO`); dos análisis y una evaluación de herramientas (`ANALISIS_HERRAMIENTAS_MCP`, `EVALUACION_HERRAMIENTAS_MCP`, `ESTUDIO_UTILIDADES_MCP`); tres manuales de 88 a 121 KB. Ni una persona nueva ni un agente saben por dónde empezar, y ninguno los lee enteros. *Las cuatro hojas de ruta se unieron en `HOJA_DE_RUTA.md` el 2026-11-22; las antiguas están en `archivo\hojas-de-ruta\`.*
3. **Documentos que se quedaron atrás:** `MANUAL_ULTIMOS_CAMBIOS.md` se paró el 2026-11-16, `manual_pantalla.md` es del 2026-10-29 y `DISENO_Y_DATOS.md` del 2026-11-07. `manual_pantalla.md` y `explica_otroslang.md` rompen la forma de nombrar del resto.
4. **El README cuenta lo que hay, no lo que se usa.** Que 73 de las 198 herramientas no se hayan llamado nunca es un dato que debería estar ahí.

## 2. MiGuguel

### Lo fuerte

- **El núcleo funciona y es lo que se usa:** índice incremental, búsqueda, dependencias, lectura de archivos y fichas. `unit_dependencies` (497 llamadas), `leer_archivo` (405), `estado_indice` (143) y `search_code` (63) suman la mayor parte del uso.
- **Una disciplina de ingeniería poco común en un proyecto personal:** comprobación completa antes de cada commit (pruebas, los dos perfiles sin avisos, BOM, rutas, capas, documentación), cada llamada MCP auditada, una ficha de riesgo y permisos por herramienta, copias aisladas para probar en vivo sin tocar el servidor en marcha y un registro de experimentos fallidos.
- **Local de verdad:** escucha solo en `127.0.0.1`, la IA es opcional y apagada por defecto, y el modelo nunca tiene la última palabra sobre los datos (los cálculos los hace Delphi, las citas se comprueban contra el archivo).

### Lo flojo

- **Mucha anchura y poca profundidad fuera del núcleo.** El analizador de Pascal trabaja por nombres y no resuelve tipos: de ahí los fallos de homónimas, el código muerto aproximado y los `override` que salían como muertos. Medidas: la búsqueda acierta en el puesto 1 un 33 % de las veces (MRR 0,44); `donde_va_esto` acierta la capa 9 de 18 veces en las reservas escritas a mano; `plan_de_cambio` incluye de media el 75 % de las unidades que luego se tocan. Las herramientas que redacta un modelo pequeño en CPU (llama3.2) son poco fiables.
- **El uso es pequeño y cae.** Desde el 2026-11-03 la auditoría registra unas 186 llamadas de Claude Code en tres semanas. Entre las 73 sin usar están justo las hechas para ayudar a un agente: `refactor_seguro`, `compilar_unidad`, `pruebas_de`, `verificar_afirmacion`, `diff_semantico`, `donde_va_esto` y las cuatro de `pastree`.
- **Lo confirma la sesión que escribe esto.** Horas de trabajo sobre el código de MiGuguel navegando casi siempre con `grep`, `sed` y lecturas directas, y unas quince llamadas al MCP de MiGuguel, casi todas para mirar estado y uso. Tres causas: las herramientas llegan al agente solo por su nombre y cada una pide cargar su esquema antes de usarla; mientras se edita, el índice va por detrás del disco; y en el repositorio propio `grep` ya es exacto y barato. En un proyecto ajeno o muy grande el balance puede ser otro, pero **no se ha medido**.
- **El mantenimiento crece con cada herramienta:** cada una es código, prueba, ficha y documentación. Los diez fallos de la evaluación salieron sobre todo de herramientas poco usadas, donde nadie los veía.

## 3. Las otras herramientas

| Herramienta | Qué aporta | Veredicto |
|---|---|---|
| **pastree** (`terceros\pastree-mcp.exe`) | Referencias y renombrados exactos de Delphi en 1 a 3 s; validado con un renombrado de 147 ediciones en 53 archivos que compila | La mejor pieza externa. Integrada como plugin, pero sin una sola llamada desde MiGuguel. |
| **Atlas** (`terceros\AtlasServer.exe`) | Linter con 342 reglas, servidor LSP y `--mcp`; SARIF desde el 2026-11-22 | Útil como linter, con mucho ruido: 7610 de sus 9567 resultados sobre MiGuguel son notas de estilo. Su `--mcp` no sustituye a pastree. |
| **StaticCodeAnalyser** | 207 reglas, CLI con SARIF | Segunda opinión. Sobre MiGuguel, sus 9 «errores» eran intencionados y sus 130 avisos de SQL concatenada, falsos. Nunca como puerta de commit sin una línea base. |
| **delphi-ide-remote-mcp** | MCP sobre RAD Studio: DelphiLSP real, MSBuild, despliegue; 44 herramientas y 428 baterías de pruebas | Lo más serio del ecosistema y la alternativa real al análisis por nombres de MiGuguel. Exige RAD Studio con licencia en la máquina y un proceso más. |
| **mcpcore** | Compilar proyectos de una lista blanca, sesión Pascal, voz | Útil y acotado. Se solapa con `compilar_unidad` de MiGuguel. |

## 4. ¿Mucho MCP es malo?

**Sí, en cinco sentidos:**

1. **Contexto.** Anunciar todas las herramientas con su esquema ocupaba unos 178 000 caracteres por sesión, antes de empezar a trabajar. La carga perezosa lo baja, pero cada herramienta pasa a costar un paso más (pedir su esquema).
2. **Elección.** Con muchas herramientas parecidas el modelo duda o elige mal, y vuelve a lo que conoce: `grep`. Es lo que dicen los datos de uso y lo que pasó en esta sesión.
3. **Solapamiento entre servidores.** Compilar está en MiGuguel, en mcpcore y en delphi-ide-remote; referencias, en MiGuguel, pastree, Atlas y DelphiLSP. Nadie le dice al agente cuál manda.
4. **Superficie de riesgo.** Cada herramienta que escribe es una puerta más. La evaluación encontró que `tarea_rechazar` con un id en texto actuaba sobre la tarea 1.
5. **Mantenimiento.** Hay más código que probar que código que se usa, y lo que no se usa se estropea sin que nadie lo note.

**Pero «muchas» no es malo por sí mismo:** lo malo es que estén todas a la vista y compitan. Una biblioteca grande con un buen índice funciona; un escritorio con 198 papeles encima, no.

## 5. Soluciones, por orden de impacto

1. **Podar con datos el 2026-12-02** (ya previsto con `uso_herramientas por=semana`): lo que no se ha usado en un mes se retira o queda solo como página web. Objetivo orientativo: unas 80 herramientas MCP.
2. **Fusionar las parecidas en una con `modo`**, como ya hace `analizar_hallazgos`: las de parejas, de 12 a 2 o 3; las de GuGu-LLM, de 8 a 2; `prompts_listar`, `prompts_crear` y `prompts_exportar` en una; `suscribir`, `desuscribir` y `suscripciones` en una.
3. **`McpHerramientas=esenciales` por defecto** (hoy es `todas`): el agente ve 22 y llega al resto con `catalogo`, `ayuda_herramienta` y `usar`.
4. **Un dueño por tarea entre servidores:** compilar, mcpcore o delphi-ide-remote; referencias, pastree. Escrito en `CLIENTES_MCP.md`, y fuera de MiGuguel lo que duplica.
5. **Llevar al agente a la herramienta en el momento justo** con hooks y skills, no con más herramientas: antes de leer un `.pas` grande, sugerir `leer_archivo modo=interfaz`; antes de renombrar, `pastree_renombrar`.
6. **Respuestas cortas y estructuradas** (la fase E de la hoja de ruta y el modo interfaz): vale más una respuesta pequeña y exacta que otra herramienta.
7. **Medir si MiGuguel ayuda de verdad** con el banco de tareas de agente (D6 del plan de 2026-11): diez encargos hechos con MiGuguel y sin él, con su coste en pasos y tokens. Es la única forma de saber si el índice ahorra trabajo o solo lo promete.
8. **Documentación:** una sola hoja de ruta; una página de «empieza aquí» para personas y otra para agentes; los manuales como referencia, no como lectura; y la tabla de grupos del README vigilada por `comprobar-manuales.ps1`.

## 6. Medidas del 2026-11-23

### Banco de tareas de agente (A6)

`tools\banco-tareas-agente.py` con las diez preguntas de `evaluacion\tareas-agente.json` (dónde se decide algo, quién
usa una unidad, si una rutina está muerta...), Claude Code sin interfaz con Sonnet, dos repeticiones por tarea, sin los
hooks del proyecto y solo con herramientas de lectura. «Con» es el MCP de una copia aislada con el repositorio indexado.

| Modo | Aciertos | Turnos (media) | Tokens de entrada (media) | Tokens de salida (media) | Coste (USD) | Segundos (media) |
|---|---|---|---|---|---|---|
| Sin MCP (Read, Grep, Glob) | 20 de 20 | 3,8 | 58 209 | 866 | 0,84 | 9 |
| Con MCP, las 169 herramientas anunciadas | 20 de 20 | 3,8 | 69 612 | 860 | 0,92 | 10 |
| Con MCP, solo las esenciales | 20 de 20 | 3,6 | 59 675 | 812 | 0,74 | 9 |

Lo que dice, sin adornos:

- **En las 40 sesiones con MCP (aquí ponía 60 por error), los agentes no llamaron ni una sola vez a una herramienta de MiGuguel.** Los
  contadores de la copia lo confirman: ni `search_code`, ni `find_usages`, ni `leer_archivo`, ni `catalogo`. Con un
  repositorio que cabe en Grep, Grep y Read bastan y el agente no busca otra cosa, aunque la pregunta le diga que tiene
  el MCP.
- **Anunciar las 169 herramientas cuesta un 20 % más de tokens de entrada sin ganar nada.** Es justo el problema del
  apartado 4, ahora medido. Con solo las esenciales el sobrecoste casi desaparece (un 2,5 %). Es el argumento para A3
  (`McpHerramientas=esenciales` por defecto).
- **Las diez tareas son demasiado fáciles para separar los modos:** todas salen bien sin MCP en 2 a 6 turnos. Para saber
  si el índice ayuda hacen falta tareas donde Grep se equivoca o se queda corto: homónimos (`Leer`, `Texto`), código
  muerto con métodos del mismo nombre, varios proyectos a la vez, código que no está en el directorio de trabajo. Es el
  siguiente paso del banco.

### Banco de escala (B5)

`tools\banco-escala.ps1` con proyectos sintéticos (unas 2,7 KB por unidad), en una copia aislada, sin depurador:

| Unidades | Indexado | `search_code` | `find_usages` | `codigo_dificil` | `nombres_mejorables` | `muertas_confianza` |
|---|---|---|---|---|---|---|
| 1 000 | 50 s | 0,08 s | 0,07 s | 0,6 s | 0,6 s | 0,5 s |
| 5 000 | 3,3 min | 0,13 s | 0,07 s | 5,7 s | 6,9 s | 1,9 s |
| 20 000 | 14 min | 1,3 s | 0,7 s | más de 60 s (cortada) | más de 60 s (cortada) | 51 s |
| 20 000 (2026-11-28) | 13 min | 0,35 s | 0,14 s | **7,4 s** | **7,1 s** | **7,9 s** |

El indexado crece casi en línea recta (unas 24 unidades por segundo) y la búsqueda aguanta. Lo que no escala son los
informes por trabajo: `codigo_dificil` y `nombres_mejorables` crecen más deprisa que el proyecto y a 20 000 unidades pasan
del límite de 60 s (ahora dejan su resultado para `resultado_pendiente`). El centinela de SQL lento no vio ninguna
sentencia de 2 s: el tiempo se va en Pascal o en muchas consultas cortas, no en una consulta mala. `/muertas` y `/zombis`
salieron rápidas porque se midieron después de `muertas_confianza` y usaron su caché: su coste sin caché es el de esa fila.

**Corregido el 2026-11-28** (última fila). Había dos causas en `TUsosVisibles.DeTrabajo`, que usan `codigo_dificil` y
`nombres_mejorables`. La primera era una consulta por tandas con `archivo_id IN (SELECT id FROM archivos WHERE trabajo_id = ?)`.
SQLite la resolvía recorriendo la lista entera del trabajo, así que cada tanda leía las referencias de todos sus archivos.
`EXPLAIN QUERY PLAN` lo enseña; con `JOIN archivos` usa el rango de rowid. En proyecto-a (3 523 archivos) una tanda pasa de 1,3 s
a 0,1 s con las mismas filas, y eso explica también los 2,2 s por tanda vistos en proyecto-d. La segunda causa era que cada
grupo de referencias recorría todos los símbolos con ese nombre, lo que es cuadrático con nombres repetidos como `Cargar` o
`Create`. Ahora va directo por (archivo, nombre) y por (unidad usada, nombre). A 3 000 unidades las tres herramientas dan
byte a byte lo mismo que antes. Los 51 s de `muertas_confianza` no eran suyos: se midieron mientras las dos herramientas
cortadas seguían calculando en segundo plano. Sola tarda 7,9 s, y crece en línea con el proyecto.

### Analizadores contra el compilador

En el repositorio aparte `medir-analizadores` (27 símbolos de MiGuguel, verdad sacada del compilador): pastree acierta el
100 % de los archivos y los 4 símbolos muertos; `find_usages` de MiGuguel, el 91 % de los archivos con un 14 % de
precisión (mezcla homónimos) y ningún muerto. Además, `find_usages` corta en 20 archivos sin `offset` (D5).

## 7. Medidas del 2026-11-30

### Banco de tareas de agente, segunda tanda (A6)

`evaluacion\tareas-agente-2.json`: nueve tareas elegidas para que Grep se equivoque.

- Tres piden los usos de un método que tiene una docena de homónimos (`TFichaProyectos.Leer`, `TBuzon.Leer`, `TArbolClases.Texto`).
- Dos preguntan por métodos muertos que tienen homónimos vivos (`TConocimiento.Exportar`, `TEtiquetas.DeTrabajo`).
- Dos son métodos vivos con un solo uso; en uno de ellos, ese uso está solo en el `.dpr`.
- Dos son sobre `p:\proyecto-a\Programa`, fuera del directorio de trabajo. Su respuesta está en `.dfm` binarios, que ripgrep salta (comprobado aparte).

Las respuestas salen del compilador: el oráculo de `medir-analizadores` sobre `569edd9`. Una repetición por tarea, con Sonnet. Los modos con MCP usan una copia aislada con el repositorio y Programa indexados, ya con los `.dfm` binarios pasados a texto.

| Modo | Aciertos | Turnos (media) | Tokens de entrada (media) | Tokens de salida (media) | Coste (USD) | Segundos (media) |
|---|---|---|---|---|---|---|
| Sin MCP (Read, Grep, Glob) | 8 de 9 | 3,6 | 57 972 | 925 | 0,49 | 12 |
| Con MCP, las 169 herramientas anunciadas | 8 de 9 | 3,7 | 63 820 | 967 | 0,67 | 12 |
| Con MCP, solo las esenciales | 9 de 9 | 3,7 | 64 277 | 940 | 0,51 | 11 |

Lo que dice, sin adornos:

- **Los homónimos no le cuestan nada a Grep.** Las siete tareas sobre el repositorio salen bien en los tres modos, en 2 a 6 turnos. El agente no busca el nombre suelto: busca la clase (`TBuzon`) y lee las líneas.
- **Dentro del repositorio, los agentes con MCP no llamaron a MiGuguel ni una vez.** Lo dice la auditoría de la copia (`mcp_auditoria`), igual que en la primera tanda.
- **Solo lo llamaron fuera del directorio de trabajo.** En las dos tareas de Programa, 3 de las 4 sesiones con MCP usaron `search_code` o `leer_archivo`.
- **El único fallo es justo el que el índice resuelve.** La pregunta era qué formularios enlazan `DsComisiones`, y uno de ellos es un `.dfm` binario que Grep no ve. Fallaron la sesión sin MCP y la sesión con MCP que no llamó a la herramienta: las dos respondieron solo `Xcomisiones`. La sesión con las esenciales llamó a `search_code` y acertó.
- **Con MCP se gasta un 10 % más de tokens de entrada**, tanto con las 169 herramientas anunciadas como con las esenciales. Aquí las esenciales no salen más baratas porque las tareas de Programa sí usaron herramientas.

En un repositorio que cabe en Grep, MiGuguel no le aporta nada a un agente como Sonnet. Aporta donde Grep no llega: formularios binarios y código fuera del directorio de trabajo. Mejorar `find_usages` no cambiará estas cifras mientras el agente no la llame.

### Analizadores contra el compilador, repetido (C1)

La medida del 2026-11-22 se repitió sobre el commit `569edd9`. pastree se midió esta vez sobre una copia limpia del commit (`git archive`), no sobre el árbol de trabajo; `find_usages` ya pagina con `offset`.

| Fuente | Archivos: precisión | Archivos: exhaustividad | Muertos acertados | Vivos dados por muertos |
|---|---|---|---|---|
| pastree `references` | 100 % (también por línea) | 100 % | 4 de 4 | 0 |
| `find_usages` | 12 % | 96 % | 2 de 4 | 3 |
| `find_usages` con filtro por clase (calculado aparte) | 89 % | 96 % | 4 de 4 | 3 |

En las columnas de muertos no cuenta el archivo que declara el método. `comparar.py` sí lo cuenta, y por eso da a `find_usages` 0 de 4 y 0.

- **pastree es exacto y rápido:** los 27 símbolos en 11 s en total.
- **El 91 % de exhaustividad del 2026-11-22 era en parte el tope de 20 archivos.** Con `offset`, `find_usages` solo pierde 3 usos, y los tres están en `MiGuguel.dpr`: el índice no guarda referencias de los `.dpr`.
- **El filtro por clase** consiste en esto: con un nombre calificado (`TBuzon.Leer`), quedarse solo con los archivos que nombran también la clase. Así la precisión sube del 12 % al 89 % sin perder nada. Hasta entonces, `find_usages` descartaba la clase en silencio y buscaba solo «Leer». Desde el mismo día filtra así, y los `.dpr` guardan referencias (hoja de ruta, C1).

Medido después en vivo, con el ejecutable nuevo, sobre el mismo código y con `medir.py --calificado`, que pasa `TClase.Metodo`. Sin contar el archivo que declara el método:

| Nombre que se pasa | Precisión | Exhaustividad | Muertos acertados | Vivos dados por muertos |
|---|---|---|---|---|
| Nombre solo | 12 % | 100 % | 2 de 4 | 0 |
| Con la clase delante | 90 % | 100 % | 4 de 4 | 0 |

Los tres usos del `.dpr` ya salen. `comparar.py` cuenta el archivo que declara el método, y con ese criterio da un 75 % de precisión.
- **Los 3 vivos dados por muertos** son, con filtro y sin él, esos mismos usos que solo están en el `.dpr`.

## 8. Medida del 2026-12-22: los hooks (A5 y A6)

¿Consiguen los hooks que los agentes usen MiGuguel? Se comparan las herramientas esenciales solas con las mismas más `hook-contexto`, `hook-grep` y `hook-sugerencias` (modo `hooks` de `banco-tareas-agente.py`), apuntados a una copia aislada. Son las siete tareas de `tareas-agente-2.json` sobre este repositorio, sin las de Programa, con Sonnet y tres repeticiones. El tope de gasto dejó una sesión sin lanzar; la tabla cuenta las 20 parejas completas.

| Modo | Aciertos | Turnos (media) | Tokens de entrada (media) | Tokens de salida (media) | Coste (USD, media) | Segundos (media) | Sesiones que llaman a MiGuguel |
|---|---|---|---|---|---|---|---|
| Esenciales | 20 de 20 | 3,1 | 59 535 | 901 | 0,052 | 9,0 | 0 |
| Esenciales y hooks | 20 de 20 | 2,9 | 59 257 | 871 | 0,047 | 11,7 | 2 |

- **El uso apenas cambia:** 2 sesiones de 20, las dos en `vivo_importar` y con `find_usages`. En ninguna de las dos había hablado `hook-grep`; el único hook que les dijo algo fue el de contexto.
- **`hook-grep` habló en 1 sesión de 20.** En la auditoría de la copia constan 13 consultas suyas para 26 búsquedas con Grep; las demás no llegaron a consultar, porque el patrón no era un identificador suelto o ya se había mirado. De las 13, 9 eran por el nombre de una clase (`TBuzon`), que no tiene homónimos ni archivos que Grep pierda. Callar ahí es lo correcto.
- **Los hooks añaden unos 2,7 s por sesión.** No se ve un gasto mayor de tokens. La diferencia de coste no es concluyente: en cada pareja, la sesión sin hooks iba siempre primero y podía dejar caliente la caché.
- **No dice si los hooks mejoran las respuestas:** las siete tareas ya salían bien solo con Grep. Eso hay que medirlo donde Grep falla, como los formularios binarios.

---

Copyright: Antonio Alcazar Ruiz 2026
