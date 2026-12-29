# 24. ¿Por qué está así? Historia de un archivo, «Buscar en todo» y diálogos

*De una línea de código a la frase con la que alguien la pidió. Y un buscador para cuando recuerdas haberlo hablado, pero no con quién.*

![¿Por qué está así? Historia de un archivo, «Buscar en todo» y diálogos](imagenes/cap24.svg)

> **Sin:** ¿Quién ha puesto este `Sleep(200)`?
>
> **Con:** `git blame`.
>
> **Sin:** Dice que he sido yo.
>
> **Con:** ¿Y has sido?
>
> **Sin:** He firmado el commit. Lo que se dice *ser*, no me acuerdo.

## Teoría exprés: de quién es una línea

`git blame` contesta **quién confirmó** una línea y cuándo. Durante treinta años eso bastó, porque quien la confirmaba era quien la había pensado. Con un agente, la firma es tuya y la línea no. Lo que quieres saber ya no es *quién*, sino **qué se estaba intentando hacer**.

Ese porqué puede estar en muchos sitios: en lo que pediste, en lo que te contestaron, en el mensaje del commit, en una decisión anotada o en un experimento que salió mal. Lo difícil no es guardarlo; es **acordarse de dónde quedó**.

## «Cómo se llegó aquí»: la historia de un archivo

**El problema.** Abres una unidad y no entiendes por qué tiene esa forma.

**La herramienta.** Al ver cualquier archivo en MiGuguel hay un desplegable, **Cómo se llegó aquí**. Junta en una línea de tiempo los encargos que lo tocaron, sus commits (también los de antes de cambiar de nombre), las decisiones y las notas. Al final, los experimentos fallidos que lo nombran.

Lo interesante es lo que dice de cada commit, porque **no finge saber más de lo que sabe**:

| Dice | Significa |
|---|---|
| **Este encargo** | Se hizo dentro de él, y ningún otro había tocado el archivo |
| **Cambiado en este encargo y confirmado después** | El cambio es de aquí; el commit vino luego |
| **Uno o varios de estos** | Lo tocaron varios antes del commit. Salen todos, sin elegir |
| **Solo el commit** | Es de antes de encender el registro, o se hizo a mano |

«Uno o varios de estos» es una respuesta peor que un nombre, y es la correcta. Elegir uno habría quedado más limpio y habría sido, algunas veces, falso.

## Pulsa el número de una línea

La versión corta. En el visor, **pulsa el número de una línea** y debajo aparece el último commit que la cambió y **el encargo del que salió**.

![El motivo de una línea, en el visor](generado/paginas/agentes-visor.png)

Si la línea todavía no está en ningún commit, salen los encargos que dejaron el archivo sin confirmar. Otra vez sin elegir: también pudiste cambiarla tú.

> **Sin:** Vale. El `Sleep(200)` salió de un encargo.
>
> **Con:** ¿Qué se pidió?
>
> **Sin:** «Que deje de fallar a veces al arrancar». Lo pedí yo.
>
> **Con:** Ya sabes por qué está. Y ya sabes que hay algo que falla a veces al arrancar.

## `/buscar-todo`: cuando no sabes dónde quedó

**El problema.** Recuerdas haber hablado de un tema. No recuerdas con qué agente, qué día, ni si acabó en código.

**La página.** `/buscar-todo` busca **a la vez** en los encargos, las decisiones, las notas y los experimentos, los commits, la bitácora, los diálogos y el código. Da los 20 resultados más recientes de cada clase, y se filtra por fuente, proyecto, agente y días.

Al buscar `freno` en el propio MiGuguel salen juntos la conversación en la que se habló de él, el commit que lo añadió con su explicación, los comandos que se lanzaron y los archivos donde está. Cinco sitios distintos y una sola pregunta.

**Cuándo sí.**

- **Antes de pedir algo.** Puede que ya se hiciera, o que se probara y saliera mal. Es el uso que más tiempo ahorra y el que menos apetece.
- **Al volver a un proyecto** después de unas semanas.
- **Cuando aparece un nombre que no te suena** y quieres su origen.

**Cuándo no.** Si solo buscas código, el buscador de siempre (capítulo 4) tiene más modos.

## Los experimentos que salieron mal

Hay un tipo de porqué que se pierde siempre: el de lo que **no** está. Probaste una idea, la mediste, no servía y la quitaste. El código queda limpio, sin rastro, y a los tres meses alguien tiene la misma idea.

En MiGuguel se apuntan en un archivo, `docs\EXPERIMENTOS_FALLIDOS.md`: qué se probó, qué se midió y por qué se deshizo. «Buscar en todo» lo lee, y «Cómo se llegó aquí» enseña los que nombran el archivo que miras. Es un simple documento de texto; copia la costumbre aunque no uses nada más de este libro.

## `/dialogos`: guardar una conversación para siempre

Los encargos caducan al cabo de un año, y se pueden borrar. Hay conversaciones que no quieres perder: la que decidió la arquitectura, la que explica una renuncia. Con GuGu-LLM encendido (`GuguLlm=1`, capítulo 32), cada encargo terminado tiene un botón, **Archivar en GuGu**, que guarda una copia fija.

`/dialogos` las enseña con su etiqueta, y las etiquetas no son intercambiables:

- **Capturado:** es un encargo que MiGuguel vio pasar. Prueba que **no ha cambiado** desde que lo archivaste; no prueba quién lo dijo.
- **Firmado:** es un mensaje que firmó una de las partes. Prueba **quién lo mandó**.

Y una advertencia seria: **la copia archivada no se puede borrar.** Ni siquiera borrando el encargo. Léela antes y comprueba que no lleva nada privado. No se archiva nada si no lo pides.

## Todo esto, sin salir de Delphi

> **Sin:** Muy bonito, pero yo vivo en Delphi. Para mirar una página web tengo que acordarme de que existe.
>
> **Con:** Pues que venga la página a verte.

**El problema.** Lo que has leído en estos tres capítulos está en el navegador, y el código lo tienes en Delphi. Lo que obliga a cambiar de ventana se mira menos. Y hay un caso en que mirarlo tarde sale caro: un agente cambia una unidad **mientras tú la tienes abierta**.

**La herramienta.** Una extensión para Delphi 13: una ventana que se acopla donde quieras y sigue al archivo que tienes delante. Está apagada de fábrica. Se enciende con `ExtensionIde=1`, y los pasos para compilarla e instalarla están en `docs\MANUAL_USUARIO.md`.

| Botón | Qué contesta |
|---|---|
| **Unidad** | Qué pediste sobre este archivo, sus commits, decisiones, notas, hallazgos y pruebas, y quién lo usa |
| **Cambios** | Qué líneas han cambiado desde el último commit |
| **Usos** (`Ctrl+Alt+U`) | Dónde se usa el nombre que hay bajo el cursor |
| **Buscar…** (`Ctrl+Alt+G`) | Dónde más aparece lo que has seleccionado |
| **Hoy** | Qué pide atención y qué has encargado hoy |
| **Nota…** y **Decisión…** | Nada: aquí escribes tú, y queda guardado con el archivo |
| **Más…** | Por qué está así esta línea, qué falta por revisar antes del commit, quién llama a esta rutina, qué significa este error y algunas más |

Doble clic en una línea te lleva a ella. Con el botón derecho sobre un hallazgo dices si es verdad, si es una falsa alarma o si ya está arreglado. Y al revés también funciona: con Delphi abierto, el botón **Abrir en Delphi** del navegador va a la línea exacta.

**Lo que tú quieras.** En **MiGuguel › Funciones…** cada una tiene su casilla. Vienen apagadas las marcas de color del margen, ejecutar las pruebas y explicar una rutina con el modelo de tu red: pintar en tu editor, lanzar programas y usar un modelo son cosas que se eligen.

**Los dos avisos.** No hace falta preguntar por ellos; salen solos:

- **Un agente ha cambiado este archivo.** Dice cuál, a qué hora y qué le habías pedido. Se queda ahí hasta que pulsas **Visto**.
- **El archivo ha cambiado en el disco y tú tienes cambios sin guardar.** Da igual quién lo haya tocado. Si guardas, se pierde lo que escribió el otro; si recargas, lo tuyo. La extensión no elige por ti: te lo dice antes de que elijas sin saberlo.

> **Sin:** ¿Y el agente puede usar la ventana para tocarme el Delphi?
>
> **Con:** No. La extensión pregunta y MiGuguel contesta. No cambia tu código, y las notas que salen de ahí las escribes tú.

**Cuándo no.** Si trabajas sin agentes y con un proyecto pequeño, te bastan los atajos de usos y de búsqueda. Y para repasar un encargo entero, con su conversación y sus pruebas, el navegador sigue siendo mejor sitio: en una columna estrecha no cabe una historia.

## Dónde falla

- **Solo encuentra lo que se guardó.** Que no salga nada no prueba que no se hiciera.
- **La historia empieza el día que enciendes el registro.** De lo anterior quedan los commits y las decisiones escritas.
- **Lo que cambias a mano entre dos encargos** no se distingue: aparecerá junto a ellos.
- **El encargo dice qué se pidió, no por qué era buena idea.** Para eso sigue existiendo `registrar_decision` (capítulo 15), y sigue mereciendo la pena. Desde el propio encargo, **Guardar como decisión** te da el texto medio escrito.
- **La extensión se entera de los agentes por los hooks** (capítulo 21). Si el agente cambió el archivo con un comando, el aviso llega al acabar el encargo. El de los cambios sin guardar no los necesita.
- **«Cambios» lee el disco**, así que no cuenta lo que aún no has guardado en Delphi. Y no distingue tus líneas de las del agente.
- **Con un nombre muy común, «Usos» no sale de su proyecto.** Si ya aparece en más de 30 archivos, no mira en los demás.

## Resumen para llevar

| Quieres saber… | Usa… |
|---|---|
| Por qué está así un archivo | «Cómo se llegó aquí», en el visor |
| De dónde salió una línea | Pulsa su número |
| Dónde se habló de algo | `/buscar-todo` |
| Si esa idea ya se probó | `/buscar-todo`, en «Decisiones, notas y experimentos fallidos» |
| Conservar una conversación | **Archivar en GuGu**, y `/dialogos` |
| Lo mismo, sin salir de Delphi | La extensión (`ExtensionIde=1`) |

Todo lo de estos tres capítulos cuenta lo que **ya pasó**. Falta lo que quieres que **no llegue a pasar**.
