# 10. Llamadas y herencia

*Dos mapas más finos que el de dependencias: quién llama a quién (rutinas) y quién hereda de quién (clases).*

![Llamadas y herencia](imagenes/cap10.svg)

En el capítulo anterior mirabas **unidades**: cajas grandes. Ahora bajas un nivel: **rutinas** (qué llama a qué) y **clases** (de quién heredan). La pregunta de fondo es la misma, *¿qué toca qué?*, pero con más detalle, y por tanto con más ocasiones de darte una sorpresa.

> **Sin:** Para saber qué hace `Total`, miro `Total`. Y luego lo que llama. Y luego lo que llama lo que llama.
>
> **Con:** ¿Hasta dónde?
>
> **Sin:** Hasta que me aburro.
>
> **Con:** Yo hasta el nivel que le digo. Después me aburro con criterio.

## Teoría exprés: dos tipos de «depende»

Hay dos maneras de que un trozo de código dependa de otro, y conviene no mezclarlas:

- **Llamar.** La rutina `Total` *llama* a `Redondear`: durante su ejecución, salta a ella. Es una relación **entre rutinas**, y cambia cada vez que escribes una línea.
- **Heredar.** La clase `TProductoFisico` *hereda de* `TProducto`: recibe todo lo suyo (campos, métodos) y puede cambiarlo. Es una relación **entre clases**, mucho más **fuerte y más estable**: es una afirmación de identidad («un producto físico *es un* producto»), no un uso puntual.

Una analogía de la vida: **llamar es pedirle algo a un vecino; heredar es ser hijo de tus padres.** Con el vecino te puedes llevar mal y cambiar de vecino. Con los padres, la cosa es más seria. Por eso, cuando alguien cambia una clase base, **todas las clases hijas se enteran** (aunque no quieran).

## `diagrama_llamadas`: el árbol de llamadas

**El problema.** Quieres entender una rutina de verdad: no solo qué hace, sino **qué necesita para hacerlo**, en cascada. Ir abriendo una a una cada rutina que llama es lento y se te acaba la memoria.

**La herramienta.** `diagrama_llamadas` dibuja el **árbol de llamadas** de una rutina como un **diagrama Mermaid**, hasta la profundidad que le pidas (de 1 a 6 niveles, por defecto 2).

> **¿Qué es Mermaid?** Un lenguaje de texto para describir diagramas. Escribes «A llama a B» y un visor lo dibuja. Lo entienden GitHub y muchas herramientas de Markdown (la web de MiGuguel dibuja su propia versión). Y, como es texto, **una IA puede leerlo y razonar sobre él** sin necesidad de ver una imagen.

```
> diagrama_llamadas  name: TPedido.Total  depth: 3

flowchart TD
  n1 --> n2
  n1 --> n3
  n2 --> n3
  n2 --> n4
  n2 --> n5
  n4 --> n3
  n1["TPedido.Total"]
  n2["ImporteConDescuento"]
  n3["Redondear"]
  n4["TProducto.PrecioConIva"]
  n5["PorcentajeDescuento"]
```

(En la salida real va dentro de un bloque ` ```mermaid `, para que se pinte directamente.) Léelo como una cascada:

- `TPedido.Total` llama a `ImporteConDescuento` **y** a `Redondear`.
- `ImporteConDescuento` llama a `Redondear`, a `TProducto.PrecioConIva` y a `PorcentajeDescuento`.
- `TProducto.PrecioConIva` llama también a `Redondear`.

Con eso ves algo que leyendo el código línea a línea no se ve: **`Redondear` se llama desde tres sitios distintos dentro del mismo cálculo.** Es el centro del cálculo del pedido.

![Llamadas de TPedido.Total](generado/paginas/llamadas.png)

**La versión web** (`/llamadas`) lo dibuja sin que escribas nada: eliges un trabajo, una unidad, una rutina y los niveles, pulsas *Dibujar*, y **pulsando cualquier rutina del dibujo** pasas a ver su propio árbol. Es la forma de «navegar» por un cálculo.

**Cuándo sí.**

- Para entender una rutina que **no escribiste tú**.
- Para saber el **alcance real** de un cambio: lo que llama una rutina es lo que puede romperla.
- Para **explicarle una rutina a una IA** sin pegar el código.

**Cuándo no, y la salvedad que está en la propia descripción:** *«las llamadas se resuelven por nombre: si dos clases tienen un método igual, se mezclan»*. MiGuguel no sabe de qué **clase** es el objeto sobre el que llamas; solo ve el nombre. En la tienda, `GastosDeEnvio` existe en tres sitios (`TProductoFisico`, `TProductoFragil` y `TPedido`), y un diagrama que pase por ahí **mezcla los tres**. Mira siempre si el nombre es único antes de fiarte de una flecha.

> **Con:** El diagrama me dice a qué *puede* llamar. No a qué llama de verdad en cada ejecución.
>
> **Sin:** ¿Y eso para qué sirve?
>
> **Con:** Para saber hasta dónde mirar, que es la mitad del problema.

## `arbol_clases`: el árbol genealógico

**El problema.** Tienes una clase base, `TProducto`, y quieres saber **quién hereda de ella** antes de tocarla. O al revés: llegas a una clase y quieres saber de quién viene.

**La herramienta.** `arbol_clases` devuelve el **árbol de herencia** de las clases de un trabajo: cada clase con su archivo y su línea, **bajo su padre**. Una clase cuyo padre no está indexado sale como raíz.

```
Árbol de clases: 8 clases, 5 con padre indexado o declarado.

TProducto · C:\Tienda\src\Producto.pas:8
  └ TProductoDigital · C:\Tienda\src\Producto.pas:33
  └ TProductoFisico · C:\Tienda\src\Producto.pas:20
    └ TProductoFragil · C:\Tienda\src\Producto.pas:28

Clases sin padre en el índice y sin hijos (4), por el padre que declaran. Su archivo y su línea: search_code con «sym:Nombre».
- TObject, sin declararlo (2): TCliente, TPedido
- FormaPedido: TFormaPedido (1): TFormaPedido
- TForm (1): TFormaPedido
```

Qué cuenta, leyéndolo bien:

- **Un árbol:** `TProducto` tiene dos hijas (`TProductoDigital` y `TProductoFisico`) y una nieta (`TProductoFragil`, hija de la física).
- **Las sueltas van aparte**, agrupadas por el padre que declaran. `TCliente` y `TPedido` no declaran ninguno, así que heredan de `TObject`. En un proyecto grande son la mayoría, y mezcladas con los árboles no dejaban ver nada.
- **`TFormaPedido` hereda de `TForm`**, que es de la VCL y no está en tu código: MiGuguel lo **nombra**, pero no puede dibujar lo que no ha indexado. (Y sale dos veces porque la declaran dos archivos: el `.dfm` y el `.pas`.)

![Árbol de TProductoFisico](generado/paginas/arbol-clases.png)

**La versión web** (`/arbol-clases`) dibuja el grafo de una clase: **a la izquierda las que heredan de ella, en el centro ella, a la derecha su padre**; si el padre no está indexado, sale atenuado y sin enlace. Y pulsando cualquier clase se abre su propio grafo. Hay además un modo *«clases con al menos N hijos»*, que enseña las clases más heredadas, y el árbol completo en texto, plegado.

**Cuándo sí.**

- Antes de **cambiar una clase base**: todas las hijas heredan el cambio.
- Para ver **de un vistazo la jerarquía** de un proyecto que no conoces.
- Para ver las clases **más heredadas**, que suelen ser el esqueleto del proyecto.

**Un requisito.** El padre de una clase solo se conoce si el trabajo se indexó con la versión actual del analizador de Pascal. Si no, la herramienta avisa («hay que reindexar») y tienes la herramienta `reanalizar_codigo` del capítulo 3.

## Un árbol real: 4156 clases

Probar esto en la tienda es fácil. Probarlo en un proyecto de verdad es otra cosa. Uno de los trabajos de este MiGuguel tiene **4156 clases**, **372 de ellas con al menos dos hijas**. Y entre ellas está `TRemotable`, una clase base del soporte de servicios web de Delphi, de la que cuelgan **427 hijas**.

Un grafo con 427 hijas no cabe en una pantalla. La página enseña **16** y avisa: *«… y 411 más»*. Es un detalle de diseño pequeño con una moraleja grande: **un buen mapa decide qué *no* dibujar.**

Otro detalle, descubierto mirando ese árbol: hay clases hijas que se llaman **igual** en unidades distintas, y en el grafo parecían la misma. La solución fue añadir la **unidad** al nombre cuando se repite. Se comprobó con un proyecto de prueba que tenía una `Address` en tres unidades: el grafo pasó a mostrar `Address · ServicioClientes` y `Address · ServicioPedidos`. Y un límite que quedó a la vista: **el enlace de cada una sigue yendo por nombre**, así que al pulsarlas se abre la primera clase llamada `Address`, no la de esa unidad concreta. Se documentó como límite conocido en lugar de esconderlo.

## `relaciones`: quién nombra a quién, y dónde

El árbol de clases cuenta la herencia. `/relaciones` cuenta otra cosa: qué clase **nombra** a cuál en su código, sin contar quién hereda de quién. Un campo de tipo `TOtra` dentro de `TUsa` es una relación, y una llamada `TOtra.Create` en la implementación de un método también.

Al elegir una clase, aparece el grafo: a la izquierda las que la nombran y a la derecha las que ella nombra. Debajo, el apartado **«Dónde se nombran»** enseña las líneas del código donde aparece cada una, con su número y su texto. Así no hace falta abrir el archivo para ver el uso. Se muestran hasta 8 clases por lado y 6 líneas por clase; lo que queda fuera se cuenta al final.

El texto se lee del archivo en el momento de abrir la página. Si cambiaste el archivo desde la última indexación, la línea puede no coincidir, y la página lo dice.

Arriba va además la **composición**: qué clases guarda dentro la que has elegido (en un campo que se queda con una instancia) y cuáles la guardan a ella. Es la diferencia entre «la menciona» y «la tiene»: un pedido *menciona* a un cliente, pero *tiene* sus líneas. Si vas a cambiar cuándo se crea o se libera un objeto, mira esta parte y no la otra.

## Qué *no* está en este capítulo

Dos cosas que a veces se confunden con estas, y que verás más adelante:

- **«Cadenas heredadas»** (`cadenas_heredadas`) no tiene nada que ver con herencia de clases: son los **tipos de cadena antiguos** (`AnsiString`, `WideString`) que quedan en un código viejo. Es una herramienta de calidad, y está en el capítulo 16.
- **El historial de cambios de una firma** es `rastro_rutina`, que viste en el capítulo 5.

## Resumen para llevar

| Quieres saber… | Pregunta a… |
|---|---|
| Qué necesita una rutina para funcionar, en cascada | `diagrama_llamadas` (y `/llamadas`) |
| Qué clase guarda a cuál, y dónde se nombran | `/relaciones` |
| Quién hereda de una clase, y de quién hereda ella | `arbol_clases` (y `/arbol-clases`) |
| Cuáles son las clases más heredadas | `/arbol-clases`, «clases con al menos N hijos» |

Y dos reglas para no fiarte de más: **las llamadas se resuelven por nombre, así que mira que sea único**, y **una clase cuyo padre no está indexado sale como raíz**, aunque en realidad cuelgue de otra.

Con esto cierras el bloque de **estructura**: dependencias entre unidades, llamadas entre rutinas y herencia entre clases. Falta una pieza que casi todo proyecto tiene y casi ningún mapa muestra: **los datos**.
