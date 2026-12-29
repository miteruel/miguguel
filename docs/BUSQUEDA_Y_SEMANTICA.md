# Búsqueda, búsqueda semántica y preguntas al código

Volver al [README](../README.md) · configuración en [MANUAL_USUARIO.md, sección 3](MANUAL_USUARIO.md#3-configuración-miguguelini).

## Sintaxis de búsqueda

| Escribes | Significa |
|---|---|
| `cliente vip` | Ambas palabras (AND). |
| `"inherited Create"` | Frase exacta. |
| `-test` | Excluye los archivos que contienen `test`. |
| `cliente OR pedido` | Cualquiera de las dos. |
| `clien*` | Prefijo. |
| `raiz:tienda` | Solo esa raíz indexada. |
| `dentro:"C:\proyectos\tienda\src"` | Esa carpeta y todo lo que hay debajo (no `src2`). |
| `path:tienda` | La ruta contiene ese texto. |
| `ext:pas` | Extensión. |
| `archivo:uCliente*` | Nombre de archivo, con `*` y `?`. |
| `carpeta:informes` | En Archivos: archivos bajo una carpeta con ese nombre. En Carpetas: carpetas con ese nombre. |
| `sym:Guardar` / `tipo:procedure` | Símbolo y tipo de símbolo (`unit`, `clase`, `record`, `interfaz`, `procedure`, `function`, `property`, `const`, `type`...). Juntos se aplican al mismo símbolo: `sym:TCliente* tipo:clase` son las clases que empiezan por `TCliente`; sin más texto, se listan los símbolos con su línea. |
| `desde:2024-01-01` / `hasta:7d` | Archivos modificados desde (o hasta) una fecha. Admite `AAAA-MM-DD`, `AAAA-MM` o relativas (`7d`, `2w`, `3m`, `1y`). En la página, los campos Desde y Hasta fijan la fecha exacta. |

Las pestañas **Contenido**, **Archivos** y **Carpetas** muestran su recuento. Una búsqueda solo de `archivo:` o `carpeta:` abre directamente la pestaña que corresponde. La búsqueda de subcadenas de nombre usa trigram a partir de 3 letras; con menos se busca con `LIKE`.

## Búsqueda semántica (opcional)

Busca por significado, no por palabras: «cuánto pago de impuestos en una venta» encuentra el código que calcula el IVA. Usa embeddings de Ollama y está **desactivada por defecto**.

Para activarla:

1. Instala Ollama, arráncalo y descarga el modelo: `ollama pull nomic-embed-text`.
2. En `MiGuguel.ini` pon `SemanticaActiva=1` y reinicia `MiGuguel.exe`. Al arrancar aparece `Búsqueda semántica activa`.
3. Indexa o re-indexa los trabajos. Tras indexar, cada trabajo genera los vectores de sus fragmentos nuevos. Es una opción por trabajo: la casilla «Generar embeddings tras indexar» del formulario (activada por defecto). Un trabajo sin ella solo indexa palabras clave y no tarda en la fase de vectores. En el panel la fila muestra «Generando embeddings» con el progreso en fragmentos, y se puede pausar o cancelar también en esa fase. Si Ollama no responde, el indexado queda Terminado y el error aparece en la columna «Último error».
4. En la búsqueda web hay dos pestañas semánticas:
   - **Semántica**: los 50 fragmentos más parecidos, con su similitud (coseno, de -1 a 1).
   - **Híbrida**: una sola lista de archivos que fusiona el ranking de palabras clave con el semántico (Reciprocal Rank Fusion). Cada archivo muestra sus líneas coincidentes y, si la semántica lo encuentra, su fragmento más parecido. Si la semántica no está disponible, muestra solo palabras clave y lo indica.

   Los filtros de raíz y carpeta se aplican en ambas; los operadores de la consulta (`-`, `OR`, `ext:`...) se tratan como texto libre.

### Preguntar al código

La pestaña **Preguntar** responde preguntas en lenguaje natural sobre tu código («¿cómo se calcula el IVA de una factura?»). Recupera los fragmentos más parecidos con la búsqueda semántica y se los da a un modelo de chat de Ollama, que responde solo con ellos. Debajo de la respuesta aparecen las fuentes: archivo, rutina, líneas, el fragmento desplegable y un botón para abrirlo en el Explorador.

- Necesita `SemanticaActiva=1` y los embeddings generados. Además, un modelo de chat descargado: `ollama pull llama3.2` (o el que pongas en `OllamaModeloChat`).
- El modelo solo se consulta al pulsar Intro o el botón **Preguntar**, no mientras escribes.
- Los filtros de raíz y de carpeta limitan de dónde salen los fragmentos.
- La respuesta es un resumen automático y puede equivocarse o no citar las fuentes: comprueba los fragmentos. Un modelo mayor responde mejor y más despacio.

### Cómo funciona por dentro

- `TProveedorOllama` llama a `POST {OllamaUrl}/api/embed` con `{"model", "input": [textos]}`. Con `SemanticaActiva=0` no hace ninguna petición.
- `TGeneradorEmbeddings` guarda un vector por fragmento en la tabla `embeddings` (BLOB de `Single`), en lotes de 16. Solo procesa los fragmentos sin vector para el modelo, así que re-indexar un archivo solo genera vectores para lo que cambió. Los vectores se borran en cascada con su archivo.
- Troceo: un fragmento largo se divide en trozos de 1200 caracteres con 200 de solape (`MiGuguel.Semantica.Trozos.pas`). Cada trozo tiene su vector, y un fragmento cuenta con su trozo más parecido. La migración v4 reconstruye la tabla `embeddings` con la columna `indice`; los vectores anteriores quedan con índice 0.
- `TBuscadorSemantico` carga los vectores del ámbito, calcula el coseno con el vector de la consulta y devuelve la página pedida y el total. Se hace en memoria: vale para uso personal, no para índices de cientos de miles de fragmentos.
- Caché de consultas: el vector de una consulta repetida se reutiliza y no vuelve a llamar a Ollama. La caché guarda hasta 64 consultas y se vacía entera al llenarse.
- Regenerar embeddings: el botón del panel borra los vectores del modelo configurado en el trabajo y lo vuelve a indexar, que genera los que faltan. Si cambias `OllamaModelo`, los trabajos generan vectores del modelo nuevo al volver a indexar.
- `FusionarRankings` (`MiGuguel.Busqueda.Fusion.pas`) fusiona las listas con RRF: cada archivo suma 1 / (60 + posición) en cada ranking. Es una función pura, sin base de datos.
- sqlite-vec (opcional): si `vec0.dll` (versión 0.1.9, de PyPI, paquete `sqlite-vec`) está junto a `MiGuguel.exe`, los vectores también se guardan en una tabla virtual `vec_<modelo>_<dimensión>` y la búsqueda usa su índice. Si la DLL no está, se usa el cálculo en Pascal. Los dos caminos dan los mismos resultados. vec0 admite como máximo 4096 vecinos por consulta, así que la tabla solo se usa y se mantiene si el modelo tiene 4096 vectores o menos (`TVectoresVec.Vigente`). En ese caso `TVectoresVec.Sincronizar` corrige solo las filas que sobran o faltan, en pasos cortos que sueltan la base. Con más vectores se deja de mantener: se borra si es pequeña, y si es grande se queda sin usar, porque borrarla retendría la base mucho rato. Hasta el 2026-12-24 se rehacía entera cada vez que cambiaba un archivo, minutos con la base retenida (`tools/medir-vectores.py`).
- `TProveedorEmbeddingsFalso` (8 dimensiones, sin modelo) sirve para los tests.
- Progreso: la base de datos (migración v2) añade a `trabajos` la columna `fase` y los contadores `embeddings_totales` y `embeddings_procesados`. Mientras un trabajo genera vectores, `fase` vale `embeddings`. No es un estado nuevo, porque la columna `estado` tiene una restricción CHECK que SQLite no permite cambiar sin reconstruir la tabla. La pausa actúa entre lotes: el lote que ya está en Ollama termina y se guarda.

### Limitaciones de la búsqueda semántica

- La pestaña Híbrida ordena los archivos de una lista de candidatos: las palabras clave (todos los archivos que coinciden) más los 200 fragmentos semánticos más parecidos. El recuento es exacto sobre esa lista, no sobre todos los archivos que podrían parecerse.
- Durante la fase de embeddings, la columna «Archivos» del panel muestra «fragmentos».
- La búsqueda por contenido (palabras clave) sigue cargando todos los ids que coinciden antes de paginar, porque el ranking bm25 se calcula en Pascal. La búsqueda por nombre sí pagina en SQL.
- Si cambias de modelo, los vectores del modelo anterior se conservan y no se usan. Para regenerarlos, cambia de modelo y re-indexa.
- Probado con `nomic-embed-text` (768 dimensiones) contra Ollama real. Los tests de la capa de embeddings usan el proveedor falso y, para Ollama, comprueban el error cuando no responde y la llamada real cuando sí responde.

---

Copyright: Antonio Alcazar Ruiz 2026
