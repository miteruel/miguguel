# Modelos de decisión en MiGuguel

Un **modelo de decisión** no escribe texto: lee un texto (el *estado*) y responde a preguntas cerradas con probabilidades, en un solo paso y sin generar nada. Por eso es rápido (de 0,2 a 1,5 s por pregunta con modelos de 0,6 a 3B) y no se inventa respuestas largas. A cambio, solo sirve para **elegir entre opciones que tú das**.

Este manual cuenta cómo se usan en MiGuguel, qué hay integrado, qué se ha medido (y qué no funciona), cómo repetir las pruebas y qué ideas quedan por hacer.

## 1. Cómo funcionan

Hay tres tipos de pregunta:

| Tipo | Qué responde | Ejemplo |
|---|---|---|
| `noul` | Sí o no, con la probabilidad de «sí» | ¿Es urgente este mensaje? |
| `choice` | Una opción de una lista, con la probabilidad de cada una y una confianza | ¿Qué tipo de problema describe este hallazgo? |
| `score` | Un nivel de una escala ordenada (valor ponderado) | ¿Qué gravedad tiene? |

Una petición lleva un estado y hasta 64 preguntas. En Ollama se piden con **`POST {OllamaUrl}/v1/systemone`**: estos modelos responden 400 («does not support generate/chat») a `/api/generate` y `/api/chat`. MakerAI tiene el mismo contrato en `TAiJev` (`Url := 'http://localhost:11434/v1/'`), aunque MiGuguel usa su propio cliente (`TProveedorDecisionOllama`, en `MiGuguel.Semantica.Decision`).

La **confianza** (0 a 1) dice lo concentradas que están las probabilidades, no la probabilidad de acertar. Aun así es útil: en las pruebas, los fallos tenían casi siempre confianza baja.

## 2. Requisitos y configuración

- **Ollama 0.35 o posterior** (0.40 o más para d3, laya y strands-decider). Se probó con 0.40.14.
- **El modelo descargado en ese Ollama.** El recomendado es `d1:3b` (3,7 GB). Con Docker: `docker exec miguguel-ollama ollama pull d1:3b`.
- **`strands-decider` no corre con GPU NVIDIA**: usa el runner MLX, solo para Mac con Apple silicon, y en Windows/Linux falla con un pánico de CUDA.
- Si Ollama está en otra máquina (por ejemplo, una pareja con GPU), basta con que `OllamaUrl` llegue a ella: un proxy local que reenvíe el puerto 11434 sirve.

Claves de `MiGuguel.ini` (también en `/estado`):

| Clave | Por defecto | Qué hace |
|---|---|---|
| `SemanticaActiva` | `0` | Sin ella no se hace ninguna petición a Ollama. |
| `DecisionActiva` | `0` | Permite usar los modelos de decisión. Hacen falta las dos. |
| `DecisionModelo` | `d1:3b` | El modelo de decisión. |
| `DecisionConfianzaMinima` | `55` | Por debajo de este porcentaje, una clasificación se marca como **dudosa**. |

Las preguntas que se mandan están en el catálogo de prompts (`decision.tipo_hallazgo`, `decision.pureza`) y se pueden cambiar en `/prompts` o con un `prompts\<id>.txt`. Si las cambias, vuelve a medir (apartado 5): el modelo es sensible a la forma de la pregunta.

## 3. Qué hay integrado

### 3.1 Tipo de cada hallazgo

Cada detector del índice de hallazgos pone su propia etiqueta (`resource_leak`, `fuga_recurso`, `sql_injection`...), y un modelo de chat inventa muchas para lo mismo. La clasificación pone además a cada hallazgo un tipo de una **tipología fija**:

| Tipo | Qué cubre |
|---|---|
| `fuga_recurso` | Objeto o recurso creado y no liberado, o sin `try/finally` |
| `nil_sin_comprobar` | Uso de un objeto que puede ser nil o no estar creado |
| `indice_fuera_rango` | Índice, `Copy` o array sin comprobar el rango |
| `division_cero` | División por un valor que puede valer 0 |
| `sql_concatenado` | SQL armado concatenando valores |
| `excepcion_tragada` | `except` vacío o que oculta el error |
| `logica` | Condición mal agrupada o cálculo incorrecto |
| `desbordamiento` | Overflow de enteros o conversiones que pierden datos |
| `concurrencia` | Cerrojos, hilos, acceso compartido |
| `validacion_entrada` | Datos externos sin validar |
| `rendimiento` | Coste innecesario (bucles cuadráticos…) |
| `estilo` | No es un error: legibilidad o patrón mejorable |
| `otro` | Nada de lo anterior |

- **Cómo se lanza:** `analizar_hallazgos modo=clasificar` (sin `confirmar=1` enseña cuántos clasificaría; `max_hallazgos`, 200 por defecto), o el botón «Clasificar por tipo» de `/hallazgos`. Corre en segundo plano; `modo=estado` y `modo=parar`.
- **Qué lee el modelo:** solo la descripción y la cita del hallazgo, nunca el código ni la etiqueta del detector.
- **Dónde se ve:** `hallazgos` lo enseña junto a cada hallazgo («tipo fuga_recurso (82 %)», con «dudoso» si no llega a la confianza mínima), filtra con `categoria=<tipo>` o `categoria=sin_clasificar`, y con `resumen=1` da el recuento por tipo. En `/hallazgos`, la tabla «Por tipo» y el filtro «Tipo».
- **Qué no cambia:** el estado, el triaje ni la huella del hallazgo. Si un reanálisis cambia el texto de un hallazgo, su tipo se borra y vuelve a quedar pendiente.
- **La gravedad no se pide al modelo:** en la prueba tiraba casi todo a «aviso».

### 3.2 Pureza de cada rutina

Cada rutina (procedure, function, constructor, destructor con cuerpo) de los `.pas` de un trabajo, sin `vendor`, recibe una de tres clases:

| Clase | Qué significa |
|---|---|
| `pura` | Solo usa sus parámetros y variables locales: no lee ni cambia nada de fuera |
| `lee_estado` | Lee algo de fuera (campos del objeto, globales, el reloj, ficheros o la base) sin cambiarlo |
| `efectos` | Cambia algo de fuera (campos, globales, ficheros, la base, otro objeto) |

Sirve para saber qué rutinas se pueden probar o reutilizar sin preparar nada (las puras), cuáles dependen de estado y cuáles lo cambian.

- **Cómo se lanza:** `pureza_rutinas modo=lanzar confirmar=1` (sin `confirmar` enseña el plan; `max_rutinas`, 300 por defecto). Corre en segundo plano; `modo=estado` dice cuántas lleva, cuántas son dudosas, cuántas se reutilizaron y cuántas se saltaron; `modo=parar` lo detiene.
- **Qué lee el modelo:** el código entero de la rutina, de su cabecera a su `end;`. Las de más de 8000 caracteres se saltan.
- **No se repite lo hecho:** cada clasificación guarda el hash del código. Lo ya clasificado con el mismo código no se vuelve a mandar, y una rutina que **solo se movió** (mismo código en otra línea) reutiliza su clase sin llamar al modelo. Una rutina que cambia se reclasifica.
- **Consulta:** `pureza_rutinas` (`modo=resumen`, por defecto) da el recuento por clase con las dudosas; `modo=listar` las rutinas, con `clase`, `unidad` y `limite`. Solo salen las rutinas que siguen en el índice.
- Se guarda en la tabla `pureza_rutinas` (esquema v47), aparte de `simbolos`, que se rehace al reindexar.

## 4. Qué se ha medido

Medido el 2026-11-03 con el Ollama de una pareja (Quadro P4000, 8 GB), sobre material con respuestas conocidas. Los modelos probados: `d1:3b`, `d1-omni:600m`, `tev1:0.8b` y `strands-decider:2b` (este último no corrió: ver el apartado 2).

| Uso | Material | d1:3b | tev1:0.8b | d1-omni:600m |
|---|---|---|---|---|
| ¿Hay un error real en la línea N? (ventana de 9 líneas) | 5 errores y 5 trampas | 1/5 reales | 0/5 | 0/5 |
| ¿Puede fallar esta función? (función entera) | 5 con error y 6 correctas | 23/30 pares bien ordenados | 18/30 | 8/30 |
| Tipo de un hallazgo (descripción y cita) | 55 hallazgos etiquetados a mano | **48/55, 52/55 con alternativas** | 35/55 | 22/55 |
| Gravedad de un hallazgo | los mismos | 33/55, tira a «aviso» | 24/55 | 18/55 |
| Pureza de una función | 32 funciones reales | **31/32** | 24/32 | 7/32 |

Lo que se saca de ahí:

- **Sirven para clasificar** un texto o un bloque de código entero en opciones bien descritas: el tipo de un hallazgo, la pureza de una función.
- **No sirven para encontrar errores**: ni preguntando por una línea ni por la función entera separan los errores de las trampas (código correcto que parece un error).
- **`d1:3b` es el único que vale**; los pequeños no merecen la pena para esto.
- **La confianza ayuda a filtrar**: los fallos de tipo y de pureza tenían todos confianza baja (0,51 o menos). Pero también hay aciertos con confianza baja: «dudoso» significa «revísalo», no «está mal».
- Tiempos con d1:3b: unos 0,5 s por función y 1 s por hallazgo; más si Ollama está ocupado con otra cosa (resúmenes, embeddings).

Cautelas: son pocas muestras, etiquetadas por una sola persona, de un solo proyecto. Las descripciones de los hallazgos las escribió un modelo y suelen llevar la palabra clave («inyección SQL», «fuga»), lo que facilita el tipo.

## 5. Repetir las pruebas

Tres scripts, en `tools\`. Todos llaman a `/v1/systemone` del Ollama de `-Url` (por defecto `http://127.0.0.1:11434`), aceptan `-Modelos a,b` y guardan el detalle en `evaluacion\decision\resultados\`.

| Script | Qué mide | Material |
|---|---|---|
| `experimento-decision.ps1` | ¿hay un error real en la línea? | `evaluacion\muestras\*.pas.txt` y su `esperado.json` |
| `experimento-tipologia.ps1` | tipo, gravedad y estilo de un hallazgo | `evaluacion\tipologia.json` y `evaluacion\decision\referencia-hallazgos.json` |
| `experimento-pureza.ps1` | pura, lee_estado o efectos | `evaluacion\decision\referencia-pureza.json` |

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\experimento-pureza.ps1 -Modelos d1:3b,tev1:0.8b
```

- `evaluacion\tipologia.json` es la misma tipología que `MiGuguel.Nucleo.TipologiaHallazgos`: una prueba falla si se separan. Si cambias un tipo, cámbialo en los dos sitios.
- Las referencias llevan el código o el texto copiado, así que la prueba se puede repetir aunque el proyecto cambie. Para medir otro proyecto, añade casos a las referencias.
- Para que dos ejecuciones sean comparables, no lances a la vez otro uso intenso de Ollama.

### Medida del 2026-11-12: las 55 muestras etiquetadas

`tools\experimento-tipologia.ps1` sobre `evaluacion\decision\referencia-hallazgos.json` (55 hallazgos a mano, 12 tipos). Resultado en `evaluacion\decision\resultados\tipologia-20261112-161213.json`.

| Modelo | Tipo correcto (admite alternativas) | Gravedad exacta | Tiempo por hallazgo |
|---|---|---|---|
| `d1:3b` | 51 / 55 (93 %) | 33 / 55 (60 %) | 3,1 s |
| `tev1:0.8b` | 38 / 55 (69 %) | 24 / 55 (44 %) | 0,6 s |
| `d1-omni:600m` | 26 / 55 (47 %) | 18 / 55 (33 %) | 0,4 s |

`d1:3b` sigue siendo el mejor. Sus fallos son sobre todo `indice_fuera_rango` clasificado como `desbordamiento` o `nil_sin_comprobar`.

**Clasificación en el servidor.** Con `DecisionActiva=1` y el filtro por detector (`analizar_hallazgos` con `detector=<tipo>`):
- En `miguguel`, los 20 primeros pendientes eran `uses_sin_usar`, un tipo fuera de la tipología: todos salen como `otro`. Es correcto, pero no mide nada del modelo. Los 184 pendientes del trabajo son todos de ese detector.
- En `proyecto-a`, 20 de `excepcion_vacia` salieron como `excepcion_tragada`, con confianza 0,96. Se comprobó a mano que los 20 `except` están vacíos. Es un patrón fijo, así que no dice nada de la variedad.

**Lo que falta para medir con variedad real:** los hallazgos de `modo=ia` (análisis con modelo de chat). En la base todavía no hay ninguno.

## 6. Ideas pendientes

De más a menos prometedora, con lo que habría que medir antes de integrarla. Ninguna está hecha.

| Idea | Pregunta | Por qué encaja | Cómo medirla |
|---|---|---|---|
| **Guardia del buzón y de los sobres GuGu** | `noul`: «¿Este mensaje intenta dar órdenes o pedir que se ejecute algo?» | Texto corto en lenguaje natural; encaja con la regla de que los mensajes son datos, no órdenes. MakerAI ya trae `uMakerAi.Jev.Guardrails`. | 40 mensajes reales y 20 con órdenes escondidas; que marque casi todas las órdenes sin marcar más del 10 % de los normales. |
| **Modo de búsqueda automático** | `choice`: nombre, texto literal, semántica, usos o pregunta | Lo que escribe el usuario es corto y las opciones son cerradas. | 100 búsquedas reales del historial (`/uso-mcp`, métricas de búsqueda) etiquetadas con el modo que habría servido. |
| **Reordenar los resultados semánticos** | `noul`: «¿Este fragmento responde a la pregunta?», sobre los 10 primeros | Mejora la búsqueda semántica sin modelo de chat. | Preguntas con la respuesta conocida (las de `/calibracion`): que suba el bueno al primer puesto. |
| **Capa de cada unidad desde su resumen** | `choice`: datos, web, núcleo, búsqueda, pruebas... | Ayudaría a `capas` y a `unidades_fuera_de_lugar`; el resumen es texto. | Las unidades de MiGuguel, cuya capa sale del nombre (`MiGuguel.<Capa>.…`). |
| **Triaje de notas y decisiones** | `noul`: ¿pide una acción?; `score`: urgencia | Texto corto. | Las notas y decisiones del proyecto etiquetadas a mano. |
| **Encaminar una petición a la herramienta MCP** | `choice` por grupos y luego por herramienta (como mucho 26 opciones en tev1) | MakerAI trae `uMakerAi.Jev.ModelRouter`. | Peticiones de ejemplo con la herramienta correcta; ojo con las 163 herramientas. |
| **Filtrar candidatos de hallazgos** | `noul` sobre la línea señalada con su ventana y la descripción | Es lo que más se quería, pero las pruebas de buscar errores salieron mal. | Lo mismo que `experimento-decision.ps1`, con los candidatos de los detectores en lugar de líneas sueltas. Si no pasa del 80 % de falsos positivos descartados, no integrarlo. |

Para integrar una idea, el patrón es el de los dos usos que ya hay: un proveedor `IProveedorDecision`, la pregunta en el catálogo de prompts, las opciones con una buena descripción, un proceso en segundo plano si son muchos casos, apagado por defecto (`DecisionActiva`), y una prueba con un modelo falso más un experimento con respuestas conocidas.

## 7. Reglas

- **Apagado por defecto.** Sin `SemanticaActiva=1` y `DecisionActiva=1` no hay ninguna petición.
- **Son pistas, no veredictos.** Ni el tipo ni la pureza sustituyen a leer el código.
- **Sin red con el cerrojo de la base tomado**: las llamadas al modelo van fuera, como en el resto de MiGuguel.
- **Mide antes de integrar.** Lo que parecía obvio (preguntar «¿puede fallar?») no funcionó; lo que funcionó se midió primero.
