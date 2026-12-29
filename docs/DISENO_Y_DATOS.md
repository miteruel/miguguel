# Diseño, datos y funciones de detalle

Volver al [README](../README.md) · configuración en [MANUAL_USUARIO.md, sección 3](MANUAL_USUARIO.md#3-configuración-miguguelini) · búsqueda y semántica en [BUSQUEDA_Y_SEMANTICA.md](BUSQUEDA_Y_SEMANTICA.md).

## SQLite: por qué una DLL externa

La `sqlite3.dll` de Delphi 13 solo trae FTS3 y FTS4. El índice necesita FTS5 y el tokenizador `trigram`. Por eso el driver FireDAC carga una DLL externa (`VendorLib`).

1. Descarga `sqlite-dll-win-x64-<versión>.zip` de <https://www.sqlite.org/download.html> (probado con **3.54.1**).
2. Comprueba el hash SHA3-256 publicado en la misma página. Para 3.54.1 (zip): `c2d09c8babb9399277055c057c97a53f1ffd7c5f11d0c1f2118ffdfa39f2daa4`.
3. Copia `sqlite3.dll` junto a `MiGuguel.exe`.

Al arrancar, MiGuguel comprueba FTS5 y trigram y se detiene con un mensaje claro si faltan.

## Diseño

- **Una conexión compartida para escribir**: el proceso usa una conexión FireDAC protegida con un lock recursivo (`TFabricaConexiones.Conexion`, `Bloquear`/`Desbloquear`). Varias conexiones de escritura chocaban entre sí con SQLITE_BUSY/LOCKED. Las lecturas van por conexiones de solo lectura (`BloquearLectura`, una por defecto y hasta `LectoresParalelos`) para que la web no espere al indexador. Cada conexión lleva el centinela de SQL lento (`MiGuguel.Datos.CentinelaSql`), que anota en `/perfil` las sentencias de 2 s o más.
- **Indexado por unidades**: el motor escribe por lotes, con una transacción por lote y una anidada por archivo. El lock se suelta entre lotes, así que la web, el gestor y la pausa no esperan a un trabajo entero.
- **Trabajos en segundo plano**: `TGestorTrabajos` mantiene una cola con un máximo de hilos. Cada trabajo es un `TThread` que pausa y cancela de forma cooperativa, comprobando cada archivo.
- **Búsqueda**: el parser convierte la consulta en datos; el SQL se construye con parámetros, nunca concatenando texto del usuario. El ranking y la paginación se hacen en Pascal sobre los ids, porque `bm25()` no admite agregaciones en SQLite.
- **Web**: htmx hace la búsqueda mientras escribes y el polling del panel. La página completa se sirve con WebStencils y el bloque de resultados lo genera Pascal, escapando el texto del usuario.
- **Rutas**: las rutas de «Abrir en el Explorador» se leen de la base por id. El cliente nunca envía una ruta. Los archivos CSV se analizan igual: se piden por id y la ruta sale de la base.
- **Cálculo fuera del modelo**: en el análisis de CSV y en las consultas del MCP, el modelo propone y Delphi calcula; ningún modelo ejecuta código.

## Análisis de CSV y esquema de datos

- **`/csv`**: lista los CSV y TSV indexados. «Analizar» muestra el perfil de cada columna: tipo (numérico, fecha, booleano, categórico o texto), vacíos, valores distintos, estadísticas (mínimo, máximo, media, mediana, desviación y atípicos por IQR), fechas extremas y los valores más frecuentes. Con Ollama, el campo «Preguntar a la IA» traduce la pregunta a una consulta, que Delphi valida y ejecuta, y después el modelo comenta la tabla de resultados.
- Límites: 20 MB por archivo y 100.000 filas analizadas. Las preguntas admiten una operación, una agrupación y un filtro.
- **`/esquema`**: para cada tabla de la base, sus registros, campos (con la clave primaria y las claves foráneas) y relaciones en las dos direcciones. Solo lee.

## Más funciones

Detalle en `docs\MANUAL_USUARIO.md` (sección «Más funciones del panel»).

- **Usos** («quién llama a X»): pestaña que lista dónde se usa un identificador, sin comentarios ni cadenas.
- **Vigilar carpetas** (casilla del trabajo): reindexa solo cuando cambian los archivos. **Duplicados** (`/duplicados`), **Calibración** (`/calibracion`, precisión@K y MRR de la búsqueda) y **Por ejemplo** (pega código y busca parecidos). Además: **Hallazgos** (`/hallazgos`), **Usos sobrantes** (`/usos-compilador`), **Enlaces** (`/enlaces`), **Relaciones** y **Tipos repetidos** (`/relaciones`, `/repetidos`), **Cambios juntos** (`/cochange`) y **Registro de errores** (`/errores`).
- **Notas y etiquetas**, **abrir en el editor**, **rutinas sin usos**, **salud del índice**, **cambios de la última indexación** y **proyectos de Delphi** (menú `/herramientas`).
- **Dependencias** (`/dependencias`): qué unidades usa una unidad y cuáles la usan, con grafo y aviso de dependencias circulares.
- **Formularios** `.dfm`/`.fmx`: añade `dfm` a las extensiones del trabajo; componentes y manejadores de eventos se enlazan con el código del `.pas`.
- **Preguntar con memoria**: la pestaña Preguntar recuerda la conversación.
- **Resumen por unidad** (`ResumenesActivos=1`): el modelo de chat resume cada `.pas` al indexar; se ve en los resultados y mejora la búsqueda semántica.
- **Servidor MCP**: ver el README. Las herramientas se listan en `docs\HERRAMIENTAS_MCP.md`.
- **Estado** (`/estado`), **atajos de teclado**, **exportar a Markdown** (`/exportar`), **visor de archivos** con resaltado (`/archivo/ver`), **«¿Quisiste decir…?»**, **búsquedas recientes y guardadas**.
- **Distribución** (zip portable e instalador Inno Setup) con un solo comando: `distribuir.cmd` (ver `docs\MANUAL_PROGRAMADOR.md`, «Distribución»). El `.iss` instala `MiGuguel.ini.ejemplo` como `MiGuguel.ini` y toma la versión de la aplicación; el instalador `.exe` solo sale si está Inno Setup 6.

## Añadir un analizador de otro lenguaje

1. Crea una unit que implemente `IAnalizadorArchivo` (`Extensiones` y `Analizar`). Devuelve líneas, símbolos y fragmentos. Ver `MiGuguel.Parsers.Pascal.pas` como ejemplo.
2. Regístrala en `CrearRegistroPorDefecto` (`MiGuguel.Parsers.Registro.pas`).
3. Añade la extensión a la lista de extensiones del trabajo.

Sin analizador propio, la extensión se indexa como texto plano: líneas y subpalabras, sin símbolos.

## Tests

`tests\MiGuguel.Tests.exe` ejecuta más de 1.700 tests DUnitX (1.787 el 2026-11-23): configuración, codificación, lexer y analizador Pascal, subpalabras, rutas, exclusiones, base de datos (migraciones, cascadas FTS y WAL), motor incremental, gestor de trabajos (límite de hilos, pausa, cancelación), parser y buscador (contenido, nombres, carpetas, ámbitos, resaltado), uniones de carpeta, capa semántica, decodificación de formularios, análisis de CSV, preguntas sobre CSV con un proveedor falso, publicación de repositorios y maquetación de la web mínima. `tests\tuguguel` prueba TuGuguel.

## Rendimiento medido

Con 3 000 archivos `.pas` en 30 carpetas y el servidor de depuración en el mismo equipo (medido en su momento; para medirlo de nuevo, y a más escala, `tools\banco-escala.ps1`):

- Indexado completo: **11 s**.
- Búsqueda de `cliente` mientras indexa: **0,16–0,22 s**.
- Búsquedas después: **5–85 ms**.

## Limitaciones detalladas

- La búsqueda carga los ids de todas las coincidencias antes de paginar. Vale para índices de uso personal, no para millones de líneas.
- El ranking de nombres solo usa el primer término para ordenar.
- Pedir el formulario de un trabajo inexistente o un error en un controlador devuelve un mensaje de error (500 con el motivo).
- **Protección de peticiones**: no hay autenticación; cualquier programa del equipo puede llamar al servidor. El enrutador rechaza con 403 las peticiones que no son GET ni HEAD cuando `Origin` no coincide con `Host` o `Host` no es local. Quedan fuera `/gugu/` y `/revision`, que tienen su propia comprobación. Las peticiones GET no pasan por esa comprobación. Es aceptado para uso personal.
- Los enlaces simbólicos y las uniones de carpeta no se siguen.
- El `.dproj` se compila con el IDE y con `dcc64`, pero no con MSBuild.
- La publicación de repositorios crea un repositorio que no compila por sí mismo: falta copiar aparte `vendor\MakerAi-13` y `sqlite3.dll`, lo que el propio `PUBLICADO.md` indica.

---

Copyright: Antonio Alcazar Ruiz 2026
