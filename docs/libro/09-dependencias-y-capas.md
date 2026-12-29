# 9. Dependencias y capas

*La pregunta que más se le hace a MiGuguel: «¿qué usa qué?». Con teoría de grafos para gente que tiene prisa.*

![Dependencias y capas](imagenes/cap09.svg)

Hay un número que lo dice todo. La primera vez que se midió qué herramientas se usaban, la más llamada fue **`unit_dependencies`**: 497 llamadas. Más que buscar, más que leer. Y no es casualidad: casi cualquier decisión sobre código (¿puedo borrar esto?, ¿dónde lo muevo?, ¿qué rompo?) termina en la misma pregunta: **¿quién depende de quién?**

> **Sin:** Quiero mover una rutina a otra unidad.
>
> **Con:** ¿Quién la usa?
>
> **Sin:** Eso lo miro cuando la mueva.
>
> **Con:** Cuando la muevas ya lo estás mirando con el compilador, a las seis de la tarde, línea a línea.

## Teoría exprés: un proyecto es un grafo

Dibuja cada unidad como una caja. Si la unidad `A` tiene `uses B`, dibuja una flecha de `A` a `B`. Lo que sale es un **grafo**: cajas y flechas. No hace falta más matemática.

Con ese dibujo salen tres ideas que usarás todo el capítulo:

- **Acoplamiento.** Cuántas flechas entran y salen de una caja. Una unidad con **muchas flechas de entrada** es muy *usada*: tocarla afecta a muchos. Una con **muchas de salida** *depende de mucho*: cualquier cambio de otras la puede romper. La que tiene las dos cosas es **el centro del proyecto**, para bien y para mal.
- **Ciclo.** Si de `A` se puede llegar a `B` siguiendo flechas, y de `B` a `A`, hay un ciclo: dos unidades que no se entienden la una sin la otra, como dos personas que se han prestado las llaves de casa. Delphi **no te deja compilar** un ciclo entre las cláusulas `uses` de la `interface`; entre las de `implementation` sí. Por eso los ciclos se van colando: *compilan*, así que nadie los ve.
- **Capas.** Un buen proyecto se parece a un edificio: la planta baja no sabe que existe el ático. Las unidades de abajo (acceso a datos, utilidades) **no deberían usar** a las de arriba (pantallas, informes). Si lo hacen, el edificio se sostiene de arriba, y cualquier cambio arriba lo hace temblar.

Con eso en la cabeza, cinco herramientas lo cuentan.

## `unit_dependencies`: qué usa y quién la usa

**El problema.** Vas a tocar `Pedidos`. Necesitas saber qué necesita para existir (lo que usa) y qué la necesita a ella (quién la usa).

**La herramienta.** Dice las dependencias de una unidad según las cláusulas `uses` indexadas: qué **usa** (separando `interface` e `implementation`) y quién la **usa**. Y **avisa de las dependencias circulares directas**.

```
> unit_dependencies  unit: Pedidos

Pedidos usa:
  Producto (interface)
  System.Generics.Collections (interface)
  Clientes (implementation)
  Descuentos (implementation)
  Redondeo (implementation)
  System.SysUtils (implementation)

La usan:
  Clientes (interface)
  FormaPedido (interface)
  PruebasPedidos (implementation)
  Tienda.dpr (programa)

Dependencia circular directa con Clientes.
```

Léela con calma: es una radiografía.

- **Usa seis cosas**, cuatro del proyecto y dos de la RTL. Nota que *`Clientes`* aparece en la sección de `implementation`.
- **La usan cuatro**, entre ellas el programa principal (`Tienda.dpr`) y las pruebas.
- Y la última línea: **`Clientes` usa `Pedidos` (en su `interface`) y `Pedidos` usa `Clientes` (en su `implementation`).** Es un ciclo legal para el compilador y un problema para ti.

**Cuándo sí.** Antes de mover, partir o borrar una unidad. Es la herramienta con la que cualquier otra se vuelve más segura.

**Cuándo no, o con cuidado.** Solo ve las cláusulas `uses`: no sabe si de verdad *llamas* a algo de la unidad que has importado. Una unidad puede estar en el `uses` y no usarse (un `uses` que sobra); eso lo veremos en la parte de calidad.

![Dependencias de Pedidos](generado/paginas/dependencias.png)

La versión web (`/dependencias`) dibuja ese grafo: a la izquierda quién la usa, a la derecha lo que usa, **y los ciclos en rojo**. La captura de arriba es la de `Pedidos`: el ciclo con `Clientes` salta a la vista.

## `camino`: ¿por qué llego hasta ahí?

**El problema.** Dices «`Clientes` no debería saber nada de `Redondeo`». Pero compilan juntas. ¿Por dónde se tocan?

**La herramienta.** `camino` calcula la **cadena de dependencias más corta** entre dos unidades. Si no hay camino, lo dice (y no es un error).

```
> camino  from: Clientes  to: Redondeo

Camino de 2 saltos: Clientes → Pedidos → Redondeo
```

`Clientes` llega a `Redondeo` pasando por `Pedidos`. Es una respuesta pequeña con una consecuencia grande: si alguien quiere desacoplar `Clientes` de `Redondeo`, ya sabe **qué eslabón tendría que cortar**.

**Cuándo sí.** Para entender un acoplamiento *antes* de proponer cambiarlo. Es la respuesta a «¿por qué esto depende de aquello?».

## `acoplamiento`: dónde se propaga un cambio

**El problema.** No sabes por dónde empezar a limpiar. ¿Cuáles son las unidades más peligrosas de tocar?

**La herramienta.** Lista las **unidades más acopladas**, de más a menos: cuántas la usan y cuántas usa ella.

```
1. Pedidos: la usan 3, usa 6
2. Descuentos: la usan 1, usa 3
3. Producto: la usan 3, usa 1
4. PruebasPedidos: la usan 0, usa 4
5. Redondeo: la usan 3, usa 1
6. FormaPedido: la usan 0, usa 3
7. Clientes: la usan 1, usa 1
8. Datos: la usan 0, usa 2
9. Formato: la usan 0, usa 1
```

Mira las dos columnas como un médico mira una analítica. **`Pedidos`** está arriba en las dos: la usan tres y usa seis; es el corazón de la tienda y, por tanto, el sitio donde un cambio se propaga más. **`Redondeo`** y **`Producto`** son muy usadas pero usan poco: son **cimientos** (buenos: estables y reutilizables). **`PruebasPedidos`** y **`FormaPedido`** no las usa nadie pero usan mucho: son **hojas** (también normal: están en la punta).

**Cuándo sí.** Para elegir *dónde tener más cuidado*, o dónde invertir en tests primero. Si dudas, empieza por la que sale primera.

## `mapa_capas`: el edificio, en pisos

**El problema.** Quieres ver el proyecto **ordenado por niveles**, no como una maraña de flechas.

**La herramienta.** `mapa_capas` ordena las unidades **de las que nadie usa a las que dependen de otras**, y marca los **ciclos**. La capa 0 es la de arriba (lo que nadie usa); la última, la de abajo (lo que usan todas).

```
16 unidades, 22 dependencias, 1 grupos en ciclo.
Capa 0: Datos FormaPedido Formato PruebasPedidos
Capa 1: Clientes* DUnitX.TestFramework FireDAC.Comp.Client Pedidos* Vcl.Forms Vcl.StdCtrls
Capa 2: Descuentos System.Generics.Collections
Capa 3: Producto System.SysUtils
Capa 4: Redondeo
Capa 5: System.Math
* = parte de un ciclo de dependencias.
```

![Mapa de capas de Tienda](generado/paginas/mapa.png)

Las dos marcas `*` son las unidades del ciclo, y en la versión web (`/mapa`) las flechas del ciclo salen **en rojo**. Fíjate también en una cosa: dice *16 unidades* y Tienda tiene 11 de verdad. **Las otras cinco son de la RTL y de librerías** (`System.Math`, `Vcl.Forms`...): el grafo las incluye porque alguien las usa. Útil para ver *de qué* se cuelga tu código; ruidoso si solo quieres tus unidades. Y un detalle visual: cuando hay muchas unidades en una capa, el dibujo es más ancho que la pantalla y se desplaza.

**Cuándo sí.** Para ver la forma general, y para detectar ciclos **indirectos** (de tres, cuatro, cinco unidades), que `unit_dependencies` no ve porque solo avisa de los directos.

## `capas`: la otra herramienta, que no es esta

Aquí hay una trampa de nombres, y mejor que la conozcas ya: **`capas` y `mapa_capas` no son lo mismo.**

- **`mapa_capas`** *deduce* los niveles a partir del grafo, para **cualquier** proyecto.
- **`capas`** comprueba una **arquitectura con reglas fijas**: unas capas con un orden y la regla *«una capa puede usar las de abajo, nunca al revés»*.

Y esas capas fijas, hoy, son las **del propio MiGuguel**: `Web > Busqueda > Semantica > Indexador > Parsers > Datos > Nucleo`, y la capa de una unidad es **el segundo segmento de su nombre** (`MiGuguel.Datos.Conexion` está en `Datos`). Mira lo que dice sobre la tienda:

```
Orden de capas (de la superior a la inferior): Web > Busqueda > Semantica > Indexador > Parsers > Datos > Nucleo.
Una capa puede usar las que están por debajo, nunca al revés.
Dependencias entre capas:
- ninguna entre capas indexadas.
Infracciones: 0.
```

«Cero infracciones» no significa que `Tienda` esté bien: significa que **ninguna unidad de Tienda pertenece a esas capas**, y la herramienta no tiene nada que comprobar. (La página `/capas` lo dice sin rodeos: *«todavía no hay dependencias indexadas»*.) Es una buena herramienta para proyectos que sigan esa convención de nombres, y hoy no es genérica. Te lo cuento porque es exactamente el tipo de cosa que descubres al probar de verdad.

**Cuándo sí.** En MiGuguel, o en un proyecto cuyas unidades se llamen `Proyecto.Capa.Nombre`. En el resto, `mapa_capas`.

## Las reglas de capas de tu proyecto: `/reglas-arquitectura`

`capas` lleva escritas las reglas de MiGuguel. Las tuyas van en un archivo de texto en la raíz del trabajo, `reglas-arquitectura.txt`, una por línea:

```
# reglas de este proyecto
Datos -> Web
Parsers -> Busqueda
```

Cada línea es «Desde -> Hacia» y significa «esto está **prohibido**». Sin punto, compara con el segundo segmento del nombre de la unidad; con punto, con el prefijo completo. La página `/reglas-arquitectura` lee el archivo, mira en el índice quién usa a quién y te dice qué unidades incumplen cada regla. Si el archivo no existe, explica cómo crearlo.

## `unidades_fuera_de_lugar`: la que no pega con sus vecinas

Para cuando un proyecto ha crecido y hay cosas guardadas en el cajón equivocado: señala **unidades de una carpeta cuyo resumen no se parece al de las demás** y propone dónde encajarían mejor. Trabaja con los resúmenes y los embeddings del capítulo 6, así que necesita que estén generados. Solo lee.

## Una historia real: el ciclo de cinco

Entre los commits de este proyecto hay uno con este mensaje:

> *«Rompe el ciclo Aplicacion → Gestor → Motor → Registro → Sqlite → Aplicacion»*

Cinco unidades, cada una usando a la siguiente, y la última usando a la primera. **Ningún ciclo directo** (así que `unit_dependencies` no lo habría marcado sobre cada una); aparecía solo mirando el conjunto, que es lo que hace `mapa_capas`. Se rompió, y para que no vuelva a ocurrir hay un script (`comprobar-ciclos.ps1`) que forma parte de la comprobación completa antes de cada commit. Con 431 unidades, su respuesta sigue siendo *«ninguno»*.

> **Sin:** ¿Y si mi proyecto tiene ciclos?
>
> **Con:** Entonces lo primero es ponerles nombre. Ya has visto cómo.
>
> **Sin:** ¿Y lo segundo?
>
> **Con:** Que no empeore. Se hace con una regla en la comprobación antes de cada commit. Lo verás en la parte 5.

## Resumen para llevar

| Quieres saber… | Pregunta a… |
|---|---|
| Qué usa una unidad y quién la usa | `unit_dependencies` (y `/dependencias`) |
| Por qué una unidad llega hasta otra | `camino` |
| Dónde se propaga más un cambio | `acoplamiento` |
| La forma general en pisos, y los ciclos | `mapa_capas` (y `/mapa`) |
| Si se respetan unas capas fijas | `capas` (hoy, las de MiGuguel) |
| Si se cumplen las reglas de tu proyecto | `/reglas-arquitectura` |
| Qué unidad está en la carpeta equivocada | `unidades_fuera_de_lugar` |

Y la lección de fondo: **un ciclo compila, así que nadie lo ve hasta que alguien lo busca.** En el siguiente capítulo, dos mapas más finos: quién **llama** a quién, y quién **hereda** de quién.
