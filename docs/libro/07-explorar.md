# 7. Explorar sin perderse

*Cinco herramientas para cuando llegas a un sitio nuevo y quieres la foto general antes de los detalles. Y un visor para lo que no es código.*

![Explorar sin perderse](imagenes/cap07.svg)

Llegas a un proyecto nuevo. O vuelves a uno que dejaste hace un año. O te toca una carpeta que nunca abriste. No tienes una pregunta concreta: tienes un **«¿qué es esto?»**.

> **Sin:** Voy a abrir la carpeta y mirar por encima.
>
> **Con:** ¿Cuántos archivos tiene?
>
> **Sin:** Pues... ahora mismo no sé decirte.
>
> **Con:** Ese «por encima» ya lleva tres horas.

Este capítulo agrupa las herramientas de **orientación**. No responden preguntas concretas (para eso están los anteriores); sirven para saber *qué preguntar*.

## `ficha_unidad`: la ficha de una sola unidad

**El problema.** Tienes una unidad delante (`Pedidos`) y quieres saber, de un vistazo, qué es: qué usa, quién la usa, cuántas rutinas tiene, qué pruebas la cubren. Si lo hicieras a mano, serían cuatro búsquedas.

**La herramienta.** `ficha_unidad` te da el resumen de una unidad en una sola llamada.

```
> ficha_unidad  unidad: Pedidos

Unidad: Pedidos
Ruta: C:\Tienda\src\Pedidos.pas
Tamaño: 2603 bytes · indexado: 2026-01-01 00:00
Rutinas: 5 implementadas, 5 públicas
Usa (6): Clientes, Descuentos, Producto, Redondeo, System.Generics.Collections, System.SysUtils
Usada por (4):
- C:\Tienda\Tienda.dpr
- C:\Tienda\src\Clientes.pas
- C:\Tienda\src\FormaPedido.pas
- C:\Tienda\tests\PruebasPedidos.pas
Pruebas que la usan: C:\Tienda\tests\PruebasPedidos.pas
```

**Qué cuenta esta ficha, si la lees bien:**

- *Usa 6 / usada por 4*: es una unidad **central** (usa mucho y la usa mucho). Tocarla tiene consecuencias.
- *Usa `Clientes`, y `Clientes` la usa a ella*: un **ciclo** de dependencias. Es un defecto puesto a propósito en la demostración y aquí ya asoma; los capítulos 9 y 10 lo explotan.
- *Pruebas que la usan: una*. Pocas, pero hay.

**Cuándo sí.** Cada vez que vayas a trabajar con una unidad que no conoces, como primer paso.

## `catalogo`: «¿qué herramienta uso?»

**El problema.** MiGuguel tiene **171 herramientas**. Nadie se las sabe. Tú tampoco, y tu IA... depende del día.

**La herramienta.** `catalogo` es el **índice de las herramientas**: le dices en tus palabras qué vas a hacer y te devuelve las más adecuadas, con una línea de uso cada una. Marca con `[escribe]` las que modifican algo.

```
> catalogo  tarea: voy a cambiar la firma de una rutina y quiero saber a quién rompo

Herramientas para «voy a cambiar la firma de una rutina y quiero saber a quién rompo», de más a menos adecuada:
- rastro_rutina: Cómo ha cambiado la firma de una rutina en las indexaciones guardadas, y cuándo.
- buscar_firma: Rutinas cuya firma contiene un texto: parte del nombre, un tipo de parámetro o el tipo que devuelve.
- aridad_llamadas: Llamadas a rutinas con distinto número de argumentos que su firma actual: un cambio de firma que no se propagó.
- diff_semantico: Resume los cambios sin confirmar de los archivos .pas por rutina, no por línea: cuáles son nuevas, quitadas, con la firma o el cuerpo cambiado, movidas de unidad (mismo cuerpo) o renombra…
- pureza_rutinas [escribe]: Dice si cada rutina de los .pas de un trabajo es pura (solo usa sus parámetros), lee_estado (lee campos, globales, reloj, ficheros o la base sin cambiarlos) o efectos (cambia algo de fuer…
...
Es una coincidencia por palabras: si no ves la que buscas, describe la tarea de otra forma.
Si alguna no está en tu lista de herramientas: ayuda_herramienta(nombre) da sus parámetros y usar(herramienta, argumentos) la ejecuta.
```

Fíjate en una cosa, y así aprendes a usarla. La pregunta era *«a quién rompo»*, y la herramienta que mejor responde a eso (`impact`, `find_usages`) **no está entre las primeras**. El propio resultado lo dice en la última línea: **es una coincidencia por palabras**. Ha puesto arriba las que hablan de «firma» porque tu frase decía «firma». Si la respuesta no te convence, **reformula**: «quién usa esta rutina antes de cambiarla» te habría llevado a otro sitio.

La última línea de la respuesta es el paso siguiente cuando tu IA solo tiene cargadas las herramientas esenciales: `ayuda_herramienta` le explica cualquiera de las que `catalogo` propone y `usar` la ejecuta. Es la carga perezosa del capítulo 33.

**Cuándo sí.** Cuando no sabes por dónde empezar, o cuando eres un agente de IA y quieres decidir sin cargar todas las descripciones. Y hay un buen motivo para tenerla: la primera vez que se midió, en octubre de 2026, **de 147 herramientas, 54 no se habían llamado nunca**. Algunas sobraban y se retiraron; otras servían, pero nadie las encontraba.

## `explicar_rutina`: «cuéntamela en cristiano»

**El problema.** Tienes delante una rutina de ochenta líneas de otra persona y quieres saber qué hace antes de ponerte a leerla.

**La herramienta.** `explicar_rutina` se la da a leer al modelo de chat y te devuelve la explicación en lenguaje llano. Necesita la IA local encendida. Y es la explicación **de un modelo**: úsala para entrar en materia, no para decidir. El código está al lado; compárala con él.

## `resumen_carpeta`: el ultraresumen

**El problema.** Tienes una carpeta con cuarenta unidades y quieres saber, en un párrafo, de qué va.

**La herramienta.** `resumen_carpeta` devuelve el **ultraresumen** de una carpeta: un resumen hecho por un modelo de lenguaje **a partir de los resúmenes de sus unidades y subcarpetas**, y así hacia arriba hasta el trabajo entero. Solo lee: el resumen se genera al indexar, con la fase de resúmenes activada.

**Un ejemplo real,** del propio MiGuguel, de su carpeta `src\Busqueda`:

> *«Este módulo constituye un conjunto avanzado de herramientas dedicadas al análisis, auditoría y documentación exhaustiva de proyectos de código fuente. Gestiona desde la introspección de la estructura de archivos y el árbol de clases hasta la evaluación profunda de métricas, detectando riesgos de programación y violaciones arquitectónicas...»*

Y aquí, la honestidad: **el resumen es correcto pero genérico.** Dice la verdad, y a la vez podría valer para casi cualquier módulo de análisis. Es lo que suele pasar con los resúmenes de un modelo local: orientan, no deciden. Úsalo para saber **si merece la pena entrar** en una carpeta, y luego entra con `ficha_unidad` o `search_code`.

Con la fase de resúmenes **desactivada** (por defecto), la herramienta lo dice claramente en lugar de inventar nada:

```
La carpeta no tiene ultraresumen. Puede que no tenga resúmenes debajo, o que el trabajo se indexara sin la casilla de resúmenes.
```

Los prompts con los que se generan estos resúmenes se pueden editar: en **Procesos IA** (`/procesos`), cada prompt (`resumen.unidad`, `ultraresumen.carpeta`...) tiene su editor, con **Guardar** y **Restaurar**.

## `atajos_busqueda`: lo que otros (o tú) ya encontraron

**El problema.** Llevas semanas haciendo las mismas búsquedas para llegar al mismo archivo.

**La herramienta.** MiGuguel apunta qué **búsquedas acabaron en un clic sobre un archivo**. `atajos_busqueda` las lista, de más a menos abiertas, y sirven de *favoritos*: «esa búsqueda te llevó aquí siete veces».

```
> atajos_busqueda

Todavía no hay búsquedas con clic registrado.
```

(En la demostración, vacía. Es una herramienta que depende de **hábito**: cuanto más uses la web, más atajos hay.)

Es, de las de este capítulo, la que menos se ha llamado: **cuando se midió, ninguna vez**. No es un defecto: es una herramienta que necesita que *ya hayas hecho cosas* para tener algo que enseñar.

## Un aparte: el vocabulario del proyecto

Una herramienta más, que ayuda a quien llega nuevo: **`glosario`** lista las **clases, records e interfaces** del código indexado, de más a menos usadas. Sirve para aprender **los nombres del equipo** antes de buscar.

```
- TPedido · C:\Tienda\src\Pedidos.pas · usos: 15
- TProducto · C:\Tienda\src\Producto.pas · usos: 12
- TProductoFisico · C:\Tienda\src\Producto.pas · usos: 7
- TLineaPedido · C:\Tienda\src\Pedidos.pas · usos: 6
...
```

Con cuatro líneas sabes que este proyecto va de **pedidos y productos**. Lo mismo, con 4000 clases, te dice cuáles son *las* clases.

En la web, el mismo vocabulario está en `/glosario`, con un filtro por nombre y el número de usos de cada término.

## Cuando lo que buscas no es código: el visor multimedia

No todo lo que hay en la carpeta de un proyecto es código: hay capturas, iconos, vídeos de demostración, sonidos. MiGuguel los muestra en `/multimedia` (Herramientas → *Multimedia*): eliges un trabajo y se reproducen los **vídeos** y **sonidos** de su carpeta y se ven sus **imágenes**, sin que estén indexados.

La historia de por qué esto fue más difícil de lo que parece es instructiva: para poder **saltar dentro de un vídeo**, el servidor tuvo que aprender a servir **trozos** de un fichero (peticiones por rangos), y como el navegador envía la ruta del fichero a mostrar, hubo que **validar esa ruta** para que no pueda escapar de la carpeta del trabajo (`..\..\`, una ruta absoluta, una unidad). Los cuatro intentos de escapar que se probaron acabaron en `404`. *Todo lo que viene del navegador es un dato no fiable, también una ruta a un fichero que existe.*

## Y lo que ya venía con Delphi: `/ayuda-delphi`

**El problema.** Lees una unidad ajena y te cruzas con un `TStringList` o un `Format`. Sabes que la ayuda de Delphi lo explica, pero está en otro programa, y al volver ya no recuerdas por qué línea ibas.

**La página.** En el visor, selecciona el nombre y pulsa **Ayuda de Delphi**: debajo de esa misma línea salen su declaración y para qué sirve. Si el nombre está en varias de las unidades que usa el archivo, salen todas, y la primera es la que usaría Delphi. Para buscar por tu cuenta, **Herramientas → Ayuda de Delphi** (`/ayuda-delphi`).

**Cuándo ojo.** Es la ayuda que se instala con Delphi: está en inglés, y sin Delphi no aparece. Y para saber de quién es el `Add` de `Lista.Add` hay que saber qué es `Lista`: si se declara en ese archivo, lo averigua y te dice de qué tipo ha partido. Si no está seguro, como dentro de un `with`, lo reconoce y te ofrece buscarlo, que es más honrado que adivinar.

## Explorar el código de los demás: `/proyectos-web`

**El problema.** Tienes que generar un PDF desde Delphi. Alguien lo habrá hecho ya, y su código estará en GitHub. Pero leerlo en el navegador, archivo a archivo, es volver a la vida de antes de este capítulo.

**La página.** **Herramientas → Buscar proyectos Pascal** (`/proyectos-web`) busca proyectos en GitHub y enseña sus estrellas, su último cambio, su licencia y su tamaño. Si uno te interesa, lo trae y lo convierte en **un trabajo más**: desde ese momento tiene búsqueda, usos, fichas y todo lo que ya conoces.

**Cuándo sí.** Para ver cómo lo resolvió otra persona, o para mirar una librería por dentro antes de decidir si la usas.

**Cuándo ojo.**

- **Es código ajeno.** Solo llega el Pascal, los formularios, la licencia y el léame; no se ejecuta nada. Pero compilarlo ya es cosa tuya: míralo antes. Y mira la **licencia** antes de copiar una línea.
- **Sale algo de tu equipo:** lo que escribes en ese cuadro y el nombre del proyecto que eliges. Solo cuando pulsas el botón, y sin cuenta.
- **Llega sin historia.** Es la foto de hoy: para ponerlo al día hay que traerlo otra vez.

Viene apagado. Se enciende poniendo una carpeta en `ProyectosWebCarpeta`; mejor una que no esté dentro de otra ya indexada.

> **Sin:** Entonces, busco uno con muchas estrellas y lo copio.
>
> **Con:** Buscas uno con muchas estrellas y lo **lees**.

## Lo que has aprendido

| Si… | Usa… |
|---|---|
| Vas a trabajar con una unidad | `ficha_unidad` |
| No sabes qué herramienta usar | `catalogo` (y reformula si no acierta) |
| Quieres saber de qué va una carpeta | `resumen_carpeta` (orienta, no decide) |
| Haces siempre las mismas búsquedas | `atajos_busqueda` |
| Llegas a un proyecto nuevo y no conoces el vocabulario | `glosario` |
| No recuerdas qué hace una clase o una rutina de Delphi | `/ayuda-delphi`, o «Ayuda de Delphi» en el visor |
| Quieres ver cómo lo resolvieron otros | `/proyectos-web` |

Con esto cierras la **parte 2 del libro: encontrar**. Tienes ya lo necesario para moverte por cualquier proyecto indexado: buscar por nombre, por forma, por significado y por resumen. En la parte 3 empezamos a **entender** de verdad: las dependencias, los ciclos, las capas y la herencia.

> **Sin:** Bueno, me has convencido de que busco mal.
>
> **Con:** No buscas mal. Buscabas con lo que había. Ahora hay otra cosa.
