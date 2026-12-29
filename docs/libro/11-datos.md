# 11. Los datos: el SQL escondido y los archivos que no son código

*Casi todo proyecto tiene una base de datos, y casi ningún mapa del código la enseña. Una herramienta, una regla y un poco de teoría de por qué el SQL dentro del código es deuda disfrazada.*

![Los datos: el SQL escondido y los archivos que no son código](imagenes/cap11.svg)

Cierras la parte de *entender* con la pieza que más sorpresas da: **los datos**. Porque el código no vive solo: lee y escribe tablas, y esas tablas son, en la práctica, **parte de la interfaz de tu programa** (si renombras una columna, se rompe).

> **Sin:** Necesito cambiar el nombre de la tabla `pedidos`.
>
> **Con:** ¿Dónde se usa?
>
> **Sin:** Pues... busco `pedidos` en el código.
>
> **Con:** Y te salen la variable `pedidos`, el comentario de «pedidos pendientes», la carpeta `pedidos` y, con suerte, la consulta.
>
> **Sin:** Con suerte.

## Teoría exprés: por qué el SQL dentro del código es una trampa

Cuando escribes esto:

```pascal
LConsulta.Open('SELECT id, fecha, total FROM pedidos WHERE cliente_id = ' + IntToStr(AClienteId));
```

**el compilador no ve una consulta: ve un texto.** Para él, `'SELECT id, fecha, total FROM pedidos ...'` es lo mismo que `'Hola, mundo'`. No comprueba que la tabla exista, ni que `fecha` sea una columna, ni que la sintaxis esté bien. Todo eso se descubre **cuando el programa corre y llega a esa línea**: en el peor caso, en producción, un martes.

Eso tiene tres consecuencias que se repiten en todos los proyectos:

1. **Un cambio en la base de datos rompe el código sin avisar.** Renombras una columna: el compilador no protesta, y la consulta falla cuando alguien pulsa un botón.
2. **No hay forma sencilla de saber qué código toca una tabla.** La búsqueda de texto te da ruido. El IDE no lo indexa.
3. **Armar el SQL con `+` es peligroso.** Si el texto del usuario entra en la consulta, un nombre como `O'Brien` rompe la comilla; uno malicioso (`'; DROP TABLE ...`) puede hacer cosas peores. Eso se llama **inyección SQL**, y la defensa es siempre la misma: **parámetros**, no concatenación.

Lo bueno es que, *como todo esto son textos dentro de un archivo*, un indexador puede encontrarlos. Es lo que hace la herramienta de este capítulo.

## `tablas_sql`: qué tablas toca el código

**El problema.** Quieres saber **qué tablas usa tu programa**, cuánto las lee, cuánto las escribe y **desde dónde**. Es el mapa de datos que no tiene nadie.

**La herramienta.** `tablas_sql` recorre el código y lista las **tablas nombradas en las consultas SQL**, con cuántas **lecturas** y **escrituras** hay de cada una y dónde.

```
> tablas_sql

Tablas nombradas en el código (lecturas y escrituras):
- lineas: 0 lecturas, 1 escrituras · C:\Tienda\src\Datos.pas:36
- pedidos: 1 lecturas, 0 escrituras · C:\Tienda\src\Datos.pas:28
```

Dos tablas en la tienda: `pedidos` se **lee** en la línea 28 (el `SELECT`) y `lineas` se **escribe** en la 36 (el `INSERT`). Si mañana tienes que renombrar `pedidos`, ya sabes que **hay una sola consulta que cambiar**, y dónde.

Con un proyecto grande, la herramienta devuelve un panorama que ningún IDE te da. Este es el del propio MiGuguel (61 líneas; las primeras):

```
- archivos: 176 lecturas, 12 escrituras · ...MiGuguel.Busqueda.Analisis.pas:109; ...
- simbolos: 90 lecturas, 5 escrituras · ...
- trabajos: 67 lecturas, 19 escrituras · ...
- carpetas: 42 lecturas, 10 escrituras · ...
- fragmentos: 31 lecturas, 4 escrituras · ...
- embeddings: 28 lecturas, 3 escrituras · ...
```

Es la **radiografía de la base de datos vista desde el código**: la tabla `archivos` se lee 176 veces y se escribe en 12 sitios; casi todo el resto del programa gira alrededor de ella. Eso es información valiosa antes de tocar el esquema.

> **Con:** Mira esto: `archivos`, 176 lecturas. Si algún día cambia su estructura, ya sé que hay 176 sitios que revisar.
>
> **Sin:** Eso suena a una pesadilla.
>
> **Con:** Sería una pesadilla *sin saberlo*. Sabiéndolo, es una tarde.

**Cuándo sí.**

- Antes de **cambiar el esquema** (renombrar, dividir o borrar una tabla o una columna).
- Para **entender un proyecto ajeno** por la parte de datos: las tablas con más escrituras son el corazón del modelo.
- Para detectar **tablas que el código ya no usa** (y quizá ya no hacen falta).

**Cuándo no, y las limitaciones honestas.** Solo ve el SQL **escrito en cadenas dentro del código**. Si tus consultas están en archivos `.sql` aparte, en un procedimiento almacenado o las construye un ORM, la herramienta no las ve (para ella no existen). Y a veces ve de más: en el listado real de MiGuguel aparece una «tabla» llamada `class`, con *0 lecturas y 60 escrituras*. No es una tabla: es un texto del código (casi seguro HTML generado por la web) que la heurística confundió con una sentencia. **Es una pista, no un veredicto.** Cuando salga un nombre que no reconoces, mira la línea antes de preocuparte.

## La regla que acompaña: SQL armado con `+`

La herramienta anterior dice **qué** tablas hay. Hay otra, la regla **R2** de `reglas` (la veremos en el capítulo 19), que dice **cómo** está escrito el SQL. Sobre la tienda:

```
[R2] aviso C:\Tienda\src\Datos.pas:28: LConsulta.Open('SELECT id, fecha, total FROM pedidos WHERE cliente_id = ' + IntToStr(AClienteId));
[R2] aviso C:\Tienda\src\Datos.pas:36: AConexion.ExecSQL('INSERT INTO lineas (pedido_id, producto_id, unidades) VALUES (' + IntToStr(APedidoId) + ', ' +
```

Las mismas dos líneas que `tablas_sql`, vistas desde otro ángulo: **las dos arman el SQL concatenando**. Aquí lo que se concatena son enteros (`IntToStr`), que no se pueden inyectar; por eso es un **aviso** y no un error. La regla del proyecto lo dice claro: *el texto del usuario nunca se concatena en SQL; se usan parámetros `?`*, y solo los enteros pueden ir literales. Que la herramienta lo marque igual está bien: es una heurística que **te obliga a mirar**, y a veces lo que miras es correcto.

## Dos historias del SQL de este proyecto

El SQL de MiGuguel también ha dado guerra. Dos casos reales, de los que figuran en las reglas del propio proyecto:

- **«Un `TFDQuery` por consulta».** Reutilizar un mismo objeto de consulta para dos consultas con **distinto número de parámetros** daba errores raros: listas de campos vacías sin ningún error, o un `List index out of bounds (0)`. Fue la causa real de un fallo en la búsqueda por nombre, y volvió a aparecer después en **otras dos herramientas** (`documentacion_huerfana` y `explicar_error`). Moraleja: *una regla escrita en la documentación no impide el mismo fallo dos veces; un test sí.*
- **El `LIMIT` con parámetro que no devolvía filas.** En una combinación concreta, `LIMIT ?` no devolvía ninguna fila; con el número escrito en el texto sí. Por eso en ese código el tamaño del lote va literal. Un ejemplo de por qué la regla dice «los enteros *sí* pueden ir literales».

## Cuando los datos no son una base de datos

Dos tipos de «datos» más, que MiGuguel también sabe leer:

**Hojas y CSV: `analizar_estructuras`.** Uno de los trabajos de este MiGuguel indexa 110 archivos CSV, TSV y XLSX. La pregunta ahí no es de tablas SQL, sino: *¿cuántos tipos de archivo distintos hay, aunque los nombres no digan nada?* La herramienta agrupa los archivos por la **forma de sus columnas** (lee solo la cabecera) y no cambia nada. La respuesta: **9 estructuras distintas**, la mayor con 42 archivos de catorce columnas iguales. Lo que parecían 110 archivos sueltos eran en realidad nueve plantillas, y es fácil encontrar el que tiene una columna de más. (En el libro no se reproduce el listado: los nombres de archivo de ese trabajo son de clientes.)

**Documentos: entidades.** Con la semántica activada (`SemanticaActiva=1`) y `EntidadesActivas=1` en `MiGuguel.ini`, el modelo de chat lee los documentos `md`, `txt` y `docx` al indexar y extrae las **entidades** que aparecen (personas, sistemas, organizaciones, conceptos) con sus **relaciones** («Ada Lovelace programó Motor Analítico»). La página **Entidades** (`/entidades`) busca por nombre y te dice en qué documento aparece cada una. Tres cosas que debes saber: solo analiza **los primeros 48 000 caracteres** de cada documento, es **lento** (como los resúmenes), y está **desactivado por defecto**. Actívalo solo si de verdad tienes documentos que mapear.

## Resumen para llevar

| Quieres saber… | Usa… |
|---|---|
| Qué tablas toca el código, y dónde | `tablas_sql` |
| Qué consultas arman el SQL con `+` | `reglas` (R2), capítulo 19 |
| Qué plantillas de datos hay entre muchos CSV | `analizar_estructuras` |
| Qué personas o sistemas aparecen en tus documentos | `/entidades` (opcional) |

Y la regla de fondo: **el SQL dentro del código es texto que el compilador no ve.** Que lo vea tu indexador es lo que lo convierte, de un riesgo invisible, en una lista.

Con esto termina la **parte 3: entender**. Ya sabes orientarte (capítulo 8), seguir las dependencias (9), las llamadas y la herencia (10) y los datos (11). En la **parte 4** cambia el verbo: ahora vas a **cambiar** código, y las herramientas que te importan son las que te dicen **qué rompes antes de romperlo**.
