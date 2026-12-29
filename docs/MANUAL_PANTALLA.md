# MiGuguel: manual de pantallas

Recorrido por cada pantalla del panel web, con una captura y una explicación de lo que se ve y de lo que se puede hacer en ella. Las capturas son del 2026-12-29, de una copia de prueba: una tienda pequeña inventada, con un trabajo llamado `tienda` y dos encargos de mentira. Se rehacen con `tools\generar-capturas-manual.ps1`.

Para el uso paso a paso, consulta también el [manual de usuario](MANUAL_USUARIO.md). Este documento es el mapa visual.

La dirección del panel es `http://127.0.0.1:<puerto>/` (puerto 8080 por defecto).

## Barra de navegación

Aparece arriba en casi todas las pantallas:

- **MiGuguel** (logo): vuelve a la portada.
- **Buscar**, **Trabajos**, **Manual**, **Estado**, **Herramientas**: las secciones principales. En la pantalla activa, el enlace va en negrita.
- Según la pantalla, la barra también añade **Dependencias**, **Duplicados**, **Análisis** u otra sección activa.
- El botón redondo de la esquina superior derecha cambia entre tema claro y oscuro.

El índice de todas las herramientas está en **Herramientas** (ver el apartado 9).

---

## 1. Portada (`/`)

![Portada](../estaticos/manual/pantallas/inicio.png)

Es la pantalla de entrada. Tiene:

- **Caja de búsqueda** grande. Escribir y pulsar Intro, o el botón **Buscar**, lleva a la pantalla de resultados.
- **Cuatro contadores**: raíces indexadas, carpetas, archivos y líneas indexadas. Sirven para comprobar de un vistazo qué hay en el índice.
- **Atención** (con el grupo de calidad activo): cuántos encargos hay por revisar y el resumen de lo que pide algo de ti.
- **Accesos rápidos**: Trabajos, Manual, Estado, Tareas y Herramientas.

Si los contadores están a cero, no hay nada indexado todavía: ve a **Trabajos** y crea uno.

---

## 2. Trabajos (`/trabajos`)

![Trabajos](../estaticos/manual/pantallas/trabajos.png)

Un **trabajo** es una carpeta raíz que MiGuguel indexa, con sus extensiones y exclusiones. Esta pantalla es el centro de control del índice.

Cada trabajo pasa por fases: indexado, resúmenes de unidades, entidades de documentos y embeddings. Las fases opcionales solo se ejecutan si el trabajo las tiene marcadas y la función correspondiente está activada. Los embeddings se generan solo con los fragmentos del propio trabajo. El detalle de cada fase (estado, procesados, duración) está en **Detalle**.

**Botón Nuevo trabajo.** Abre el formulario de creación (ver más abajo).

**Tabla de trabajos.** Una fila por trabajo, con estas columnas:

| Columna | Qué significa |
|---|---|
| Trabajo | Nombre y carpeta raíz. |
| Estado | Estado actual: inactivo, en cola, ejecutando, pausado, cancelado, terminado, interrumpido o error. Si el trabajo está vigilado, aparece «· vigilada». Si está oculto, «· oculta en búsquedas». |
| Progreso | Barra y porcentaje. Durante los embeddings o los resúmenes, cuenta fragmentos o unidades en lugar de archivos. |
| Archivos | Archivos procesados sobre el total. |
| Último error | El último error del trabajo, si lo hubo. |

Si una indexación se para antes de terminar, el trabajo queda **interrumpido**. Se reanuda con **Indexar**, que solo procesa los archivos pendientes.

**Botones de cada fila.** Cambian según el estado:

- **Indexar** (o **Reindexar**, si el trabajo ya se indexó alguna vez): lanza la indexación. Solo procesa lo que cambió.
- **Detalle**: abre la página de progreso del trabajo, con sus fases en orden, el elemento actual y el tiempo de cada una.
- **Documentación**: abre la arquitectura del trabajo, por capas (`/documentacion`).
- **Pausar / Reanudar / Cancelar**: aparecen mientras el trabajo está activo. Un trabajo pausado muestra Reanudar y Cancelar.
- **Editar**: abre el formulario con los datos del trabajo. No se puede editar mientras está activo.
- **Regenerar embeddings**: solo aparece con la búsqueda semántica activada. Borra los vectores del modelo actual y los genera de nuevo.
- **Vaciar**: borra el índice del trabajo, pero conserva el trabajo y su configuración.
- **Eliminar**: borra el trabajo y su índice. Pide confirmación. Un trabajo activo no se puede eliminar; hay que cancelarlo antes.

**Exportar / importar trabajos (JSON).** Panel plegable al final. Exporta la configuración de los trabajos (sin estado ni índice) a un fichero JSON, o importa uno para crear trabajos. Los trabajos con el mismo nombre no se duplican, y el informe de importación dice cuáles se han creado y cuáles no.

### Formulario de trabajo (Nuevo trabajo / Editar)

Campos:

- **Nombre**: obligatorio y único.
- **Carpeta**: la raíz que se indexa. Obligatoria. No puede solaparse con otra raíz ya indexada.
- **Tipo de trabajo**: **Código** (indexa el texto para buscar y navegar) o **Parcelas** (nombres, tamaños y hash, para hallar carpetas duplicadas). Se fija al crear el trabajo y no cambia después.
- **Extensiones**: separadas por comas. Por defecto, `pas,dfm,dpr,dpk`.
- **Exclusiones**: nombres de carpeta o archivo, con comodines `*` y `?`.
- **Tamaño máximo por archivo (MB)**: entre 1 y 1024.
- **Generar embeddings tras indexar**: necesario para la búsqueda semántica. Tarda más.
- **Resumir cada unidad y cada carpeta (ultraresumen)**: usa el modelo de chat. Es lento y solo tiene efecto con `ResumenesActivos=1` en `MiGuguel.ini` (o con el interruptor de **Estado**).
- **Extraer entidades de los documentos**: `md`, `txt` y `docx`. Es lento y solo tiene efecto con `EntidadesActivas=1`.
- **Vigilar la carpeta**: reindexa solo cuando cambian los archivos.
- **Visible en búsquedas y relaciones**: marcada por defecto. Si la desmarcas, el trabajo sigue indexado, pero no sale en ninguna búsqueda ni relación.

---

## 3. Buscar (`/buscar`), sin consulta

![Buscar sin consulta](../estaticos/manual/pantallas/buscar_vacia.png)

La pantalla de búsqueda antes de escribir nada:

- **Caja de búsqueda.** Los resultados aparecen mientras escribes (con una pausa corta). Acepta la sintaxis que se explica en el apartado 4.
- **Selector de raíz**, «Todas las raíces» por defecto. Solo ofrece los trabajos visibles.
- **Dentro de la carpeta.** Limita la búsqueda a una carpeta y lo que contiene.
- **Guardar**. Guarda la búsqueda actual para repetirla más tarde.
- **Ayuda de sintaxis** en el centro: ejemplos de consultas y filtros de fecha y tamaño (`desde:7d`, `hasta:2023-12`, `tam:>100k`).
- **Recientes.** Las últimas búsquedas que has hecho. Aparece vacío hasta que buscas algo.

---

## 4. Buscar (`/buscar`), con resultados

![Resultados de búsqueda](../estaticos/manual/pantallas/buscar_resultados.png)

Esta captura es de la búsqueda `Redondear`.

**Pestañas.** Cada una lleva un recuento entre paréntesis:

- **Contenido (4)**: líneas que contienen el texto. Es la pestaña por defecto.
- **Archivos (0)**: archivos cuyo nombre coincide.
- **Carpetas (0)**: carpetas cuyo nombre coincide.
- **Usos**: archivos que usan un identificador (quién llama a una rutina).
- **Por ejemplo**: pegas un fragmento de código y busca parecidos.
- **Semántica**: búsqueda por significado. Solo con la semántica activada.
- **Híbrida**: combina la búsqueda por texto y la semántica.
- **Preguntar**: hace una pregunta sobre el código. Usa el modelo de chat, que puede ser Ollama nativo o MakerAI (ver **Estado**).

**Tarjeta de resultado.** Cada archivo es una tarjeta:

- **Nombre** del archivo, con el término resaltado.
- **Ruta**, con migas de pan. Cada carpeta de la ruta es un enlace.
- **Fragmentos**: las líneas que coinciden, con su número y la rutina o clase que las contiene (por ejemplo, «en TPedido.Total»).
- **Ver las N coincidencias**: muestra todas las coincidencias del archivo.
- **Botones de acción**:
  - **Abrir en el Explorador**: abre la carpeta del archivo en Windows.
  - **Ver**: abre el visor de MiGuguel con el archivo y sus líneas.
  - **Dependencias**: lleva a la pantalla de dependencias de la unidad.
  - **Buscar aquí**: repite la búsqueda limitada a la carpeta del archivo.
  - **Notas**: notas y etiquetas sobre el archivo.

> **Si salen copias o código ajeno**, añade su carpeta a las exclusiones del trabajo (**Trabajos → Editar**).

---

## 5. Dependencias (`/dependencias`), resumen

![Dependencias, resumen](../estaticos/manual/pantallas/dependencias.png)

Muestra qué unidades Pascal son las más usadas en el índice.

- **Campo de búsqueda.** Escribe el nombre de una unidad, por ejemplo `MiGuguel.Datos.Conexion`, y pulsa **Ver dependencias**.
- **Tabla «Las unidades más usadas».** Columnas: unidad, número de archivos que la usan, y la marca **externa** cuando la unidad no está indexada (es de la RTL o de una librería). Cada nombre es un enlace a su detalle.

---

## 6. Dependencias (`/dependencias?unidad=...`), detalle

![Dependencias, detalle](../estaticos/manual/pantallas/dependencias_detalle.png)

El detalle de una unidad, en este caso `Pedidos`:

- **Definiciones.** Una línea por archivo que define la unidad. Cada línea muestra el nombre, la **ruta completa** del archivo y el enlace **Ver el archivo**.
  - Si hay varias copias de la misma unidad, la ruta sirve para distinguirlas.
- **Diagrama.** Muestra a la izquierda las unidades que la usan («la usan») y a la derecha las que usa («usa»). La unidad central es la de la búsqueda.
- **Listas «La usan (N)» y «Usa (N)»**. Cada unidad enlaza a su propio detalle. Si hay dependencias circulares, aparece un aviso destacado, como en la captura.

---

## 7. Código duplicado (`/duplicados`)

![Código duplicado](../estaticos/manual/pantallas/duplicados.png)

Busca rutinas repetidas o casi iguales.

- **Raíz (opcional)** y **Dentro de la carpeta (opcional)**: limitan la búsqueda.
- **Similitud**: ≥ 95 % por defecto. Las copias exactas se detectan por su texto. Las muy parecidas, por sus vectores, y necesitan la búsqueda semántica activada.
- **Tamaño mínimo**: solo se consideran rutinas de al menos ese número de caracteres. Por defecto, 300.
- **Buscar duplicados**: lanza la búsqueda. Antes de pulsarlo, la pantalla solo muestra la explicación.

---

## 8. Análisis del código (`/analisis`)

![Análisis del código](../estaticos/manual/pantallas/analisis.png)

Métricas del código indexado. Sin filtro cuenta todas las raíces; con raíz o carpeta, solo ese ámbito.

- **Filtros**: raíz (selector) y carpeta (ruta completa). **Aplicar** recalcula. Debajo se indica el ámbito y el tiempo de cálculo.
- **Resumen por raíz**: archivos, tamaño, líneas no vacías, unidades, clases, rutinas y propiedades.
- **Por extensión**: el mismo recuento agrupado por extensión.
- **Las 20 rutinas más largas**: nombre, raíz, archivo, líneas y el enlace **Ver**.

---

## 9. Herramientas (`/herramientas`)

![Herramientas](../estaticos/manual/pantallas/herramientas.png)

Índice de todo lo que MiGuguel hace además de buscar. Cada tarjeta es un enlace a su pantalla. La tabla resume las principales. La página tiene además, entre otras, las tarjetas Procesos IA, Entidades y relaciones, Capas de la arquitectura, Impacto de un archivo, Reglas del proyecto, Carpetas duplicadas, Carpetas vacías, Ultraresumen, Registro de errores, Código compartido, Ruta de lectura, Carpetas por significado, Boletín de cambios, Mapa de riesgo de cambio, Borrador de revisión, Carpetas gemelas, Documentación, Mapa de calor, Evolución, Decisiones, Archivos zombi, Ramas quitadas, Editor de tablas, Parejas, Descargar instalador, Swagger de la API, Repositorios git, Perfil de ejecución y Ayuda de rutas:

| Tarjeta | Para qué sirve |
|---|---|
| Buscar | Contenido, archivos, carpetas, usos, por ejemplo, semántica y preguntas. |
| Trabajos | Las carpetas indexadas, su estado y la vigilancia automática. |
| Dependencias | Qué unidades usa una unidad y cuáles la usan, con grafo. |
| Explorar carpetas | El árbol de carpetas indexadas, con el número de archivos. |
| Estadísticas del código | Líneas, rutinas más largas, clases grandes y tamaños (Análisis). |
| Proyectos | Unidades de cada `.dpr` o `.dproj` y unidades huérfanas. |
| Pendientes | Comentarios TODO, FIXME, HACK, XXX y BUG. |
| Rutinas sin usos | Candidatas a código muerto. |
| Duplicados | Copias exactas y rutinas muy parecidas. |
| Notas y etiquetas | Anotaciones sobre archivos y rutinas. |
| Cambios | Qué añadió, cambió o quitó la última indexación. |
| Salud del índice | Archivos ignorados, errores y cobertura de vectores. |
| Calibración | Mide la calidad de la búsqueda con tus consultas. |
| Copias de seguridad | Crea, descarga y borra copias de la base de datos. |
| API JSON | Búsqueda, usos y dependencias en JSON para scripts. |
| Estado | Diagnóstico de la aplicación, la base de datos y Ollama. |
| Manual | Guía de uso y manual para programadores. |

---

## 10. Estado del sistema (`/estado`)

![Estado del sistema](../estaticos/manual/pantallas/estado.png)

Diagnóstico en el momento de cargar la página (para actualizarlo, recarga):

- **Aplicación**: puerto, si el icono de la bandeja está activo, si la búsqueda semántica está activada y la versión de SQLite.
- **Base de datos**: ruta, tamaño (fichero más WAL), **versión del esquema** (por ejemplo `65 (correcto)` significa que coincide con la que espera la aplicación), archivos y fragmentos indexados, trabajos por estado y vectores por modelo. Arriba, **Cambiar a** permite elegir otra base de `datos\bases\`, y **Crear una base nueva (vacía)** crea una. No se puede cambiar de base mientras haya indexaciones o vaciados en curso.
- **Salud**: resumen de una línea: base abierta, Ollama, cerrojo de la base, indexación en curso y número de errores (enlace a `/errores`).
- **Extensión vec0 (sqlite-vec)**: si la DLL está cargada. Sin ella, la búsqueda semántica usa el camino lento en Pascal.
- **Ollama**: servidor, si responde, si el modelo de embeddings está descargado y qué modelo de chat se sirve (y si lo sirve MakerAI).
- **Ajustes en marcha**: cambios de configuración sin reiniciar:
  - Interruptores de **resúmenes de unidades**, **entidades de documentos** y **trazado de bloqueos**.
  - **Proveedor de chat**: Ollama nativo o MakerAI. Con MakerAI se elige el driver (`lmstudio`, `ollama`, `openai`, `claude`, `gemini`, `groq`, `mistral`, `deepseek` o `generic`), la URL (vacía: la del driver) y el modelo. **Listar modelos** pide al servidor la lista de modelos disponibles.
  - La casilla de aceptación de envío de archivos a la nube: hace falta para los drivers que no son locales.
  - **Cambiar proveedor** aplica el cambio en caliente. **Guardar en MiGuguel.ini** lo escribe en el fichero conservando sus comentarios y deja una copia en `MiGuguel.ini.bak`. Sin guardar, los cambios valen hasta reiniciar.
- **Trabajos**: si hay alguno activo.
- **Rendimiento**: número de búsquedas registradas, tiempo medio, consultas lentas (por encima de 1 s) y el archivo de registro.
- **Módulos**: grupos de funciones compilados y activos (`Modulos` en `MiGuguel.ini`).

Si el esquema aparece con otro número, la base y el ejecutable no son de la misma versión.

---

## 11. Manual (`/manual`)

![Manual](../estaticos/manual/pantallas/manual.png)

Índice de los manuales incluidos en el panel: usuario, programadores, pantallas, IA avanzado, Claude Code y hooks, y además **el libro**, por capítulos (`/manual/libro`). Cada uno tiene un índice propio. Los enlaces abren la versión del manual dentro del panel.

---

## 12. Notas y etiquetas (`/notas`)

![Notas y etiquetas](../estaticos/manual/pantallas/notas.png)

Lista de las notas que has escrito sobre archivos y rutinas:

- **Buscar en las notas**: filtra por texto.
- **Etiqueta**: filtra por etiqueta.
- **Filtrar**: aplica los dos filtros.

Las notas se crean desde el botón **Notas** de cada resultado de búsqueda. Si no has escrito ninguna, la pantalla lo indica.

---

## 13. Pendientes en los comentarios (`/pendientes`)

![Pendientes](../estaticos/manual/pantallas/pendientes.png)

Comentarios con marcas de trabajo pendiente:

- **Pestañas por marca** con su recuento: Todas, TODO, FIXME, HACK, XXX y BUG. Pulsar una marca filtra la lista.
- **Raíz** y **Carpeta** para limitar el ámbito. **También en minúsculas** incluye las marcas escritas en minúsculas.
- **Paginación**: 50 por página, con «Anterior» y «Siguiente».
- **Cada resultado** muestra la marca, el archivo con su ruta, el número de línea, el texto del comentario y el enlace **Ver**.

---

## 14. Explorar carpetas (`/explorar`)

![Explorar carpetas](../estaticos/manual/pantallas/explorar.png)

Árbol de las carpetas indexadas, por trabajo:

- Cada trabajo es una tarjeta con su nombre, su carpeta raíz y el total de archivos.
- Dentro, las carpetas de primer nivel. Pulsa una para abrirla y ver sus subcarpetas y archivos.
- **Buscar aquí**: repite la búsqueda limitada a esa carpeta.

---

## 15. Copias de seguridad (`/copias`)

![Copias de seguridad](../estaticos/manual/pantallas/copias.png)

Gestiona copias de la base de datos del índice (no de los archivos de código):

- **Base de datos actual**, su tamaño y la **carpeta de copias**.
- **Crear copia ahora**. La copia bloquea la base mientras se hace: con índices grandes puede tardar minutos y la interfaz no responde a otras búsquedas hasta que termina.
- **Copia diaria**: si pones una carpeta en `CopiaDiariaCarpeta`, cada día se guarda un zip con lo que no se puede rehacer (encargos, decisiones, notas, recetas, reglas). Aquí se ve la última y se recupera, siempre en una base nueva. No va cifrada.
- **Copias guardadas**, de la más reciente a la más antigua, con descarga y borrado.
- **Restaurar una copia (a mano)**: MiGuguel no restaura automáticamente. Hay que cerrar el servidor, sustituir `miguguel.db` por la copia, borrar los ficheros `-wal` y `-shm` y volver a arrancar.

---

## 16. Rutinas sin usos (`/muertas`)

![Rutinas sin usos](../estaticos/manual/pantallas/muertas.png)

Candidatas a código muerto: rutinas cuyo nombre no aparece en ningún otro sitio del código indexado.

- Es una **pista, no una prueba**. No ve los usos por RTTI ni por nombre en una cadena, ni los manejadores de eventos de formularios que no estén indexados (por eso conviene añadir `dfm` a las extensiones), ni las rutinas llamadas desde fuera del índice.
- Los nombres repetidos (`Create`, `Execute`...) no se detectan.
- **Raíz** y **Dentro de la carpeta** filtran. El contador indica el total y la lista va de la rutina más larga a la más corta.
- **Ver** abre la rutina; **Usos** muestra quién la nombra.

Si salen rutinas de librerías de otros, excluye su carpeta (por ejemplo `vendor`) del trabajo.

---

## 17. Salud del índice (`/salud`)

![Salud del índice](../estaticos/manual/pantallas/salud.png)

Lo que la última indexación de cada trabajo no pudo o no quiso indexar:

- **Filtros** por raíz y carpeta.
- **Última indexación**: estado y error del último intento de cada trabajo.
- **Archivos ignorados**: archivos con las extensiones del trabajo que la última indexación se saltó. Si la lista está vacía, no se saltó ninguno.
- **Unidades .pas sin símbolos**: unidades indexadas de las que no se extrajo ningún símbolo. Señal de un analizador que no entiende el archivo.
- **Cobertura de vectores**: fragmentos con vector frente al total, por trabajo. Solo sale con la búsqueda semántica activada.

---

## 18. Cambios de la última indexación (`/cambios`)

![Cambios](../estaticos/manual/pantallas/cambios.png)

Qué archivos añadió, modificó o quitó la última indexación de cada trabajo. Se rehace en cada indexación, también en las automáticas de las carpetas vigiladas.

- **Filtros** por raíz y carpeta.
- **Modificados** y **Nuevos** con su recuento, la raíz y la fecha de la indexación.
- **Tabla**: tipo de cambio (modificado, nuevo, quitado), archivo, trabajo y **Ver**.

---

## 19. Proyectos de Delphi (`/proyectos`)

![Proyectos de Delphi](../estaticos/manual/pantallas/proyectos.png)

Proyectos de Delphi indexados (`.dpr`, `.dpk`, `.dproj` y `.groupproj`) y las unidades que forman cada uno. Sirve para saber qué unidades pertenecen a un proyecto y cuáles han quedado huérfanas.

Si no sale ninguno, añade `dpr`, `dproj` y las demás extensiones a las del trabajo y vuelve a indexar. Debajo están las **unidades huérfanas**: las que ningún proyecto ni otra unidad usa.

---

## 20. Calibración de la búsqueda (`/calibracion`)

![Calibración](../estaticos/manual/pantallas/calibracion.png)

Mide con tus propias consultas cómo resuelve la búsqueda cada modo.

- **Consultas y resultados esperados**: una por línea, con la forma `consulta => archivo o símbolo esperado`. Varios resultados aceptables se separan con `|`. Las líneas que empiezan por `#` son comentarios.
- **Top 5**: cuántos primeros resultados se miran.
- **Medir la calidad de la búsqueda**: ejecuta cada consulta en cada modo y dice si el resultado esperado está en los primeros puestos.

Úsalo para comparar modos, o antes y después de cambiar el modelo de embeddings.

---

## 21. Documentación de la API (Swagger)

![Swagger](../estaticos/manual/pantallas/swagger.png)

Documentación interactiva de la API JSON de solo lectura, en `/estaticos/swagger/index.html`. Funciona sin internet.

- **Título y descripción** de la API, con la advertencia de que solo atiende peticiones desde esta máquina.
- **Endpoints agrupados** por tema: Trabajos (`/api`, `/api/trabajos`), Búsqueda (`/api/buscar`), Relaciones (`/api/usos`, `/api/dependencias`) y Archivos (`/api/archivo`).
- **Cada endpoint** se despliega con sus parámetros, sus respuestas y un botón **Try it out** para probarlo desde la propia página.
- **openapi.json**: enlace a la especificación OpenAPI completa.

---

## 22. Procesos IA (`/procesos`)

![Procesos IA](../estaticos/manual/pantallas/procesos.png)

Estado de los procesos de IA que no son una búsqueda.

- **Consultas por lotes**: las consultas lanzadas con la herramienta `consulta_lote`, con su progreso. Se guardan en la carpeta `consultas\`; el progreso de cada una está en su `estado.txt`. Recarga la página para verlo al día. Si no hay ninguna, lo indica.
- **Modelo de chat en uso**: el que responde ahora mismo. Se cambia en **Estado**.
- **Avisos del buzón «claude-miguguel»**: mensajes que dejan los hooks de Claude Code, por ejemplo los archivos `.pas` cambiados en una sesión y el reindexado del trabajo `miguguel`.

---

## 23. Seguir a los agentes

Están en **Herramientas**, en el grupo «Qué se ha hecho» casi todas. Solo se llenan con los hooks puestos y, los encargos, con `EncargosTrabajos`. El porqué de cada una, en el libro, capítulos 21 a 25.

| Pantalla | Qué ves | Qué puedes hacer |
|---|---|---|
| **Atención** (`/atencion`) | Encargos por revisar, código sin probar, cambios sin commit y commits sin subir, de todos los repositorios | **Revisado**, archivar en GuGu |
| **Mi día** (`/mi-dia`) | Lo pedido y lo hecho en un día o una semana, por trabajo, con los tokens | Lanzar tus informes, exportar |
| **Encargos** (`/encargos`) | Cada petición, con su respuesta, archivos, commits y comandos | Ver las líneas que cambiaron, guardarlo como decisión, borrarlo |
| **Qué pasaría si se deshace** (`/encargo/deshacer`) | Archivo por archivo, si se podría deshacer, si se conserva lo de después o si choca. Con `EncargosFotosDias` | Solo mirar |
| **Bitácora** (`/bitacora`) | Cada edición y cada comando, con su resultado | Filtrar, exportar |
| **Buscar en todo** (`/buscar-todo`) | Encargos, decisiones, commits, bitácora, diálogos y código a la vez | Filtrar por fuente, trabajo, agente y días |
| **Fallos repetidos** (`/fallos-repetidos`) | Errores que han salido más de una vez y qué se hizo después | Ir al encargo |
| **Archivos conflictivos** (`/archivos-conflictivos`) | Los que se cambian una y otra vez, y los que volvieron a fallar | Ir a su historia |
| **Diálogos** (`/dialogos`) | Sobres firmados y encargos archivados en GuGu | Abrirlos |

### Atención

![Atención](../estaticos/manual/pantallas/atencion.png)

Lo que falló, lo que espera tu respuesta y lo que está sin probar o sin commit. **Revisado** lo quita de la lista.

### Mi día

![Mi día](../estaticos/manual/pantallas/mi_dia.png)

Lo pedido hoy y cómo quedó. «A medias» es lo que falló o lo que te pregunta algo.

### Lista de encargos

![Lista de encargos](../estaticos/manual/pantallas/encargos.png)

Una línea por petición. Arriba dice qué trabajos se guardan y cuánto tiempo.

### Un encargo

![Un encargo](../estaticos/manual/pantallas/encargo.png)

Arriba, los números y **¿Me lo creo?**: si lo que se vio respalda el trabajo, con sus motivos. Debajo, qué pediste, qué cambió, qué gastó y qué dijo el agente.

### Qué pasaría si se deshace

![Qué pasaría si se deshace](../estaticos/manual/pantallas/deshacer.png)

Aquí nadie ha tocado el archivo después: volvería a como estaba.

### Bitácora

![Bitácora](../estaticos/manual/pantallas/bitacora.png)

Las pruebas fallaron una vez y a la segunda pasaron. «Observado» es lo que vio el hook.

### Buscar en todo

![Buscar en todo](../estaticos/manual/pantallas/buscar_todo.png)

La misma palabra en encargos, decisiones, commits, bitácora y código.

## 24. Otras pantallas nuevas

| Pantalla | Para qué |
|---|---|
| **Asistente** (`/asistente`) | Encender por pasos la IA, el MCP y el registro. No escribe nada hasta el último paso |
| **Registrar agentes** (`/registrar-agentes`) | Qué hooks tiene cada trabajo. Ponerlos o quitarlos desde aquí pide `ScriptsDesdeWeb=1` y tu confirmación |
| **Recetas** (`/recetas`) | Tus informes, montados con bloques |
| **Mis reglas** (`/mis-reglas`) | Avisos de lo que tú digas, montados con bloques |
| **Ayuda de Delphi** (`/ayuda-delphi`) | La ayuda instalada en tu equipo |
| **Proyectos Pascal** (`/proyectos-web`) | Buscar en GitHub y traer uno |
| **Sentencias with** (`/sentencias-with`) | Dónde hay `with` en un trabajo |
| **Parejas** (`/parejas`) | Otros MiGuguel de tu red, su Escritorio remoto y su consola |

Lo que hace cada una, en `MANUAL_USUARIO.md`.

### Asistente de configuración

![Asistente de configuración](../estaticos/manual/pantallas/asistente.png)

El primer paso: qué piezas hay y cómo están ahora.

### Recetas

![Recetas](../estaticos/manual/pantallas/recetas.png)

Las plantillas de las que puedes partir.

### Mis reglas

![Mis reglas](../estaticos/manual/pantallas/mis_reglas.png)

Ejemplos listos para usar o cambiar.

### Registrar agentes

![Registrar agentes](../estaticos/manual/pantallas/registrar_agentes.png)

Eliges el trabajo y ves qué hooks tiene.

---

## Lo que este manual no cubre

Algunas páginas no tienen apartado aquí: **Tareas** (`/tareas`), los informes de calidad (`/calidad`, `/hallazgos`, `/zombis`, `/parcelas`…), el perfil de ejecución (`/perfil`) y las decisiones (`/decisiones`). Para todas: **Herramientas** (`/herramientas`) las lista con una línea cada una, y `MANUAL_USUARIO.md`
explica cada página y cada clave del `.ini`.

## Si sale código que no es del proyecto

En búsquedas, dependencias, pendientes y duplicados pueden aparecer copias de trabajo o librerías de otros (`vendor`, por ejemplo). Añade esas carpetas a las exclusiones en **Trabajos → Editar** y vuelve a indexar con **Vaciar** e **Indexar**: cambiar la configuración no toca el índice ya construido.

---

Copyright: Antonio Alcazar Ruiz 2026
