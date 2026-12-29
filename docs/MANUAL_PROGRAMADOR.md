# MiGuguel: manual para programadores

Documentación técnica para mantener y ampliar MiGuguel. Para las reglas de trabajo del día a día, ver `AGENTS.md` (comunes) y `CLAUDE.md` (Claude Code). Para el uso de la aplicación, ver `docs\MANUAL_USUARIO.md`.

## 1. Visión general

```
┌──────────────────────────── Navegador (htmx) ────────────────────────────┐
│  búsqueda · trabajos · atención · encargos · recetas · informes            │
└───────────────┬──────────────────────────────────────────────────────────┘
                │ HTTP en 127.0.0.1 (WebBroker standalone, Indy); los agentes, por POST /mcp
┌───────────────▼──────────────────────────────────────────────────────────┐
│ Web: TEnrutadorWeb → Controladores · TServidorMcp → herramientas MCP     │
│      WebStencils para la estructura; HTML de resultados en Pascal        │
└───────┬─────────────────────────┬──────────────────────────┬─────────────┘
        │                         │                          │
┌───────▼────────┐   ┌────────────▼────────────┐   ┌─────────▼────────────┐
│ Gestor         │   │ Búsqueda                │   │ Semántica            │
│ TGestorTrabajos│   │ TParserConsulta         │   │ TProveedorOllama     │
│ THiloTrabajo   │   │ TBuscador (FTS5, LIKE)  │   │ TGeneradorEmbeddings │
│                │   │ Fusión RRF              │   │ TBuscadorSemantico   │
└───────┬────────┘   └────────────┬────────────┘   └─────────┬────────────┘
        │                         │                          │
┌───────▼─────────────────────────▼──────────────────────────▼────────────┐
│ Indexador (TMotorIndexador) · Parsers (Pascal, texto plano)            │
└───────────────────────────────┬────────────────────────────────────────┘
                                │
┌───────────────────────────────▼────────────────────────────────────────┐
│ Datos: TFabricaConexiones (una conexión compartida + lock),            │
│        Esquema y Migraciones, repositorios (Trabajos, Estadísticas)    │
│        SQLite con FTS5 y trigram (sqlite3.dll externa)                 │
└────────────────────────────────────────────────────────────────────────┘
```

Hilos del proceso: el principal, los de Indy (uno por petición HTTP), un `THiloTrabajo` por trabajo en ejecución y los de tareas de fondo (vigilancia de carpetas, hallazgos, auditoría, copia diaria...). Todos escriben por la misma conexión SQLite, protegida con un lock recursivo; las lecturas pueden ir por otra (sección 4).

## 2. Estructura del código

```
MiGuguel.dpr                      Arranque: configuración, base, gestor, servidor, consola
MiGuguel.ini                      Configuración del usuario
src\Nucleo\                       Configuración, idioma, git, procesos, catálogo de herramientas y lógica pura
src\Datos\                        Conexión, esquema, migraciones y una unidad por tabla o grupo de tablas
src\Parsers\                      Analizadores: Pascal, formularios, proyectos, Python, JavaScript, C#, ActionScript, MXML
src\Adaptadores\                  Lectura de otros formatos (XML, ZIP, SQLite)
src\Indexador\                    Motor de indexado, gestor de trabajos, codificación, exclusiones, vigilancia, parcelas
src\Semantica\                    Embeddings, chat, resúmenes, entidades, modelos de decisión, catálogo de prompts
src\Busqueda\                     Buscador y análisis: usos, impacto, calidad, encargos, atención...
src\Estructuras\                  Consulta y perfil de archivos de datos
src\Aplicacion\                   Raíz de composición (TAplicacion), bases, ajustes del .ini, copia diaria
src\Web\                          Servidor, enrutador, controladores y servidor MCP
plantillas\                       Plantillas WebStencils (layout, páginas, parciales)
estaticos\                        htmx, Blockly, CSS y JavaScript, todo en local
idioma\                           Catálogos de traducción (el español es la clave)
tools\                            Comprobaciones, pruebas en vivo, hooks de los agentes y generadores
puente\                           Puente stdio para clientes MCP que no hablan HTTP
consola\                          mg.exe: consultar el índice desde la consola, sin MCP
tests\                            MiGuguel.Tests.dpr y unidades DUnitX
ide\                               La extensión de Delphi (MiGuguelIDE.dpk) y compilar.cmd
docs\                             Manuales
```

Prefijos: `T` tipos, `I` interfaces, `F` campos, `E` excepciones. Las units se llaman como `MiGuguel.<Capa>.<Nombre>.pas`.

**Capas.** El segundo segmento del nombre es la capa, y cada una solo usa las de su nivel o inferiores: Nucleo < Datos < Parsers y Adaptadores < Indexador y Semantica < Busqueda y Estructuras < Aplicacion < Web. La capa Web no lleva SQL. Lo vigila `tools\comprobar-capas.ps1`.

**Grupos opcionales.** Parte del programa se puede dejar fuera al compilar (`SIN_CALIDAD`, `SIN_REVISION`...) o apagar con la clave `Modulos` del `.ini`. La lista de grupos y qué rutas y unidades tiene cada uno está en `MiGuguel.Nucleo.Modulos`. El perfil básico no lleva ninguno, así que todo cambio se compila en los dos perfiles.

Este manual explica cómo funcionan las piezas y por qué; no es una lista completa de unidades. Para saber qué hace una en concreto, su cabecera o la herramienta `ficha_unidad`.

## 3. Modelo de datos

Esquema en `MiGuguel.Datos.Esquema.pas`. La versión actual es **66** (`VersionEsquemaActual`; las posteriores a la 4 están resumidas en la tabla de abajo), guardada en `PRAGMA user_version`. La v5 añade `referencias` (usos de identificadores) y `resumenes` (resumen de cada unidad); la v6, `dependencias` (cláusulas uses); la v7, `trabajos.vigilar`; la v8, `notas`, `ignorados`, `cambios` y `proyecto_miembros`; la v9, el índice `ix_fragmentos_simbolo`, sin el que el borrado de un trabajo grande no termina; la v10, `trabajos.visible`: un trabajo oculto sigue indexado pero no sale en las búsquedas ni en las relaciones (`CondicionTrabajoVisible`), salvo en una búsqueda que lo nombra con `raiz:` o `root`; la v11, `clics`; la v12, `ramas_excluidas`; la v13, `fotos`; la v14, `entidades`, `entidades_relaciones` y `entidades_archivos` (entidades extraídas de los documentos con el modelo de chat, con el hash del archivo para saber cuándo repetir la extracción).

| Tabla | Contenido |
|---|---|
| `trabajos` | Raíces indexadas: nombre, ruta, extensiones, exclusiones, tamaño máximo, estado, progreso, contadores de archivos y de embeddings, `fase`, `generar_embeddings`, último error y fechas. |
| `carpetas` | Carpetas indexadas por trabajo, con `ruta_minusculas` para búsqueda. |
| `archivos` | Archivos: ruta, nombre, extensión, tamaño, fecha de modificación, hash SHA-256, `ruta_minusculas`. |
| `lineas_fts` | FTS5 (`unicode61`, sin diacríticos) con el contenido línea a línea. `rowid = archivo_id * 4194304 + num_linea`. |
| `nombres_fts` | FTS5 con tokenizador `trigram` para nombres de archivo y carpeta. `rowid = id*2` (archivo) o `id*2+1` (carpeta). |
| `simbolos` | Símbolos Pascal de cada archivo: nombre, tipo, líneas. |
| `fragmentos` | Trozos de código por rutina o sección, con su texto y líneas. Base de la búsqueda semántica. |
| `embeddings` | Vectores: `fragmento_id`, `modelo`, `indice` (trozo), `dimension`, `vector` (BLOB de `Single`), `fecha`. Clave: `(fragmento_id, modelo, indice)`. |

Reglas del esquema:

- Las rutas se guardan normalizadas (absolutas, con `\`, sin barra final).
- Las claves foráneas tienen `ON DELETE CASCADE`. Las tablas FTS no se benefician de la cascada: los triggers `trg_archivos_borrado` y `trg_carpetas_borrado` las limpian.
- `trabajos.estado` tiene una restricción CHECK con los estados permitidos. Por eso el estado de embeddings es la columna `fase`, no un estado nuevo.

### Historial de versiones

| Versión | Cambio |
|---|---|
| 1 | Esquema inicial. |
| 2 | Columnas `fase`, `embeddings_totales`, `embeddings_procesados` en `trabajos`. |
| 3 | Columna `generar_embeddings` en `trabajos`. |
| 4 | `embeddings` reconstruida con la columna `indice` en la clave primaria. Los vectores antiguos quedan con índice 0. |
| 5 a 14 | Referencias, resúmenes, dependencias, vigilancia, notas, clics, ramas excluidas, fotos y entidades (ver el párrafo de arriba). |
| 15 | Tipo de carpeta asignado a mano. |
| 16 | Buzón de mensajes entre sesiones de IA. |
| 17 | Interruptores de resúmenes y entidades por trabajo; suscripciones y reclamos de archivos. |
| 18 | Parejas emparejadas. |
| 19 | Estado de cada fase de un trabajo. |
| 20 | Decisiones del equipo sobre un archivo. |
| 21 | Historial de archivos cambiados en cada indexación. |
| 22 | Foto de las rutinas tras cada indexación. |
| 23 | Uso de las herramientas MCP. |
| 24 | Ajustes internos de la aplicación. |
| 25 | Símbolos de la sección `interface`. |
| 26 | Avisos de indexación para las parejas y fallos de la suite por trabajo. |
| 27 | Bandeja de avisos recibidos de las parejas. |
| 28 | Trabajos de parcelas. |
| 29 | Ultraresumen por carpeta. |
| 30 | Registro de errores (`/errores`). |
| 31 | Historia de los ultraresúmenes. |
| 32 | Vector de cada ultraresumen. |
| 33 | Suscripciones a la deriva del ultraresumen. |
| 34 | Historial de tareas largas con su duración. |
| 35 y 36 | Sesiones registradas del buzón y huella de su token. |
| 37 | Columnas de la cabecera de CSV y XLSX (trabajos de estructuras). |
| 38 y 39 | Cola de tareas de las parejas (`tareas_gugu`) y su sentido (recibida o enviada). |
| 40 y 41 | GuGu-LLM: sesiones, sobres firmados, auditoría encadenada y huella del token de cada parte. |
| 42 | Índice de hallazgos por unidad: `hallazgos` y `hallazgos_analisis`. |
| 43 | Evaluaciones de modelos sobre un archivo: `evaluaciones`, `evaluaciones_resultados` y `evaluaciones_hallazgos`. |
| 44 | Auditoría de las llamadas al servidor MCP: `mcp_auditoria`. |
| 45 | Traza de los resúmenes de unidades: `resumenes_pasos`, una fila por cada llamada al modelo (tramos y resumen final), con el prompt, las líneas, lo enviado y lo devuelto sin limpiar. Se borra al reindexar. |
| 46 | Tipo normalizado de cada hallazgo: columnas `categoria`, `categoria_confianza` y `categoria_modelo` en `hallazgos` (e índice `ix_hallazgos_categoria`). Las pone un modelo de decisión; `tipo` (la etiqueta del detector, parte de la huella) no cambia. |
| 47 | Pureza de cada rutina: `pureza_rutinas` (ruta, rutina, línea, hash del código, clase `pura`/`lee_estado`/`efectos` con CHECK, confianza, modelo). Aparte de `simbolos` para sobrevivir a reindexar; el hash permite reutilizar la clase si la rutina solo se movió. |
| 48 | Tipos de hallazgo descartados por el usuario: `tipos_hallazgo_descartados` (tipo y fecha). |
| 49 | Trabajo de solo lectura: columna `trabajos.solo_lectura`. Un trabajo marcado no admite cambios desde la web ni desde MCP. La migración comprueba antes si la columna existe, para que volver a migrar no falle. |
| 50 | Latido de cada fase: columna `trabajo_fases.actualizado`, el momento del último avance, para saber si una fase lleva mucho sin avanzar. Como la v49, comprueba antes si la columna existe. |
| 51 | Índices `ix_parcelas_archivos_corrida` e `ix_parcelas_carpetas_corrida` por (trabajo, corrida): la limpieza del final de una pasada busca las filas de corridas anteriores sin recorrer todo el trabajo. |
| 52 | Quita las dependencias repetidas (misma unidad, nombre y sección en el mismo archivo). Las dejaba el indexador: un `.dpr` o `.dpk` sin referencias se «completaba» en cada pasada y volvía a guardar sus dependencias sin borrar las anteriores (en proyecto-a, 97 090 filas para 4 243 distintas). Desde el 2026-11-30 los `.dpr` y `.dpk` guardan referencias, y completar borra antes las del archivo. |
| 53 | Columna `referencias.tipo`: en «Q.Nombre», el tipo de Q si el analizador lo sabe (`MiGuguel.Parsers.Pascal.Tipos`), o `:unidad` en los nombres de unidad del `uses` y la cabecera. Con ella el código muerto y los usos visibles distinguen métodos homónimos de clases distintas. Los `.pas` se vuelven a analizar una vez (marca «unidad Pascal v4»). |
| 54 | Tabla `uso_otros_origenes` (nombre, origen, llamadas, último): las llamadas a herramientas desde la web y desde A2A, por herramienta y origen. `uso_mcp` queda para las de los agentes por MCP; `TUsoMcp.Registrar` recibe el origen y `LlamarHerramientaConLimite` lo pasa (`ouWeb` desde `TControladorPaneles.TextoDe` y desde Procesar con `ClienteWeb`, `ouA2A` desde A2A). |
| 55 | Tabla `campos_clase` (archivo, clase, campo, tipo, forma, línea): los campos de las clases y records de cada `.pas` con su tipo principal en minúsculas y la forma (`directo` o `array`), que saca `TTiposCalificador.Resolver` en la misma pasada que los tipos de los calificadores. `/relaciones` (`MiGuguel.Busqueda.Relaciones`) la usa para marcar como composición el vínculo de una clase con la de sus campos (`TVinculoClase.Campos`). Se borra con su archivo. Los `.pas` se vuelven a analizar una vez (marca «unidad Pascal v5»). |
| 56 | Bitácora de los agentes: `acciones_agente`, lo declarado con `registrar_accion` y lo observado por el hook. |
| 57 | Encargos a los agentes: `encargos`, `encargo_fotos` (el estado de git al empezar), `encargo_archivos` y `encargo_commits`. |
| 58 | Columna `encargo_archivos.sin_confirmar` (si al acabar quedaba sin commit) y tabla `gugu_capturados` (encargos archivados en GuGu). |
| 59 | Columna `encargos.revisado`: el fin que tenía el encargo cuando la persona lo dio por revisado. |
| 60 | Recetas: `recetas`, con la definición en JSON y su versión. |
| 61 | `recetas_informes`, `recetas_pasos` y `recetas_dia` (cada ejecución, para compararla con la siguiente) y columna `decisiones.encargo`. |
| 62 | `encargo_tokens`: lo que gastó cada petición de un encargo, por modelo. |
| 63 | `mis_reglas`: los avisos que define la persona en `/mis-reglas`. |
| 64 | `parejas_conexion`: usuario y puertos con los que la persona abre el escritorio o la consola de cada pareja. |
| 65 | `encargo_archivos.antes` y `despues`: huella del contenido al empezar y al acabar, guardado en `<base>-fotos\`. |
| 66 | Sin cambios de forma: rehace `ruta_minusculas` y `absoluta` en las rutas con mayúsculas acentuadas, que se guardaban sin bajar. |

Migraciones (`MiGuguel.Datos.Migraciones.pas`): cada versión se aplica en una transacción, con `if LVersion < n`. El modo WAL se fija una vez, fuera de la transacción. Si la base tiene una versión posterior a la que entiende el programa, se rechaza el arranque. Una tabla nueva va también en `Copiadas` o en `Excluidas` de `MiGuguel.Datos.CopiaDatos` (copia diaria); lo exige una prueba. Procedimiento completo: skill `anadir-migracion`.

## 4. Conexión y concurrencia

`TFabricaConexiones` mantiene una única conexión FireDAC para escribir (`Conexion`), con un lock recursivo (`Bloquear` / `Desbloquear`), y un grupo de conexiones de solo lectura.

**Lectura.** El código que solo lee va entre `BloquearLectura` y `DesbloquearLectura`: usa una conexión con `PRAGMA query_only` que, con WAL, lee lo último confirmado sin esperar al indexador. Hay `LectoresParalelos` ranuras (una de fábrica). Escribe `BloquearLectura;` y en la línea siguiente `try`, porque con `LecturaPlazoSeg` distinto de 0 puede lanzar `EBaseOcupada`. No guardes esa conexión para usarla fuera de la sección. Orden de los cerrojos: lectura y después compartido, nunca al revés.

Motivos de la única conexión de escritura, documentados en el código y en la historia del proyecto:

- Varias conexiones a la misma base produjeron `SQLITE_BUSY` y `SQLITE_LOCKED` con FireDAC, incluso con `busy_timeout`.
- FireDAC usa el shared cache por defecto, que causa bloqueos de tabla.

Reglas:

- Los repositorios toman el lock dentro de cada método. Los llamadores no lo necesitan para una operación simple.
- Las operaciones que esperan a la red (Ollama) van **fuera** del lock.
- El indexado prepara cada archivo sin el lock y escribe por lotes pequeños, una transacción por lote, para que la web no espere a un trabajo entero.
- Cada `TFDQuery` se usa para una sola consulta. Reutilizarlo con otro SQL y otro número de parámetros dejó listas vacías sin error.

## 5. Indexado

### Flujo

1. `THiloTrabajo.Execute` lee el trabajo, marca el inicio (`MarcarInicio`) y crea un `TMotorIndexador` con su propio registro de analizadores.
2. `TMotorIndexador.Indexar` recorre la raíz (`RecorrerCarpeta`), omite exclusiones y reparse points (junctions, symlinks) y cuenta los candidatos para el progreso.
3. Por cada archivo (`ProcesarArchivo`):
   - Si el tamaño y la fecha coinciden con los guardados, no se hace nada.
   - Si no, se calcula el SHA-256. Si coincide, solo se actualiza la fecha.
   - Si cambió, se detecta la codificación (`TDetectorCodificacion`: BOM, NUL, UTF-8 estricto, Windows-1252 como último recurso), se analiza con el parser de su extensión y se reemplazan líneas, símbolos y fragmentos en una transacción.
4. `EliminarNoVistos` borra archivos y carpetas que ya no existen.
5. Si hay proveedor de embeddings y el trabajo tiene `generar_embeddings`, se ejecuta `TGeneradorEmbeddings.Generar` en la fase de embeddings (`fase = 'embeddings'`). Si el generador vuelve porque se canceló o pausó a mitad (sin error), la fase se cierra con `TFasesTrabajo.CerrarEnCurso(..., 'interrumpida')`, no como terminada: `Terminar` solo si `AContinuar` sigue en True. Al reanudar, `TGeneradorEmbeddings` genera solo los fragmentos sin vector (prueba en vivo, 2026-11-12).
6. `MarcarFin` deja el trabajo en `terminado`, `cancelado` o `error`, y limpia la fase.

### Progreso

- Indexado: `archivos_procesados` / `archivos_totales`, y `progreso` en porcentaje.
- Embeddings: `embeddings_procesados` / `embeddings_totales`, en fragmentos. El panel usa estos contadores mientras `fase = 'embeddings'`.

### Gestor de trabajos

`TGestorTrabajos` (`MiGuguel.Indexador.Gestor.pas`):

- Cola con un máximo de hilos simultáneos (`MaxTrabajosSimultaneos`).
- `Encolar`, `Pausar`, `Reanudar`, `Cancelar`, `EstaActivo`, `HayActivos`.
- Pausa y cancelación son **cooperativas**: el motor pregunta `PuedeContinuar` antes de cada archivo y antes de cada lote de embeddings. La pausa actúa entre unidades de trabajo, no a mitad de una.
- La propiedad `Proveedor` (`IProveedorEmbeddings`) decide si el trabajo genera embeddings. Es `nil` si la semántica está desactivada.
- Al destruirse, cancela los hilos activos y espera a que terminen.

## 6. Búsqueda por palabras clave

- `TParserConsulta.Analizar` convierte el texto en un `TConsulta`: términos, grupos OR, frases, negativos, prefijos y filtros (`raiz`, `dentro`, `path`, `ext`, `archivo`, `carpeta`, `sym`, `tipo`). El texto del usuario no se concatena en SQL.
- `TBuscador` (`MiGuguel.Busqueda.Buscador.pas`):
  - **Contenido:** `lineas_fts` con `MATCH` y `bm25()`. Como `bm25()` no admite agregaciones, se obtienen las filas y se agrupan en Pascal. Hay un bonus por símbolo que coincide y otro por segmento del nombre del archivo (`BonusNombre`, término que coincide con «MiGuguel.Datos.Migraciones.pas» por su segmento «Migraciones»; `EsSegmentoDelNombre`). La expresión FTS (`ExpresionFtsModo`) une los grupos con AND (todas las palabras en la misma línea); `EsPalabraVacia` quita las palabras vacías sueltas si hay otra palabra con contenido. `BuscarPorContenido` repite con OR si el AND no da nada, y deja `TBuscador.RespaldoOrUltimo` para que la página avise (`threadvar`, por hilo).
  - **Nombres:** `nombres_fts` (trigram) para términos de 3 o más letras, y `LIKE` con escape `~` para menos. La paginación va en SQL (`LIMIT`/`OFFSET` literales).
  - **Carpetas y archivos:** filtros de ámbito con `CondDentro` (una carpeta y lo que hay debajo, no `src2` para `src`).
- **Contexto de símbolo:** `CargarContextos` rellena `TLineaEncontrada.Contexto` con la rutina que contiene cada línea (`TCliente.Guardar`), con una sola consulta a `simbolos` (solo `procedure`, `function`, `constructor` y `destructor`) para todos los archivos de la página. Si dos rutinas contienen la línea, gana la que empieza más tarde. En los fragmentos semánticos, el nombre viene de `fragmentos.simbolo_id` (`TResultadoSemantico.Simbolo`).
- El HTML de los resultados lo genera `MiGuguel.Web.Controladores.Buscar.pas`, escapando todo el texto del usuario. `LineasHtml` pinta las líneas y pone una cabecera «en TCliente.Guardar» cuando cambia la rutina.

## 7. Búsqueda semántica

Activa solo con `SemanticaActiva=1`. Con 0 no hay ninguna petición a Ollama.

### Componentes

| Unit | Responsabilidad |
|---|---|
| `MiGuguel.Semantica.Interfaces` | `IProveedorEmbeddings` (nombre del modelo, dimensión, `GenerarEmbeddings`), `IBuscadorSemantico`, `TResultadoSemantico`, `EProveedorDesactivado`. |
| `MiGuguel.Semantica.Ollama` | `TProveedorOllama`: `POST {OllamaUrl}/api/embed` con `{"model", "input": [...]}`, lee `embeddings`. Errores como `EProveedorOllama`. |
| `MiGuguel.Semantica.Falso` | `TProveedorEmbeddingsFalso`: vectores de 8 dimensiones, deterministas. Para tests. |
| `MiGuguel.Semantica.Trozos` | `TrozosDeTexto`: trozos de 1200 caracteres con 200 de solape. |
| `MiGuguel.Semantica.Generador` | `TGeneradorEmbeddings.Generar`: rellena `embeddings` por lotes de 16 fragmentos. |
| `MiGuguel.Semantica.Buscador` | `TBuscadorSemantico.Buscar`: coseno contra los trozos del ámbito, un mejor trozo por fragmento, paginación. |
| `MiGuguel.Semantica.Saneador` | `ISaneadorTexto` y `TProveedorSaneado`: envuelve cualquier `IProveedorChat` y sanea la pregunta antes de cada llamada, nunca el prompt de sistema. Se inyecta en `TAplicacion` (`FSaneador`). En el perfil completo, `CrearSaneadorMakerAi` (en `MiGuguel.Semantica.MakerAi`) usa `TSanitizerPipeline` de MakerAI: quita caracteres invisibles, normaliza homoglifos, neutraliza marcadores falsos y envuelve el texto con el aviso de contenido externo. No bloquea (registra los patrones de inyección) y no decodifica `%XX`. En el perfil básico, `TSaneadorSinFiltro` devuelve el texto igual. |
| `MiGuguel.Busqueda.Incorporacion` | Documento de incorporación a un trabajo (`incorporacion`, `/incorporacion`): tamaño, puntos de entrada, capas y pasos siguientes. Solo lee. |
| `MiGuguel.Busqueda.ReglasPropias` | Reglas de arquitectura del proyecto (`reglas-arquitectura.txt`, página `/reglas-arquitectura`; la herramienta `reglas_propias` se retiró el 2026-11-22). La parte pura (`Parsear`, `Coincide`, `Infracciones`) no toca la base. |
| `MiGuguel.Busqueda.InventarioMigracion` | Inventario para migrar a otro lenguaje (página `/migracion`; la herramienta `inventario_migracion` se retiró el 2026-11-22): unidades, formularios, pruebas y dependencias externas agrupadas, con una pista por grupo (`Pista` es función pura). |
| `MiGuguel.Busqueda.Consenso` | Cruza dos listas de hallazgos por ruta y línea (lo usaba `consenso_revision`, retirada el 2026-11-22). Función pura: no toca la base ni los archivos. |
| `MiGuguel.Parsers.Pascal.SentenciasWith` y `MiGuguel.Busqueda.SentenciasWith` | Página `/sentencias-with`. La primera es pura: sobre el lexer, encuentra cada `with`, lo que abre, su rutina, hasta dónde llega y cuántos lo rodean. La segunda lee del disco los archivos Delphi del trabajo, sin `vendor\`, y los ordena. No guarda nada. |
| `MiGuguel.Web.Controladores.AnalisisTrabajo` | Páginas `/glosario`, `/incorporacion`, `/calidad`, `/migracion`, `/reglas-arquitectura` y `/sentencias-with`. Cada una tiene una función `Contenido*` que devuelve solo el cuerpo, para probarla sin plantilla. |
| `MiGuguel.Nucleo.Secretos` | Detector de secretos para una línea (`TSecretos.Linea`): claves `sk-`, `AKIA` y asignaciones de contraseña. Función pura. La usan la publicación y `MiGuguel.Busqueda.Secretos`. |
| `MiGuguel.Busqueda.Secretos` | Búsqueda de secretos en los archivos de texto de un trabajo (herramienta `secretos`). Solo lee; nunca devuelve el valor. |
| `MiGuguel.Busqueda.PlantillaTest` | Esqueleto de test DUnitX para una rutina, con sus llamadas reales (antes la herramienta `plantilla_test`, retirada el 2026-11-18: ver `archivo\herramientas-retiradas\`). El test falla a propósito hasta completarlo. |
| `MiGuguel.Busqueda.ExplicarRutina` | Código de una rutina para explicarla con el modelo (`TExplicarRutina.Fuente`). No llama al modelo: eso lo hace la herramienta `explicar_rutina`, con el prompt `explicar.rutina` del catálogo. |
| `MiGuguel.Web.Controladores.Diff` | Página `/diff?id=N`: diferencias de un archivo con git y coloreado (`TDiffWeb.Html`, función pura). |
| `MiGuguel.Web.Controladores.Paneles` | Páginas `/estilo`, `/comparar` y `/explicar`. Cada una llama a la herramienta MCP correspondiente con `TextoDe` (`LlamarHerramientaAuditada`) y muestra su texto, sin copiar su lógica. Tiene además lo que comparten las páginas que pintan el texto de una herramienta: `TextoConEnlaces` (rutas indexadas → enlaces al visor, con los ids buscados de una vez por `TRepositorioArchivos.PorRutas` con la conexión de lectura) y la espera de un resultado pendiente: `EsperaSiPendiente` convierte el error de tiempo agotado en un bloque que vuelve a pedir `GET /resultado-pendiente` (núcleo) cada `SegundosEspera`, con las clases CSS de la página (`asistente`, `paneles` o `hw`, de una lista cerrada). |
| `MiGuguel.Web.Controladores.HerramientaWeb` | `/herramienta`: la lista de herramientas y, de cada una, su ficha y un formulario hecho de su `inputSchema` (`Argumentos`). `ModoDe` decide por la ficha: solo lee, se ejecuta por GET; escribe con riesgo medio o alto, por `POST /herramienta/ejecutar` con `hx-confirm`; riesgo crítico, `proceso:ejecutar` o `usar`, no se ejecuta. La llamada va por `TServidorMcp.Procesar` (`tools/call`) con el cliente `ClienteWeb`: auditoría, solo lectura, módulos, tope de tamaño y límite de tiempo como la de un agente. |
| `MiGuguel.Nucleo.Idioma` | Traducción de los textos: `Tr('texto en español')` y `TrF('%d archivos', [N])` devuelven el texto en el idioma actual, sacado de `idioma\<código>.json` (el español es la clave; sin traducción, sale en español). `TIdioma` guarda el idioma del proceso (clave `Idioma`, fijado en `TAplicacion`) y el de cada petición web (`FijarHilo`, que el enrutador fija con `Accept-Language` si `Idioma=auto` y limpia al acabar), y traduce las marcas `{{t:...}}` de las plantillas (`TPlantillas.Renderizar`). Los catálogos se mantienen con `tools\extraer-textos.py`. Reglas y fases: `docs\PLAN_MULTILINGUE.md`. |
| `MiGuguel.Web.Controladores.Idioma` | `GET /idioma.js`: define en el navegador `tr` y `trf` (como `Tr`/`TrF`; `trf` admite `%s`, `%d` y `%0:s`) con las traducciones, al idioma de la petición, de las claves que encuentra en los `tr('...')`/`trf('...')` de `estaticos\*.js` (`ClavesDeJs`, con la misma expresión que `extraer-textos.py`; las lee una vez). Sin caché en el navegador (`Vary: Accept-Language`). El layout lo carga antes que los demás scripts. |
| `MiGuguel.Nucleo.RutaLarga` | Operaciones de disco con rutas de más de 260 caracteres: `Extendida` añade `\\?\` (o `\\?\UNC\`) a una ruta absoluta larga, y `Existe`, `ExisteArchivo`, `CrearCarpetas`, `Mover` y `Copiar` llaman a la API de Windows con ella, sin las comprobaciones de `System.IOUtils`. `LeerBytes`, `Tamano` y `FechaModificacion` leen con ella cuando la ruta es larga (con una corta, `System.IOUtils` como siempre). La usan archivar y desarchivar (`TArchivado.Mover`, `TPlanArchivado`), mover una unidad, publicar, la copia previa de `bom_corregir`, el indexador (enumerar carpetas y leer archivos: antes una carpeta de más de 260 caracteres no se enumeraba y su rama se perdía sin aviso), `TLectura` (`leer_archivo`) y el visor. |
| `MiGuguel.Nucleo.DireccionLocal` | `TDireccionLocal.EsLocal` (Host u Origin de esta máquina) y `OrigenPermitido` (CSRF y rebinding). La única copia: la usan `TServidorMcp.HostLocal`, `TSeguridadWeb`, el MCP de los proyectos custom y el enrutador mínimo de TuGuguel. |
| `MiGuguel.Web.Controladores.Asistentes` | Páginas `/antes-del-commit`, `/planificar`, `/seguridad`, `/mapas`, `/historia` y `/mantenimiento` (grupo `calidad`), y las secciones que usan `/calidad` (verificar, pureza, estructuras, copias, atajos) y `/estado` (por qué fue lento); esas páginas del núcleo solo las enlazan si el grupo está disponible. Cada sección se pide aparte por htmx (`/asistentes/seccion`, `/seguridad/seccion`) con una lista cerrada de secciones, y llama a su herramienta MCP con `TControladorPaneles.TextoDe` (que va por `LlamarHerramientaAuditada`: queda en la auditoría con el cliente `ClienteSecciones`; A2A hace lo mismo con `ClienteA2A`). El texto se pinta con `TextoConEnlaces`, que convierte cada ruta absoluta de un archivo indexado en un enlace a `/archivo/ver` por id. Si la herramienta pasó del límite de tiempo, la sección espera al resultado con `TControladorPaneles.EsperaSiPendiente`; `ArgumentosDeSeccion` dice qué herramienta y qué argumentos (`TDatosSeccion`: trabajo, base, tarea, nombre, unidad, rutina, afirmación). Las tres acciones que escriben van por `POST /asistentes/accion` con una lista cerrada (`ArgumentosDeAccion`: reanalizar, limpiar_historial, pureza_lanzar) y `hx-confirm`. El POST `/seguridad/bom-corregir` recibe solo el id del trabajo: la lista de archivos la calcula el servidor con `TBomArchivos.Revisar`, y la puerta de `LlamarHerramienta` aplica la solo lectura. |
| `MiGuguel.Web.Controladores.InformePdf` | Página `/trabajos/informe.pdf?id=N`: el informe HTML impreso a PDF con Microsoft Edge (`TInformePdf.Comando`, función pura). |
| `MiGuguel.Semantica.OllamaChat` | `TProveedorOllamaChat` (`IProveedorChat`): `POST {OllamaUrl}/api/chat` sin streaming, temperatura 0,2, espera hasta 5 minutos. Quita los bloques `<think>`. Con `SemanticaActiva=0` lanza `EProveedorDesactivado` sin ninguna petición. |
| `MiGuguel.Semantica.Preguntas` | `TPreguntador`: recupera hasta `MaxFuentes` (6) fragmentos con `IBuscadorSemantico`, construye el prompt (`ConstruirPrompt`, fragmentos numerados `[n]` con archivo, rutina y líneas) y consulta al `IProveedorChat`. Sin fuentes no llama al modelo. |
| `MiGuguel.Busqueda.Fusion` | `FusionarRankings`: Reciprocal Rank Fusion, `1 / (60 + posición)`. Función pura. |

### Generación

- Solo genera los fragmentos sin vector para el modelo activo. Por eso re-indexar un archivo solo calcula lo que cambió.
- Cada fragmento se divide en trozos. Un lote de 16 fragmentos se envía a Ollama en una sola petición, con todos sus trozos.
- Los vectores se guardan en una transacción por lote, con `INSERT OR REPLACE`.
- `TamanoLoteEmbeddings` es literal en el SQL: un `LIMIT` con parámetro no devolvía filas en esta combinación.

### Búsqueda

- El vector de la consulta sale de la caché (`GCacheConsultas`, clave `modelo + #1 + texto`, hasta 64 entradas) o se pide a Ollama.
- Se cargan los vectores del modelo y la dimensión del ámbito. El coseno se calcula en Pascal. Se agrupa por fragmento quedándose con el trozo más parecido.
- Se devuelve una página (`AInicio`, `ACuenta`) y el total. El texto del trozo ganador se lee de la base solo para la página pedida.

### Preguntar al código (RAG)

`FilasPreguntar` (controlador de búsqueda) llama a `TPreguntador.Preguntar` con el `TBuscadorSemantico` y `TAplicacion.ProveedorChat`, y pinta la respuesta (`MarkdownAHtml`, que escapa todo) y las fuentes (`ResultadoFuente`). Detalles que importan:

- El modelo solo se consulta con el parámetro `go=1`. El formulario del modo Preguntar usa `hx-trigger="submit"` (no responde al teclear) y lleva un campo oculto `go`. Abrir la pestaña sin `go` solo muestra la ayuda.
- Las pestañas hacia y desde «Preguntar» son enlaces normales, no htmx: el formulario no se actualiza con las respuestas parciales, así que debe regenerarse al cambiar de modo.
- El prompt del sistema (`PromptSistema`) pide responder en español, usar solo los fragmentos, citarlos como `[n]` y decir cuándo no bastan. Los modelos pequeños no siempre citan.
- El proveedor de chat y el de embeddings son independientes (`OllamaModeloChat` y `OllamaModelo`). Para otro modelo de lenguaje, implementa `IProveedorChat` y créalo en `TAplicacion.Inicializar`.
- La llamada al modelo se hace sin el lock de la base de datos.

### Híbrida

`FilasHibridas` (controlador de búsqueda): ranking de palabras clave (todos los archivos que coinciden) más los archivos de los 200 fragmentos semánticos más parecidos (un fragmento por archivo). `FusionarRankings` los une. El recuento es el tamaño de esa unión.

## 8. Web

### Servidor y arranque

- `TServidorWeb` (`MiGuguel.Web.Servidor.pas`): `TIdHTTPWebBrokerBridge` en `127.0.0.1` y el puerto de la configuración. `WebRequestHandler.WebModuleClass` apunta a `TWebModuleMiGuguel`.
- `TWebModuleMiGuguel.AccionPorDefecto` llama a `TEnrutadorWeb.Procesar`.
- **Bandeja del sistema** (`MiGuguel.Nucleo.Bandeja.pas`): con `Bandeja=1`, `TBandeja` crea en su propio hilo una ventana oculta (clase `MiGuguelBandeja`) y un icono con menú (abrir panel, abrir manual, salir). Elegir Salir activa un `TEvent` que libera al programa principal. Si el icono no se puede crear, el programa vuelve al modo Intro. Con `Bandeja=0` el programa espera con `Readln`. `OcultarConsolaPropia` oculta la consola solo si este proceso es el único que la usa (`GetConsoleProcessList` = 1), para no tocar una terminal ajena. El icono sale de `estaticos\logo.ico`; sin ese fichero se usa el genérico de Windows.

### Enrutador

Tres sitios deben cambiar a la vez al añadir una ruta (skill `anadir-ruta-web`; lo comprueba `tools\comprobar-rutas.ps1`):

1. Un valor en `TRutaWeb` (`MiGuguel.Web.Rutas.pas`).
2. Su `Definir(método, patrón, ruta)`: en `DefinicionesRutas` (`MiGuguel.Web.Enrutador.pas`) si es del núcleo, o en `MiGuguel.Web.Rutas.<Grupo>.pas` si es de un grupo opcional. Los patrones admiten `{id}`.
3. Un caso de despacho en ese mismo archivo: `Despachar` del enrutador o el `case` del grupo.

Si la ruta es de un grupo, añádela también a su lista en `MiGuguel.Nucleo.Modulos`: una prueba falla si falta. Su descripción para `/ayuda` va en `MiGuguel.Web.Controladores.Ayuda`.

La lista completa de rutas, con los grupos activos, está en `/ayuda`. Estas son las primeras, las que explican el resto:

| Método | Ruta | Acción |
|---|---|---|
| GET | `/` | Portada. |
| GET | `/parciales/estadisticas` | Contadores de la portada. |
| GET | `/trabajos` | Página de trabajos. |
| GET | `/trabajos/lista` | Lista de trabajos (polling). |
| GET | `/trabajos/nuevo` | Formulario de trabajo nuevo. |
| GET | `/trabajos/{id}/editar` | Formulario de edición. |
| POST | `/trabajos` | Crear. |
| POST | `/trabajos/{id}/guardar` | Guardar cambios. |
| POST | `/trabajos/{id}/indexar`, `pausar`, `reanudar`, `cancelar`, `vaciar`, `eliminar`, `regenerar` | Acciones sobre el trabajo. |
| GET | `/buscar` | Búsqueda (`q`, `modo`, `raiz`, `carpeta`, `pagina`, `ver`). |
| GET | `/carpetas/sugerir` | Sugerencias de carpeta. |
| POST | `/archivo/abrir`, `/carpeta/abrir` | Abre el Explorador con un id. La ruta sale de la base. |
| GET | `/manual` | Índice de los manuales. |
| GET | `/manual/{nombre}` | Manual convertido a HTML: `usuario`, `programador`, `pantalla`, `ia`, `claude` o `hooks`; ningún otro nombre es válido. Lee `docs\MANUAL_*.md`, o su traducción `docs\<idioma>\MANUAL_*.md` si la petición es en otro idioma y existe (`TIdioma.ArchivoTraducido`); si no, el español con un aviso. |

Errores de un controlador: `TEnrutadorWeb` responde 500 con un código; el mensaje queda en el registro con ese mismo código (`TRegistro.ErrorInterno`). Si se agota la espera de lectura, responde 503. Un id inválido en una ruta con `{id}` responde 404.

### Plantillas

- WebStencils (`TPlantillas.Renderizar`): `@LayoutPage 'layout.html'`, `@RenderBody`, `@Var.Propiedad` para objetos `TComponent` con propiedades publicadas.
- La salida de las variables **se escapa**. El HTML de resultados se construye en Pascal y se concatena; las plantillas solo sirven para la estructura fija.
- Las peticiones htmx (cabecera `HX-Request`) reciben solo el bloque de resultados.

### Manuales en el panel

`MiGuguel.Web.Markdown.pas` convierte el Markdown a HTML en cada petición: un subconjunto (títulos, párrafos, listas, tablas, bloques de código, citas, separadores, negrita, cursiva, código en línea, enlaces). Todo se escapa, y solo se permiten enlaces `http`, `https`, rutas del sitio, anclas y relativos. Si editas un manual, se ve al recargar la página, sin recompilar.

El libro va por la misma página: `MiGuguel.Nucleo.Libro` lee los capítulos de `docs\libro` (`/manual/libro` es el índice y `/manual/libro-<capítulo>` cada uno) y sus imágenes (`/manual/imagen/{nombre}`). El nombre de la URL solo se compara con lo que hay en la carpeta. Las partes están en `TLibro.ParteDe` y en `PARTES` de `tools\generar-libro.py`: si cambia una, cambia la otra.

Limitación del conversor: no hay listas anidadas con sangría propia (las sublistas se aplanan).

En la hoja de estilos (`estaticos\app.css`), la tarjeta del manual ocupa el ancho de la página y el texto corrido se queda en una línea legible. En las tablas, un valor largo sin espacios se parte en vez de ensanchar su columna, salvo en la primera.

Hay un manual aparte, `docs\MANUAL_CLAUDE_CODE.md` (en el panel, `/manual/claude`), con lo que no está en estos: los hooks y el perfil de Claude Code, y por dentro la evaluación de modelos, la ficha de riesgo de cada herramienta MCP, la auditoría de llamadas y la redacción de secretos.

### Lectura de formularios

Con este servidor `ContentFields` es nil en POST. `ParametroCuerpo` (`MiGuguel.Web.Parametros.pas`) decodifica `application/x-www-form-urlencoded` a mano. Una casilla desmarcada no envía nada: el controlador compara con `'1'`.

## 9. Configuración

`TConfiguracion` (`MiGuguel.Nucleo.Configuracion.pas`) lee `MiGuguel.ini` con `TMemIniFile`, no con `TIniFile`, porque la API de Windows no admite el BOM UTF-8. Valida los rangos y lanza `EConfiguracionInvalida` si un valor no es válido. Si el fichero no existe, lo crea con los valores por defecto.

Para añadir una clave (skill `anadir-clave-config`): su fila en la tabla `MiGuguel.Nucleo.ClavesIni`, con el valor por defecto y el rango (así sale sola en Estado), la propiedad en `TConfiguracion`, y la documentación en el README y en el manual de usuario. Si es de IA, de MCP o de registro de los agentes, valora explicarla en el asistente (`MiGuguel.Nucleo.AsistenteConfig`).

`TAplicacion` (`MiGuguel.Aplicacion.Aplicacion.pas`, capa `Aplicacion`) guarda la configuración, la ruta base, el gestor y los proveedores de IA, con propiedades de clase. Es la raíz de composición: crea y conecta lo de las capas de abajo y la usa la capa Web. Lo que las capas bajas necesitan de ella lo leen de dos soportes que ella fija: `TEntorno.Configuracion` (`MiGuguel.Nucleo.Entorno`) y `TProveedoresActuales` (`MiGuguel.Semantica.Proveedores`: embeddings, chat con saneador y decisión), para no depender de una capa superior.

## 10. Pruebas

El proyecto `tests\MiGuguel.Tests.dpr` usa DUnitX, con más de dos mil pruebas. Cada unit de pruebas se llama como lo que prueba: `MiGuguel.Tests.<Tema>.pas`. `tools\unidades-sin-prueba.ps1` lista las units de `src\` que ninguna nombra (es una pista, no un veredicto).

| Qué | Con qué |
|---|---|
| Pruebas unitarias y de base de datos | `probar.cmd`. Usan una base temporal. Una llama a Ollama solo si responde en `127.0.0.1:11434` |
| Compilar los dos perfiles sin avisos | `construir.cmd <carpeta>` y `construir.cmd <carpeta> basico`, siempre en una carpeta aparte si el servidor está en marcha |
| Todo lo anterior, más BOM, rutas, capas, textos traducidos, documentación MCP y manuales | `tools\comprobar-todo.ps1`. Es lo que se pasa antes de un commit; si sale bien, escribe `dcu\comprobar-todo.ok` |
| Una función entera en vivo | `tools\probar-*.ps1`: levantan una copia aislada, con su puerto y su base, y nunca tocan el 8080. `-Ejecutable` usa uno compilado aparte |
| Los editores de bloques en el navegador | `tools\probar-recetas-editor.mjs` y `tools\probar-mis-reglas-editor.mjs`, con Edge sin ventana; los lanzan sus `probar-*.ps1` |
| Todas las herramientas MCP | `tools\comprobar-mcp.ps1`. Una herramienta nueva necesita su caso en `comprobar-mcp.py` |

Para una prueba en vivo nueva, parte de `tools\copia-en-vivo.ps1`. Un experimento que se mide y se deshace se apunta en `docs\EXPERIMENTOS_FALLIDOS.md`.

Criterio: todas las pruebas pasan y la compilación no tiene advertencias ni pistas en ninguno de los dos perfiles.

## 11. Cómo ampliar

### Nuevo analizador de lenguaje

1. Crea una unit `MiGuguel.Parsers.<Lenguaje>.pas` con una clase que implemente `IAnalizadorArchivo`: `Extensiones` y `Analizar`. Devuelve `TResultadoAnalisis` con líneas, símbolos y fragmentos.
2. Regístrala en `CrearRegistroPorDefecto` (`MiGuguel.Parsers.Registro.pas`).
3. Añade la extensión a las extensiones del trabajo.
4. Tests en `MiGuguel.Tests.Pascal.pas` o un fixture nuevo.

Sin analizador propio, una extensión se indexa como texto plano: líneas y subpalabras, sin símbolos ni fragmentos (y por tanto sin semántica).

### Nuevo proveedor de embeddings

Implementa `IProveedorEmbeddings`. El generador y el buscador no dependen del proveedor concreto. `TAplicacion.Inicializar` lo crea; cambia ahí la elección si quieres otro.

### Nueva pestaña de búsqueda

1. Un valor de modo (constante) en `MiGuguel.Web.Controladores.Buscar.pas`, y su aceptación en `ModoEfectivo`.
2. Una función que devuelva el HTML de los resultados, con el mismo patrón que `FilasSemanticas` o `FilasHibridas`.
3. Una rama en `Pagina` y una pestaña en `Pestanas` o `PestanaFija`.

### Nueva acción sobre un trabajo

`TAccionTrabajo`, un caso en `Ejecutar`, un botón en `AccionesDe` (con su condición de estado), una ruta y un caso en el enrutador. Si la acción modifica datos, comprueba `EstaActivo` antes.

### Nueva herramienta MCP

`tools\nueva-herramienta-mcp.ps1` crea el esqueleto; el resto lo explica la skill `anadir-herramienta-mcp`. Declara su ficha en `MiGuguel.Nucleo.Herramientas` (grupo, riesgo, confirmación y permisos): de ahí salen la tabla de `docs\HERRAMIENTAS_MCP.md`, el MCP de solo lectura y lo que admiten las recetas.

### Nueva condición de «Mis reglas»

Una ficha en `TReglasPersona.Fichas` (`MiGuguel.Nucleo.MisReglas`) y su comprobación: en SQL (`MiGuguel.Datos.MisReglas`) si mira el código, o en `TMisReglas.Cumple` (`MiGuguel.Busqueda.MisReglas`) si mira los encargos. El bloque del editor sale de la ficha.

### Nuevo texto

En español y dentro de `Tr('...')` o `TrF('...', [...])`, con la frase entera; después, `python tools\extraer-textos.py` y su traducción en `idioma\en.json`. Reglas: `docs\PLAN_MULTILINGUE.md`.

## 12. Decisiones de diseño

- **Sin ORM.** FireDAC con SQL explícito: el esquema tiene FTS5, triggers y restricciones que un ORM no modela bien.
- **Una conexión de escritura y un lock.** Es el compromiso que evitó los bloqueos de SQLite con varios hilos. Tiene un coste: las operaciones largas no pueden ir con el lock tomado.
- **Hilo por trabajo.** Más simple que una cola de tareas, y suficiente con un máximo bajo de trabajos simultáneos.
- **Ranking en Pascal.** `bm25()` no admite agregaciones en SQLite. Los ids se ordenan en memoria.
- **Escapado en Pascal.** WebStencils escapa las variables, así que el HTML de resultados se construye en Pascal, escapando el texto del usuario.
- **Rutas siempre desde la base.** El cliente manda ids; la ruta del archivo sale de la tabla. Así no se puede abrir una ruta arbitraria.
- **Lo que registra a los agentes es para la persona.** Los encargos, sus tokens, la atención y las reglas no se entregan por MCP ni en el contexto inicial. Guardar diálogos viene apagado de fábrica.
- **Avisar no es frenar.** La atención y las reglas solo enseñan. Lo que impide una orden es un hook aparte (`tools\hook-freno.ps1`), que instala la persona.
- **Semántica opcional y desactivada.** No añade dependencias ni tráfico si no se activa.
- **Vectores en BLOB de `Single`.** Sin extensiones de vectores: el coseno va en Pascal. Escala bien para uso personal.

## 13. Limitaciones conocidas

- El panel no tiene usuarios ni contraseña: quien pueda abrir `127.0.0.1` en ese equipo lo usa entero. Los POST desde otra página web se rechazan (403) por `Host` y `Origin`.
- La búsqueda por contenido carga todos los ids que coinciden antes de paginar (el ranking bm25 está en Pascal).
- La búsqueda semántica carga en memoria todos los vectores del ámbito.
- Dos trabajos pueden generar los mismos vectores a la vez. Es correcto, pero repite llamadas.
- La pestaña Híbrida cuenta sobre sus candidatos (todos los archivos con palabras clave más los 200 fragmentos semánticos más parecidos), no sobre todo lo que podría parecerse.
- El `.dproj` se escribió a mano y solo compila con `dcc64`, no con MSBuild.
- Casi todas las páginas se prueban por su HTML; con navegador solo hay pruebas de los dos editores de bloques.

## 14. Lo que se registra de los agentes

De aquí salen `/encargos`, `/bitacora`, `/atencion`, `/mi-dia` y parte de `/mis-reglas`. Es para la persona: nada de esto va por MCP.

```
hook-encargo.ps1  ──POST /encargos/evento──►  encargos, encargo_archivos, encargo_commits, encargo_tokens
hook-bitacora.ps1 ──POST /bitacora/evento──►  acciones_agente (observado)
registrar_accion  ──MCP────────────────────►  acciones_agente (declarado)
                                                   │
              Contraste · Llegada · Jornada · Repetidos · Atencion · MisReglas  (capa Busqueda)
                                                   │
                        /encargo · /archivo/historia · /mi-dia · /atencion · /mis-reglas
```

| Pieza | Unidades | Lo que conviene saber |
|---|---|---|
| Encargos | `MiGuguel.Datos.Encargos`, `MiGuguel.Busqueda.Encargos` | Petición, respuesta y lo que cambió, comparando git al empezar y al terminar. Solo en los trabajos de `EncargosTrabajos`, y con los secretos quitados |
| Qué pasaría si se deshace | `MiGuguel.Datos.FotosEncargo`, `MiGuguel.Busqueda.DeshacerEncargo` | Con `EncargosFotosDias`, el contenido de antes y de después, por su SHA-256, en `<base>-fotos\`. El estado de cada archivo sale de comparar tres versiones; la mezcla la hace `git merge-file` en una carpeta temporal. Solo mira |
| Líneas que cambiaron | `MiGuguel.Busqueda.CambiosEncargo` | Pregunta a git, o usa lo guardado si `EncargosFotosDias` está puesto, y dice de dónde lo ha sacado |
| Tokens | `MiGuguel.Nucleo.Tokens`, `MiGuguel.Datos.EncargoTokens` | El hook lee el archivo de la sesión y manda cifras; el servidor no abre esa ruta. Sin datos es «no se sabe», no cero. Los precios los pone la persona (`PreciosTokens`) |
| Bitácora | `MiGuguel.Datos.Bitacora`, `MiGuguel.Busqueda.Bitacora` | Cruza lo que el agente declara con lo que el hook ve. No se edita; se borra sola por antigüedad (`BitacoraDias`) |
| Qué se lanzó de verdad | `MiGuguel.Busqueda.ComandoAgente` | Parte la línea en órdenes y mira el programa de cada una: nombrar `git commit` no es hacer un commit |
| Hooks de cada trabajo | `MiGuguel.Busqueda.HooksAgentes` | Lo que enseña `/registrar-agentes`. Desde ahí se ponen o se quitan solo con `ScriptsDesdeWeb=1`, con el cambio a la vista y la confirmación de la persona; ninguna herramienta MCP lo hace |
| Mi día y lo que se repite | `MiGuguel.Busqueda.Jornada`, `MiGuguel.Busqueda.Repetidos` | Se calculan al pedirlas, sin guardar nada |
| Buscar en todo | `MiGuguel.Busqueda.Todo`, `MiGuguel.Busqueda.Experimentos` | Seis fuentes, cada una por su lado; los experimentos salen de `docs\EXPERIMENTOS_FALLIDOS.md` del proyecto |
| Diálogos | `MiGuguel.Datos.GuguCapturados` | «Capturado» no es «firmado»: prueba que no ha cambiado, no quién lo dijo |
| Lo dicho y lo visto | `MiGuguel.Busqueda.Contraste` | Prefiere callar a acusar en falso |
| ¿Me lo creo? | `MiGuguel.Busqueda.ConfianzaEncargo` | La nota del encargo: junta el contraste, si se probó después de cambiar código, si las pruebas nuevas cuentan y lo que quizá no se esperaba. Se calcula al abrirlo; no guarda nada |
| Cómo se llegó aquí | `MiGuguel.Busqueda.Llegada` | Une cada commit con sus encargos; si hay duda, los enseña todos |
| Atención | `MiGuguel.Busqueda.Atencion` | Solo lo que pide algo hoy. El contenido va aparte (`/atencion/contenido`), porque ejecuta git |
| Mis reglas | `MiGuguel.Nucleo.MisReglas`, `MiGuguel.Datos.MisReglas`, `MiGuguel.Busqueda.MisReglas` | Se calculan al pedirlas: no se guarda ningún resultado |

Para que un agente nuevo quede registrado basta con que mande esos dos eventos; los de Claude Code y Codex los ponen `tools\instalar-hooks-claude.ps1` y `tools\instalar-hooks-codex.ps1`. Detalles: `docs\MANUAL_HOOKS.md`.

## 15. Recetas, asistente y copia diaria

- **Recetas** (`/recetas`): `MiGuguel.Nucleo.Recetas` dice qué es una receta válida y trae las plantillas, `MiGuguel.Datos.Recetas` las guarda y `MiGuguel.Datos.InformesReceta` guarda cada ejecución, para compararla con la anterior (`MiGuguel.Nucleo.CompararTextos`). Solo admiten herramientas que cumplen `TCatalogoHerramientas.SoloLee`, comprobado al guardar y al ejecutar.
- **Editor de bloques:** Blockly en local (`estaticos\blockly`), con `recetas.js` y `mis-reglas.js`. El servidor no se fía del navegador: vuelve a validar la definición que llega.
- **Asistente** (`/asistente`): `MiGuguel.Nucleo.AsistenteConfig` decide qué proponer y por qué, y `MiGuguel.Aplicacion.AjustesIni` escribe el `.ini`. Solo se guarda lo confirmado en el último paso.
- **Buscar proyectos Pascal** (`ProyectosWebCarpeta`): `MiGuguel.Nucleo.ProyectosWeb` decide qué nombre y qué entrada del zip valen, `MiGuguel.Busqueda.ProyectosWeb` habla con GitHub y `MiGuguel.Aplicacion.ProyectosWeb` lo trae en un hilo, uno cada vez. Se baja un zip y no se clona: así no llega nada que no sea texto y se puede dejar a medias.
- **Copia diaria** (`CopiaDiariaCarpeta`): `MiGuguel.Datos.CopiaDatos` guarda en un zip lo que no se rehace indexando; `MiGuguel.Aplicacion.CopiaDiaria` la hace una vez al día. Se recupera siempre en una base nueva.
- **Conectar con las parejas** (`ParejasConexion`, `RdcManagerXExe`): `MiGuguel.Nucleo.ConexionPareja` decide qué se lanza y valida equipo, usuario y puertos; `MiGuguel.Datos.ListaRdc` escribe la lista para RDCManagerX. No se guarda ninguna contraseña.
- **Orden de consola** (`consola\`, `mg.exe`): `MiGuguel.Consola.Ordenes` traduce cada orden a una petición al servidor. No abre la base.

## 16. Detalle por función

Notas de cada pieza, por si vas a tocarla. Las fechas y las versiones de esquema dicen de cuándo es cada una.

### Errores sin detalle, auditoría en cola y paginado (revisión MCP y web)

- **Errores hacia el cliente.** `TRegistro.ErrorInterno(E, contexto)` (`MiGuguel.Nucleo.Registro`) escribe la clase, el mensaje y el contexto en el registro y devuelve `error interno (código XXXXXXXX, detalle en el registro)`. Lo usan las herramientas MCP (antes devolvían `E.Message`) y el 500 de `TEnrutadorWeb.ProcesarPeticion`, que deja una sola línea de registro por fallo.
- **Auditoría en cola.** `TAuditoriaMcp.Registrar` solo encola. El hilo escritor (`EscribirPendientes`) escribe por tandas de hasta 50 filas, en una transacción y con su propia conexión (`TFabricaConexiones.CrearConexion`); no comparte la conexión compartida. `Listar`, `Total` y `Purgar` llaman antes a `Vaciar`, que espera como mucho 5 s. `TFabricaConexiones.EnAntesDeLiberar` hace que `Liberar` espere a esa cola; la finalización de la unidad se desengancha primero.
- **Paginado con los mismos filtros.** `TErrores.ListarPagina` y `TErrores.Contar`; `THallazgos.Listar` acepta `Desde` (`OFFSET`). La tabla de errores se recorta cada 100 inserciones, no en cada una.
- **Helpers de la web.** `TPlantillas.Paginador` (enlaces «Anterior» y «Siguiente»), `TPlantillas.AbrirFormulario(accion, clase, confirmacion)` (apertura de formularios POST, con `onsubmit` de confirmación cuando hace falta) y `TPlantillas.SelectorRefresco` (el selector «Actualizar sola»).
- **Scripts de cliente.** `estaticos/refresco.js` recarga la página con el intervalo elegido (10 s por defecto, guardado en `localStorage`) y no recarga mientras hay foco en un campo. `estaticos/htmx-errores.js` muestra un aviso cuando falla una petición htmx, porque htmx no cambia el contenido ante un error.
- **Log.** `/log` lee solo la cola del archivo (`LeerCola`, 512 KB), no el fichero entero.
- **Puerto de parejas.** `EnRedPrivada` (`MiGuguel.Web.Servidor`) responde 403 a las conexiones de IP fuera de red privada y bucle local; usa `EsIpPrivada` de `MiGuguel.Nucleo.Enlaces`.
- **Versión.** `TAplicacion.VersionAplicacion` es la que anuncia `serverInfo` del MCP. Debe coincidir con el `VerInfo` de `MiGuguel.dproj`.
- **Listas únicas.** `InformesDeCalidad` (`MiGuguel.Web.Mcp.Comun`) es la lista de informes que reúne `auditoria_completa`. La descripción de cada habilidad A2A (`DescripcionHabilidad`) sale del catálogo MCP.
- **Hallazgos.** `THallazgosEstaticos.RecalcularCon(trabajo, cancelar, progreso)` y `THallazgosEstaticosEnSegundoPlano` (`Iniciar`, `Parar`, `EnMarcha`, `Estado`) para el análisis estático en segundo plano. `THallazgos.DescartarTipo` y `RestaurarTipo` (esquema v48).
- **Calibración.** La página explica para qué sirve cada medida (`Explicacion` en `MiGuguel.Web.Controladores.Calibracion`).

### Índice de hallazgos por unidad (esquema v42)

Lo que los detectores han visto en cada unidad, con su triaje. Una capa de datos y dos productores:

- `MiGuguel.Datos.Hallazgos` (`THallazgos`): tabla `hallazgos` (unidad, familia `estatico` o `ia`, fuente, tipo, gravedad, confianza, línea, texto, **cita literal**, hash del archivo, estado, vigente, huella, nota) y `hallazgos_analisis` (con qué hash y modelo se analizó cada archivo y familia). La huella es el SHA-256 de familia, tipo, ruta y cita normalizada, sin la línea y con un número de ocurrencia: el mismo hallazgo movido de sitio conserva su estado de triaje. `GuardarAnalisis` va en una transacción: añade lo nuevo, actualiza lo que existía y marca no vigente lo de esa familia que ya no sale.
- `MiGuguel.Busqueda.HallazgosEstaticos` (`THallazgosEstaticos.Recalcular`): recorre los `.pas` del trabajo (sin `vendor`) con `TEstilo.ExceptVacios`, `TEstilo.BloquesComentados` y `TAridad.Descuadradas`. Sin modelo ni red. La aridad entra con confianza baja. Los archivos se leen con `THallazgosEstaticos.LeerLineas`: si el contenido no es UTF-8 válido (un byte en ANSI dentro de un archivo UTF-8, por ejemplo) se relee entero como ANSI, en vez de fallar. Un archivo que de todos modos no se puede leer se cuenta en `NoLeidos`, se anota en el registro y no se guarda como analizado, así que la pasada siguiente lo reintenta.
- `MiGuguel.Semantica.HallazgosIA` (`THallazgosIA`): hilo aparte, una unidad cada vez, solo las que cambiaron desde el último análisis de IA; tope de unidades y de caracteres; el modelo contesta un array JSON (prompt `hallazgos.unidad` del catálogo). Un hallazgo solo se guarda si `LocalizarCita` encuentra su cita en el archivo; la confianza se recorta a media y se aceptan 8 por unidad. Un error del proveedor detiene el proceso (`TErrores.Registrar`) sin marcar la unidad como analizada.
- Enganche: `TGestorTrabajos.DespuesDeIndexar` (callback con el id del trabajo, tras la indexación y antes de los embeddings) se asigna en `MiGuguel.dpr` y, si `HallazgosAlIndexar=1`, llama a `THallazgosEstaticosEnSegundoPlano.Encolar`: el análisis va en su propio hilo (o espera al que esté en marcha), no en el del trabajo, y no retrasa los embeddings. Así el indexador no depende de la capa de búsqueda. `Recalcular` solo lee del disco las unidades cuyo hash ha cambiado o cuyos hallazgos de aridad o de `uses` son otros; al cambiar un detector hay que subir `THallazgosEstaticos.VersionDetectores` para que se revisen todas. `TUsesSinUsar.Revisar` toma el cerrojo de lectura archivo a archivo: una sola consulta para todo el trabajo lo retuvo decenas de minutos en un proyecto de 3219 unidades.
- Clasificación por tipo (esquema v46): `MiGuguel.Nucleo.TipologiaHallazgos` (los tipos y su descripción, funciones puras; la misma lista que `evaluacion\tipologia.json`, y una prueba lo comprueba), `MiGuguel.Semantica.Decision` (`TProveedorDecisionOllama`, que implementa `IProveedorDecision` con `POST {OllamaUrl}/v1/systemone` y una pregunta `choice`; desactivado sin `SemanticaActiva` y `DecisionActiva`) y `MiGuguel.Semantica.ClasificadorHallazgos` (hilo aparte, de uno en uno, sobre `THallazgos.PorClasificar`; guarda con `GuardarCategoria`; una opción fuera de la tipología queda como `otro` con confianza 0). `IniciarPorDetector` clasifica solo los hallazgos de un detector (`ATipo`, el tipo del hallazgo; `Iniciar` es el mismo proceso con filtro vacío). `THallazgos.PorClasificar` y `CuantosPorClasificar` aceptan ese filtro. La herramienta lo recibe como `detector` en `analizar_hallazgos modo=clasificar`. La pregunta es el prompt `decision.tipo_hallazgo` del catálogo. `GuardarAnalisis` borra la categoría si cambia el texto del hallazgo. `TAplicacion.ProveedorDecision` va siempre a Ollama, aunque el chat sea de MakerAI.
- Pureza de rutinas (esquema v47): `MiGuguel.Datos.Pureza` (`TPurezaRutinas`: guardar, listar y resumir solo las rutinas que siguen en el índice con cuerpo, y `DelTrabajo` para cargarlo todo de una vez) y `MiGuguel.Semantica.PurezaRutinas` (`TClasificadorPureza`: busca las candidatas dentro del hilo, lee cada archivo una vez, reutiliza la clase por hash si la rutina se movió, salta las de más de 8000 caracteres y pregunta con el prompt `decision.pureza`). Herramienta `pureza_rutinas` en `MiGuguel.Web.Mcp.Calidad`. Pruebas en `tests\MiGuguel.Tests.PurezaRutinas.pas`. Guía de uso y medidas: `docs\MANUAL_MODELOS_DECISION.md`.
- Superficie: herramientas `hallazgos` (filtro `categoria`), `marcar_hallazgo` y `analizar_hallazgos` (`modo=clasificar`) en `MiGuguel.Web.Mcp.Calidad`; página `/hallazgos` y los POST `/hallazgos/marcar`, `/hallazgos/analizar` y `/hallazgos/clasificar` (`MiGuguel.Web.Controladores.Hallazgos`, grupo `calidad`). Claves `HallazgosAlIndexar`, `HallazgosIAMaxUnidades`, `HallazgosIAMaxCaracteres`, `DecisionActiva`, `DecisionModelo` y `DecisionConfianzaMinima`.
- Pruebas: `tests\MiGuguel.Tests.Hallazgos.pas` (almacén, estático con archivos reales, IA con `TProveedorChatFalso`), `tests\MiGuguel.Tests.ClasificadorHallazgos.pas` (tipología, petición y respuesta de `/v1/systemone`, categoría, migración v46 y el proceso con un modelo de decisión falso) y las de contrato MCP en `MiGuguel.Tests.McpEscritura.pas`. El análisis con un modelo de chat real no está probado; la clasificación con `d1:3b` real se midió con `tools\experimento-tipologia.ps1`.
- Los argumentos 0/1 de las herramientas se leen con `ArgumentoEnteroEntre(..., 0, 0, 1)`: `ArgumentoEntero` acota a 1 como mínimo, y un `confirmar` ausente valdría 1.

### Referencias cruzadas (esquema v5)

- Tabla `referencias(archivo_id, nombre, linea)`: un identificador por línea (en minúsculas), sin comentarios ni cadenas. Lo rellena `TAnalizadorPascal.Analizar` (`TResultadoAnalisis.Referencias`) y lo guarda `TMotorIndexador.InsertarContenido`; `LimpiarContenido` la vacía al reindexar un archivo.
- `TMotorIndexador.CompletarReferencias` rellena las referencias de archivos `.pas` ya indexados que no cambiaron (sin ellas, un archivo indexado antes de la v5 no tendría usos hasta que se modificase). Solo lee el archivo si no tiene ninguna fila.
- Consulta: `TBuscador.Usos(Nombre, Consulta, Pagina, Total, Ver)`. Agrupa por archivo ordenando por número de usos y reutiliza `CargarArchivos` y `CargarContextos`. El texto de cada línea sale de `lineas_fts` (rowid = archivo_id * 4194304 + línea).
- Pestaña `usos` en `MiGuguel.Web.Controladores.Buscar.pas` (`ModoUsos`).

### Resúmenes de unidades (esquema v5)

- Tabla `resumenes(archivo_id, modelo, texto, hash, fecha)`. `MiGuguel.Semantica.Resumenes` (`TGeneradorResumenes`) pide al `IProveedorChat` un resumen de cada `.pas` sin él, con los símbolos y el comienzo del código. La llamada al modelo se hace sin el lock.
- Cada resumen se guarda también como un fragmento (`hash = 'resumen'`, `simbolo_id` nulo, líneas 1–1) para que `TGeneradorEmbeddings` lo vectorice. `LimpiarContenido` borra resumen y fragmento al reindexar.
- Se activa con `ResumenesActivos=1` (exige `SemanticaActiva=1`): `MiGuguel.dpr` asigna `TGestorTrabajos.ProveedorChat`, y `THiloTrabajo.Execute` ejecuta la fase antes de los embeddings. La fase usa `trabajos.fase = 'resumenes'` y los contadores de embeddings para el progreso.
- `TArchivoEncontrado.Resumen` lo carga `CargarArchivos` con un `LEFT JOIN`.

### Dependencias entre unidades (esquema v6)

- Tabla `dependencias(archivo_id, unidad, nombre, seccion)`: `unidad` en minúsculas (se enlaza con `simbolos.nombre_minusculas` de tipo `unit`), `nombre` con las mayúsculas del código, `seccion` interface, implementation o programa. La rellena `ExtraerDependencias` (`MiGuguel.Parsers.Pascal`) con los tokens entre `uses` y `;` (nombres con puntos; se salta `in 'ruta'`). La migración v6 también vacía `referencias` para que `CompletarReferencias` recalcule referencias y dependencias en archivos sin cambios.
- Ahora el símbolo `unit` lleva el nombre completo con puntos (antes solo el primer segmento).
- Consultas: `TDependencias` (`MiGuguel.Busqueda.Dependencias`): `Usa`, `UsadaPor`, `Definiciones`, `MasUsadas`, `Mutuas` (dependencia circular directa). Cada una toma el lock y usa un `TFDQuery` propio.
- Web: `/dependencias?unidad=X&raiz=Y` (`MiGuguel.Web.Controladores.Dependencias`, plantilla `dependencias.html`). El grafo es un SVG que genera `GrafoSvg` (`MiGuguel.Web.GrafoDependencias`, texto escapado, máximo `MaxNodosPorLado` nodos por lado). Herramienta MCP `unit_dependencies`.
- Limitación: solo se detectan ciclos directos (A usa B y B usa A), no los de tres o más unidades.

### Formularios .dfm/.fmx

- `TAnalizadorFormulario` (`MiGuguel.Parsers.Formulario`), registrado para `dfm` y `fmx`. Recorre las líneas con una pila de bloques (`object`, `inherited`, `inline` e `item`; `end`/`end>` cierran). No hay tipos de símbolo nuevos porque `simbolos.tipo` tiene un CHECK que SQLite no deja cambiar sin reconstruir la tabla: raíz = `clase`, componente = `property` (padre = clase raíz, firma = su clase), evento = `procedure` (nombre = manejador, firma = «OnClick de Boton»).
- Los manejadores, componentes y clases se guardan también en `referencias`. Las listas `( ... )` y los bloques `{ ... }` se saltan y las líneas hexadecimales se indexan vacías, para no ensuciar la búsqueda. Un fragmento por formulario raíz.
- Los .dfm binarios (Delphi antiguo) llegan al analizador pasados a texto. `TDetectorCodificacion.DetectarParaLeer` los reconoce por la firma `TPF0`, con o sin la cabecera de recurso `$FF $0A $00`, y los convierte con `ObjectResourceToText` u `ObjectBinaryToText`. Exige que la primera línea sea una cabecera de formulario («object X: TY»): un binario dañado da a veces un «formulario» sin clase en vez de fallar. Lo usan los que leen (el indexador, `TLectura` y el visor); `Detectar` sigue diciendo `cdBinario`, así que `bom_corregir` y lo demás que reescribe archivos no los toca. La codificación guardada es `formulario-binario`.

### Preguntar con memoria

- `TAlmacenConversaciones` (`MiGuguel.Semantica.Conversaciones`, accesible por `TAplicacion.Conversaciones`): conversaciones en memoria por id (32 caracteres hexadecimales que genera `NuevoId` y valida `IdValido`). Límites: `MaxConversaciones`, `MaxTurnosPorConversacion`, `MinutosCaducidad`.
- El formulario de Preguntar lleva un `cid` oculto que genera la página completa; las peticiones htmx lo reenvían. `TPreguntador.Preguntar` tiene una sobrecarga con historial: `ConsultaDeBusqueda` antepone la pregunta anterior a la consulta de fragmentos y `ConstruirPrompt` incluye los últimos `MaxTurnos` turnos (respuestas recortadas a `MaxRespuestaPrevia`) avisando de que sus citas `[n]` ya no valen.
- Solo se guarda un turno si hubo fuentes y el modelo respondió. `ask_code` del MCP sigue sin memoria.

### Vigilancia de carpetas (esquema v7)

- Columna `trabajos.vigilar` (`TTrabajo.Vigilar`); `TRepositorioTrabajos.Crear` tiene el parámetro opcional `AVigilar` y `Actualizar` la guarda. La casilla del formulario es `vigilar=1`.
- `MiGuguel.Indexador.Vigilancia`: `THiloVigilante` (un hilo por carpeta, `ReadDirectoryChangesW` asíncrono con `FILE_FLAG_OVERLAPPED`, se para con un evento) y `TVigilancia` (`Sincronizar` alinea los hilos con la base: arranca, para o reinicia si cambió la ruta, las extensiones o las exclusiones). `TFiltroCambios.Relevante` descarta lo que no merece reindexar (extensión ajena o carpeta excluida; un nombre sin extensión cuenta, porque puede ser una carpeta movida).
- Agrupación: se avisa tras `VigilanciaEsperaSegundos` sin cambios nuevos, o a los 10 tiempos de espera del primero si no paran. El aviso es el callback `TAlCambiarCarpeta`: `MiGuguel.dpr` lo conecta con `TGestorTrabajos.Encolar`; si devuelve False (ya activo) el hilo reintenta tras otra espera.
- `Sincronizar(AConexion, True)` al arrancar reindexa una vez los trabajos vigilados ya terminados. El controlador de trabajos llama a `Sincronizar` tras guardar o eliminar. `TAplicacion.Vigilancia` se libera antes que el gestor.
- Limitación: ReadDirectoryChangesW no es fiable en unidades de red; para carpetas remotas conviene reindexar a mano.

### Duplicados

- `TDuplicados` (`MiGuguel.Busqueda.Duplicados`): `Exactos` agrupa por `fragmentos.hash` (solo fragmentos con símbolo y longitud mínima) y `Parecidos` carga el primer trozo de cada fragmento (hasta `MaxFragmentos`), normaliza los vectores y compara todos los pares (coseno = producto escalar). Se ignoran los pares con el mismo hash (ya salen en las copias) y los solapados del mismo archivo. La carga se hace con el lock y la comparación sin él. Coste cuadrático: de ahí el tope.
- Página `/duplicados` (`MiGuguel.Web.Controladores.Duplicados`), solo calcula con `go=1`.

### Mapa semántico

- `TMapasSemanticos` (`MiGuguel.Busqueda.MapaSemantico`): un vector por archivo. En modo léxico, los identificadores de `referencias` que el trabajo declara en `simbolos` (sin `unit`), con TF-IDF normalizado (`Ponderar` quita los de un solo archivo y los de más de la mitad) y similitud por índice invertido (`SimilitudDispersa`). En modo semántico, la media normalizada de los embeddings de los fragmentos del archivo (`SimilitudDensa`). Con la matriz de similitud: `CalcularVecinos` (los `MaxVecinos` primeros), `Agrupar` (árbol de arriba abajo con k-medoides: primer centro el más central, los demás el más alejado de los ya elegidos; a partir del tercero solo si se parece a los centros menos que la media del tema; hojas de `HojaMaxima` archivos o profundidad `ProfundidadMaxima`) y `Etiquetar` (los términos que más pesan en el tema que en su padre). Los uses salen de `dependencias` por el nombre del archivo sin extensión. La matriz se descarta: se guardan vecinos, conectados por uses y los pares sin uses.
- Lee con `BloquearLectura`, un `TFDQuery` por consulta (`Renovar`) y los ids por tandas de 500 en el SQL. Tope `MaxArchivos` (2000, los de más contenido). Caché en memoria por trabajo, modo y modelo, que vale mientras no cambie la firma del trabajo (número de archivos, id máximo y `fecha_indexado` máxima).
- Página `/semantica` (`MiGuguel.Web.Controladores.Semantica`, grupo calidad): árbol con `<details>` anidados, vecinos con `GrafoSvg` y pares sin uses.

### Calibración

- `TCalibracion` (`MiGuguel.Busqueda.Calibracion`) es lógica pura: `ParsearCasos`, `Coincide`, `MetricasCaso`, `Resumir` y `Evaluar` (recibe un `ARanker` que devuelve ids de archivo y un `ADatos` que da ruta y símbolos). `DatosDeArchivo` lee la base.
- `/calibracion` (GET formulario, POST ejecuta) construye los rankings de palabras clave (`IdsContenido`), semántica (`Buscar`, un archivo cuenta una vez en la posición de su mejor fragmento) e híbrida (`FusionarRankings`), con caché por consulta. Guarda las consultas en `datos\calibracion.txt`.

### Buscar por ejemplo

- `TEjemplo.Identificadores` (`MiGuguel.Busqueda.Ejemplo`) tokeniza con `TLexerPascal` y se queda con los identificadores más largos que no sean reservados, cortos ni comunes (lista `Comunes`). `ConsultaPalabras` los une con OR.
- Modo `ejemplo` en `MiGuguel.Web.Controladores.Buscar.pas` (`FilasEjemplo`): el formulario usa un `textarea` y solo se envía con submit; «Por ejemplo» es un enlace normal. La consulta efectiva sustituye al texto pegado, y el ejemplo (recortado a `MaxEjemplo`) va al buscador semántico. Los modos `usos` y `ejemplo` no ofrecen exportar.

### Notas, informes y proyectos (esquema v8)

- **Notas**: tabla `notas` (sin clave foránea: se ancla a `ruta_minusculas`) y `TNotas` (`MiGuguel.Datos.Notas`). Las etiquetas se guardan como `,a,b,` para buscar una exacta con `LIKE '%,a,%'`. `TArchivoEncontrado.NumNotas` lo carga `CargarArchivos` con una subconsulta. `MiGuguel.Web.Controladores.Notas`: `GET /notas` (lista), `GET /notas/archivo?id=` (panel htmx dentro de la tarjeta), `POST /notas` y `POST /notas/eliminar`; el cliente solo manda ids de archivo.
- **Ayuda de Delphi** (`/ayuda-delphi` y «Ayuda de Delphi» en el visor): `MiGuguel.Nucleo.Chm` abre los `.chm` de `Help\Doc` con Windows, sin extraer nada (adaptado de delphi-ide-remote-mcp, MIT); `MiGuguel.Nucleo.AyudaDelphi` es puro (nombres de página, puntos y limpieza del HTML con una lista cerrada de etiquetas) y `MiGuguel.Busqueda.AyudaDelphi` busca un nombre en las unidades del `uses`. La ayuda escribe `-Col` donde el nombre lleva `.Col` (`System.Generics-Collections.TList.htm`). No se guarda nada: abrir un libro cuesta unos milisegundos. Para un miembro (`Memo1.Lines.Add`), `MiGuguel.Parsers.Pascal.Cadena` lee lo que hay delante del punto y su tipo (`TTiposCalificador.Nombres`, que no cambia lo que guarda el índice) y `TAyudaDelphi.DeMiembro` sigue cada paso por la ayuda: página del miembro, si no en los antecesores, y de su declaración el tipo del paso siguiente. Si algo no se sabe, no se adivina. El botón lo añade `visor.js` con el evento `menu-seleccion` que lanza `menu-seleccion.js`. No va por MCP. Prueba en vivo: `tools\probar-ayuda-delphi.ps1`.
- **Editor**: `TEditorExterno` (`MiGuguel.Nucleo.Editor`) parte la plantilla `EditorComando` en ejecutable y argumentos, sustituye `{archivo}` (alias `{ruta}`) y `{linea}` solo en los argumentos (la línea la valida `LineaValida`: 1 a 9999999) y lanza con `ShellExecute` (sin consola, sin interpretar `&` ni `|`). `POST /archivo/editar?id=&linea=`: la ruta sale de la base y la línea es un entero. `Plantilla` usa `EditorComando` y, si está vacío, para los archivos de Delphi (`EsDeDelphi`) el `bds.exe` de `DelphiInstalado` (HKCU y HKLM `Software\Embarcadero\BDS\<versión>\RootDir`, la versión más alta con el ejecutable en disco) con el `BDSLauncher.exe` de su carpeta (`LanzadorDe`): la plantilla es la que registra RAD Studio para los `.pas` (`"BDSLauncher.exe" "bds.exe" /np`), y `Abrir`, si `UsaLanzador` (BDSLauncher sin marcadores), no pone el archivo en la línea de comandos: como el Explorador, habla por DDE con `bdsLauncher|system` (si no atiende, lanza el lanzador y espera hasta 10 s), solo con el servidor cuyo proceso es ese `BDSLauncher.exe` (los de otras versiones se llaman igual), y le manda `[open("ruta")]`; así se abre en el Delphi abierto. Sin lanzador, `bds.exe -pDelphi "{archivo}"`, que arranca otro Delphi. `AbreDelphi` da la etiqueta «Abrir en Delphi». La usan el botón de los resultados, el del visor (`TControladorVisor.Acciones`) y `/archivo/editar`.
- **Extensión de Delphi** (`ide\`, paquete `MiGuguelIDE`): `Registro` (menú, ventana acoplable y editor, con la Open Tools API), `Marco` (lo que se ve), `Cliente` (un hilo para la red), `Datos` (lee y valida las respuestas), `Plantillas` (los trozos de código que se insertan) y `Ajustes` (`%APPDATA%\MiGuguel\ide.ini` y `revisado.ini`). El hilo no usa `TThread.Queue`: un temporizador recoge los resultados, y así el paquete se puede descargar en cualquier momento. Cada segundo hace `POST /ide/recoger`, que es también la señal de vida; `POST /archivo/editar` deja el pedido en `TColaIde` y espera hasta 2,5 s: si nadie lo recoge, lo retira y abre como antes. `GET /ide/unidad?ruta=` da la ficha ya traducida y `GET /ide/ver?ruta=` redirige al visor. Las demás vistas (`/ide/usos`, `/ide/buscar`, `/ide/cambios`, `/ide/hoy`) salen de `MiGuguel.Busqueda.VistasIde` con el mismo formato, el de `TArmadorFicha`, y la ventana las pinta igual. `/ide/toque` se pregunta cada 5 s y da el último cambio de un agente: `TVistasIde.Redactar` prefiere la edición que vio el hook y, si no la hay, el encargo terminado; su `clave` permite no repetir lo ya visto. El choque con cambios sin guardar no pasa por el servidor: `RevisarConflictos` recuerda la fecha en el disco de cada archivo abierto mientras no tiene cambios. Los usos se piden con `TBuscador.PrimerosUsos`, de una sola consulta: por páginas, `Create` tardaba de 1 a 6 s en cada una. No se abren `.dpr` ni `.dpk` porque cambiarían el proyecto abierto. Lo que se pide de una línea o del proyecto está en `MiGuguel.Busqueda.EditorIde` y `MiGuguel.Web.Controladores.IdeEditor`. Lo que se puede apagar es `TFuncionIde`; una función nueva va ahí, con su clave, nombre y explicación en `Ajustes` y su caso en `PedirFuncion`. Una respuesta con `seguir` no ha terminado: la extensión vuelve a preguntar en esa dirección, y así las pruebas y el modelo no ocupan una petición. Las marcas del margen (`TPintorMiGuguel`) son de lo guardado en el disco y solo se pintan si el texto de la línea coincide; `FMovidas` compensa las líneas añadidas sin guardar. `/ide/explicar` comprueba el modelo con `TDireccionLocal.EsDeCasa` y `EsDeNube` antes de leer la rutina. Pruebas: `MiGuguel.Tests.ExtensionIde`, `MiGuguel.Tests.EditorIde`, `tools\probar-extension-ide.ps1` y `tools\probar-editor-ide.ps1`; ninguna abre Delphi.
- **CSRF**: `TSeguridadWeb.OrigenPermitido` (`MiGuguel.Web.Seguridad`) se aplica en `TEnrutadorWeb.Procesar` a toda petición que no sea GET o HEAD: `Host` debe ser local y, si viene `Origin`, coincidir con `Host`. El MCP tiene además su propia comprobación.
- **Indexación**: `ignorados` y `cambios` se vacían al empezar cada indexación del trabajo y se rellenan desde `TMotorIndexador` (`RegistrarIgnorado`, `RegistrarCambio`). Los motivos son `demasiado_grande`, `binario` y `error`. Los eliminados se anotan en `EliminarNoVistos`.
- **Proyectos**: `TAnalizadorProyecto` (`MiGuguel.Parsers.Proyecto`) para `dpr`, `dpk`, `dproj` y `groupproj` devuelve `Miembros` (rutas relativas) y, de los `uses` de un `.dpr`/`.dpk`, `Dependencias`. El motor las guarda en `proyecto_miembros` con la ruta absoluta resuelta (`GuardarMiembros`, a partir de `FRutaActual`). La migración v8 vacía `referencias` para que se completen.
- **Informes**: `TInformes` (`MiGuguel.Busqueda.Informes`) tiene `SinUsos` (rutinas cuyo nombre aparece en `referencias` tantas veces como rutinas con ese nombre hay en `simbolos`, es decir, solo en sus declaraciones), `Ignorados`, `PasSinSimbolos`, `Cobertura`, `Cambios`, `Proyectos`, `Miembros` y `Huerfanas`. `MiGuguel.Web.Controladores.Informes` los muestra con la plantilla genérica `informe.html` (marcadores `<!--TITULO-->` y `<!--CONTENIDO-->`) y el menú `/herramientas`.

### Mejoras de la tercera tanda

- `estaticos\tema.js` crea el botón `#tema-boton` al cargar (script `defer`, todas las páginas lo tienen a través de
  `layout.html`). Estados: `auto` (sin `data-theme`), `claro` (`light`) y `oscuro` (`dark`). Clave de
  `localStorage`: `miguguel.tema`.
- El script en línea del `<head>` de `layout.html` lee esa clave y pone `data-theme` antes de pintar. Si cambias la
  clave o los valores, cámbialos en los dos sitios (`tema.js` y `layout.html`).
- Los colores siguen en las variables de `app.css`. Un CSS nuevo debe usar `var(--...)` y no colores fijos; si
  necesitas un color fijo, define su versión para oscuro en `:root[data-theme="dark"]` y en
  `@media (prefers-color-scheme: dark)` (con `:root:not([data-theme="light"])`), como hace `app.css`.
- Hoja de estilos que gana en la cascada: `tema.css` va después de `dependencias.css`, así que sus reglas pueden
  sobrescribir a las de páginas anteriores con la misma especificidad.

### Tanda de integración con IA y utilidades

- **Catálogo de prompts** (`MiGuguel.Semantica.Prompts`, `TCatalogoPrompts`): todos los prompts que se envían a un modelo tienen identificador y texto por defecto en el código (`resumen.unidad`, `ultraresumen.carpeta`, `entidades.documento`, `preguntas.sistema`, `auditor.revision`, `consulta.variables_globales`). Si existe `prompts\<identificador>.txt` junto al programa, ese texto manda, sin recompilar. Un archivo vacío no desactiva el prompt. `prompts_exportar` escribe los textos por defecto que falten. Los prompts se escriben en español y piden la respuesta «en {idioma}»: `Texto` cambia la marca por el idioma actual del hilo (`TIdioma.ParaModelo`) y `Plantilla` la deja, para editarla. Un prompt nuevo que pida un idioma usa la marca, no «en español» (lo comprueba `NingunPromptDelProgramaFijaElEspanol`).
- **Caché de estáticos** (MiGuguel.Web.CacheEstaticos, usada por TEnrutadorWeb.ServirEstatico): cada archivo de `estaticos\` se sirve con `ETag` (tamaño y fecha de modificación, entre comillas) y `Cache-Control: no-cache`. El navegador revalida en cada página con `If-None-Match` y, si el archivo no cambió, recibe un 304 vacío en lugar de descargarlo. `Coincide` admite varias etiquetas, el prefijo `W/` y `*`. Al probarlo con `curl` desde PowerShell 5.1, la cabecera hay que pasarla desde un archivo (`-H @cab.txt`), porque PowerShell elimina las comillas dobles del argumento.
- **Consultas por lotes** (`MiGuguel.Semantica.Consultas`, `TConsultasLote`): aplican un prompt a varios archivos en un hilo aparte. Cada consulta crea `consultas\<fecha-hora>-<nombre>\` con `prompt.txt`, `meta.txt`, `procedencia.txt`, `estado.txt` (se actualiza archivo a archivo) y un `.md` por archivo. `procedencia.txt` guarda el SHA-256 del prompt, el modelo y el hash, el tamaño y la ruta de cada archivo (o «ausente»), para saber si una respuesta sigue valiendo cuando cambian el prompt o el código (`TConsultasLote.Procedencia`). No toman ningún cerrojo. El texto de cada archivo se recorta a `MaxCaracteresArchivo`.
- **Troceo de entidades** (`TExtractorEntidades.Troceo`): peticiones de hasta `MaxTextoPeticion` = 4000 caracteres, cortadas en un salto de línea y con `SolapeTrozo` = 400 de solape; como mucho `MaxPeticionesPorArchivo` = 12 trozos. Motivo: con peticiones mayores el modelo local superaba el tiempo de espera de Ollama.
- **Cambio de modelo de chat en caliente**: `TProveedorOllamaChat.FijarModelo` (bajo `TMonitor`) y `TAplicacion.CambiarModeloChat` / `TAplicacion.ModeloChat`. Cada petición usa el modelo que tenía al empezar. La ruta `POST /ollama/modelo-chat` (`TControladorEstado.CambiarModeloChat`) solo acepta modelos que Ollama tenga descargados. No cambia MiGuguel.ini ni los embeddings: cambiar el modelo de embeddings obliga a regenerar los vectores.
- **Impacto de cambios sin indexar** (`MiGuguel.Busqueda.ImpactoCambios`, `TImpactoCambios.Calcular`): lee `.pas` del disco, extrae sus rutinas con el analizador y cruza cada una con el índice (`TAnalisisImpacto`, usos en tests con `referencias`). Una declaración y su implementación cuentan como una sola rutina (la que tiene cuerpo), con la firma en la clave para no fundir sobrecargas.
- **Utilidad de BOM** (`MiGuguel.Busqueda.Bom`, `TBomArchivos`): `Revisar` solo lee. `Corregir` copia cada original a `datos\copias-bom\<fecha-hora>\` antes de escribir, con nombre corto (`Calculo.<hash>.pas`; la ruta aplanada pasaba de 260 caracteres) y una línea en `originales.txt` con su ruta; un archivo que falla queda omitido con su motivo sin parar a los demás. Modo `mbUtf8Bom` añade el BOM; modo `mbAnsi` convierte a Windows-1252, y si el texto tiene caracteres que ANSI no tiene, se omite. Las rutas se validan dentro de la raíz del trabajo.
- **Carnet y glosario**: `TCarnet.Construir` usa un `TFDQuery` por consulta (reutilizar uno para consultas distintas dejó la lista de campos vacía y reventaba) y no falla si no hay unidades indexadas. `TGlosario.Terminos` excluye `vendor\` y no cuenta sus usos.
- **Conexión de lectura**: `TFabricaConexiones.BloquearLectura` usa una segunda conexión con `PRAGMA query_only`. Para que funcione hacen falta tres opciones de FireDAC que, por defecto, lo impedían: `SharedCache=False`, `LockingMode=Normal` y `JournalMode=WAL`. `TFabricaConexiones.ParaLeer` devuelve la de lectura para los repositorios que reciben la conexión como parámetro. Test de concurrencia en `MiGuguel.Tests.Busqueda` (`UnLectorNoEsperaNiFallaMientrasOtroEscribe`).
- **Indexado por lotes**: `TMotorIndexador` prepara cada archivo sin cerrojo (`PrepararArchivo`) y lo escribe en lotes (`AplicarLote`: `MaxArchivosLote`, `MaxBytesLote`, `MaxMsLote`) con una transacción por lote y una anidada por archivo. `EliminarNoVistos` borra en pasos de 50 filas; `TInstantaneas.Registrar` toma el cerrojo por pasos.
- **Nota de conexiones**: `PRAGMA synchronous = NORMAL` (seguro con WAL; ante un corte de luz se pierden las últimas confirmaciones, que la siguiente indexación rehace).

### Resaltado y orden de los resultados

- `ResaltarLineaConTerminos` (en `MiGuguel.Web.ResaltadoPascal.pas`) resalta una línea y marca los términos. Parte las
  coincidencias en los límites de los spans para que `<mark>` nunca cruce un `<span>`. No conoce el estado multilínea
  (comentarios y cadenas que empiezan en líneas anteriores).
- `LineasHtml` (en `MiGuguel.Web.Controladores.Buscar.pas`) usa el resaltador de Pascal solo si el parámetro `APascal`
  es verdadero; el resto de extensiones sigue usando `TBuscador.ResaltarHtml`.
- Estilos de la marca dentro de código: `estaticos\resaltado.css` (variable `--marca-codigo` y `--marca-codigo-borde`).

- `src\Busqueda\MiGuguel.Busqueda.Orden.pas`: `TOrdenResultados`, `TMetadatoOrden` (nombre, fecha de la base como texto, tamaño), `TMetadatosOrden` (diccionario por id), `OrdenDeTexto` (valores exactos; cualquier otro, relevancia), `TextoDeOrden`, `OrdenarIds`. Sin relevancia devuelve los ids tal como llegan. Los ids sin metadatos van al final, por id. Los empates se resuelven por id ascendente.
- `TBuscador.Contenido(..., AOrden)`: si el orden no es relevancia, `MetadatosDeArchivos` carga los metadatos del ranking completo (tramos de 500 ids) antes de paginar. Esto repite el coste de la limitación ya conocida («la búsqueda por contenido carga todos los ids antes de paginar»), ahora también con los metadatos.
- `TBuscador.Archivos(..., AOrden)` y `IdsPorNombre(..., AOrden, ...)`: la página se ordena en SQL. Para nombre, `LOWER(x.nombre), x.id`; para fecha, `x.fecha DESC, x.id`; para tamaño, `x.tamano DESC, x.id`. Las columnas van fijas; el valor del cliente solo elige entre ellas. Las carpetas siempre usan relevancia.
- Web: `OrdenDeTexto(ParametroConsulta(ARequest, 'orden'))` en `TControladorBuscar.Pagina`. Se pasa a los enlaces como `TextoDeOrden` (valor canónico, nunca el texto crudo). `UrlBusqueda` escribe `orden=` solo si no es vacío ni `relevancia`. `SelectorOrden` construye el formulario.
- Diferencia conocida: el nombre se compara con `LowerCase` en Pascal (Unicode) y con `LOWER` en SQL (solo ASCII). Solo se nota en nombres con letras no ASCII mayúsculas.
- Exportar Markdown (`/exportar`) no recibe `orden`: sigue saliendo en relevancia.

- `tests\MiGuguel.Tests.Orden.pas`: 8 tests puros (valores, ida y vuelta, nombre, fecha, tamaño, empates, relevancia, ids sin metadatos) y 3 con base de datos (orden de `Contenido` y `Archivos` con tres archivos; paginación con 503 archivos, que cruza el tramo de 500).

### Filtros de fecha y tamaño

- `MiGuguel.Busqueda.FiltrosExtra` (sin dependencias de base de datos): `InterpretarFecha(valor, ANow, AInicio, AFin)` devuelve
  el periodo `[AInicio, AFin)`; `InterpretarTamano(valor, ARango)` devuelve `Minimo` (0 = sin límite) y `MaximoExclusivo`
  (0 = sin límite). `FechaComoTexto` usa el mismo formato que `TMotorIndexador.FormatearFecha`: si cambia uno, cambia el otro,
  porque la comparación es de texto.
- `TConsulta` tiene `FechaDesde` (inclusive), `FechaHastaExclusiva`, `TamanoMinimo`, `TamanoMaximoExclusivo` y `Avisos`.
  `TieneFiltroArchivo` indica que hay filtros de fecha o tamaño; `SoloNombre` los cuenta como filtros de nombre.
- `TParserConsulta.AnalizarEn(texto, ANow)` fija la fecha de referencia (para tests); `Analizar` usa `Now`.
- `TBuscador` (`AgregarFiltros`) añade `a.fecha_modificacion >= ?`, `a.fecha_modificacion < ?` y `a.tamano >= n` / `a.tamano < n`
  (los enteros van literales). Como está después del bloque de carpetas, no se aplica a `Carpetas`.
- El controlador de búsqueda elige Archivos si hay filtros de archivo y no hay `archivo:`. Muestra `Avisos` como
  `<p class="aviso-filtro">` escapado con `TBuscador.EscaparHtml`.
- No hay decimales en `tam:` (`tam:1.5m` no es válido). Las fechas relativas anteriores a 1900 se rechazan.
- El rango de fechas se compara como texto con el formato de `fecha_modificacion`; `hasta:` usa el inicio del día siguiente como límite exclusivo.
- Los usos (`Usos`) aplican el filtro por la misma función `AgregarFiltros`, pero no hay test de usos con fecha o tamaño.

### Explorar carpetas

- `MiGuguel.Busqueda.Arbol` (`TArbolExplorar`): `Raices`, `Carpeta`, `Hijas`, `Archivos`, `TotalRecursivo`. Cada
  consulta toma el lock de la conexión y usa su propio `TFDQuery`.
- Totales por subárbol: `CondicionSubarbol` compara `ruta_minusculas` con un rango, no con LIKE. No se filtra por
  `trabajo_id` a propósito: `ruta_minusculas` es único en toda la tabla, y con ese filtro el planificador usaba el
  índice de `trabajo_id` (166 ms en vez de 2 ms para 25 hijas con 50.000 archivos).
- Dependencia: `carpetas.num_archivos` se actualiza al final de cada indexación (`ActualizarContadores`). Durante
  una indexación en curso, los totales pueden estar desfasados.
- Rendimiento medido con datos sintéticos (50.000 archivos, 5.526 carpetas, ejecución de test temporal, ya
  retirado): `Raices` 3 ms, `TotalRecursivo(raíz)` 2 ms, `Hijas(raíz)` 2 ms, `FragmentoHijos(raíz)` 7 ms.
  Con LIKE, `Hijas(raíz)` tardaba 719 ms.
- Controlador: `TControladorExplorar` (`Pagina`, `Hijos`, y `FragmentoHijos` para los tests). La plantilla lleva
  `<!--EXPLORAR-->` como marcador, igual que `estado.html`.
- Rutas nuevas en `MiGuguel.Web.Enrutador.pas`: `rwExplorar` (`/explorar`) y `rwExplorarHijos` (`/explorar/hijos`).

### Análisis del código

- Unit `MiGuguel.Busqueda.Analisis`: `TAnalisisCodigo` con un método de clase por bloque. Cada consulta usa un `TFDQuery` propio dentro de `Bloquear`/`Desbloquear`.
- El ámbito se aplica en una CTE `f` con cinco parámetros `?` (hay raíz, raíz, hay carpeta, longitud del prefijo, prefijo). La carpeta se compara con `ruta_minusculas` por prefijo `substr`, sin `LIKE`.
- Las líneas no vacías salen de una CTE `lc` que agrupa `lineas_fts` por `rowid / 4194304` (mismo cálculo que el indexador). Esa CTE se recalcula en cada consulta que la usa.
- Las clases cuentan métodos distintos (`COUNT(DISTINCT nombre_minusculas)`) y solo padres que son `clase` del mismo archivo.
- Limitación conocida: una rutina declarada en `interface` y luego implementada genera dos símbolos (declaración y cuerpo). Por eso «Rutinas» y el histograma la cuentan dos veces. Para corregirlo haría falta distinguir ambos en el esquema, lo que no se ha hecho aquí.
- Al añadir una métrica nueva, respeta el orden de parámetros de `ValoresAmbito` y `CteAmbito`.

### Pendientes (`/pendientes`)

- Unit `MiGuguel.Busqueda.Pendientes`: `ExtraerPendientes` y `ExtraerPendiente` son funciones puras. Recorren la línea
  como el lexer: las cadenas `'...'` (con `''`) no abren comentario; `//`, `{ }` y `(* *)` sí. Una línea que empieza
  por `*` cuenta entera como comentario. Las marcas son palabras completas (`IndiceMarca`, `MarcaValida`).
  Limitación: un comentario `{ }` de varias líneas solo se detecta en la línea que tiene la llave de apertura o en las
  que empiezan por `*`; las líneas intermedias sin `*` no se detectan.
- `TBuscadorPendientes.Consultar` lee FTS con un `TFDQuery` (lock tomado), filtra y ordena en Pascal, pagina y rellena la
  rutina con una consulta a `simbolos` solo para los 50 de la página. `Raices` lista los trabajos para el filtro.
- Controlador `TControladorPendientes` (`MiGuguel.Web.Controladores.Pendientes`), plantilla `plantillas\pendientes.html`
  (marcador `<!--PENDIENTES-->`), estilos `estaticos\pendientes.css`. Ruta `rwPendientes` en el enrutador (tres sitios).
- El ámbito de raíz y carpeta replica la lógica de `CondDentro` de `TBuscador`, en la unit nueva (no se tocó el buscador).
- Tests: `tests\MiGuguel.Tests.Pendientes.pas` (función pura y base de datos: agrupación, recuentos, minúsculas, raíz,
  carpeta, paginación, código y cadenas que no salen, aviso de límite).

### Exportar e importar trabajos en JSON

- Rutas (`MiGuguel.Web.Enrutador.pas`): `GET /trabajos/exportar` y `POST /trabajos/importar`, en `TRutaWeb`,
  `DefinicionesRutas` y `Despachar`. Acciones en `TControladorTrabajos.Exportar` e `Importar`.
- `MiGuguel.Datos.TrabajosJson.pas`:
  - `TrabajosAJson`: escribe el JSON de configuración con `System.JSON`.
  - `JsonATrabajos(AJson, out AErrores)`: lee el documento. Un error del documento (JSON roto, formato o versión
    distintos, lista ausente) va en `AErrores` y el resultado queda vacío. Un error de un elemento va en
    `TTrabajoImportado.Error`, y los demás elementos se devuelven igualmente.
  - `ImportarTrabajosJson(AConexion, AJson)`: devuelve un `TInformeImportacion` con `Importados` y `Omitidos`. Usa
    `TRepositorioTrabajos.Listar` para los nombres (comparación en minúsculas) y `TRepositorioTrabajos.Crear`, que
    valida carpeta y solapamiento y lanza `ETrabajoInvalido` (su mensaje es el motivo). Cualquier otra excepción
    también omite solo ese trabajo.
- Límites: el cuerpo de la importación no puede pasar de 1 MB (`MaximoCuerpoImportacion`, medido en caracteres del
  cuerpo recibido). El tamaño va en MB, entre `MinimoTamanoMB` y `MaximoTamanoMB`.
- Las rutas importadas deben ser absolutas (unidad o UNC). Las extensiones y exclusiones no admiten comas, porque
  `TListas` las guarda separadas por comas.
- Pruebas: `tests\MiGuguel.Tests.TrabajosJson.pas` (ida y vuelta, JSON roto, campos que faltan, tipos erróneos,
  tamaño fuera de rango, rutas relativas, comas, caracteres especiales, nombre duplicado, carpeta inexistente,
  solapamiento, importación parcial, JSON roto sin efectos, sin indexado).
- La plantilla usa `hx-post` sobre un formulario con `datos` (urlencoded, sin multipart). El informe lleva un
  `hx-get` a `/trabajos/lista` para refrescar la lista cuando hay trabajos importados.
- Si se cambia el formato, sube `VersionTrabajosJson` y decide cómo leer las versiones anteriores.

### API JSON (`/api`)

- `MiGuguel.Web.Api` (`TApiJson`): solo construye texto JSON a partir de records. No depende de la base de datos
  ni de WebBroker. Los tests (`MiGuguel.Tests.Api`) la cubren sin servidor.
- `MiGuguel.Web.Controladores.Api` (`TControladorApi`): validación de parámetros (400), comprobación de origen (403),
  consulta del índice (500 con mensaje si falla) y respuesta. El símbolo de archivo se lee en
  `SimbolosDeArchivo`, con `Bloquear`/`Desbloquear` y un `TFDQuery` propio.
- Enrutamiento: las rutas `/api` y `/api/...` son exactas (`TPatronRuta`). Un `/api...` no reconocido responde JSON
  desde `TEnrutadorWeb.Procesar`.

Convenciones:

- Cabecera de error: `TApiJson.Error` → `{"error": ...}`. Todo error de la API usa esta forma; no añadir HTML.
- Números Int64 (tamaños) se escriben con `IntToStr`; los `Single` (similitud), con `FormatFloat('0.######')` y
  `TFormatSettings.Invariant` para que el separador decimal sea siempre el punto.
- Una ruta nueva de la API se añade en los tres sitios del enrutador, un método `TApiJson` y un método
  `TControladorApi`. Los parámetros del índice (`TApiJson.Indice`) se mantienen a mano.
- No se añade CORS. Si un día hiciera falta un cliente web de otro origen, habría que decidirlo aparte.

Rutas:

| Método | Ruta | Respuesta | Errores |
|---|---|---|---|
| GET | `/api` | `{nota, endpoints[]}` | 403 |
| GET | `/api/trabajos` | `{trabajos[{id, nombre, ruta_raiz, estado, archivos_totales, vigilar}]}` | 403, 500 |
| GET | `/api/buscar` | `{modo, q, total, pagina, por_pagina, resultados[]}` (la forma de `resultados` depende de `modo`) | 400, 403, 404 (semántica desactivada), 500 |
| GET | `/api/usos` | `{nombre, total, pagina, por_pagina, resultados[]}` | 400, 403, 500 |
| GET | `/api/dependencias` | `{unidad, usa[], usada_por[], circulares[]}` | 400, 403, 404, 500 |
| GET | `/dependencias/exportar?formato=graphml\|dot&raiz=` | Descarga del grafo de dependencias (`TExportacionGrafo`, sobre `TGrafoUnidades.Cargar`) | 400 (formato no válido), 500 |
| GET | `/entidades?q=` | Página de entidades extraídas de los documentos (`TEntidades`, plantilla `entidades.html`). Sin `EntidadesActivas`, explica cómo activarla | 500 |
| GET | `/api/archivo` | `{id, ruta, nombre, extension, tamano, fecha_modificacion, raiz, resumen, simbolos[]}` | 400, 403, 404, 500 |

### Sugerencias de símbolos (`GET /sugerir/simbolos`)

- Unidad de datos: `MiGuguel.Busqueda.Sugerir` (`TSugerirSimbolos.Sugerir`, `LimiteSuperior`). Controlador:
  `MiGuguel.Web.Controladores.Sugerir` (`TControladorSugerir.Simbolos`). Ruta `rwSugerirSimbolos` en los tres sitios
  del enrutador.
- Consulta: subconsulta `DISTINCT` sobre el rango de `simbolos.nombre_minusculas`, `ORDER BY` alfabético y `LIMIT 500`;
  la consulta exterior cuenta los usos en `referencias` solo para esos 500 candidatos y ordena por usos. Así el coste no
  depende del número de símbolos del prefijo. Medido con 100.000 símbolos en una sola unidad: 2,7 ms en el peor prefijo
  (el que coincide con todos). Ver «Limitaciones».
- Cliente: `estaticos\autocompletar.js` (IIFE sin dependencias; el DOM se crea con `createElement` y `textContent`). Lee
  el campo `input[name=q]` de `#buscador`, el campo oculto `modo` (solo `contenido`, `archivos`, `carpetas`, `usos`) y
  el `select` `raiz`. Para buscar al aceptar, llama a `htmx.trigger(campo, 'keyup')`: el formulario tiene
  `keyup changed delay:300ms`, así que la búsqueda se hace una sola vez.
- Si cambias los modos del formulario de búsqueda, cambia también `MODOS` en `autocompletar.js`.

Limitaciones conocidas:

- Usos aproximados en prefijos con muchos nombres: solo se cuentan los 500 primeros nombres en orden alfabético del
  rango. Un nombre muy usado que quede más allá de esos 500 no sale aunque tenga más usos que los sugeridos.
- Los nombres con mayúsculas no ASCII (por ejemplo `Ñandu`) se guardan en `nombre_minusculas` con `LowerCase`, que no
  pliega las mayúsculas no ASCII. Un prefijo escrito en minúscula acentuada (`ñan`) no encuentra esa clave. Es el mismo
  comportamiento que el indexador; arreglarlo exige cambiar la clave y reindexar, así que no se ha tocado.
- Los usos cuentan todo el índice, también los de otros trabajos, aunque se filtre por raíz (así es más barato).

**Pruebas.** `tests\MiGuguel.Tests.Sugerir.pas`: límite superior (con `_`, `%`, acentos, U+FFFF), y con base de datos:
sugerencia de un archivo indexado, sin repetidos, máximo 10, prefijo corto vacío, filtro por raíz, caracteres LIKE como
literales, acentos y mayúsculas, orden por usos y alfabético.

### Analizadores de otros lenguajes

Los de Python, JavaScript/TypeScript, C# y ActionScript son analizadores heurísticos por líneas, no parsers completos.
Se apoyan en `MiGuguel.Parsers.Lexico`:

- `TLexicoCodigo.Limpiar(ALineas, AOpciones)` devuelve las líneas con comentarios y cadenas sustituidos por espacios.
  `TOpcionesLexicas` describe la sintaxis de cada lenguaje (comentario de línea, bloques, plantillas, triples comillas,
  `@""` de C#, regex de JavaScript). Conserva la longitud de cada línea, así que las columnas no cambian.
- `TEscanerLlaves` lleva las llaves y los paréntesis. `Declarar` deja un símbolo pendiente: se cierra con la primera llave
  fuera de paréntesis (su cuerpo) o con un `;` (declaración sin cuerpo). `DeclararSinCuerpo` fija el rango a una línea.
  `AmbitoClase` dice si la línea está directamente dentro del cuerpo de una clase, registro o interfaz.
- `TLexicoCodigo.Fragmentos` construye los fragmentos. `TLexicoCodigo.AgregarReferencias` añade las referencias.

Python usa la sangría en lugar de llaves: `TAnalizadorPython` mantiene una pila de bloques con su sangría. Las líneas
dentro de paréntesis abiertos no cuentan para la sangría; si una línea empieza con `def`, `class` o `@`, se descarta un
paréntesis mal cerrado para no perder el resto del archivo.

**Módulos y dependencias de Python.** Las dependencias se resuelven igual que en Pascal: una fila de `dependencias`
apunta a un archivo cuando hay un símbolo `unit` con ese nombre. En Python el nombre del módulo sale del archivo, y el
analizador solo ve el texto, así que `TAnalizadorPython` implementa también `IAnalizadorConModulo`
(`MiGuguel.Parsers.Interfaz`): el motor (`TMotorIndexador.AnalizarTexto`) le pasa la ruta y el analizador añade el
símbolo `unit` (al final de la lista, porque los fragmentos apuntan a los símbolos por índice).

El nombre del módulo lleva su paquete: `ModuloDeRuta` sube mientras la carpeta tenga `__init__.py` (`pk.nucleo.config`).
`Analizar` solo ve el texto y deja cada `import` como está escrito (`a.b`, `.hermano`, `..nucleo.x`; un `?` delante marca
un candidato: en `from x import y`, `y` puede ser un submódulo o un nombre dentro de `x`). `CompletarModulo` los resuelve
contra el disco: los relativos desde la carpeta del archivo, subiendo un nivel por punto; los absolutos buscando
`a/b/c.py` o `a/b/c/__init__.py` en la carpeta del archivo y en las `MaxNivelesBusqueda` de arriba, porque la raíz de
importación (la del proyecto, `src`...) no se conoce. Lo que no existe en disco es externo y se queda con su primer
componente (`os`); un candidato que no es archivo se descarta. Sección de la dependencia: `import`.

La firma del símbolo (`módulo Python v2 pk.nucleo.config`) es la marca de los módulos con su nombre completo: un `.py` ya indexado sin
ella no toma el atajo de «sin cambios» en `PrepararArchivo` y se reanaliza entero una vez. Otro lenguaje que nombre sus
módulos por el archivo solo tiene que implementar `IAnalizadorConModulo`.

**ActionScript 3.** `TAnalizadorActionScript` limpia con `TLexicoCodigo.Limpiar` y después `QuitarCondicionales` borra los
`COMPILE::JS` con sus dos llaves, para que su contenido quede en el ámbito de la clase. El nombre del módulo es el paquete y el
nombre del archivo (`módulo ActionScript v1 com.juego.Nave`, la marca de reanálisis; está en `CondicionMarcaModulo`).
`CompletarModulo` lee el paquete de las líneas y busca en el disco las clases (`.as` y `.mxml`) del mismo paquete (sección
`paquete`) y las de un `import a.b.*`, y se queda con las que el código nombra con sus mayúsculas.

**MXML.** `TAnalizadorMxml` recorre el XML de una pasada (sin exigir que esté bien formado) y deja una copia del texto en la que
solo queda el código, en su sitio: el de los `fx:Script`, los nombres de los componentes, los manejadores y los enlaces. Esa copia,
con una línea 0 delante (`public class X extends <etiqueta raíz> {` y un `var` por cada `id`), la analiza `TAnalizadorActionScript`;
después se resta la línea 0. El paquete no está escrito en el archivo: `BuscarPaquete` lo saca de la carpeta, comparando la ruta con el
`package` de un `.as` de la misma carpeta o de las de encima, y si no hay, desde `src\main\royale`, `src\main\flex` o `src`. La
marca de reanálisis es `módulo MXML v1 `. La sección de las dependencias por etiqueta es `etiqueta`.

Para añadir otro lenguaje con llaves: limpiar con `TLexicoCodigo.Limpiar`, declarar símbolos con `TEscanerLlaves`, y
registrar la clase en `CrearRegistroPorDefecto`. La unit de tests `MiGuguel.Tests.Lenguajes.pas` muestra el patrón.

Limitaciones conocidas (no son errores, son el alcance heurístico):

- Python: el texto de las f-strings no produce referencias. Las constantes con anotación (`X: int = 1`) no son símbolos.
  Solo `-> None` en la firma indica procedimiento. La firma de un `def` multilínea es solo su primera línea. Las funciones
  anidadas tienen `padre` vacío. La resolución de imports mira el disco al analizar: si el archivo ya no está donde
  estaba, o se importa desde una raíz a más de `MaxNivelesBusqueda` carpetas, el import queda como externo. Un script
  suelto sin `__init__.py` lleva su carpeta relativa a la raíz (`scripts.alta`), así que dos con el mismo nombre en carpetas distintas ya no se confunden; en la raíz del trabajo se queda con su nombre. `importlib`,
  `__import__` y los imports dinámicos no se ven. Las carpetas sin `__init__.py` (paquetes de espacio de nombres) no
  suman su nombre al del módulo.
- JavaScript/TypeScript: el literal regex se detecta por el carácter anterior y solo en una línea; el texto JSX puede
  confundirse con regex. El contenido de las plantillas `${...}` no produce referencias. Los métodos de objetos literales
  no son símbolos. Los miembros de interfaz solo cuentan si son métodos (con paréntesis). Un `const`, `let` o `var` sin
  punto y coma seguido de un bloque puede asociar ese bloque al símbolo equivocado. Las funciones flecha con parámetros
  que ocupan varias líneas no se detectan.
- C#: los `#if`/`#else` se tratan como código, así que llaves de ramas distintas pueden desequilibrar un bloque. Las
  funciones locales, los eventos y los delegados no son símbolos. Dentro de `$"..."` las comillas anidadas en una
  interpolación pueden cerrar la cadena antes de tiempo. El nombre de un operador sobrecargado es el tipo que devuelve.
- ActionScript: los literales XML (E4X) se leen como código, así que un apóstrofo suelto en su texto puede tapar el resto de la
  línea, y una llave sin pareja, desequilibrar la clase. Las funciones dentro de otras y las `var` no son símbolos. Los
  archivos sin `package` no reciben dependencias de su carpeta. No se resuelve lo que solo está en el SDK.
- MXML: un rótulo con forma de llamada («Total (euros)») cuenta como uso de ese nombre. Una expresión con comillas o paréntesis sin
  pareja no se lee. Las funciones de un `fx:Component` salen como de la clase del archivo.

### Registro y consultas lentas

- `TRegistro` (`MiGuguel.Nucleo.Registro`): `Inicializar(ARuta, ATamanoMax)` se llama en `MiGuguel.dpr` tras
  `TAplicacion.Inicializar`. Sin llamada, el registro está desactivado y las llamadas no hacen nada.
  Escribe con una sección crítica y no lanza excepciones. No registrar datos sensibles: en las consultas solo se
  guarda el texto de búsqueda truncado a 200 caracteres.
- `TMetricasBusqueda.Registrar(modo, consulta, ms, umbral, resultados)` devuelve True si la búsqueda fue lenta. El
  resultado `-1` significa «no medido»: la búsqueda híbrida lo usa, porque fusiona sus listas en otra función y no
  devuelve el total.
- La lista de lentas es circular de 10 posiciones; `UltimasLentas` devuelve la más reciente primero.
- Rotación: solo se hace al escribir, comparando el tamaño actual con el máximo; si la rotación falla, se sigue en el
  mismo archivo.
- Para forzar avisos en pruebas manuales, `ConsultaLentaMs` no admite valores menores de 50.

### Copias de seguridad de la base entera

`MiGuguel.Datos.Copias` y `MiGuguel.Web.Controladores.Copias`. La copia diaria es otra cosa: ver la sección 15.

- `TGestorCopias.Crear(RutaBD)`: comprueba espacio (`EspacioSuficiente`, margen del 20 %), elige nombre
  (`NombreDisponible`, con sufijo `-N` si ya existe), ejecuta `VACUUM INTO ?` dentro de `Bloquear`/`Desbloquear` y
  después llama a `Comprobar`. `Comprobar` abre la copia con `TFabricaConexiones.CrearConexion` (conexión propia y
  temporal, la libera el llamador) y pide `PRAGMA integrity_check`. Si la comprobación falla, borra la copia y lanza
  `ECopiaError`. Sin espacio lanza `ECopiaEspacio`.
- Carpeta: `TGestorCopias.CarpetaCopias(RutaBD)` = `copias\` junto a la base.
- Validación: `NombreCopiaValido` es una función pura (sin regex: prefijo `miguguel-`, 8 dígitos, `-`, 6 dígitos,
  sufijo opcional `-` + 1 a 4 dígitos, `.db`). El nombre que llega del cliente solo se usa si `RutaDeCopia` lo encuentra
  en `Listar`. `Eliminar` pasa por la misma búsqueda.
- Web: los nombres se leen sin `Trim` (un espacio sobrante es un nombre no válido). Las acciones que modifican
  responden 303 a `/copias?aviso=<código>`; los textos de aviso son fijos (nunca se muestra texto del cliente). La
  descarga devuelve un `TFileStream` en `ContentStream` con `FreeContentStream = True` (lo libera el enrutador).
- Tests: `tests\MiGuguel.Tests.Copias.pas` (13 tests: nombres válidos y maliciosos, espacio, sufijos, listado,
  creación con datos, dos copias seguidas, comprobación, borrado y resolución de nombres).
- Limitación conocida: la comprobación de espacio no se puede probar en CI sin llenar un disco; `EspacioSuficiente` sí
  está cubierta por tests unitarios. El `-journal`/`-wal` de una copia se borra junto con ella al eliminarla.

### Servidor MCP

- `MiGuguel.Web.Mcp` (`TServidorMcp.Procesar`) implementa JSON-RPC 2.0 sobre HTTP (transporte «Streamable HTTP» sin SSE): `initialize`, `ping`, `tools/list` (paginado de 50 en 50 con `nextCursor`, `McpTamanoPagina`), `tools/call`, `resources/list` y `resources/read` (dos documentos fijos), `prompts/list` y `prompts/get`. Las notificaciones devuelven 202 sin cuerpo; un JSON roto, -32700; un método desconocido, -32601. Un fallo dentro de una herramienta es un resultado con `isError`, no un error del protocolo.
- `MiGuguel.Web.Controladores.Mcp` expone `POST /mcp` (y responde 405 a `GET /mcp`). Rechaza con 403 cualquier petición cuyo `Host` u `Origin` no sea `localhost`, `127.0.0.1` o `[::1]` (defensa contra DNS rebinding y páginas web), y cuerpos de más de 1 MB.
- De fábrica, `tools/list` anuncia solo las esenciales (`McpHerramientas`); el resto se alcanza con `catalogo`, `ayuda_herramienta` y `usar`. `/mcp?herramientas=lectura` anuncia y acepta solo las que no escriben.
- Cada llamada deja una fila en `mcp_auditoria`, con los secretos quitados. Pasado `McpTiempoMaximoSeg`, la herramienta sigue en segundo plano y su resultado se pide con `resultado_pendiente`.
- La lista de herramientas, generada, está en `docs\HERRAMIENTAS_MCP.md`. Para añadir una, ver la sección 11.

### Atajos de teclado y búsquedas guardadas

- `estaticos\atajos.js` es un IIFE sin dependencias. Escucha `keydown` en `document` y `htmx:afterSwap` para reiniciar
  la selección. No guarda referencias a nodos de resultados: en cada pulsación consulta
  `article.resultado.resultado-activo` y `article.resultado`.
- La ruta a copiar es el `textContent` de `.migas` del resultado. Las migas separan con `\`, así que la ruta sale
  ya con barras invertidas; si cambia la generación de migas en `MiGuguel.Web.Controladores.Buscar.pas`
  (`Migas`), hay que revisar `c`.
- `o` pulsa el botón de la tarjeta cuyo texto contiene «Abrir en el Explorador» (petición `hx-post` normal). Si se
  cambia ese texto, cambia también `TEXTO_BOTON_ABRIR` en el script.
- El diálogo de ayuda se crea en `iniciar()` y se oculta con el atributo `hidden`.
- El copiado usa `navigator.clipboard.writeText` y, si falla, `document.execCommand('copy')` sobre un `textarea`
  temporal.

- Clave de `localStorage`: `miguguel.busquedas.v1`. Forma: `{ "recientes": [{q, modo, raiz, carpeta, t}], "guardadas": [{nombre, q, modo, raiz, carpeta, t}] }`. Al leer se valida cada campo; lo que no cumple se descarta.
- El registro de recientes se hace desde el JS: en `htmx:pushedIntoHistory` (temporizador de 2 s), en `submit` de formularios `/buscar` y en el clic sobre `.pestanas a`.
- El aviso de campo vacío (`#resultados p.vacio` que empieza por «Escribe algo para buscar») se sustituye por el panel tras cada `htmx:afterSettle`. Si cambias ese texto en `MiGuguel.Web.Controladores.Buscar.pas`, cambia también `TEXTO_HINT_VACIO` en `busquedas.js`.
- El fragmento htmx de `#resultados` anida otro `<div id="resultados">`. Por eso el JS no fija el nivel del selector.

### Página de estado (`/estado`)

- Controlador: `TControladorEstado.Pagina` (`src\Web\MiGuguel.Web.Controladores.Estado.pas`). Plantilla `plantillas\estado.html` con el marcador `<!--ESTADO-->`, que se sustituye en Pascal. Estilos en `estaticos\estado.css`, enlazados desde `plantillas\layout.html`.
- Ruta: `rwEstado` en `TRutaWeb`, `Definir('GET', '/estado', rwEstado)` en `DefinicionesRutas` y un caso en `Despachar`.
- Lectura de la base: todo va dentro de `TFabricaConexiones.Bloquear` / `Desbloquear`, con un `TFDQuery` por consulta. La petición a Ollama se hace fuera del lock y solo con `SemanticaActiva=1`. Ollama se consulta con `GET {OllamaUrl}/api/tags`, con 2 segundos de espera.
- `TFormato` (`src\Nucleo\MiGuguel.Nucleo.Formato.pas`): tamaños con coma decimal (`1,5 KB`) y comparación de nombres de modelo (un nombre sin etiqueta equivale a `:latest`).
- Limitación: la bandeja se muestra según la configuración (`Bandeja`), no según si el icono se creó de verdad, porque `TBandeja.Activa` no se guarda en ningún sitio accesible desde la web.

### Exportación a Markdown

- `MiGuguel.Busqueda.Exportacion` (`src\Busqueda\`) es una unit pura: recibe `TArchivoEncontrado`,
  `TCarpetaEncontrada` o `TResultadoSemantico` y devuelve el texto. No toca la base de datos ni la web.
  Límite: `MaximoResultadosExportacion` (200). Los parámetros opcionales `ATotal` indican el total real de la
  búsqueda, para la nota de recorte.
- Escapado: el texto de los archivos va en código en línea con un delimitador de comillas invertidas más largo que
  la secuencia más larga del texto (`CodigoEnLinea`), o en un bloque con valla de al menos tres (`BloqueCodigo`).
  El resto del texto escapa los caracteres de Markdown con barra invertida (`EscaparMarkdown`). Los saltos de
  línea en una frase pasan a espacio. No se genera HTML.
- `TControladorExportar.Exportar` (`MiGuguel.Web.Controladores.Exportar.pas`) reúne las páginas de
  `TBuscador.Contenido`, `Archivos` o `Carpetas` hasta 200 resultados, o pide 200 fragmentos a
  `TBuscadorSemantico.Buscar`. Usa `TParserConsulta` y `AplicarAmbito` como `/buscar`.
- Ruta `GET /exportar` en los tres sitios del enrutador (`TRutaWeb.rwExportar`, `DefinicionesRutas` y `Despachar`).
  Para la pestaña de la página de resultados, `UrlConRuta` construye las URL de `/buscar` y de `/exportar` con los
  mismos parámetros; `EnlaceExportar` pinta el enlace.
- Modos que se exportan: `contenido`, `archivos`, `carpetas` y `semantica`. El archivo se llama `busqueda.md`.

### Sugerencias cuando no hay resultados

`MiGuguel.Busqueda.Sugerencias.pas` contiene funciones puras: `DistanciaLevenshtein` (sin distinguir mayúsculas; una transposición cuesta 2) y `MejoresSugerencias`, que filtra y ordena candidatos por distancia y después alfabéticamente, sin repetidos.

`TBuscador.CandidatosSugerencia(ATermino)` reúne los candidatos desde la base: nombres de `simbolos` por rango sobre `nombre_minusculas` (usa `ix_simbolos_nombre`) y nombres de `archivos` por LIKE. Ambas consultas van limitadas a 500 filas y se hacen con el lock de la conexión. Si el término tiene menos de dos letras, usa las que haya.

`TControladorBuscar.Pagina` llama a `SugerenciaHtml` cuando el modo es contenido o archivos, el total es 0 y hay término libre. Usa el primer término libre. `SustituirTermino` cambia la primera aparición de palabra completa que no esté precedida de `-`, así que los filtros y operadores de la consulta original se conservan. Todo el HTML pasa por `EnlaceBuscarAqui` y `TBuscador.EscaparHtml`.

Limitación: `archivos` no tiene índice por `nombre`. La consulta de archivos recorre la tabla hasta reunir 500 coincidencias. Con cientos de miles de archivos, si hace falta más velocidad habría que añadir una columna `nombre_minusculas` con índice, lo que es un cambio de esquema (nueva versión en `MiGuguel.Datos.Esquema.pas`).

### Visor de archivos (`/archivo/ver`)

- **Ruta:** `GET /archivo/ver?id=N&linea=L`, registrada en los tres sitios de `MiGuguel.Web.Enrutador.pas`
  (`TRutaWeb`, `DefinicionesRutas`, `Despachar`). La ruta del archivo se lee de la base con `TBuscador.RutaArchivo`;
  nunca se acepta una ruta del cliente. Un id que no existe, o un archivo que ya no está en disco, da 404 con una
  página amable.
- **Límites:** más de 1 MB o bytes NUL se rechazan con un mensaje dentro de la página (código 200). El texto se
  decodifica con `TDetectorCodificacion` (`MiGuguel.Indexador.Codificacion.pas`).
- **Resaltado:** `MiGuguel.Web.ResaltadoPascal.pas` es una unit pura. `ResaltarPascalHtml` devuelve el texto
  completo con spans `pas-kw`, `pas-cm`, `pas-st`, `pas-nm` y `pas-dr`, todo escapado. `LineasPascalHtml` devuelve
  las filas `<div class="linea" id="L<n>">` y marca `linea-activa` la línea pedida. Como no usa el lexer para
  posiciones, recorre el texto por su cuenta y sin perder caracteres: un tramo que cruza líneas (un comentario
  `{ }` de varias líneas, por ejemplo) se cierra al final de cada línea y se vuelve a abrir en la siguiente, así
  que cada fila es HTML equilibrado. Los saltos de línea (CRLF o LF) se conservan tal cual.
- **Estilos y plantilla:** `estaticos\visor.css` (enlazado en `layout.html`) define los colores `--pas-*` para claro,
  oscuro por `prefers-color-scheme` y `data-theme="dark"`. `plantillas\visor.html` sigue el patrón de `manual.html`.
- **Tests:** `tests\MiGuguel.Tests.Visor.pas` comprueba que el texto se conserva al quitar etiquetas y desescapar,
  que cada línea está equilibrada, que un comentario de varias líneas se resalta en todas sus líneas, y las clases
  de palabras reservadas, cadenas, números y directivas.
- **Límite conocido:** el visor lee el archivo completo en cada petición y no usa caché.

### Distribución

Un solo comando: `distribuir.cmd` (o `tools\distribuir.ps1`). Tarda unos 3 minutos y hace, en orden:

1. Comprueba lo necesario antes de tocar nada: RAD Studio, MakerAI, `sqlite3.dll`, `MiGuguel.ini.ejemplo` y lo que
   pide `tools\paquete.lista`. MakerAI se toma de `vendor\MakerAi-13\Source`; si está vacío, de la variable `makerai`
   de RAD Studio (la del IDE), con un aviso; `-MakerAI <carpeta>` la fija.
2. Con `-Comprobar`, pasa antes `tools\comprobar-todo.ps1`. Si falla, no se distribuye.
3. Compila en release (`-$O+ -$D- -GD`) el servidor, el puente stdio, la orden de consola y la extensión de Delphi en `dist\compilado\`, con sus propios `.dcu`
   (`dcu\Win64\Release`). No toca el `MiGuguel.exe` de la raíz, así que vale con el servidor en marcha. Los avisos de
   MakerAI (de terceros) solo se cuentan; los de nuestro código se enseñan.
4. Monta `paquete\`: `MiGuguel.exe`, el puente y `mg.exe`, comprimidos con UPX si `upx.exe` está en el PATH o en
   `salida-instalador\` (`-SinUpx` lo evita). El `.map`, que pone nombres de rutina en los errores, no va dentro: se
   guarda en `salida-instalador\MiGuguel-<versión>.map`. Para usarlo, cópialo junto al ejecutable de esa misma versión
   como `MiGuguel.map`. También lleva la extensión (`extension-delphi\`), lo que diga `tools\paquete.lista` y `MiGuguel.ini.ejemplo`, también copiado como `MiGuguel.ini`
   para usar el zip sin instalar. **Nunca lleva el `MiGuguel.ini` personal ni `datos\`.** Tampoco la revista (`docs\revista`, 80 MB): se quitan sus enlaces del `README.md` del paquete.
5. Arranca el paquete en una carpeta temporal y un puerto libre y pide cada página con `tools\pruebas-humo.ps1`.
   `-SinPrueba` lo omite.
6. Deja en `salida-instalador\` `MiGuguel-<versión>.zip`, `MiGuguel-instalador-<versión>.exe` (solo si está Inno
   Setup 6: `winget install JRSoftware.InnoSetup`; con `-ExigirInstalador`, falla sin él) y `MiGuguel-<versión>.sha256.txt`.
   Copia el zip a `descargas\`, de donde lo sirve el panel en `/descargas/paquete`, y escribe en `README.md` y
   `README.en.md` el enlace al instalador y los SHA-256 (`tools\actualizar-descargas-readme.ps1`): confírmalos en Git.

La versión sale de `VersionAplicacion` (`MiGuguel.Aplicacion.Aplicacion`); `-Version x.y.z` la cambia con un aviso si no
coincide. `-SinCompilar` usa el `MiGuguel.exe` de la raíz (de depuración) y avisa si el código es más nuevo.
`empaquetar.cmd`, `empaquetar.ps1` y `tools\crear-paquete.ps1` son atajos de este comando.

- El script `.iss` toma los ficheros de `..\paquete\*` y el icono de `..\estaticos\logo.ico`. `distribuir.cmd` le pasa
  la versión con `/DMyAppVersion`. **No cambies el `AppId`** entre versiones: es la identidad de la instalación.
- `instalador\instalar.ps1` (instalación sin administrador, desde el zip) y `desinstalar.ps1` listan los archivos del
  programa uno a uno: si el paquete lleva un archivo nuevo en la raíz, añádelo a las dos listas. La extensión
  va aparte: con Delphi abierto está bloqueada; al instalar solo avisa y al desinstalar se para antes de borrar nada.
- `datos\` es del usuario: el `.iss` la declara en `[Dirs]` con `uninsneveruninstall` y `users-modify`. No la añadas a
  `[UninstallDelete]`.
- `MiGuguel.ini` va con `onlyifdoesntexist` y `uninsneveruninstall`.
- El instalador exige privilegios de administrador por defecto, con opción de instalación por usuario.
- Icono incrustado en el `.exe`: **no se ha hecho**. `brcc32` 5.40 falla con `estaticos\logo.ico` («Allocate failed»)
  y dcc64 por línea de comandos necesita el `.res` ya generado. Si se quiere, hay que regenerar el icono en un formato
  que brcc32 entienda.
- Ficheros generados que no se versionan: `paquete\`, `dist\`, `descargas\`, `salida\`, `release\`,
  `salida-instalador\`, `dcu\`.

---

Copyright: Antonio Alcazar Ruiz 2026
