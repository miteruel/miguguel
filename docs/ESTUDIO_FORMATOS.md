# Estudio: adaptadores para formatos que no son código

Este documento estudia cómo añadir a MiGuguel archivos que no son texto de programación (hojas de cálculo, bases de datos, documentos de Word, PDF...). Solo es un estudio: no hay código nuevo para estos formatos.

## 1. Punto de partida

Ya hay soporte para texto plano:

- **`.md` y `.txt`** se indexan igual que el código. El analizador genérico (`TAnalizadorTextoPlano`, en `MiGuguel.Parsers.Texto.pas`) divide el archivo en líneas y las guarda en `lineas_fts`. No crea símbolos.
- Un archivo se indexa solo si su extensión está en las **extensiones del trabajo**. Por eso hay que añadir `md` o `txt` al trabajo. El valor por defecto de un trabajo nuevo es `pas,dfm,dpr,dpk`.
- El resumen de carpetas, el buscador y el visor funcionan con estas líneas. El visor muestra el texto sin resaltado.

Esto ya demuestra que el modelo funciona: **cada formato solo tiene que producir texto con su ubicación**. Todo lo demás (búsqueda, FTS, hash incremental, vigilancia, resultados) se reutiliza.

## 2. Qué es un adaptador

Un adaptador convierte un archivo en un **contenido extraído**: una lista de fragmentos de texto, cada uno con una ubicación legible (hoja y celda, página, tabla y fila...). El índice no necesita saber nada más del formato.

Contrato propuesto (no implementado):

```text
IAdaptadorFormato
  Extensiones: lista de extensiones
  Extraer(ARuta, ALimites): TContenidoExtraido
      Fragmentos: [ (ubicacion: string, texto: string) ]
      Advertencias: [ string ]      // p. ej. «hoja omitida por tamaño»
      Metadatos: [ (clave, valor) ] // autor, fecha, número de hojas... (opcional)
```

Dónde encaja en el código actual:

- **Registro:** `TRegistroAnalizadores` ya asocia extensiones con analizadores. Un adaptador binario sería un registro paralelo, porque su entrada es el archivo y no un texto ya leído.
- **Motor:** `ProcesarArchivo` lee el archivo como texto. Para un formato binario, lo que se lee es el resultado de `Extraer`, y lo que se guarda son líneas con su ubicación en `lineas_fts`.
- **Ubicación:** hoy `lineas_fts` solo guarda el número de línea. Para una hoja de cálculo haría falta guardar también la ubicación. Opciones: prefijar la línea de texto (`[Hoja1!A5] valor`), o una tabla auxiliar `ubicaciones` con una fila por fragmento. La primera es más sencilla y no cambia el esquema; la segunda permite mostrar el resultado con enlace directo.
- **Hash incremental:** `archivos.hash` ya es el SHA-256 del archivo completo. Un archivo que no cambia no se vuelve a extraer.

## 3. Formatos: esfuerzo y valor

| Formato | Qué contiene | Esfuerzo | Dependencias nuevas | Valor para ti | Recomendación |
|---|---|---|---|---|---|
| `.md`, `.txt` | Texto | Hecho | Ninguna | Alto | Ya está |
| `.csv`, `.tsv` | Texto con separadores | Bajo | Ninguna | Alto | Fase 1 |
| `.docx` | ZIP con XML (`word/document.xml`) | Medio | Descompresor ZIP (en Delphi, `System.Zip`) | Medio | Fase 1 |
| `.xlsx` | ZIP con XML (`xl/sharedStrings.xml`, hojas) | Medio | Igual que `.docx` | Alto | Fase 1 |
| `.db` (SQLite) | Tablas y filas | Medio | Ninguna: ya usamos SQLite | Medio-alto | Fase 2 |
| `.xls` | Formato binario BIFF8 dentro de un contenedor OLE2 | Alto | Parser propio o librería | Medio | Fase 2 o 3 |
| `.pdf` | Texto comprimido, fuentes y objetos | Muy alto | Librería nativa (p. ej. pdfium o poppler) | Medio | Decisión aparte |
| Imágenes | Píxeles | Muy alto (necesita OCR) | Motor de OCR | Bajo para búsqueda de texto | Fuera de alcance por ahora |
| `.exe`, `.dll` | Código compilado | Bajo (extraer cadenas) | Ninguna | Bajo | Baja prioridad |

Notas por formato:

- **CSV/TSV.** Cada fila es una línea con sus campos. Hay que decidir el separador (coma, punto y coma, tabulador) y la codificación (ANSI o UTF-8). Se puede detectar por la primera línea.
- **DOCX y XLSX.** Son ZIP con XML dentro. Para texto basta leer los nodos de texto del XML. En XLSX, el texto de las celdas suele estar en `sharedStrings.xml`, y las celdas numéricas o de fórmula se referencian por posición. Conviene leer el texto y el valor calculado sin ejecutar nada.
- **SQLite (.db).** MiGuguel ya tiene FireDAC y SQLite. Un adaptador abre el archivo en solo lectura (`PRAGMA query_only` o una conexión de solo lectura), lista las tablas y recorre las columnas de texto. Cada fila sería una línea del tipo `tabla | columna=valor`. **Hay que excluir siempre `datos\miguguel.db` y las bases de `datos\bases\`**, para no indexar el propio índice.
- **XLS (BIFF8).** Es el formato más antiguo y el más costoso. Hay que leer el contenedor OLE2 (con sus sectores FAT), localizar el flujo `Workbook` y leer los registros BIFF (sobre todo la tabla de cadenas compartidas, SST). Es factible con un parser propio de unos cientos de líneas, pero es código delicado. Usar Excel por automatización COM es una mala opción: exige Excel instalado y es lento y frágil.
- **PDF.** El texto suele estar en flujos comprimidos con Flate y en codificaciones de fuente que no son Unicode directo. Un parser propio no es realista. La opción razonable es una librería nativa, lo que añade una DLL junto al ejecutable, como ya hacemos con `sqlite3.dll`. Los PDF escaneados necesitan OCR, que no está en el alcance.

## 4. Riesgos de seguridad

Los archivos del usuario no son de confianza: pueden estar corruptos o ser maliciosos.

- **Descompresión masiva (zip bombs).** Limitar el tamaño descomprimido total, el número de entradas y la razón de compresión.
- **XML externo (XXE).** Desactivar las entidades externas y los DTD al leer XML. Sin esto, un XLSX podría leer archivos locales.
- **Macros y fórmulas.** Nunca se ejecutan. Solo se lee el texto almacenado.
- **Bases de datos.** Abrir siempre en solo lectura, sin escribir ni crear journal. Excluir el índice.
- **Límites de recursos.** Tamaño máximo por formato (ya existe `TamanoMaximoMB` para el tamaño del archivo), tiempo máximo por archivo y memoria. Un archivo que falle se registra en `ignorados` y el indexado sigue.
- **Rutas.** Igual que hoy: el cliente nunca envía una ruta. Los visores de binarios muestran el texto extraído, nunca el archivo original en el navegador.

## 5. Rendimiento

- La extracción de un XLSX grande puede tardar segundos. Debe ir por el gestor de trabajos, con progreso por archivo, como la indexación actual.
- Un trabajo con muchos binarios grandes puede tardar mucho. Conviene un límite por formato y una opción por trabajo para no extraer un tipo si no se quiere.
- El hash incremental evita releer lo que no cambia.

## 6. Búsqueda e interfaz

- Los resultados deben indicar la **ubicación** (hoja y celda, página, tabla y fila), no solo la línea.
- El visor de un binario muestra el texto extraído con sus ubicaciones y un enlace al archivo en el explorador de Windows, sin renderizar el binario en el navegador.
- El filtro por extensión ya existe (`ext:xlsx`). Un filtro por tipo de contenido (`tipo:hoja`, `tipo:tabla`) sería un añadido natural.

## 7. Propuesta de fases

1. **Fase 1: CSV/TSV y OOXML (DOCX, XLSX).** Sin dependencias nuevas. Cubre los formatos de oficina más usados. Incluye los límites de seguridad y las ubicaciones en el resultado.
2. **Fase 2: SQLite (.db).** Reutiliza FireDAC. Requiere excluir el índice y decidir qué bases del usuario se indexan.
3. **Fase 3: XLS (BIFF8).** Parser propio, con pruebas sobre archivos reales de distintas versiones.
4. **Fase 4: PDF.** Solo si se acepta la dependencia nativa.

Para cada fase: primero un adaptador con sus pruebas (archivos de ejemplo en `tests\`), después la integración en el motor, y al final la interfaz.

## 8. Decisiones pendientes

- **Formatos de la fase 1.** ¿CSV, DOCX y XLSX? ¿Algún otro que uses a diario?
- **PDF.** ¿Se acepta una DLL nativa junto al `.exe`, igual que `sqlite3.dll`?
- **Bases de datos del usuario.** ¿Se indexan los `.db` de tus proyectos? Son datos que pueden ser sensibles. Propongo que sea una opción explícita por trabajo, desactivada por defecto.
- **Límites.** ¿Qué tamaño máximo por tipo de archivo es razonable? Propongo empezar con los mismos 2 MB de hoy y permitir subirlo por trabajo.
- **Ubicación en `lineas_fts`.** ¿Prefijo en el texto (más sencillo) o tabla `ubicaciones` (enlaces directos a la celda)?

## 9. Prueba de concepto sugerida

Antes de decidir todo lo anterior, una prueba de concepto de unos días: un adaptador de **XLSX** que extraiga el texto de `sharedStrings.xml` y de las hojas, con los límites de descompresión y sin XXE. Con ella se comprueba el contrato, el rendimiento real sobre archivos de tu equipo y el aspecto de los resultados con ubicación.

---

Copyright: Antonio Alcazar Ruiz 2026
