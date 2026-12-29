# 12. Antes de tocar

*La pregunta más barata de la programación: «¿qué rompo si cambio esto?». Seis herramientas para hacerla antes y no después.*

![Antes de tocar](imagenes/cap12.svg)

Empieza la **parte 4: cambiar con seguridad**. Hasta ahora has *mirado*. Ahora vas a *tocar*, y en cuanto tocas hay una cosa que cambia por completo: los errores dejan de ser teóricos.

> **Sin:** Voy a cambiar la firma de `Redondear`: le añado un parámetro.
>
> **Con:** ¿Quién la llama?
>
> **Sin:** Pues... el compilador me lo dirá.
>
> **Con:** El compilador te lo dirá a la décima vez que compiles, cuando ya hayas tocado cuatro archivos, y ninguno era el que tenías en la cabeza.
>
> **Sin:** ...¿Cuántos son?
>
> **Con:** Dímelo tú. Tienes una herramienta que contesta en un segundo.

## Teoría exprés: el radio de la explosión

Cuando cambias algo en un programa, el cambio **se propaga**: afecta a lo que lo usa, y a lo que usa lo que lo usa. Los ingenieros hablan del **radio de la explosión** (*blast radius*): hasta dónde llegan los efectos si algo sale mal.

Tres cosas determinan ese radio, y las tres se pueden medir antes de escribir una línea:

1. **Cuánta gente lo usa.** Cambiar algo que usan dos sitios no es lo mismo que cambiar algo que usan doscientos.
2. **Si hay red de seguridad.** Una rutina muy usada *y con tests* es incómoda; una muy usada *sin tests* es una mina.
3. **Si hay historia.** Una rutina que alguien dejó «así a propósito» (con una decisión escrita) pide una conversación antes de tocarla.

Las herramientas de este capítulo miden exactamente eso. Y la regla de oro: **no las uses para decidir si cambiar, sino para saber cómo hacerlo.** Un cambio de alto riesgo sigue siendo posible; lo que no es aceptable es descubrirlo a las seis de la tarde.

## `antes_de_cambiar`: el chequeo de todo

**El problema.** Vas a editar un archivo. Querrías saber, **en una sola pantalla**: cuánta gente lo usa, si hay tests, qué se decidió sobre él en el pasado, y qué otros archivos suelen cambiar con él.

**La herramienta.** `antes_de_cambiar` es el **chequeo previo completo**: riesgo, usos en código y en tests, decisiones previas y archivos que suelen cambiar junto con el tuyo. Si otra sesión tiene reclamado el archivo, te avisa.

```
> antes_de_cambiar  path: C:\Tienda\src\Redondeo.pas

Antes de cambiar C:\Tienda\src\Redondeo.pas
Riesgo: medio. Lo usan 4 archivos de código. No hay unidades de tests que la usen.
Usos en código: 4 archivos; en tests: 0.
  - Descuentos
  - Pedidos
  - Producto
  - Tienda.dpr
Sin decisiones registradas. Si el cambio tiene motivo, regístralo con registrar_decision.
Ningún archivo cambia junto con él de forma repetida.
```

Cuatro líneas, cuatro respuestas: **riesgo medio**, **cuatro unidades la usan** (con nombre), **ningún test**, **ninguna decisión previa**. Y una invitación al final: si el cambio tiene un porqué, regístralo (capítulo 15).

Ahora mira qué pasa cuando alguien *sí* dejó escrito el porqué. Después de registrar una decisión sobre ese archivo, la misma llamada devuelve:

```
Decisiones previas: 1. La última: Se redondea a dos decimales por una norma contable: no cambiar sin hablarlo con administración.
```

Es una línea, y puede ahorrarte una bronca. **Te lo dice antes de que lo cambies**, no cuando ya está en producción.

**Cuándo sí.** Siempre que vayas a editar un archivo que no sea trivial. De hecho, es la primera que deberías llamar tras `estado_indice`.

**Un dato de su historia.** Esta herramienta tuvo un fallo curioso: para un archivo `.pas` buscaba *el nombre del archivo* como si fuera un identificador. Con una unidad llamada `MiGuguel.Busqueda.Aridad` (nombre con puntos), no encontraba ninguna definición y decía **«riesgo desconocido»**: una respuesta que parecía prudente y en realidad no decía nada. Se arregló para que, en un archivo Pascal, cuente **las unidades que lo usan**. Es la razón por la que la salida de arriba dice «Descuentos, Pedidos, Producto, Tienda.dpr» y no un recuento vago.

## `impact` y `riesgo_cambio`: dos formas de medir lo mismo

Son las herramientas «de detalle» de la anterior. Y aquí hay una sutileza que conviene entender, porque a veces dan respuestas distintas **a propósito**.

**`impact`** responde a: *«¿qué pasa si cambio este identificador?»* Dice dónde se define, cuántos archivos de código y de tests lo **usan**, y un nivel de riesgo (bajo, medio, alto).

```
> impact  name: Redondear

Identificador: Redondear
Riesgo: medio
Lo usan 4 archivos de código. No hay tests indexados que lo usen.
Definiciones: 1
Archivos de código que lo usan: 4
Archivos de tests que lo usan: 0
  - C:\Tienda\src\Descuentos.pas
  - C:\Tienda\src\Pedidos.pas
  - C:\Tienda\src\Producto.pas
  - C:\Tienda\src\Redondeo.pas
Proyectos que la compilan:
  - C:\Tienda\Tienda.dpr
Aviso: los usos se buscan por nombre; dos símbolos con el mismo nombre en unidades distintas se cuentan juntos.
```

El nivel sale de un criterio sencillo: **menos de 3 archivos, bajo; de 3 a 9, medio; 10 o más, alto.** Y fíjate en la lista: aparece `Redondeo.pas`, el archivo que *define* la rutina, entre los que «la usan» (porque en él aparecen las líneas de su declaración y definición). Es un detalle que conviene recordar al leer el recuento: **4 archivos «que la usan» son, en realidad, 3 más el propio.**

**`riesgo_cambio`** responde a otra pregunta: *«¿es arriesgado tocar esta unidad o este identificador?»*, y suma más cosas: los usos, **las dependencias circulares**, las infracciones de capas y **la falta de tests**.

```
> riesgo_cambio  name: Redondeo

Riesgo: alto.
- Lo usan 5 archivos de código. No hay tests indexados que lo usen.
- Ningún archivo de tests la usa: los cambios no tienen red de seguridad.
Usos: 5 en código, 0 en tests. Definiciones: 1.
```

(Cinco y no cuatro porque aquí se pregunta por la *unidad*, y a la unidad la nombra también `Tienda.dpr`.)

Lo mismo que `impact` vio como **medio**, `riesgo_cambio` lo ve como **alto**. No hay contradicción: `impact` mide **cuánta gente depende de ello**; `riesgo_cambio` añade **si estás protegido**. Con tests que la nombraran, esa misma rutina saldría con menos riesgo; **sin ningún test**, sale alta, porque si te equivocas, nadie te lo dirá.

> **Con:** Cuando una herramienta dice «medio» y la otra «alto», fíate de la más pesimista.
>
> **Sin:** ¿Por qué?
>
> **Con:** Porque la optimista no ha mirado si tienes red.

**Cuándo sí.** `impact` para una rutina o clase concreta; `riesgo_cambio` para una unidad entera o cuando quieres el análisis completo, con motivos.

## `impacto_cambios`: lo que acabas de editar, sin reindexar

**El problema.** Ya has editado el archivo. Todavía no has reindexado (el índice sigue siendo la foto de antes). ¿Qué efecto tiene lo que has escrito?

**La herramienta.** `impacto_cambios` mide el impacto de **archivos `.pas` editados que aún no están indexados**: qué rutinas tienen, quién las usa y qué tests las nombran. Se usa justo **después de editar, antes de reindexar**.

Esto es lo que dijo después de añadir un parámetro a `Redondear`:

```
Impacto de los cambios en «tienda» (cifras de la última indexación):
- Redondear · Redondeo.pas:13 · riesgo medio
    usos en código: 4 · en tests: 0
    ningún test la nombra

1 rutina(s), 0 nueva(s), 1 usada(s) sin test.
Las referencias del archivo editado pueden estar desfasadas hasta reindexar.
```

Lee la última línea: *«las referencias pueden estar desfasadas hasta reindexar»*. Es una herramienta que **te avisa de sus propios límites**: las cifras son las de la última indexación (la foto antigua). Para saber a quién rompe de verdad el cambio, hay que **reindexar y volver a mirar**. Lo veremos en el capítulo 14, con el mismo ejemplo, hasta el final.

## `cambios_juntos`: el acoplamiento que no está en el código

**El problema.** Hay archivos que **no se usan entre sí** (no hay `uses` que los una) pero que, en la práctica, **siempre cambian a la vez**. Cada vez que tocas uno, tienes que acordarte del otro. Ese acoplamiento no aparece en ningún grafo de dependencias.

**La herramienta.** MiGuguel apunta qué archivos cambian en cada indexación. `cambios_juntos` lista los **pares que cambian en las mismas indexaciones sin que una unidad use a la otra** (al menos dos veces). Son la señal de un **límite mal puesto**: lo que cambia junto debería estar junto, o separarse con una interfaz.

En la demostración, que se ha indexado una sola vez, la respuesta es honesta: *«ninguna pareja de archivos ha cambiado junta al menos 2 veces sin estar enlazada por uses»*. Necesita historia: varias indexaciones **con cambios**.

**Una historia real de esta herramienta.** Para encontrar los pares, la consulta emparejaba **todos los archivos de cada indexación**. Una de las indexaciones de este proyecto tenía 4417 archivos (la primera carga): eso son **unos diez millones de pares**. La herramienta pasaba de 60 segundos y, mientras seguía en segundo plano, **retenía el cerrojo de la base de datos**: hasta `estado_indice` tardó 8,5 s, y las herramientas que se apoyan en ella (`antes_de_cambiar` y `capsula_ticket`) daban tiempo agotado. La solución fue ignorar las indexaciones de más de 200 archivos: una carga inicial o un refactor masivo no dicen qué cambia junto. Sobre la base real, de **más de 60 s a 0,05 s**. La lección es general: *una herramienta lenta no solo es lenta: arrastra a las demás.*

## `capsula_ticket`: por dónde empiezo

**El problema.** Te dan una tarea escrita en un ticket («arreglar el redondeo del importe») y no sabes **en qué archivos** tienes que mirar.

**La herramienta.** `capsula_ticket` propone **los archivos probables** para una tarea descrita en texto, con el motivo de cada uno, combinando **dos señales**: la búsqueda por intención (lo que dice el texto) y los cambios juntos (lo que suele tocarse con esos archivos). Devuelve además la lista **lista para pegar en una conversación**.

```
> capsula_ticket  ticket: Redondear

Archivos probables para la tarea, de más a menos probable:
- [15] C:\Tienda\src\Redondeo.pas — intención #1 (léxico #1)
- [14] C:\Tienda\src\Pedidos.pas — intención #2 (léxico #2)
- [13] C:\Tienda\src\Producto.pas — intención #3 (léxico #3)
- [12] C:\Tienda\src\Descuentos.pas — intención #4 (léxico #4)

Para pegar en la conversación:
...
```

**Y una advertencia de uso, aprendida probando.** Con el texto «`ImporteConDescuento devuelve demasiados decimales: revisar Redondear`» la respuesta fue *«ningún archivo encaja con ese texto»*. La razón: la parte por palabras exige que **todas** las palabras estén en la misma línea (capítulo 4), y una frase larga nunca cumple eso. Con una sola palabra, `Redondear`, salieron cuatro archivos. **Regla práctica: pásale pocas palabras y específicas (un nombre de rutina, de clase, de unidad), no una frase.** Con la búsqueda semántica activada, las frases largas sí funcionan, porque se apoyan en el significado.

## El ritual de antes de tocar

Si te quedas con una sola cosa de este capítulo, que sea este orden:

1. **`estado_indice`**: ¿está al día el índice? (capítulo 3)
2. **`antes_de_cambiar`** sobre el archivo: la foto completa.
3. **`impact`** o **`riesgo_cambio`** si algo te preocupa: el detalle.
4. *(Tras editar)* **`impacto_cambios`**: lo que has escrito, antes de reindexar.

Son cuatro llamadas y tardan menos que escribir el mensaje del commit.

## Resumen para llevar

| Quieres saber… | Pregunta a… |
|---|---|
| Todo lo que importa de un archivo antes de editarlo | `antes_de_cambiar` |
| Quién usa un identificador concreto | `impact` |
| Si es peligroso tocar una unidad (con tests, ciclos, capas) | `riesgo_cambio` |
| El efecto de lo recién editado sin reindexar | `impacto_cambios` |
| Qué archivos cambian siempre juntos aunque no se usen | `cambios_juntos` |
| Por dónde empezar con una tarea | `capsula_ticket` |

Y la frase para el monitor: **el riesgo no está en cambiar, está en no saber qué cambias.** En el próximo capítulo, la mitad de ese riesgo: **los tests**, es decir, qué parte de tu código puede protegerte cuando te equivoques.
