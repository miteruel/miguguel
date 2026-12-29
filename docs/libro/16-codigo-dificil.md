# 16. Código difícil: olores, deuda y rutinas que dan miedo

*Herramientas para encontrar lo que hace que un proyecto cueste de mantener, y un recordatorio constante: un aviso no es un hallazgo hasta que lo has mirado.*

![Código difícil: olores, deuda y rutinas que dan miedo](imagenes/cap16.svg)

Empieza la **parte 5: mantener limpio**. En las partes anteriores buscabas, entendías y cambiabas *algo concreto*. Ahora das un paso atrás y te haces una pregunta más incómoda: **¿qué parte de este proyecto se va a poner en mi contra?**

> **Sin:** Mi código está limpio.
>
> **Con:** ¿Cuántas rutinas tiene de más de doscientas líneas?
>
> **Sin:** ...Una. Pero es especial.
>
> **Con:** Siempre lo es.

## Teoría exprés: olores y deuda

Hay dos palabras que se repiten en este mundo y que conviene tener claras.

- **Olor de código** (*code smell*). Un patrón que **no es un error** (el programa funciona) pero **huele mal**: sugiere que algo está mal diseñado, aunque no falle hoy. Una rutina enorme, un bloque de código comentado, un `try ... except end` que se traga los errores, un nombre como `Datos` o `Aux`. Ninguno rompe nada; todos hacen el siguiente cambio más difícil.
- **Deuda técnica.** La metáfora es del dinero: cada atajo es un **préstamo**. Te permite entregar hoy, pero **pagas intereses**: cada cambio posterior cuesta un poco más. Si no amortizas, los intereses acaban comiéndose todo el tiempo y el proyecto se queda parado «porque cualquier cambio rompe algo».

Las herramientas de este capítulo detectan olores. No te dicen «esto está mal»: te dicen **«aquí huele; mira»**. Y esa distinción es la lección más importante del capítulo.

Un ejemplo real. La primera vez que se hizo una auditoría del propio MiGuguel, una de las herramientas (`aridad_llamadas`) devolvió **62 avisos**. Se revisaron uno a uno, y **ninguno era un error**: la herramienta contaba como argumentos las comas que había dentro de cadenas, de arrays y de genéricos. Un aviso falso no es un drama; el drama es **no mirarlo** y cambiar código por un aviso que no era real. Volveremos a esto al final.

## `codigo_dificil`: las rutinas que dan miedo

**El problema.** Quieres saber qué rutinas serían **más peligrosas de tocar**, no solo las más largas.

**La herramienta.** `codigo_dificil` puntúa cada rutina combinando **tres factores**: cuánto **mide**, cuánto **se usa** y si **alguien la ha anotado**. La propia salida explica la fórmula: *1 punto por cada 10 líneas (máximo 10), 1 por cada 5 usos (máximo 5) y 5 más si es larga y nadie la ha anotado*.

```
Puntuación: 1 por cada 10 líneas (máx. 10), 1 por cada 5 usos (máx. 5) y 5 si es larga y nadie la ha anotado.
- [4] AnadirLinea · C:\Tienda\src\Pedidos.pas · 30 líneas, 5 usos, 0 notas
- [2] Total · C:\Tienda\src\Pedidos.pas · 16 líneas, 5 usos, 0 notas
- [1] AnadirLaMismaLineaSumaLasUnidades · C:\Tienda\tests\PruebasPedidos.pas · 16 líneas, 2 usos, 0 notas
- [1] GastosDeEnvio · C:\Tienda\src\Pedidos.pas · 12 líneas, 3 usos, 0 notas
- [1] GastosDeEnvio · C:\Tienda\src\Producto.pas · 4 líneas, 8 usos, 0 notas
...
```

Mira la lógica: una rutina **larga, muy usada y sin anotar** es la peor combinación. Larga, porque cuesta entenderla; muy usada, porque cualquier cambio se propaga; **sin notas**, porque nadie dejó dicho por qué. Es la fórmula de «difícil de tocar», no solo de «grande». (Y la **nota** que dejaste con `anotar`, en el capítulo 15, **debería bajarla**, según la propia fórmula: el conocimiento escrito tiene recompensa.)

**Honestidad sobre lo que ves.** En la lista completa, `GastosDeEnvio` sale **varias veces**, unas con 1 línea y otras con 4. No son seis rutinas: son las **declaraciones** (de una línea) y las **definiciones** de la misma rutina en las tres clases que la tienen, más la del pedido. Es el mismo fenómeno de siempre: en Pascal, una rutina aparece una vez en la `interface` y otra en la `implementation`, y el índice las guarda como símbolos distintos. Mira solo las entradas con más de una línea; y apunta que este informe necesita **agrupar** mejor.

## `anidamiento`: la flecha de la sangría

**El problema.** Hay un olor que se ve **sin leer**, solo mirando la silueta del código: el código que se desplaza cada vez más a la derecha. Es la «flecha» `if` dentro de `if` dentro de `for` dentro de `if`...

**La herramienta.** `anidamiento` lista las **rutinas con mucha sangría** (niveles de anidamiento), de más a menos.

```
Rutinas muy anidadas (niveles de sangría, de más a menos):
- 6 niveles · AnadirLinea · C:\Tienda\src\Pedidos.pas (30 líneas)
```

**Seis niveles** en 30 líneas. Si recuerdas `TPedido.AnadirLinea`: un `if` dentro de otro dentro de un `for` dentro de otro `if`... para acabar haciendo una cosa sencilla (añadir una línea o sumar unidades). Es el candidato perfecto para **dividir en dos rutinas**; de hecho, es justo la nota que dejaste en el capítulo anterior.

**Cuándo sí.** Para elegir **qué refactorizar primero**: la que más sangría tiene suele ser la que más cuesta de leer.

## `unidades_dios`: una unidad que lo hace todo

**El problema.** Hay unidades que, con los años, se han convertido en el cajón de sastre: cuarenta rutinas de diez temas distintos.

**La herramienta.** `unidades_dios` busca **unidades con demasiadas rutinas que no se parecen entre sí**. Concretamente: **25 rutinas o más y 6 grupos de nombres distintos o más** (el «grupo» es el prefijo del nombre: `CalcularX`, `ImprimirY`, `GuardarZ`...). Los dos criterios a la vez: muchas rutinas *y* de muchos temas. Una unidad con cuarenta rutinas todas `Calcular...` no es un dios; es un especialista.

```
Ninguna unidad tiene tantas rutinas y de tantos tipos como para llamarla «dios».
```

La tienda es demasiado pequeña. **Una historia real:** la rutina `Execute` del hilo de indexado de MiGuguel tenía **242 líneas** y hacía cuatro cosas distintas (indexar archivos, generar resúmenes, extraer entidades, calcular embeddings), una detrás de otra. Se **partió en un procedimiento por fase**, y `Execute` quedó en unas 80 líneas, con el mismo orden y el mismo comportamiento. Se verificó **reindexando un trabajo real**: las cuatro fases terminaron. Partir sin cambiar comportamiento es el mejor momento para usar `antes_de_cambiar` (capítulo 12) y reindexar después.

## `excepciones_vacias`: los errores que se tragan

**El problema.** Hay un olor que no se ve nunca, porque **precisamente no hace nada**: un `except` vacío que se traga un error y sigue como si nada.

**La herramienta.** `excepciones_vacias` encuentra los `except` que **no registran ni relanzan** el error: los fallos se tragan sin dejar rastro.

```
Excepciones que se tragan sin registrar:
- C:\Tienda\src\Pedidos.pas:110 · except que no registra ni relanza el error
```

Es la `GastosDeEnvio` del pedido: un `try ... except end;` alrededor del cálculo. Si falla, **nadie se entera**: el gasto de envío sale como cero y nadie sabe por qué. Es, probablemente, el olor **más peligroso** de la lista: no huele mal, porque no huele a nada.

**Cuándo sí.** Siempre que la ejecutes: casi todos los hallazgos merecen una mirada. A veces hay un motivo legítimo (cerrar un recurso en un `finally`), pero casi siempre el remedio es **registrar el error** (con `TErrores.Registrar` en este proyecto) o dejarlo subir.

## `bloques_comentados` y `mezcla_indentacion`: la basura visible

Dos olores de higiene:

**`bloques_comentados`** encuentra **código apartado en comentarios** `{ }` o `(* *)` que nadie borró.

```
Bloques comentados con pinta de código:
- C:\Tienda\src\Pedidos.pas:93 · 3 líneas de código dentro de un comentario hasta la línea 97
```

El bloque del IVA que ya no se aplica, dentro de `TPedido.Total`. **El control de versiones existe para eso**: si ese código importa, está en git; si no, sobra. Dos límites que conviene saber: solo mira los comentarios `{ }` y `(* *)`, **no las líneas `//`**, y pide al menos **tres líneas** que parezcan código dentro del bloque.

**`mezcla_indentacion`** encuentra archivos que **mezclan tabuladores y espacios** en la sangría: en tu editor se ven alineados, y en el de tu compañero, no.

```
Ningún archivo mezcla tabuladores y espacios en la sangría.
```

## `nombres_mejorables`: los nombres que no dicen nada

**El problema.** Un nombre como `Datos`, `Util`, `Aux` o `Valor`, repetido cientos de veces, no te dice qué contiene.

**La herramienta.** `nombres_mejorables` señala los **nombres genéricos muy usados** (`datos`, `util`, `helper`, `temp`, `aux`, `manager`, `handler`, `valor`, `item`, `obj`...) y los nombres de una o dos letras, para ver dónde un nombre claro ayudaría.

```
No hay nombres genéricos muy usados.
```

En la tienda no hay: la herramienta lo dice sin inventar nada. Es una respuesta tan válida como cualquier otra, y conviene verla de vez en cuando para recordar que **«no hay hallazgos» es un resultado**, no un fallo.

## `cadenas_heredadas`: los tipos de cadena antiguos

Una herramienta de **modernización**: busca los **tipos de cadena heredados** (`AnsiString`, `WideString`, `AnsiChar`) que quedan en el código desde antes de Unicode. No es un error, pero son una fuente clásica de fallos de acentos y de rendimiento cuando se mezclan con `string`.

```
Sin hallazgos: Tipos de cadena heredados (AnsiString, WideString, AnsiChar).
```

(Sí: en el capítulo 10 dije que no tenía que ver con herencia de clases. «Heredado» aquí es *legacy*, lo que se heredó del pasado.)

## `aridad_llamadas`: un cambio que no se propagó

La última del capítulo es la que ya conoces de la parte 4: **llamadas a rutinas con distinto número de argumentos que su firma**, señal de un cambio de firma que no se propagó. Aquí interesa su **historia**, porque es el mejor ejemplo del capítulo de cómo **una herramienta puede estar mal sin que se note**.

**Primera historia: el exceso de avisos.** Los 62 avisos del principio eran todos falsos: contaba las comas de dentro de las cadenas, los arrays `[a, b]` y los genéricos `TPair<string, string>` como separadores de argumentos. Se corrigió, y después **no daba ningún aviso**. Parecía un buen resultado.

**Segunda historia: la herramienta que no detectaba nada.** Era un mal resultado. Al preparar la demostración de este libro se puso una llamada con un argumento de menos (`Redondear(Result)` donde la rutina pide dos) y la herramienta dijo *«ninguna llamada descuadrada»*. La causa: solo miraba nombres que aparecían **una sola vez** en el índice, y toda rutina declarada en la `interface` y definida en la `implementation` aparece **dos**. Solo detectaba rutinas privadas. Se rehízo la regla (vale cualquier nombre cuyas declaraciones piden todos los mismos parámetros) y, para no volver a subir los falsos positivos, se **ignoran las llamadas calificadas** (`LCliente.Execute(...)`, que puede ser un método de la RTL con el mismo nombre) y **el texto de las cadenas** (`'Usa ('` no es una llamada). Sobre las 271 unidades de `src` da **0 avisos**; sin esos dos filtros daba **2, ambos falsos**.

La lección es doble y hay que aprendérsela de memoria:

> **Una herramienta que da demasiados avisos tiene un fallo. Una que no da ninguno, también.** Se prueban las dos cosas: con un caso que **no debe** saltar y con uno que **sí debe**.

> **Sin:** Pues a mí mi herramienta de análisis nunca me da avisos.
>
> **Con:** ¿Y la has probado con un error de verdad?
>
> **Sin:** ...No.
>
> **Con:** Entonces no sabes si funciona o si no ve nada.

## `/sentencias-with`: ¿de quién es este nombre?

**El problema.** `with` ahorra teclear y cobra intereses, como toda deuda. Mira esto (es un ejemplo inventado para el libro):

```
with Cliente, Pedido do
  Total := Total + Descuento;
```

¿De quién es `Descuento`? Si los dos objetos tienen uno, manda **el último**: el de `Pedido`. Si solo lo tiene `Cliente`, es el suyo. Y si solo lo tiene `Cliente` **hoy**, y mañana alguien añade un `Descuento` a `TPedido`, esta línea empieza a leer otro valor. Nadie la ha tocado, compila igual y no hay ningún aviso.

**La página.** `/sentencias-with` enseña cada `with` del trabajo: su rutina, los objetos que abre, cuántos lo rodean y cuántas líneas ocupa. Primero salen los peores, que son los que están **dentro de otro** o abren **varios objetos**.

**Cuándo sí.** Al heredar código antiguo, y antes de añadir un campo a una clase que se usa mucho.

**Cuándo no.** Un `with` de tres líneas con un solo objeto no es una emergencia. No hagas una campaña para quitarlos todos: cada uno que quitas es un cambio, y puedes equivocarte de dueño justo al arreglarlo.

En un proyecto con librerías de otros metidas dentro, los primeros puestos serán suyos. Para eso está **Ocultar carpetas**: escribes las que no quieres ver y salen de las listas y de los totales, y la página dice cuántas ha ocultado.

**Dónde falla.** Solo dice *dónde* están. **No resuelve de qué objeto es cada nombre**: eso lo sabe el compilador. Y con ramas `{$IFDEF}` que abren cada una su `begin`, puede contar líneas de más.

> **Sin:** Lo uso para no repetir el nombre del formulario.
>
> **Con:** ¿Y quién lee luego esas doscientas líneas?
>
> **Sin:** Yo.
>
> **Con:** ¿Y sabes de quién es cada `Caption`?
>
> **Sin:** El lunes lo sabía.

## `/calidad`: las cuatro listas en una página

Las herramientas de este capítulo tienen también su página. `/calidad?trabajo=ID` junta cuatro listas, cada una con su pista: las rutinas públicas que nadie usa fuera de su unidad (los puntos de entrada), las unidades con rutinas y ningún test que las nombre, el código difícil de tocar y las unidades «dios».

Es una página para revisar, no un veredicto. Cada lista dice qué mirar y por qué. Si alguna lista está vacía, lo dice el propio texto.

## El índice de hallazgos: no tires los avisos, guárdalos

Hasta aquí cada herramienta contesta y se olvida. Ejecutas `excepciones_vacias`, lees la lista, arreglas dos cosas y mañana la lista vuelve entera, con las que ya miraste y decidiste que estaban bien. Eso cansa, y lo que cansa se deja de hacer.

> **Sin:** Ya miré ese aviso la semana pasada. Era un falso positivo.
>
> **Con:** ¿Y dónde lo anotaste?
>
> **Sin:** En mi cabeza.
>
> **Con:** Pues hoy tu cabeza ha perdido.

El **índice de hallazgos** es esa memoria. Guarda, **por unidad**, lo que los detectores han visto: la línea, la gravedad, la confianza que el propio detector se tiene, **la cita literal del código** y un estado que decides tú: `pendiente`, `confirmado`, `falso_positivo` o `arreglado`. Tres herramientas lo manejan: `analizar_hallazgos` lo rellena, `hallazgos` lo consulta (con `resumen=1`, el recuento por unidad: **por dónde empezar**) y `marcar_hallazgo` anota tu veredicto. La web tiene la página `/hallazgos` para lo mismo con botones.

Tiene dos productores propios y una puerta para los ajenos.

**El estático** reúne lo de este capítulo (excepciones vacías, bloques comentados, aridad). No usa modelo ni red: sobre las 284 unidades de `src` tarda unos **800 ms**, y sobre una carpeta de 39 unidades de código de terceros, **350 ms** para 18 hallazgos. Con `HallazgosAlIndexar=1` se actualiza solo al acabar cada indexación (viene apagado: lo enciendes tú). La aridad entra con confianza **baja** a propósito, por su historia de dos párrafos más arriba, y en esa carpeta se vio por qué: los dos avisos de aridad que salieron en la primera página de la lista eran falsos, y los dos por lo mismo, un comentario con paréntesis detrás de un nombre que parecía una llamada.

**El de IA** es otra cosa, y hay que ponerle cinturón. Pide a un modelo que revise las unidades **que han cambiado desde la última vez** (el hash del archivo decide), una a una, en segundo plano, con tope de unidades y de tamaño, y exige `confirmar=1` porque gasta modelo. Y lleva la regla del capítulo 34: **un hallazgo del modelo solo entra si su cita existe de verdad en el archivo**. Si el modelo dice «línea 120, `Conexion.Free;`» y esa línea no está, se descarta y se cuenta como descartado. Además un modelo nunca se da a sí mismo confianza alta, y se aceptan ocho por unidad como mucho: el que lista veinte cosas, inventa. Esto lo he probado con un modelo falso que contesta lo que le programo (respuestas con vallas, con prosa alrededor, con citas inventadas, que falla a mitad), **no con un modelo real**: cuánto acierta uno de verdad en tu código es una medida que te toca hacer a ti.

**Los de fuera** entran con `importar_hallazgos`: si usas otro analizador que exporte en formato **SARIF** (un estándar para listas de avisos), sus hallazgos se guardan aquí, en su propia familia, para no mezclarlos con los de casa. Así el veredicto se anota en un solo sitio.

Lo importante es el **triaje**. Cada hallazgo se identifica por su origen, su tipo, su archivo y su cita, **sin la línea**: si el código se mueve, sigue siendo el mismo, y un `falso_positivo` **no vuelve como pendiente mientras el código no cambie**. Lo comprobé reanalizando después de marcar uno: sigue marcado, con su nota. Si arreglas el código y el detector deja de verlo, queda como «ya no se detecta», no desaparece: el historial es tuyo.

> **Sin:** ¿Entonces el índice me dice dónde están los errores?
>
> **Con:** Te dice dónde han mirado los detectores y qué vieron. Son **pistas**. Lees la cita, vas al código, decides.
>
> **Sin:** Y si el modelo se equivoca.
>
> **Con:** Lo marcas `falso_positivo` y no te lo vuelve a poner. Eso es lo que lo hace usable.

## Cómo usar todo esto sin volverte loco

Tantas herramientas generan mucha información. Un orden práctico:

1. **Empieza por lo que oculta errores:** `excepciones_vacias`. Casi siempre hay algo que arreglar y es barato.
2. **Sigue por lo que complica los cambios:** `codigo_dificil` y `anidamiento`, y cruza el resultado con `acoplamiento` (capítulo 9): **lo difícil y muy acoplado** va primero.
3. **Deja la higiene para cuando toques el archivo:** `bloques_comentados`, `mezcla_indentacion`, `nombres_mejorables`. Se arreglan en un minuto, mientras estás ahí.
4. **Mira siempre cada aviso antes de actuar.** Un aviso no es un hallazgo hasta que lo has mirado.

## Resumen para llevar

| Quieres saber… | Pregunta a… |
|---|---|
| Qué rutinas serían las más peligrosas de tocar | `codigo_dificil` |
| Qué rutinas tienen demasiada sangría | `anidamiento` |
| Qué unidades hacen demasiadas cosas | `unidades_dios` |
| Qué errores se están tragando | `excepciones_vacias` |
| Qué código muerto hay en comentarios | `bloques_comentados` |
| Qué archivos mezclan tabuladores y espacios | `mezcla_indentacion` |
| Qué nombres no dicen nada | `nombres_mejorables` |
| Qué tipos de cadena antiguos quedan | `cadenas_heredadas` |
| Dónde hay `with`, y cuáles se leen peor | `/sentencias-with` |
| Qué cambios de firma no se propagaron | `aridad_llamadas` |
| Por qué unidad empezar, y qué avisos ya miraste | `hallazgos` (con `resumen=1`), `analizar_hallazgos`, `marcar_hallazgo` |

En el siguiente capítulo, otro tipo de olor, el más extendido de todos: **lo repetido**.
