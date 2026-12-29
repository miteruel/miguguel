# 22. Qué pediste y qué pasó: encargos y bitácora

*Dos registros del mismo trabajo. Uno lo cuenta por lo que tú pediste; el otro, por lo que el agente hizo. Y entre los dos, una pregunta incómoda.*

![Qué pediste y qué pasó: encargos y bitácora](imagenes/cap22.svg)

> **Sin:** Ha cambiado catorce archivos.
>
> **Con:** ¿Qué le habías pedido?
>
> **Sin:** Que corrigiera una errata.
>
> **Con:** ¿Y los otros trece?
>
> **Sin:** Eso me pregunto yo desde el martes.

## Teoría exprés: declarado y observado

Un piloto cuenta cómo fue el vuelo. La caja negra también. Normalmente coinciden, y nadie mira la caja negra. El día que no coinciden, es lo primero que se busca.

Con un agente pasa igual. Hay dos fuentes:

- **Declarado:** lo que el agente dice que hizo. Es su versión. Suele ser buena, y explica cosas que un registro no puede explicar.
- **Observado:** lo que vio el hook. No explica nada, pero no se olvida de nada ni se convence de nada.

Ninguna sustituye a la otra. Lo útil es tenerlas **juntas y etiquetadas**, para saber siempre de dónde sale cada frase.

## `/encargos`: la historia contada por lo que pediste

**El problema.** Dentro de un mes, nadie recordará por qué se cambió aquello. El diff dice *qué* cambió. El porqué era una frase tuya en un chat que ya no está abierto.

**La página.** `/encargos` guarda **una entrada por cada cosa que pides**: tu petición con tus palabras, lo que contestó el agente al terminar, los archivos que cambiaron, los commits que salieron y los comandos que se le vieron lanzar.

![Un encargo por dentro](generado/paginas/agentes-encargo.png)

*(Las capturas de esta parte son de un repositorio de prueba con un solo archivo, `Uno.pas`, y tres encargos inventados.)*

Tres detalles de cómo está hecho:

- **Los archivos salen de git, no del agente.** Se compara el repositorio al empezar y al terminar, así que da igual si editó con su herramienta o con un comando de consola: si cambió, sale.
- **«Ver las líneas que cambiaron»** enseña el diff allí mismo. Se le pregunta a git, y la página dice de dónde lo ha sacado.
- **Se busca** por texto de la petición o de la respuesta, por archivo y por commit. La pregunta «¿de qué encargo salió este commit?» tiene respuesta.

**Cuándo sí.** Nada más terminar el agente: abres su encargo, miras qué cambió y pulsas **Revisado**.

**Cuándo ojo.** Si tú tocas un archivo a mano mientras el agente trabaja, también saldrá en su encargo: git no sabe de quién son las manos. Y si había otra sesión a la vez en el mismo proyecto, la página avisa de que pueden estar mezclados.

### ¿Y si lo deshago?

**El problema.** El encargo salió mal, y quieres volver a como estaba. Git te devuelve al último commit, no a hace una hora: si tenías cosas tuyas a medias, se van también.

**La página.** Con `EncargosFotosDias` puesto (de fábrica es `0`, apagado), MiGuguel guarda cómo estaban los archivos antes y después de cada encargo. Dentro del encargo sale **Qué pasaría si se deshace**, y te dice de cada archivo si volvería a como estaba, si se puede conservando lo que cambió después, o si choca y tendrías que decidir tú.

**De momento solo mira.** No hay botón para deshacer. Primero conviene ver si acierta.

**Cuándo ojo.** Lo que Git ignora no se ve. Y lo que se guarda es tu código, comprimido pero sin cifrar, junto a la base de MiGuguel.

### Qué gastó

Cada encargo terminado de Claude Code dice también **cuántos tokens usó**, por modelo y con los de sus subagentes. `/mi-dia` suma los del día o la semana.

**Para qué sirve.** No es para racanear. Es para ver lo que se sale de lo normal: si corregir una errata gastó diez veces más que ayer, algo pasó, y casi siempre es que el agente estuvo dando vueltas. Abre ese encargo y mira la bitácora. A veces la culpa es de la petición, que era vaga.

**Lee bien la cifra.** Casi todo lo de entrada suele ser *leído de caché*: la conversación entera se vuelve a mandar en cada paso, y lo repetido se cobra mucho más barato. Un número de muchos millones asusta más de lo que cuesta.

**El dinero lo pones tú.** MiGuguel no trae precios, porque cambian y se quedarían viejos. Si copias los de tus modelos en `PreciosTokens`, sale un coste estimado en dólares. Con una suscripción, esa cifra es lo que habría costado por API, no lo que pagas.

**Lo que no cuenta:** Codex, los encargos de antes de encenderlo y algunos gastos aparte, como las búsquedas web. Cuando no hay datos dice que no se sabe, **nunca cero**. Para la factura, la consola de tu proveedor.

## `/bitacora`: cada paso, con su resultado

**El problema.** Algo se rompió a las seis y diez, y quieres saber qué se lanzó a las seis y ocho.

**La página.** `/bitacora` es la lista de **lo que el agente hizo**: cada edición y cada comando, clasificados (una compilación, unas pruebas, un commit) y con cómo acabaron.

![La bitácora](generado/paginas/agentes-bitacora.png)

| | Encargos | Bitácora |
|---|---|---|
| Responde a | ¿Qué pedí y qué salió de ahí? | ¿Qué hizo exactamente y qué falló? |
| Cada línea es | Una petición tuya | Una acción del agente |
| De fábrica | Apagado (`EncargosTrabajos`) | Anota en cuanto el hook está puesto |
| Dice cuánto costó | Sí, los tokens (Claude Code) | No |
| Se conserva | 365 días (`EncargosDias`) | 90 días (`BitacoraDias`) |
| ¿Se puede borrar? | Sí, cada encargo | A mano no: caduca sola |
| ¿La lee un agente? | No | Sí, si la pide |

Un encargo puede tener decenas de acciones, o ninguna. Lo normal es empezar por el encargo y bajar a la bitácora solo cuando algo no cuadra.

## `registrar_accion` y `bitacora`: la versión del agente

Lo **declarado** llega por MCP. Con **`registrar_accion`**, el agente deja constancia de un paso: qué tipo de cosa era, cómo acabó y un resumen de una línea. Puede contar lo que un hook no ve nunca, como *una decisión*. Con **`bitacora`** la consulta, por ejemplo para revisar lo que hizo otra sesión.

Y entonces MiGuguel hace la comparación. Si el agente declara que una compilación, unas pruebas o un commit acabaron **bien**, se busca detrás algo observado en las tres horas anteriores:

| Sale | Significa |
|---|---|
| **Respaldada** | El hook vio lo mismo acabar bien |
| **Contradicha** | Lo último que vio de eso falló |
| **Sin respaldo** | No vio nada de eso |

Cuidado con la tercera. **«Sin respaldo» no es «mentira»**: puede que lo hiciera donde el hook no mira, o que ese agente no tenga hook. Es la diferencia entre un testigo que dice «no fue así» y uno que dice «yo no estaba».

> **Sin:** O sea, que pillas al agente mintiendo.
>
> **Con:** Casi nunca miente. Lanza las pruebas, fallan tres, arregla dos y al final escribe «todo correcto» porque se acuerda del último verde.
>
> **Sin:** Eso también lo hago yo.
>
> **Con:** Por eso lo apunta otro.

## Qué se guarda y qué no

- **De una edición**, la ruta; no el contenido, salvo que enciendas `EncargosFotosDias`.
- **De un comando**, el comando y el final de su salida.
- **De un encargo**, el texto entero de tu petición y de la respuesta.
- **Los secretos conocidos** (claves de API, contraseñas con pinta de contraseña) se quitan antes de guardar. «Conocidos» es la palabra importante: si pegas algo privado que no lo parece, se queda. Puedes borrar ese encargo.

Y todo está en tu disco, en la base de MiGuguel.

## Dónde falla

- **`ok` significa «el comando no dio error»**, no «está bien hecho». Unas pruebas en verde que no prueban nada también son `ok`.
- **Sin hook no hay registro**, y con MiGuguel parado tampoco. El hueco no se rellena después.
- **La respuesta del agente es su versión**, aunque esté guardada con buena letra.

## Resumen para llevar

| Quieres saber… | Mira… |
|---|---|
| Qué pediste y qué salió de ahí | `/encargos` |
| Qué pasaría si lo deshago | El encargo, con `EncargosFotosDias` puesto |
| Cuántos tokens costó | El encargo, «Qué gastó»; `/mi-dia` los suma |
| Qué se lanzó a tal hora y cómo acabó | `/bitacora` |
| Si lo que declara tiene algo detrás | La columna «Contraste» |
| Lo que un agente cuenta de sí mismo | `registrar_accion` (escribe), `bitacora` (lee) |

Tener el registro es la mitad. La otra es que **un registro que nadie mira no controla nada**. El siguiente capítulo es para que mirarlo cueste dos minutos.
