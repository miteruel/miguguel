# 1. El problema

*Tu código es más grande que tu memoria. Y que la de tu IA.*

![El problema](imagenes/cap01.svg)

## Dos programadores y un proyecto

A lo largo de este libro te vas a cruzar con dos programadores imaginarios. Se llaman **Sin** y **Con**. Trabajan en el mismo proyecto, cobran lo mismo y tienen el mismo café. La única diferencia es que Con usa MiGuguel y Sin todavía no. Aparecerán de vez en cuando, sobre todo cuando haya algo que contar con un poco de guasa.

Este es el proyecto: unos 2900 archivos de Object Pascal y 4156 clases. Es real: es uno de los que MiGuguel tiene indexados mientras se escribe esto. Y hoy les ha caído un encargo muy normal.

> **El encargo:** Necesito que el IVA de los pedidos se calcule con la fecha del pedido, no con la de hoy. Para el viernes.
>
> **Sin:** (abre la carpeta, ve 2898 archivos, cierra la carpeta)
>
> **Con:** (escribe `IVA` en un cuadro de texto)

No hace falta que sigas leyendo para saber quién va a llegar antes al viernes. Pero sigue, que de eso va el libro.

## Dos maneras de perderse

Un proyecto grande te pierde de dos formas distintas.

**La primera es la tuya.** No te acuerdas de dónde estaba aquel cálculo, ni de qué unidad llamaba a cuál, ni de si esa rutina que quieres borrar la usa alguien. Con cuatro mil clases, tu memoria hace lo que puede, que es poco. Buscas con el explorador de archivos, abres tres unidades equivocadas, y a la cuarta recuerdas que era *esa*, la que está en una carpeta con nombre de planeta.

**La segunda es la de tu asistente de IA.** Un agente como Claude Code o Codex no tiene un mapa de tu proyecto: lo explora como tú, abriendo archivos. Y cada archivo que abre se queda en su contexto, que es finito. Un archivo de 1,5 MB (en este proyecto hay unos cuantos de iconos) puede llenar de golpe buena parte de ese contexto. Con el contexto lleno, el agente empieza a olvidar o, peor, a inventar: te propone llamar a una rutina que no existe porque *sonaba bien*.

> **Sin:** Le he pedido a la IA que cambie el IVA y ha tardado un rato y me ha dicho que ha leído «los archivos relevantes».
>
> **Con:** ¿Cuántos?
>
> **Sin:** No lo sé. Muchos.
>
> **Con:** Ya. Los míos son tres, y sé cuáles.

## La idea: un índice

Un libro de mil páginas no se lee entero para encontrar una palabra: se mira el índice del final. El índice no es el libro; es una lista ordenada de «aquí aparece tal cosa» con el número de página. Cuesta hacerlo una vez y se consulta mil veces.

**MiGuguel hace el índice de tu código.** Recorre las carpetas que le dices, lee los archivos y guarda en una base de datos (SQLite) lo que luego necesitarás preguntar:

- el **texto**, línea a línea, para buscar palabras;
- los **símbolos**: qué clases, rutinas y constantes define cada archivo, y en qué línea;
- las **referencias**: quién usa qué identificador;
- las **dependencias**: qué unidad usa a qué otra;
- los **fragmentos** del código, para poder buscar *por significado* si tienes Ollama;
- y cosas más sutiles que verás a lo largo del libro, como qué cambió en cada indexación.

Con eso se pueden contestar en milisegundos preguntas que de otro modo te cuestan media tarde: *¿dónde se usa esto?, ¿qué pasa si lo cambio?, ¿quién llama a quién?, ¿qué código no usa nadie?*

## Qué es MiGuguel

Dicho en una frase: **un indexador y buscador local de código**, hecho en Delphi 13. Pero esa frase se queda corta. Hoy hace dos cosas, y conviene tenerlas claras desde el principio, porque cambian cómo se lee el resto del libro:

1. **Te dice qué hay en tu código.** Dónde está cada cosa, quién la usa, qué rompes si la tocas y qué sobra.
2. **Te dice qué han hecho tus agentes.** Si trabajas con Claude Code, Codex o parecidos, qué les pediste, qué cambiaron, qué falló y si lo que te contaron coincide con lo que se vio.

La segunda es más reciente y ha acabado siendo igual de importante. Un agente escribe en una tarde más código del que tú lees en una semana, y cuando algo va mal la pregunta no es «¿quién lo escribió?», sino **«¿qué se le pidió, qué hizo y por qué?»**. Sin un registro, la única respuesta es la memoria, y ya hemos quedado en que no da para tanto.

> **Sin:** El agente ha terminado. Dice que todo pasa.
>
> **Con:** ¿Y pasa?
>
> **Sin:** Lo dice él.
>
> **Con:** El mío también lo dice. Yo, además, lo miro.

Para eso están estas páginas. Son la **parte 6** del libro entera:

| Página | Para qué | Cap. |
|---|---|---|
| `/asistente` | Elegir qué activar, paso a paso | 21 |
| `/registrar-agentes` | Poner los hooks en un proyecto | 21 |
| `/encargos` | Lo que pediste, lo que contestó y lo que cambió | 22 |
| `/bitacora` | Cada paso del agente, con su resultado | 22 |
| `/atencion` | Lo que pide algo de ti hoy | 23 |
| `/mi-dia` | El resumen del día o de la semana | 23 |
| `/fallos-repetidos` | Los errores que vuelven, y qué vino después | 23 |
| `/archivos-conflictivos` | El código que se toca y se rompe una y otra vez | 23 |
| `/buscar-todo` | Buscar a la vez en encargos, decisiones, commits, bitácora, diálogos y código | 24 |
| `/dialogos` | Las conversaciones que archivaste | 24 |

En la web están en **Herramientas → Qué se ha hecho**. El asistente está también en **Herramientas**, el registro de agentes se abre desde **Trabajos**, y «Atención» sale además en el menú.

A MiGuguel se le pregunta por dos puertas:

- **Tú, desde una web** en tu propio ordenador (`http://127.0.0.1:8080`): buscas, navegas, ves grafos, revisas lo que hicieron los agentes. Más de cien páginas, aunque a diario usarás cuatro.
- **Tu agente, por MCP**, el protocolo con el que asistentes como Claude Code, Codex o Claude Desktop llaman a programas externos. Tiene **171 herramientas**, de las que solo se anuncian 23 esenciales (el capítulo 33 explica por qué menos es más). Así el agente pregunta en lugar de adivinar.

Muchas herramientas existen en las dos puertas; otras (`antes_de_cambiar`, `comprobar_cambio`, `reclamar`...) son sobre todo del agente, y las verás con su nombre y su salida en texto porque ese es el formato en que las lee: breve y sin adornos. Con lo tuyo pasa al revés: **lo que pediste a un agente y lo que se dijo no se le entrega a ningún agente**. Eso es para ti y se ve en la web.

## Quién manda aquí

La regla que ordena todo lo demás cabe en una línea: **los agentes trabajan, MiGuguel informa y tú decides.**

- **Al agente** le da contexto exacto en lugar de archivos enteros, y le comprueba si lo que acaba de cambiar rompe llamadas o si el índice está al día. Se equivoca menos, y cuando se equivoca lo descubre antes.
- **A ti** te da el registro de lo hecho y su porqué, y te señala lo que necesita tu atención hoy.
- **Ninguna de las dos cosas decide por ti.** Una herramienta da pistas, no veredictos; un mensaje de otra sesión es información, no una orden; y publicar, borrar o cambiar tu configuración sigue siendo cosa tuya.

Lee Object Pascal con un analizador propio (unidades, clases, herencia, rutinas, formularios `.dfm`), y también Python, JavaScript/TypeScript y C#. Con cualquier otra extensión lo trata como texto plano: sigues pudiendo buscar palabras, pero no hay símbolos.

## Por qué en local

Esta es una decisión de diseño, no un detalle:

- **Tu código no sale de tu equipo.** El servidor solo escucha en `127.0.0.1`: nadie más de la red puede verlo.
- **Con la búsqueda por palabras clave no se envía nada a ningún sitio.** Con la búsqueda por significado, los fragmentos se mandan a Ollama; si Ollama corre en tu máquina, tampoco salen. Eso lo decides tú en `MiGuguel.ini` y está **apagado por defecto**.
- **No hay cuota, no hay conexión, no hay «el servicio está caído».** Si tienes luz, tienes índice.

> **Sin:** ¿Y por qué no se lo pego todo a un chat y que lo lea?
>
> **Con:** Porque son 2898 archivos, porque el chat no va a recordarlos, y porque la mitad es del cliente y no quiere que esté en ningún chat.
>
> **Sin:** Ah. Eso último no lo había pensado.

## Qué te vas a encontrar en el libro

El libro tiene ocho partes y un epílogo, y no hace falta leerlas todas:

| Si… | Lee… |
|---|---|
| Quieres **buscar y entender código** tú mismo, desde la web | Partes 1, 2 y 3 |
| Trabajas con **un agente de IA** (Claude Code, Codex) y quieres saber qué hace | Partes 1 y 6; después, la 4 |
| Quieres **cambiar y limpiar** código con más seguridad | Partes 4 y 5 |
| Llevas **varias sesiones u ordenadores** a la vez | Parte 7 |
| **Mantienes o amplías MiGuguel** | Partes 1 y 8, y los apéndices |

Cada herramienta se explica con la misma ficha de cuatro preguntas, porque el libro no es un catálogo: es una explicación de *por qué querrías* cada cosa.

1. **¿Qué problema tenía yo antes?** Con un caso concreto.
2. **¿Qué hace, en una frase, y cómo se llama?**
3. **¿Cuándo la uso y cuándo no?**
4. **¿Cómo se ve lo que devuelve?** Con una salida real.

Casi todos los ejemplos salen de dos sitios: un **proyecto de demostración** pequeño llamado *Tienda* (con los defectos puestos a propósito, para que cada herramienta tenga algo que encontrar) y la **historia real de MiGuguel**, que se ha ido revisando con sus propias herramientas. Las salidas que verás están generadas por un script sobre ese proyecto, no escritas a mano, así que son lo que de verdad devuelve el programa.

Y de vez en cuando, te diré dónde falla una herramienta. Lo que sigue no es una venta: es un manual de uso con las costuras a la vista.

## Y ahora, manos a la obra

En el próximo capítulo vas a tenerlo funcionando en diez minutos. Si pasan once, no cuenta como fracaso: el reloj no lo vigila nadie y el café, tampoco.
