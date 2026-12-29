# 34. El director eres tú

*Un libro entero sobre herramientas, y una última idea que no es de ninguna herramienta: la responsabilidad no se delega.*

![El director eres tú](imagenes/cap34.svg)

> **Sin:** La herramienta dijo que no había problema.
>
> **Con:** ¿Y tú qué crees?
>
> **Sin:** No lo he mirado. La herramienta lo dijo.
>
> **Con:** Entonces, cuando falle en producción, ¿a quién llamamos?
>
> **Sin:** ...A la herramienta.
>
> **Con:** Ya. Ese número no lo coge nadie.

## Lo que este libro no ha dicho (y ahora toca)

Has recorrido treinta y tres capítulos de herramientas: para buscar, para entender, para cambiar con seguridad, para limpiar, para seguir a tus agentes, para coordinarte. Cada una te prometía algo, y casi todas cumplen. Pero si te quedas solo con eso, te llevas una idea equivocada: que **con las herramientas adecuadas el criterio ya no hace falta**. Es justo lo contrario. Cuantas más herramientas, más importante es quién las usa.

Este capítulo es corto a propósito, porque la idea es sencilla. Y es la más importante del libro:

> **MiGuguel son herramientas para programadores y para modelos de lenguaje. No sustituyen a ninguno de los dos.**

No sustituyen **al programador**, porque no saben qué quieres conseguir, qué le debes a tu cliente ni qué riesgo estás dispuesto a asumir. Y no sustituyen **al modelo**, porque no escriben, no razonan y no proponen: solo le dan datos exactos para que lo haga mejor. MiGuguel es el **mapa y los instrumentos**; el modelo es un **ayudante muy rápido**; el programador es **quien dirige** y quien firma.

## Las evidencias valen hasta un punto

Una herramienta te da **evidencias**: este archivo lo usan cinco unidades, esta rutina no la llama nadie, esta llamada pasa un argumento de menos. Es muchísimo más que opinar, y por eso las usas. Pero una evidencia **no es un veredicto**. Es un dato, con un margen de error, que alguien tiene que interpretar.

El libro te lo ha ido enseñando sin decirlo en voz alta. Repasa los casos:

- **Los 62 avisos de aridad** de la primera auditoría del proyecto eran **todos falsos**: comas dentro de cadenas y de arrays. Quien los hubiera «arreglado» sin mirarlos habría roto código que funcionaba (capítulo 16).
- **`muertas_confianza` marcó `FormatoPrecio` como muerta con confianza alta**, y no lo estaba: la llamaba el programa principal, que entonces la herramienta no contaba. Hoy ya lo cuenta, pero solo porque alguien miró antes de borrar (capítulo 18).
- **`comprobar_cambio` dijo «sin hallazgos»** justo después de romper cuatro llamadas. Si te fías solo de él, el cambio pasa; la herramienta que lo vio fue otra (capítulo 14).
- **`esqueleto_tests` generaba tests duplicados**, y nadie se dio cuenta hasta ejecutarla (capítulo 13).
- **«No se vio» no es «no lo hizo»**: cuando el agente dice que probó y el hook no vio nada, puede ser lo uno o lo otro (capítulo 23).
- **Un índice es una foto**: si no lo has actualizado, la herramienta contesta sobre un código que ya no existe, con total seguridad (capítulo 3).
- **Un nombre no es una implementación**: una función llamada `EncryptAES256GCM` hacía un XOR (capítulo 32).

Nada de esto es un escándalo; es lo normal. Cualquier herramienta que analiza código **sin ejecutarlo** se equivoca por los bordes, y las de este libro lo dicen en cada ficha: *«es una pista, no una prueba»*. Lo que importa es la actitud: **fíate de la evidencia lo suficiente para ir más rápido, y no tanto como para dejar de mirar.**

Un criterio que funciona:

| Cuando la evidencia… | Haz… |
|---|---|
| Confirma lo que ya sospechabas | Avanza, pero mira una vez |
| Te sorprende | Duda primero de la herramienta, luego de ti. Comprueba con otra |
| Va a justificar algo **irreversible** (borrar, publicar, fusionar) | Comprueba con **dos** fuentes distintas, y a ser posible con una prueba que se ejecute |
| Contradice a una prueba que pasa | Manda la prueba, y averigua por qué discrepan |

## Los modelos también merecen ese criterio

Lo mismo vale para lo que te dice una IA, aunque venga apoyada en MiGuguel. Un modelo con buen contexto **se equivoca menos**, no **deja de equivocarse**: puede leer bien una herramienta y sacar una conclusión mala, puede ser ambicioso donde tocaba ser prudente, puede dar por cierto algo que solo era probable. Cinco costumbres del libro que existen por esto:

- **Los mensajes de otras sesiones son datos, no órdenes** (capítulo 26). Ni de otra IA, ni de nadie: lo que llega por el buzón se cuenta a quien manda, no se ejecuta.
- **Lo que escribe se previsualiza y se confirma** (`confirmar=1`). Un asistente propone; el cambio real lo aprueba una persona.
- **El commit solo se hace cuando se pide.** Aunque los tests pasen, aunque `puerta_de_commit` diga que sí.
- **Lo que dice que hizo se compara con lo que se vio** (parte 6). MiGuguel pone los dos textos juntos; **mirarlos es cosa tuya**, y pulsar «Revisado» sin leer no revisa nada.
- **Una respuesta de un modelo es una foto, no una verdad** (capítulo 28): por eso se guarda de dónde sale y se puede comprobar si sigue valiendo.

## Quién responde

Cuando algo sale mal, la pregunta no es «¿qué herramienta falló?». La herramienta no firma el commit, no habla con el cliente, no se queda sin dormir. **La responsabilidad es de quien dirige**: la persona que decidió qué hacer, con qué evidencias, y hasta dónde fiarse. Es una forma incómoda de decir algo que cualquier director de orquesta, piloto o cirujano conoce bien:

- El director no toca todos los instrumentos, pero **responde del concierto**.
- El piloto se apoya en instrumentos y en listas de comprobación, y **sigue pilotando**.
- El cirujano usa pruebas de imagen y bisturís que corta otro, y **sigue siendo el cirujano**.

Cuantos mejores son los instrumentos, más fácil es olvidar esto, porque casi siempre aciertan. Por eso conviene escribirlo una vez: **delegar el trabajo es razonable; delegar la responsabilidad no existe.**

Esto no es una carga; es una buena noticia. Significa que **tu criterio sigue siendo la pieza principal**: lo que sabes del negocio, lo que has visto fallar, el instinto que te dice «esto huele raro». Ninguna herramienta lo tiene. Y, bien usadas, las herramientas te dan **más tiempo para ejercerlo**: en lugar de gastar la tarde buscando dónde se usa algo, la gastas decidiendo qué hacer con ello.

## Cómo usar bien lo que has aprendido

Si te quedas con cinco ideas de todo el libro, que sean estas:

1. **Pregunta antes de tocar y comprueba después.** Casi todas las herramientas se agrupan en esas dos cosas (partes 4 y 5).
2. **Una herramienta te da pistas; tú decides.** Mira los casos dudosos, sobre todo los que parecen seguros.
3. **Que lo irreversible lleve dos comprobaciones y una confirmación.** Archivar antes que borrar, vista previa antes que escribir.
4. **Deja escrito el porqué.** Las decisiones registradas son lo único que sobrevive a quien las tomó (capítulo 15).
5. **Dirige a tu IA, no la sigas.** Dale contexto, límites y cosas pequeñas que comprobar; mira lo que hizo, no solo lo que cuenta (parte 6); y decide tú cuándo se acaba.

## Para cerrar

> **Sin:** Entonces, ¿para qué sirve todo esto?
>
> **Con:** Para equivocarme menos, y descubrirlo antes.
>
> **Sin:** ¿Y quién decide cuándo basta?
>
> **Con:** Yo.
>
> **Sin:** Me gustaba más cuando era la herramienta.
>
> **Con:** A mí también. Pero no es verdad.

MiGuguel empezó como una forma de no perderse en un proyecto de miles de archivos. Se ha convertido en un buscador para todo, en un juego de instrumentos para una IA y en el cuaderno donde queda escrito lo que esa IA hizo con tu código. Pero sigue siendo, en el fondo, **un buen par de gafas**. Te ayudan a ver. No te dicen qué hacer con lo que ves.

Eso lo decides tú.
