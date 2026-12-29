# 3. Cómo piensa MiGuguel

*Qué guarda cuando indexa, cómo sabe qué ha cambiado y cómo comprobar que lo que te dice sigue siendo verdad.*

![Cómo piensa MiGuguel](imagenes/cap03.svg)

Puedes usar MiGuguel durante meses sin leer este capítulo. Pero cuando algo no salga como esperas («¿por qué no encuentra lo que acabo de escribir?»), la respuesta casi siempre está aquí. Son diez minutos de teoría que ahorran horas de desconcierto.

## Lo que hay dentro de un índice

Imagina que MiGuguel es un bibliotecario muy maniático. Cuando le das una carpeta, no se queda con los libros: **hace fichas**. Y hace varios tipos de ficha, cada uno para un tipo de pregunta.

| Ficha | Qué contiene | Contesta a… |
|---|---|---|
| **Archivos y carpetas** | Ruta, tamaño, fecha, un hash (una huella) del contenido | «¿Qué hay?» «¿Ha cambiado?» |
| **Líneas** | El texto de cada archivo, línea a línea | «¿Dónde aparece esta palabra?» |
| **Símbolos** | Clases, rutinas, constantes, tipos: nombre, tipo, línea de inicio y fin, y de quién cuelgan | «¿Dónde se define esto?» |
| **Referencias** | Cada identificador usado, por archivo y línea | «¿Quién usa esto?» |
| **Dependencias** | Las cláusulas `uses`: qué unidad usa a cuál | «¿De qué depende esta unidad?» |
| **Fragmentos** | Trozos de código por rutina o sección | «¿Qué código *se parece* a lo que busco?» |
| **Vectores** (embeddings) | Una huella numérica del *significado* de cada trozo | La búsqueda por significado (capítulo 6) |

Y fichas aparte para cosas que no vienen del código: **notas** tuyas sobre un archivo, **decisiones** («por qué lo dejamos así»), el historial de **qué cambió en cada indexación**, los **resúmenes** de unidades si usas un modelo de chat...

Todo esto vive en **un único archivo SQLite** en tu disco. No hay servicios ni procesos escondidos: si algún día quieres saber qué sabe MiGuguel de tu código, ese archivo es la respuesta.

> **Sin:** O sea, que es una base de datos de mi código.
>
> **Con:** De *tu* código. Con tu consentimiento. Y con una cosa que tu base de datos de pedidos no tiene: sabe qué rutina contiene cada línea.

## Un trabajo es una carpeta

Ya lo viste en el capítulo 2: cada carpeta que indexas es un **trabajo**. Tienes tantos como quieras (el MiGuguel del autor tiene siete: `miguguel`, `tienda`, `pruebas`...), siempre que no se solapen. Un trabajo tiene sus extensiones, sus exclusiones, un tamaño máximo por archivo y un estado.

Hay dos tipos:

- **De código** (el normal): lee el texto, lo analiza y hace todas las fichas de arriba.
- **De parcelas**: no lee el texto, solo recorre la carpeta y guarda hashes y firmas. Su página propia es la de duplicados, que verás en la parte 5.

Y un trabajo no es un solo paso. Al indexar pasa por **fases**, una detrás de otra:

1. **Indexado:** leer los archivos y hacer las fichas.
2. **Resúmenes:** un modelo de chat resume cada unidad (opcional).
3. **Entidades:** un modelo extrae nombres y relaciones de los documentos (opcional).
4. **Embeddings:** calcular los vectores de los fragmentos (opcional).

De las cuatro, **solo la primera es imprescindible**. Las otras tres necesitan un modelo (Ollama, por ejemplo) y se activan en `MiGuguel.ini` con `ResumenesActivos`, `EntidadesActivas` y `SemanticaActiva`; la semántica y los resúmenes vienen apagados por defecto.

## Cómo sabe qué ha cambiado

Reindexar no es empezar de cero. MiGuguel es **vago de manera inteligente**: solo vuelve a leer lo que cambió, y lo averigua en tres pasos cada vez más caros:

1. **¿Coinciden el tamaño y la fecha de modificación?** Entonces no hace nada. (Es el caso de casi todos los archivos.)
2. **Si no coinciden: calcula el hash.** Un hash es una *huella* del contenido: el mismo texto da siempre la misma huella, y un cambio de una coma da otra totalmente distinta. Si la huella coincide con la guardada, el archivo está igual (alguien lo guardó sin cambiar nada) y solo se actualiza la fecha.
3. **Si la huella cambió: lee, analiza y reemplaza.** Detecta la codificación (BOM, UTF-8, y como último recurso Windows-1252), lo analiza con el analizador de su extensión y sustituye las líneas, símbolos y fragmentos **en una sola transacción**: si algo falla a medias, el archivo queda como estaba, no a medias.

Al final, borra del índice lo que ya no existe en disco. Los enlaces y uniones de carpeta (*junctions*, *symlinks*) se ignoran, para no leer dos veces lo mismo.

Por eso reindexar un proyecto grande, que la primera vez tarda minutos, tarda **segundos** cuando has cambiado tres archivos.

## El índice puede quedarse atrás (y es normal)

Aquí está la trampa. Como el índice es una **foto**, en cuanto editas un archivo, la foto deja de ser exacta. MiGuguel no se entera solo (salvo que actives la *vigilancia* del trabajo, que reindexa al detectar cambios). Entre «guardaste el archivo» y «reindexaste» hay un hueco, y en ese hueco el índice miente un poco.

No es un defecto: es el precio de ser rápido. Pero hay que saber que ocurre, y hay herramientas para vivir con ello. Son las de este capítulo.

## Las herramientas de salud del índice

Estas herramientas no buscan código: **comprueban el índice**. Las usan sobre todo los agentes de IA, que necesitan saber si pueden fiarse de lo que acaban de leer.

### `estado_indice`: «¿está al día?»

- **El problema.** Le preguntas algo al índice y no sabes si el trabajo está terminado, a medias, pausado o fallido. Con un trabajo a medias, las respuestas pueden estar incompletas.
- **La herramienta.** Lista los trabajos con su estado y su progreso.
- **Cuándo.** **Al empezar cualquier sesión** y siempre que una respuesta te extrañe. Es la primera que debes llamar. Cuando se midió el uso, en octubre de 2026, era la tercera más llamada, por detrás de `unit_dependencies` y `leer_archivo`.
- **Lo que devuelve** (sobre la demostración):

```
Trabajos: 1. Los de estado distinto de terminado pueden tener resultados incompletos.
- tienda: terminado, 13/13 archivos · última indexación terminada: 2026-01-01 00:00
```

(En la salida real la fecha es la de tu última indexación; en estas muestras la fijamos para que no cambien.)

Fíjate en la advertencia de la primera línea: *«los de estado distinto de terminado pueden tener resultados incompletos»*. Es lo más importante que dice.

> **Sin:** ¿Y esa búsqueda no sale porque no existe, o porque el índice va por detrás?
>
> **Con:** Eso es lo primero que miro. `estado_indice`.
>
> **Sin:** Pues yo lo primero que hago es sospechar de mí mismo.
>
> **Con:** Es una buena segunda opción.

### `frescura`: «¿este archivo ha cambiado?»

- **El problema.** Estás a punto de fiarte de lo que el índice dice sobre un archivo concreto, pero lo editaste hace cinco minutos.
- **La herramienta.** Compara el hash del archivo en disco con el guardado y dice si cambió.
- **Cuándo.** Antes de fiarte de cualquier respuesta sobre un archivo que sabes que tocaste. Para *todo* el trabajo, `cambios_pendientes` (lo verás en la parte 4).
- **Lo que devuelve:**

```
Archivo: C:\Tienda\src\Pedidos.pas
Trabajo: tienda (indexado 2026-01-01 00:00)
Estado: al día.
```

### `reindexar_trabajo`: «recoge lo que acabo de cambiar»

- **El problema.** Acabas de cambiar código y quieres que el índice lo sepa, sin abrir la web.
- **La herramienta.** Encola la reindexación del trabajo.
- **Cuándo.** Después de editar, si vas a hacer preguntas sobre lo editado. Es una operación que *escribe* en el índice: una sesión de IA bien educada te la pide, no la lanza sola.
- **Caso real.** Al partir una rutina de 242 líneas en un procedimiento por fase, se reindexó el trabajo para comprobar el resultado: las cuatro fases terminaron.

### `controlar_trabajo`: «espera», «sigue» y «déjalo»

- **El problema.** Has lanzado una indexación enorme, el ordenador se queda sin aire y no quieres abrir la web para pararla. O el trabajo que se iba a indexar ya no hace falta.
- **La herramienta.** Hace lo que los botones de `/trabajos`: **pausar**, **reanudar** o **cancelar** un trabajo, o pausar y reanudar **todos** a la vez, y también **parar un vaciado** en curso. Pausar y reanudar no piden confirmación, porque se deshacen solos; **cancelar y parar un vaciado sí** (`confirmar=1`), porque cancelar tira el avance de esa pasada. Un trabajo que aún está en cola no se puede pausar, solo cancelar.
- **Cuándo.** Cuando una indexación estorba (pausa) o ya no vale la pena (cancela). Antes, `estado_indice` te dice qué trabajos están activos.
- **Caso real.** Probada con dos indexaciones de verdad (una de unos 1500 archivos y otra en cola, con un solo hueco simultáneo): se pausó y se reanudó la primera, se comprobó que a la segunda, en cola, solo se podía cancelarla, y se canceló la que estaba corriendo; el estado pasó a «cancelado» unos instantes después.

### `prever_indexacion`: «¿cuánto va a tardar?»

- **El problema.** Antes de lanzar una reindexación de un trabajo enorme, quieres saber si te da tiempo de ir a por el café o a por la cena.
- **La herramienta.** Estima la duración con lo que tardó la última indexación completa, por archivo.
- **Lo que devuelve en la demostración:** `Última indexación de «tienda»: menos de 1 s para 13 archivos.` y `Reindexar ahora (13 archivos): menos de 1 s.` Con un proyecto tan pequeño la cuenta es trivial; en uno de miles de archivos es la que te dice si vas a por el café o a por la cena. Sin ninguna indexación completa, contesta que no tiene con qué medir: no adivina.

### `reanalizar_codigo`: «el analizador ha aprendido algo nuevo»

- **El problema.** Una versión nueva del analizador guarda más datos (por ejemplo, de qué clase hereda cada clase), pero los archivos ya indexados no los tienen: el indexado incremental no los relee porque *no han cambiado*.
- **La herramienta.** Marca los archivos de código (`.pas`, `.dpr`, `.dproj`, `.dfm`) de un trabajo para que se analicen otra vez, **sin tocar los resúmenes ni las entidades** (que son lo caro). Encola la reindexación.
- **Cuándo.** Cuando actualizas MiGuguel y una herramienta te avisa de que el trabajo se indexó con un analizador anterior (el árbol de clases lo hace).

### `configuracion_trabajo`: «¿por qué no aparece mi archivo?»

- **El problema.** Un archivo que existe no sale en las búsquedas.
- **La herramienta.** Dice qué acepta el trabajo: extensiones, tamaño máximo, carpetas excluidas, ramas quitadas del índice. Con una carpeta como argumento, dice si queda fuera y por qué regla.
- **Lo que devuelve:**

```
Trabajo «tienda» (codigo)
Raíz: C:\Tienda
Extensiones que acepta: pas,dpr,dfm
Tamaño máximo por archivo: 2 MB
Carpetas excluidas por nombre, en cualquier nivel:
Ramas quitadas del índice: ninguna.
```

### `estado_de_cambios` y `resultado_pendiente`: el propio MiGuguel

- **`estado_de_cambios`** pregunta por el programa, no por el índice: ¿el MiGuguel en marcha está al día con el disco? Dice si su ejecutable es anterior a algún fuente y qué claves del `.ini` han cambiado desde que arrancó (la configuración solo se lee al arrancar). Es la respuesta a «lo he cambiado y no hace nada».
- **`resultado_pendiente`** recoge lo que tardó demasiado. Una herramienta que pasa de `McpTiempoMaximoSeg` (60 segundos) responde con un identificador y sigue trabajando por detrás; con él se recoge el resultado durante una hora, sin repetir el cálculo.

### `compactar_base` y `modulos_activos`: las de mantenimiento

- **`compactar_base`** informa de cuánto espacio libre tiene la base de datos y, con `confirmar=1`, la compacta. Al borrar trabajos, SQLite no devuelve el espacio al sistema; esta lo recupera. No se puede mientras haya trabajos indexando.
- **`modulos_activos`** dice qué grupos de herramientas están compilados y cuáles activos según la clave `Modulos`. Úsala antes de pedir una herramienta de un grupo: si no aparece, probablemente el grupo está desactivado.

```
Modulos configurado: todos
- basico: compilado, activo
- revision: compilado, activo
- calidad: compilado, activo
- equipo: compilado, activo
- coordinacion: compilado, activo
- ia: compilado, activo
- documentacion: compilado, activo
- gugullm: compilado, activo
- pastree: compilado, activo
- makerai: compilado, activo
- atlas: compilado, activo
```

Los tres últimos son **plugins**: puentes a programas externos. Que el grupo esté activo no quiere decir que el plugin funcione: cada uno se enciende aparte y tiene su tarjeta en `/estado`.

## Dos historias reales de índices que se quedan atrás

**La búsqueda que no encontraba nada.** Probando una herramienta de búsqueda por firma sobre el propio MiGuguel, devolvió «ninguna rutina tiene una firma que contenga `TArray<string>`». Pero MiGuguel *está lleno* de rutinas con ese tipo. La causa: el índice era de las 05:17 y esas rutinas se habían escrito después. No era un fallo de la herramienta: la foto estaba vieja. Lo primero que hay que hacer ante un resultado vacío que no esperabas es `estado_indice`.

**El trabajo que se quedaba en 0.** Un trabajo de 1551 archivos se quedaba clavado en «embeddings 0/16591» por mucho que se reiniciara, y no era el índice: era un archivo de iconos de 1,8 MB que, convertido en trozos para Ollama, pasaba el tiempo de espera de 120 segundos. Esta historia, con sus números, está en el capítulo 6.

## Lo que has aprendido

- El índice es una **foto**: rápida, local y un poco vieja desde el momento en que editas.
- **Indexar es incremental:** tamaño y fecha, luego hash, y solo entonces leer.
- Los trabajos tienen **fases**, y solo la primera es obligatoria.
- Cuando una respuesta te extrañe: **`estado_indice` primero, `frescura` después.**

> **Sin:** Entonces, antes de cambiar nada, ¿qué hago?
>
> **Con:** Primero entender qué rompes. Pero eso es la parte 4, y ahora toca aprender a buscar bien.
