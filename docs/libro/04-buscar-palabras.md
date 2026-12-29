# 4. Buscar por palabras

*Por qué buscar «porcentaje» encuentra `PorcentajeDescuento`, y otras pequeñas magias que no son magia.*

![Buscar por palabras](imagenes/cap04.svg)

Este es el capítulo de la herramienta que más vas a usar: `search_code`. Y como lleva una sola herramienta, el resto del capítulo es **teoría**, que es lo que de verdad hace que sepas buscar bien. Prometo que es la parte divertida.

## El problema: grep no sabe nada

Antes de tener un índice, buscas con lo que hay: `Ctrl+Shift+F` del IDE, `findstr`, `grep`. Funcionan. Pero tienen tres defectos que notas al cabo de un rato:

1. **Releen todo cada vez.** En un proyecto grande, cada búsqueda es un paseo por miles de archivos.
2. **Te devuelven una lista, no una respuesta.** Treinta archivos, todos «igual de relevantes». Tú decides cuál es el bueno.
3. **No saben qué es una rutina.** Te dan la línea, pero no te dicen que esa línea está dentro de `TPedido.Total`. Tienes que abrir el archivo y mirar hacia arriba.

> **Sin:** Busco `Total` y me salen 412 coincidencias.
>
> **Con:** A mí también. Pero la primera es la rutina que se llama `Total`, y me dice en qué clase está.
>
> **Sin:** ¿Y cómo sabe cuál es la primera?
>
> **Con:** Ahora te lo cuento. Pon un café.

## Teoría exprés: el índice invertido

Piensa en el **índice analítico** al final de un libro de cocina: «huevo, 12, 45, 67». No está ordenado por página sino **por palabra**, y cada palabra apunta a los sitios donde aparece. Buscar «huevo» no consiste en leer el libro: consiste en mirar una línea.

Eso se llama un **índice invertido**: en lugar de «esta página contiene estas palabras» (el libro), guardas «esta palabra aparece en estas páginas» (el índice). Es la idea detrás de todos los buscadores, de Google a tu navegador.

MiGuguel usa **FTS5**, el motor de búsqueda de texto que viene dentro de SQLite. Al indexar, trocea el texto de cada línea en **palabras** (los *tokens*) y apunta dónde está cada una. Ojo a un detalle que importa: el índice trata **cada línea como un documento aparte**, así que cuando buscas dos palabras, las dos tienen que estar **en la misma línea**. Al buscar, no lee nada: consulta el índice. Por eso tarda milisegundos aunque haya cuatro millones de líneas.

Dos detalles de cómo trocea, que explican cosas que te van a pasar:

- **No distingue mayúsculas ni acentos.** `LINEA`, `línea` y `Linea` son la misma palabra. No hace falta que te acuerdes de si ibas a escribir `pedido` o `Pedido`, ni de si le pusiste tilde.
- **Una palabra es una secuencia de letras y números.** `Result := Redondear(Result);` son tres palabras: `result`, `redondear`, `result`. Los símbolos como `:=` o `;` no cuentan.

### ¿Y cómo ordena? (El misterio de la primera coincidencia)

Cuando hay muchos resultados, FTS5 los ordena con una puntuación llamada **bm25**. No hace falta entender la fórmula; basta con la idea de fondo, que es de sentido común:

- Una palabra **rara** vale más que una frecuente. Si buscas `Redondear` y esa palabra solo sale en cuatro archivos, esos archivos son «de verdad» sobre eso. Si buscas `Result`, que sale por todas partes, no distingue nada.
- Importa **cuántas veces** aparece y **cuánto texto** hay alrededor: una mención en una línea corta vale más que una en un párrafo enorme.

Además, MiGuguel añade un **bonus cuando la palabra coincide con el nombre de un símbolo** (una rutina o una clase). Por eso los archivos que *definen* algo llamado `Total` suben por encima de los que solo lo *mencionan* en un comentario.

## La magia de las subpalabras

Hay una cosa que ningún buscador de texto clásico hace, y es la que más va a alegrarte el día. Mira esto, sobre el proyecto de demostración:

```
> search_code  query: porcentaje

1 archivos con coincidencias:
C:\Tienda\src\Descuentos.pas
  9: function PorcentajeDescuento(AUnidades: Integer): Integer;   (en PorcentajeDescuento)
  20: function PorcentajeDescuento(AUnidades: Integer): Integer;   (en PorcentajeDescuento)
  36: Result := Redondear(AProducto.PrecioConIva * AUnidades * (100 - PorcentajeDescuento(AUnidades)) / 100, 2);   (en ImporteConDescuento)
```

Buscaste `porcentaje` y MiGuguel te encontró `PorcentajeDescuento`. En ninguna línea aparece la palabra `porcentaje` suelta.

¿Cómo? Porque al indexar parte **cada identificador en sus subpalabras** siguiendo la convención `MayúsculaInicial`:

| Identificador | Se guarda también como |
|---|---|
| `TMiClaseCliente` | `t mi clase cliente` |
| `GetHTTPValue` | `get http value` |
| `mi_variable` | `mi variable` |
| `PorcentajeDescuento` | `porcentaje descuento` |

Así, aunque no sepas cómo se llama exactamente la rutina, *sabes de qué va*, y con una palabra del nombre llegas a ella. Si no recuerdas si era `CalcularImporteConDescuento` o `ImporteConDescuento`, buscas `importe descuento` y da igual.

> **Sin:** Yo busco `Descuento` y no me sale `ImporteConDescuento`.
>
> **Con:** Normal: para tu buscador es otra palabra entera.
>
> **Sin:** ¿Y si me equivoco de nombre?
>
> **Con:** Entonces buscas por lo que *sí* sabes, que es de qué va.

## `search_code`: la ficha

**El problema.** Sabes parte de lo que buscas (una palabra, un fragmento, una idea del nombre) pero no *dónde está*.

**La herramienta.** `search_code` busca en el índice y devuelve archivos con las líneas encontradas y la **rutina que contiene cada línea**. Es la misma búsqueda que la pestaña *Contenido* de la web.

**Argumentos.**

| Argumento | Para qué |
|---|---|
| `query` | Lo que buscas. Admite la sintaxis de abajo. |
| `root` | Limitar a un trabajo. Sin él, busca en todos los visibles. |
| `folder` | Limitar a una carpeta (y lo que hay debajo). |
| `limit` | Cuántos archivos devolver, hasta 20. |
| `mode` | `contenido` (por defecto), `archivos`, `carpetas` o `semantica`. |

**La sintaxis,** pensada para parecerse a la de un buscador web:

| Escribes | Significa |
|---|---|
| `cliente vip` | Las dos palabras **en la misma línea**. |
| `"inherited Create"` | La **frase exacta**. |
| `-test` | **Excluye** los archivos que contienen `test`. |
| `cliente OR pedido` | Una de las dos. |
| `clien*` | **Prefijo**: empieza por `clien`. |
| `raiz:tienda` | Solo el trabajo llamado `tienda`. |
| `dentro:"C:\proyectos\src"` | Esa carpeta y todo lo que hay debajo. |
| `ext:pas` | Solo esa extensión. |
| `archivo:uCliente*` | Por **nombre de archivo**, con `*` y `?`. |
| `carpeta:informes` | Archivos dentro de una carpeta con ese nombre. |
| `sym:Guardar` | Archivos que **definen** el símbolo `Guardar`. |
| `tipo:procedure` | Símbolos de ese tipo (`unit`, `clase`, `function`, `const`...). |

Y se pueden combinar. Esta es de las que más rendimiento da: *«las rutinas que asignan `Result` llamando a `Redondear`, sin contar los tests»*:

```
> search_code  query: "Result :=" Redondear -test

3 archivos con coincidencias:
C:\Tienda\src\Pedidos.pas
  98: Result := Redondear(Result);   (en TPedido.Total)
C:\Tienda\src\Producto.pas
  54: Result := Redondear(FPrecio * 1.21, 2);   (en TProducto.PrecioConIva)
  65: Result := Redondear(FPeso * 2.5, 2);   (en TProductoFisico.GastosDeEnvio)
C:\Tienda\src\Descuentos.pas
  36: Result := Redondear(AProducto.PrecioConIva * AUnidades * (100 - PorcentajeDescuento(AUnidades)) / 100, 2);   (en ImporteConDescuento)
```

Y esta, `sym:Total`, para *«dime qué archivos definen algo llamado `Total`»*, sin ruido de quien solo lo menciona:

```
> search_code  query: sym:Total

1 archivos:
C:\Tienda\src\Pedidos.pas
```

**Cuándo sí.** Casi siempre que empieces algo: es tu primera herramienta de exploración. Cuando recuerdas una palabra, una frase, parte de un nombre.

**Cuándo no.**

- Para saber **quién usa** un identificador de forma fiable (ignorando comentarios y cadenas): `find_usages`, en el siguiente capítulo.
- Para buscar **por lo que significa**, sin saber cómo se llama: capítulo 6.
- Para saber **qué rutina tiene una firma parecida** (`TArray<string>`, `Integer`): `buscar_firma`, también en el siguiente.

## Nombres de archivo y de carpeta: los trigramas

Para buscar por **nombre de archivo o carpeta** (pestañas *Archivos* y *Carpetas*, filtros `archivo:` y `carpeta:`), MiGuguel usa otro truco: los **trigramas**. Un trigrama es un trozo de tres letras seguidas. `Pedidos` se guarda como `ped`, `edi`, `did`, `ido`, `dos`. Buscar `edi` es mirar en una lista y ya.

Ventaja: encuentras un nombre por **cualquier parte** (`dido` encuentra `Pedidos`), no solo por el principio. Limitación honesta: **con menos de tres letras no hay trigramas**, y MiGuguel recurre a buscar por subcadena, que es más lento. Ya lo avisa el manual: a partir de tres, es más rápido.

## Errores típicos

| Te pasa | Casi seguro |
|---|---|
| Buscas algo que acabas de escribir y no sale | El índice va por detrás de tu editor. `estado_indice` y reindexa (capítulo 3). |
| Salen demasiados resultados | Añade una segunda palabra (en la misma línea), o `-test`, o `raiz:`/`dentro:` para acotar. |
| Buscas dos palabras que sabes que están en el archivo y no sale nada | Las palabras de una búsqueda tienen que estar **en la misma línea**: el índice guarda cada línea por separado. Busca solo la más rara y mira el archivo, o usa `sym:` (por ejemplo, `sym:ImporteConDescuento`). |
| Buscas `Total` y salen también `ImporteTotal` y `TotalGeneral` | Es el efecto de las subpalabras. Para el identificador exacto, usa `sym:Total` o `find_usages` (capítulo 5). |
| Una frase entre comillas no sale | Las comillas piden las palabras **seguidas**. Los símbolos que haya entre ellas (`:=`, `(`) y las mayúsculas no cuentan: si no sale, es que hay otra palabra en medio. |
| «No hay resultados» de un archivo que existe | Su extensión no está entre las del trabajo, o está excluido: `configuracion_trabajo` (capítulo 3). |

## Lo que has aprendido

- Un **índice invertido** convierte «leer miles de archivos» en «mirar una lista».
- Se busca sin acentos ni mayúsculas, y los identificadores `MayúsculaInicial` se parten en **subpalabras**: busca por lo que sabes del nombre.
- El **ranking** premia las palabras raras y los nombres que coinciden con un símbolo.
- Cada línea llega con **la rutina que la contiene**: no tienes que abrir nada para saber dónde estás.

En el próximo capítulo, lo que `search_code` no hace bien: saber **quién usa** algo, con exactitud, y buscar por la forma de una rutina.
