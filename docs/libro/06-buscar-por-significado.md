# 6. Buscar por significado

*Cuando no sabes cómo se llama lo que buscas. Con teoría de embeddings sin una sola ecuación.*

![Buscar por significado](imagenes/cap06.svg)

Hasta ahora, todo lo que has buscado lo has buscado **por nombre**: una palabra, un trozo de nombre, un identificador. Pero a veces no sabes el nombre. Sabes **qué hace**.

> **Sin:** Sé que en algún sitio se comprueba que el NIF es válido.
>
> **Con:** ¿Cómo se llama la rutina?
>
> **Sin:** Si lo supiera no estaría preguntando.
>
> **Con:** Pues busca `NIF`.
>
> **Sin:** Ya. Salen ochenta. La que valida el dígito de control es una que se llama `ComprobarIdentificacionFiscal`.
>
> **Con:** Entonces `NIF` no te lo iba a encontrar nunca. Necesitas buscar por **significado**.

Este capítulo trata de eso. Es la parte más «de moda» de MiGuguel y también la más fácil de usar mal, así que además de la herramienta te cuento cuándo **no** conviene.

## Teoría exprés: un vector es una dirección en el mapa del significado

Imagina un mapa. En un mapa de verdad, dos ciudades cercanas están cerca *en el territorio*. Ahora imagina un mapa donde la cercanía no es geográfica sino de **significado**: «perro» está cerca de «gato» y lejos de «hipoteca»; «validar un NIF» está cerca de «comprobar un documento de identidad» y lejos de «pintar un botón».

Una **embedding** (un «vector», en la jerga) es la **dirección de un texto en ese mapa**: una lista de números que lo sitúa. No la inventas tú: la calcula un modelo de lenguaje especializado, entrenado precisamente para que los textos de significado parecido queden en direcciones parecidas.

Con eso, buscar por significado es muy simple en teoría:

1. Calculas la dirección de lo que buscas («dónde se valida el NIF»).
2. Calculas la dirección de cada trozo de tu código.
3. Te quedas con los trozos cuya dirección **más se parece** a la de tu pregunta. «Se parece» se mide con el **coseno** del ángulo entre las dos direcciones: apuntando igual, 1; sin relación, 0.

Tres consecuencias de este esquema que explican casi todo lo que te va a pasar:

- **Los trozos se calculan una vez** (al indexar) y se guardan. La pregunta se calcula en el momento.
- **El modelo es el que manda.** Dos modelos distintos dan mapas distintos, y sus vectores no se pueden comparar. Por eso, si cambias de modelo hay que regenerar todos los vectores.
- **No entiende de exactitud, entiende de parecido.** Eso es una virtud cuando buscas ideas y un defecto cuando buscas un nombre.

## Cómo lo hace MiGuguel

1. **Al indexar** (si lo activas), cada fragmento de código se divide en **trozos de 1200 caracteres**, con 200 de solape para no cortar una idea justo por la mitad. Cada trozo se manda a **Ollama** (el modelo por defecto es `nomic-embed-text`) y el vector que vuelve se guarda en el índice. Solo se calculan los fragmentos **que faltan**: reindexar un archivo solo recalcula lo que cambió.
2. **Al buscar**, se calcula el vector de tu pregunta (con una pequeña memoria para no repetirlo), se compara con los vectores del ámbito y se devuelven los trozos más parecidos, **uno por fragmento**.

Tres cosas que debes saber de antemano:

- **Está apagado por defecto** (`SemanticaActiva=0`). Con el valor por defecto, no se hace **ninguna** petición a Ollama. Se activa en el asistente (`/asistente`, paso «IA local»), que comprueba si Ollama responde y qué modelos tienes, o a mano en `MiGuguel.ini`; y por trabajo, con la casilla *Generar embeddings*.
- **Tu código se manda a Ollama.** Si `OllamaUrl` apunta a `localhost`, no sale de tu equipo. Si lo apuntas a otra máquina, ese código viaja hasta ella. Es una decisión tuya, y es una de las pocas partes de MiGuguel donde el código se envía a un modelo (las otras son los resúmenes, las entidades y `ask_code`, que usan el modelo de chat: mira a dónde apunta antes de activarlos). Ojo con los modelos de Ollama «de nube»: se piden a tu máquina, pero se ejecutan fuera. El asistente no los propone nunca.
- **Hace el indexado más lento.** Es una fase más (embeddings), que va después de leer los archivos. Para un proyecto grande, puede ser mucho más lenta que indexar.

## `buscar_por_intencion`: la búsqueda que mezcla las dos

**El problema.** Quieres buscar por lo que hace el código, pero también quieres que, si ya sabes una palabra, esa palabra pese.

**La herramienta.** `buscar_por_intencion` toma una pregunta en lenguaje natural («dónde se valida el NIF») y la busca **de dos maneras a la vez**: por palabras (como `search_code`) y por significado. Cada resultado dice **qué criterio lo trajo** (devuelve 10 por defecto y como mucho 50). Los dos rankings se combinan con una fórmula sencilla, la *fusión de rangos recíprocos* (`1 / (60 + posición)`): que un archivo salga alto en las dos listas vale más que salir el primero en una sola.

Formato de la salida (con un ejemplo ilustrativo, no una salida real: la demostración del libro se indexa sin semántica, y prefiero no inventarte una respuesta):

```
- C:\Proyecto\src\Fiscal.pas [léxico #4, semántico #1] (en ComprobarIdentificacionFiscal)
- C:\Proyecto\src\Clientes.pas [semántico #2] (en ValidarCliente)
- C:\Proyecto\src\Nif.pas [léxico #1]
```

Lee esos corchetes: `léxico #4, semántico #1` significa «por palabras salió cuarto, por significado salió el primero». Te dicen *por qué* te ha traído cada resultado, y eso te permite decidir cuánto fiarte.

**Cuándo sí.**

- Tienes una **idea** y no un nombre: «dónde se calcula el IVA», «qué código reintenta una conexión».
- Entras a un proyecto **ajeno** y no conoces el vocabulario.
- Tus palabras y las del código no coinciden (tú dices *cliente*, el código dice *tercero*).

**Cuándo no.** Si ya sabes cómo se llama, `search_code` o `find_usages`. Y si la semántica está apagada (`SemanticaActiva=0`), la parte por significado no se aplica y solo trabaja la de palabras. Y ojo con esa parte de palabras: exige que **todas** las palabras estén en la misma línea, así que una pregunta larga («dónde se valida el NIF») no encuentra nada *por palabras*. Sin semántica, usa una o dos palabras específicas; con ella, la parte por significado compensa.

**La versión web.** Son las pestañas **Semántica** (solo significado) e **Híbrida** (palabras y significado juntos, el mismo mecanismo que acabas de ver).

## `ask_code`: preguntar al código

**El problema.** No quieres una lista de sitios: quieres una **respuesta**.

**La herramienta.** `ask_code` responde una pregunta en lenguaje natural usando un **modelo de lenguaje local** (Ollama), y lo hace en dos pasos. Primero busca por significado los **seis fragmentos** más relevantes; luego se los da al modelo junto con tu pregunta y le pide que **responda en español, usando solo esos fragmentos y citándolos como `[1]`, `[2]`**. Esa técnica se llama RAG (*retrieval-augmented generation*, generación apoyada en recuperación), y su gracia es que el modelo **responde sobre tu código, no sobre lo que se acuerda de internet**.

La respuesta vuelve con sus fuentes, para que las compruebes. En la web es la pestaña **Preguntar**.

**Cuándo sí.** Preguntas de comprensión: «¿cómo funciona el indexado incremental?», «¿qué pasa cuando un archivo cambia a mitad de indexar?».

**Cuándo no, y ojo.**

- **Es lento a propósito.** Un modelo local puede tardar minutos, y MiGuguel espera hasta cinco. Solo se lanza **cuando tú lo pides** (pulsas el botón; no responde mientras tecleas).
- **Los modelos pequeños no siempre citan.** El prompt se lo pide, pero un modelo pequeño puede olvidarse. Si no cita, **no te fíes**: pide las fuentes o repite con `buscar_por_intencion`.
- **Sin fuentes, no responde.** Si la búsqueda no encuentra fragmentos, MiGuguel no le pregunta al modelo: antes que inventar, calla.
- Necesita **dos modelos distintos**: el de embeddings (`OllamaModelo`) y el de chat (`OllamaModeloChat`). Son independientes.

> **Sin:** Le pregunto a la IA y me contesta con mucha seguridad. A veces se equivoca.
>
> **Con:** La mía también. Por eso me da el número de la fuente. Compruebo la fuente.
>
> **Sin:** ¿Y si no la da?
>
> **Con:** Entonces es una opinión.

## Cuándo la búsqueda por significado es *peor*

Conviene decirlo en voz alta, porque es el error más común de quien acaba de descubrirla:

| Quieres… | Usa… | Por qué |
|---|---|---|
| Un **identificador exacto** (`Redondear`) | `search_code`, `find_usages` | El significado no distingue `Redondear` de `Truncar`: para él «parecen» lo mismo. |
| **Todos** los usos de algo | `find_usages` | La semántica devuelve «los más parecidos», no «todos». |
| Una palabra **rara o inventada** (`Pelayo`, `Agroseguro`) | `search_code` | El modelo no sabe qué significa un nombre propio. |
| Una **idea**, sin saber el nombre | **La semántica** | Aquí gana por goleada. |
| Entender cómo funciona algo | `ask_code` | Te junta seis fragmentos y los explica. |

La regla práctica: **por nombre cuando lo sabes, por significado cuando no.** Y cuando dudes, la híbrida.

## Dos historias reales

**El trabajo que se quedó en 0.** Uno de los trabajos de este proyecto, de 1551 archivos, tenía 16 591 fragmentos pendientes de vectorizar y se quedaba parado en `0/16591` aunque lo reiniciaran. Los vectores ya calculados (en toda la base había más de 44 000) estaban a salvo; el problema era el **primer lote**. Incluía `uFontAwesomeIcons.pas` (1,8 MB) y `uBootstrapIcons.pas` (1,5 MB): archivos de iconos, **un solo fragmento** cada uno. Troceados en 1200 caracteres salen **1811 y 1505 trozos**. En total, unos **3445 trozos en una sola petición** a Ollama, que no cabía en los 120 segundos de espera. Fallaba siempre, por mucho que se reiniciara.

La solución fue poner límites: **como mucho 24 trozos por fragmento** (un archivo de iconos no necesita 1800 vectores para saber que es un archivo de iconos) y **como mucho 64 trozos por petición**. Con el lote real: de 3445 trozos en una petición que no terminaba, a **85 trozos en dos peticiones, 6,3 segundos**. La lección: *los límites de tamaño no son un detalle: un dato atípico bloquea un proceso entero.*

**Cuando el modelo falla, el trabajo se pausa.** Antes, si Ollama no respondía, el trabajo terminaba como si nada y, al relanzarlo, el contador empezaba otra vez desde cero (aunque los vectores guardados no se perdían, daba esa impresión). Ahora, un fallo del modelo deja el trabajo **Pausado**, con el motivo a la vista; al arreglar Ollama y pulsar **Reanudar**, **sigue por donde iba** y el contador suma lo hecho. O lo cancelas, si prefieres. Lo ya generado se conserva.

## Resumen para llevar

- Un **vector** es la dirección de un texto en un mapa de significado; buscar es encontrar las más cercanas.
- Es **opcional y local por defecto**; si lo usas, el código viaja a Ollama.
- **`buscar_por_intencion`** mezcla palabras y significado y te dice qué criterio trajo cada resultado.
- **`ask_code`** responde con fuentes; compruébalas.
- **Por nombre cuando lo sabes, por significado cuando no.**

Con esto termina la parte de *buscar*. En el siguiente capítulo, lo que MiGuguel sabe **resumir**: carpetas, unidades y proyectos enteros, para cuando quieres la foto general antes de meterte en los detalles.
