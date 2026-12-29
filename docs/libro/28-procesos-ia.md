# 28. Procesos de IA por lotes y prompts

*Preguntarle lo mismo a un modelo sobre treinta archivos, sin quedarte mirando, y saber después si la respuesta sigue valiendo.*

![Procesos de IA por lotes y prompts](imagenes/cap28.svg)

> **Sin:** Le pregunté al modelo qué variables globales tiene cada módulo.
>
> **Con:** ¿Cuántos módulos?
>
> **Sin:** Veintidós. Pego uno, espero, copio la respuesta, pego el siguiente...
>
> **Con:** Yo lanzo uno y me tomo un café.
>
> **Sin:** ¿Y cuando cambie el código?
>
> **Con:** Tu respuesta estará caducada y no lo sabrás. La mía me lo dice.

## Teoría exprés: un prompt es una receta

Un **prompt** es el texto que le das al modelo para que haga algo: «resume esta unidad», «lista sus variables globales». Se parece mucho a una receta: **ingredientes** (el archivo) y **pasos** (las instrucciones). Si cambias la receta, cambia el plato.

Eso tiene una consecuencia práctica que casi todo el mundo descubre tarde: **si un prompt vive escrito dentro del programa, cambiarlo exige recompilar.** Y una respuesta del modelo **sin saber con qué prompt y sobre qué versión del código se hizo** es un dato que no puedes comprobar ni repetir. Los dos problemas tienen solución barata, y es lo que hace este capítulo.

(Todo lo de aquí **necesita un modelo**: la búsqueda semántica activada y Ollama —u otro proveedor— respondiendo. Sin eso, las herramientas existen pero no tienen a quién preguntar. Los ejemplos de este capítulo no salen de la demostración sino del propio MiGuguel.)

## `prompts_listar`: las recetas, a la vista

**El problema.** ¿Qué le dice MiGuguel exactamente al modelo cuando resume, o cuando audita? Y si no te gusta, ¿cómo lo cambias?

**La herramienta.** Los prompts salen de un **catálogo**. `prompts_listar` los enseña y dice cuáles has personalizado: los de los **resúmenes**, las **entidades**, las **preguntas** al código, la explicación de una rutina, el mensaje de commit, la revisión de hallazgos y las **consultas por lotes**. Son veinte.

Para cambiar uno **sin recompilar**, edítalo en **Herramientas → Procesos IA** (`/procesos`), con *Guardar* y *Restaurar*, o pon tu texto en `prompts\<id>.txt`, junto al programa. Desde ese momento **manda el tuyo**, y `prompts_listar` lo marca como personalizado.

Esto responde, de paso, una de las preguntas más frecuentes sobre MiGuguel: *«¿dónde se editan los prompts del resumen?»* → en `prompts\resumen.unidad.txt`. La regla del proyecto para quien programa es la contraria: **no pongas un prompt nuevo como literal en el código; añádelo al catálogo**, para que se pueda ver y editar.

## `consulta_lote`: el mismo prompt, muchos archivos

**El problema.** Quieres aplicar **una pregunta a varias unidades** (qué variables globales tiene cada una, qué hace cada una) y quedarte con las respuestas ordenadas.

**La herramienta.** `consulta_lote` lanza un prompt sobre **varios `.pas` de un trabajo, en segundo plano**, y guarda el resultado en una carpeta de `consultas\`. Devuelve el nombre de esa carpeta. Tres cosas importantes:

- **Un hilo aparte, sin cerrojo.** Un lote **no bloquea la base de datos ni la web**; puedes seguir trabajando.
- **Límites:** hasta **30 archivos por llamada** y **12.000 caracteres por archivo**. Los más largos se recortan y el `.md` de la respuesta lo indica. (Un modelo no lee ilimitado, y es mejor saberlo que descubrirlo.)
- **Todo queda en disco.** En la carpeta de la consulta: `estado.txt` con el progreso, **un `.md` por archivo** con la respuesta, y `procedencia.txt`.

## `procedencia.txt` y `consulta_vigencia`: ¿sigue valiendo?

Esta es la idea que me parece más valiosa del capítulo, y la más barata. Cada consulta guarda en `procedencia.txt` **de dónde salió**:

- el **hash del prompt** (qué receta se usó),
- el **modelo**,
- el **hash de cada archivo** (sobre qué versión del código).

Y `consulta_vigencia` compara ese registro con el disco de **hoy**. Solo lee. Esto es lo que contesta sobre una auditoría de revisión de hace unos días en el propio MiGuguel:

```
La consulta «20261029-174159-miguguel-auditor_revision» ya no refleja el código: 3 archivo(s) distinto(s).
- cambiado: E:\claudecode\googleme\MiGuguel\src\Busqueda\MiGuguel.Busqueda.Buscador.pas
- cambiado: E:\claudecode\googleme\MiGuguel\src\Busqueda\MiGuguel.Busqueda.Aridad.pas
- cambiado: E:\claudecode\googleme\MiGuguel\src\Busqueda\MiGuguel.Busqueda.Asistencia.pas
```

Tres posibles estados por archivo: **cambiado**, **desaparecido**, **aparecido**. Con eso sabes si puedes fiarte de las respuestas (nada ha cambiado), si te conviene repetir solo las de los archivos tocados, o si toda la consulta es historia.

> **Sin:** Pero la respuesta del modelo seguirá ahí, bien redactada.
>
> **Con:** Sí. Por eso es peligrosa: la prosa no caduca, aunque el código sí.

Es la lección general: **una respuesta de un modelo es una foto, no una verdad.** Guardar de dónde sale cuesta tres líneas, y es lo que permite saber cuándo tirarla.

## El panel `/procesos`

En **Herramientas → Procesos IA** (`/procesos`) ves las consultas con su **estado y su número de respuestas**, el **modelo en uso** y los últimos avisos del buzón. Solo lee (no marca los avisos como leídos). Es la ventana para vigilar un lote largo sin abrir carpetas.

## Los modelos: Ollama y MakerAI

Por defecto, el modelo de chat es **Ollama local**. Se puede cambiar a otros proveedores mediante **MakerAI**; `modelos_makerai` pregunta a un driver qué modelos ofrece (LM Studio, Ollama, OpenAI, Claude, Gemini, Groq, Mistral, DeepSeek o genérico). Dos reglas de seguridad que conviene conocer:

- Con un proveedor **que no sea local**, el texto de tus archivos **sale de tu equipo**. Por eso la tarjeta *Ajustes en marcha* de `/estado` exige marcar una casilla de confirmación antes de usarlo.
- Las **claves de API no se piden en MiGuguel**: MakerAI las lee del **entorno**. Así no quedan en un `.ini` ni en una base de datos.

El cambio es **en caliente** para el chat (los procesos que empiecen después usan el nuevo; el que está en marcha termina con el suyo). Los **embeddings no**: cambiar el modelo de embeddings obliga a regenerar los vectores.

## Cuándo sí, cuándo no

**Sí:** inventarios repetitivos (variables globales, entidades, qué hace cada unidad), revisiones sobre un conjunto acotado, cualquier cosa donde la pregunta es **la misma** para muchos archivos.

**No:** para preguntas distintas por archivo (usa `ask_code`, capítulo 6), para decisiones (el modelo propone, tú decides), ni cuando el código sale de tu equipo y no deberías. Y no te fíes de una respuesta sin mirar su vigencia.

## Resumen para llevar

| Quieres… | Usa… |
|---|---|
| Ver qué prompts hay y cuáles has cambiado | `prompts_listar` |
| Cambiar un prompt sin recompilar | `/procesos`, o `prompts\<id>.txt` |
| La misma pregunta sobre hasta 30 archivos | `consulta_lote` |
| Saber si las respuestas siguen valiendo | `consulta_vigencia` |
| Vigilarlo desde la web | `/procesos` |
| Ver los modelos de un proveedor | `modelos_makerai` |

Con esto **cierra la parte 7**: ya sabes trabajar con varias sesiones, varias máquinas y un modelo haciendo de ayudante. En la **parte 8** damos la vuelta al libro: dejas de usar MiGuguel y empiezas a **entenderlo y a ampliarlo** por dentro.
