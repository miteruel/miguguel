# Evaluación de modelos

> **Dos formas de hacerlo.** Esto es el examen de referencia, con muestras de respuestas conocidas (aciertos y trampas). Para comparar modelos con *cualquier archivo de tu código* está la herramienta de MiGuguel: el enlace «Evaluar con modelos» del visor de archivos (`/evaluar`) (la herramienta MCP `evaluar_modelos` se retiró el 2026-11-22). Hacen el mismo proceso (el «hola» de carga, las preguntas medidas, la descarga) y guardan el historial en la base; ver `docs\MANUAL_IA_AVANZADO.md`, apartado 12.19.

Un examen reproducible para comparar modelos de Ollama con el mismo material: unas **muestras** (una unidad de código o un texto), unos **prompts** y una lista de **modelos**. Lo ejecuta `tools\evaluar-modelos.ps1` y deja un informe con tiempos, errores y aciertos.

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\evaluar-modelos.ps1
```

Parámetros útiles (todos opcionales):

| Parámetro | Por defecto | Para qué |
|---|---|---|
| `-Modelos a,b` | `evaluacion\modelos.txt` | Qué modelos probar. Acepta `deepcoder` y busca `deepcoder:latest`. |
| `-Prompts id,id` | todos | Solo esos prompts (el `id` de cada `prompts\*.json`). |
| `-Muestras patron` | todas | Solo las muestras cuyo nombre encaje (comodines: `inventario*`). |
| `-Repeticiones N` | 1 | Repite cada pregunta N veces: con temperatura 0 mide la estabilidad; con más temperatura, la variación. |
| `-Contexto N` | 16384 | `num_ctx`. Con el 4096 de Ollama los modelos que razonan se quedan sin sitio y responden vacío. |
| `-TimeoutSeg N` | 3600 | Tiempo máximo de **cada llamada**. Es alto a propósito: cambiar de modelo tarda. |
| `-Temperatura`, `-Semilla` | 0, 42 | Para que dos ejecuciones sean comparables. |
| `-ConservarCargado` | no | No descarga el modelo al acabar (por defecto se descarga para liberar memoria). |
| `-SoloComprobar` | no | Enseña el plan (modelos × preguntas) sin llamar a Ollama. |

## Cómo se hace el examen

Para cada modelo, en este orden:

1. **«hola»**, con el mismo contexto que las preguntas y como mucho 8 tokens de respuesta. Sirve para que el modelo se cargue *antes* de preguntar: así la primera pregunta no paga la carga y la carga se mide aparte (`Hola` y `Carga` en el informe).
2. **Cada pregunta** (prompt × muestra × repetición), una tras otra. Se mide con el reloj y con lo que dice Ollama: espera total, carga, tokens leídos, tokens generados y tokens por segundo. También si terminó por `length` (se quedó sin contexto), si la respuesta llegó **vacía**, y cuánto «pensó».
3. **Se descarga** el modelo (`keep_alive: 0`) para que el siguiente empiece de cero y la carga sea comparable.

Un fallo (modelo que no existe, tiempo agotado, error de Ollama) no corta la evaluación: queda anotado y se sigue. El resultado se guarda tras cada pregunta, así que un corte a mitad conserva lo hecho.

## Qué hay en cada carpeta

- `muestras\`: el material. El tipo lo da la extensión anterior a `.txt`: `inventario.pas.txt` es código Pascal y `politica-copias.md.txt` es Markdown. Llevan `.txt` al final a propósito, para que MiGuguel no indexe como código del proyecto unas unidades con errores colocados.
- `muestras\<muestra>.esperado.json`: lo que se espera de esa muestra (ver abajo).
- `prompts\*.json`: cada prompt con su `id`, `formato` (`hallazgos` o `libre`), `extensiones` de muestra a las que se aplica, `sistema` y `usuario`. En `usuario` valen `{nombre}`, `{codigo}` (el texto tal cual) y `{codigo_numerado}` (cada línea con su número).
- `modelos.txt`: los modelos de siempre, uno por línea.
- `resultados\<fecha>\` (no se versiona): `informe.md`, `resultados.csv`, `resultados.json` (con la fecha, el equipo, la versión de Ollama, los parámetros y un hash de cada muestra y prompt, para saber si dos informes son comparables) y `respuestas\` con el texto completo de cada respuesta, su razonamiento y su error.

## Cómo se puntúa

**Prompts de `formato: hallazgos`.** La respuesta debe ser un array JSON de hallazgos con su cita, como en el análisis de MiGuguel. Contra el `esperado.json` de la muestra:

- **Aciertos:** cuántos de los errores colocados (`esperados`) encontró: un hallazgo cuenta si su cita existe en la muestra y su línea cae a ±`tolerancia` (2) de la línea esperada.
- **Trampas:** construcciones correctas que parecen un error (`trampas`: un `record` que no se libera, un `LIMIT` con `IntToStr`, un índice ya comprobado...). Señalarlas es un falso positivo seguro.
- **Otros:** hallazgos válidos que no estaban previstos. No son ni acierto ni error: hay que mirarlos a mano (puede haber un fallo real que no coloqué).
- **Inventados:** hallazgos cuya cita no existe en la muestra.

**Prompts de `formato: libre`.** Si el `esperado.json` tiene `"contiene": { "<id del prompt>": ["palabra", ...] }`, el informe da el porcentaje de esas palabras que aparecen en la respuesta (sin distinguir mayúsculas ni espacios). Sin eso, solo se miden tiempos y errores.

## Añadir material

- **Otra muestra de código:** copia una unidad en `muestras\<nombre>.pas.txt`, coloca los errores que quieras y escribe en `<nombre>.pas.txt.esperado.json` su línea (`esperados`) y las líneas correctas pero sospechosas (`trampas`). Si luego cambias el fichero, actualiza los números de línea.
- **Otro texto:** `muestras\<nombre>.md.txt` y, si quieres puntuarlo, su `contiene` por prompt.
- **Otro prompt:** un `.json` nuevo en `prompts\`. El de `hallazgos.json` es el mismo que usa MiGuguel (`hallazgos.unidad`): si cambia allí, cámbialo aquí para medir lo mismo.

## Para que los números valgan

- No lances un análisis de hallazgos de MiGuguel ni otro uso intenso de Ollama a la vez: los tiempos se contaminan.
- Un modelo grande que no cabe en tu GPU se pasa a CPU y tarda mucho: no es culpa del modelo, es de tu equipo. El informe lo refleja en los tok/s.
- Una sola ejecución es una anécdota. Para decidir entre dos modelos parecidos, usa `-Repeticiones 3` y más de una muestra.
- Esto mide la utilidad para *este* uso (hallazgos en Pascal con el prompt de MiGuguel y resúmenes cortos), no la calidad general de un modelo.
