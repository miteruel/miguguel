# 20. La auditoría completa

*Trece comprobaciones en una sola llamada, un informe que se guarda, y la parte difícil: decidir qué haces con él. Y cómo montarte el tuyo.*

![La auditoría completa](imagenes/cap20.svg)

Llegas al último capítulo de la parte 5 con un arsenal: sabes encontrar el código difícil (16), lo repetido (17), lo muerto (18) y las reglas rotas (19). Cada herramienta, por separado, responde a una pregunta. Pero a veces la pregunta es más grande: **«¿cómo está este proyecto?»**

> **Sin:** ¿Cómo está el proyecto?
>
> **Con:** Mal.
>
> **Sin:** ¿Mal cuánto?
>
> **Con:** Esa es la pregunta buena. Para eso hay una auditoría.

## `auditoria_completa`: la visita al médico

**El problema.** Quieres un diagnóstico **de punta a punta** de un trabajo, sin tener que acordarte de trece herramientas ni de llamarlas una a una.

**La herramienta.** `auditoria_completa` **ejecuta en serie las comprobaciones de calidad de un trabajo** y devuelve un **informe en Markdown**, que además **se guarda** en `datos\auditorias\` para que lo conserves y lo compares. Las trece comprobaciones son de las partes anteriores:

| Qué mira | Comprobación | Capítulo |
|---|---|---|
| Errores escondidos | `excepciones_vacias`, `aridad_llamadas` | 16 |
| Lo difícil de tocar | `codigo_dificil`, `anidamiento`, `unidades_dios` | 16 |
| La estructura | `acoplamiento` | 9 |
| La red | `sin_prueba` | 13 |
| Lo que sobra | `muertas_confianza`, `bloques_comentados` | 18, 16 |
| Lo repetido | `constantes_repetidas` | 17 |
| La higiene | `mezcla_indentacion`, `nombres_mejorables`, `cadenas_heredadas` | 16 |

Cada apartado del informe **es la salida de la herramienta que lleva su nombre**. No hay nada nuevo: es la suma, con un encabezado y en orden. Su valor es de **comodidad y de constancia**: una sola llamada, el mismo formato siempre, un archivo guardado.

Así responde sobre la demostración:

```
# Auditoría de tienda

Informe completo (5040 caracteres) guardado en: C:\MiGuguel-demo\bin\datos\auditorias\auditoria-1-20260101-000000.md
Léelo por partes, o llama a la herramienta de un apartado para ver solo ese.

- bloques_comentados: Bloques comentados con pinta de código: (1 líneas más)
- excepciones_vacias: Excepciones que se tragan sin registrar: (1 líneas más)
- cadenas_heredadas: Sin hallazgos: Tipos de cadena heredados (AnsiString, WideString, AnsiChar).
- anidamiento: Rutinas muy anidadas (niveles de sangría, de más a menos): (1 líneas más)
- aridad_llamadas: Llamadas con distinto número de argumentos que la firma actual (posible cambio sin propagar): (1 líneas más)
...
- muertas_confianza: 5 rutinas sin usos aparentes (se muestran de la confianza más alta a la más baja): (5 líneas más)
- acoplamiento: 1. Pedidos: la usan 3, usa 6 (8 líneas más)
```

**Y fíjate en una cosa:** la línea de `aridad_llamadas` es **el defecto de la demostración** (`Redondear(Result)`, que pide dos argumentos), y nadie le dijo dónde mirar. Ese es el truco de la auditoría: **encuentra lo que no sabías que buscabas.**

**Cuándo sí.**

- Al **heredar un proyecto**, como primera foto.
- **Periódicamente** (cada mes, cada release), para ver la tendencia: el informe queda guardado, y comparar dos informes responde a «¿hemos mejorado?».
- Antes de **una limpieza grande**, para decidir por dónde empezar.

**Cuándo no.** Si solo te importa una cosa (el código muerto, las reglas), llama a **esa** herramienta: es más rápida. Y **no es una puerta de commit**: la auditoría describe el estado del proyecto; el commit lo guarda `puerta_de_commit` (capítulo 14).

## La parte difícil: qué hacer con el informe

Un informe de auditoría es una **lista de cosas**. Sin criterio, genera dos males opuestos: **ignorarlo** («ya lo miraré») o **intentar arreglarlo todo** (y no acabar nada). La propia descripción de la herramienta lo dice con una frase sabia: *«después interpreta el informe y prioriza»*. Esa es la tarea.

Cuatro preguntas que te ayudan a priorizar cada hallazgo:

1. **¿Es real?** Un aviso no es un hallazgo hasta que lo has mirado. Mira **cada uno** por encima, y descarta los falsos positivos. (Es el aprendizaje del capítulo 16.)
2. **¿Es barato de arreglar?** Una excepción tragada o una constante repetida cuestan minutos y se llevan lo que se llevan: son **ganancias rápidas**.
3. **¿Reduce un riesgo, o solo mejora el aspecto?** Un `except` vacío es un riesgo; un tabulador mezclado, no.
4. **¿Está en un sitio que vas a tocar?** La limpieza **gratis** es la que haces mientras estás en el archivo por otro motivo. La que obliga a abrir un archivo que no tocabas, **cuesta**.

Con esas cuatro, la lista del informe se ordena sola. Una regla práctica de reparto:

| Hallazgo | Prioridad | Por qué |
|---|---|---|
| Excepciones que se tragan | **Alta** | Ocultan fallos que no ves |
| Llamadas descuadradas (aridad) | **Alta** | Es un error en espera |
| Rutinas muy anidadas y muy usadas | **Media** | Dificultan los cambios |
| Código muerto de confianza alta | **Media** | Cuesta leerlo, pero no rompe nada |
| Unidades sin pruebas, las más usadas | **Media-alta** | Es la falta de red |
| Constantes repetidas | **Baja-media** | Barato, y evita errores |
| Bloques comentados, tabuladores, nombres | **Baja** | Higiene: al tocar el archivo |

## Una auditoría real

La primera auditoría que se hizo del propio MiGuguel (el repositorio entero, con estas mismas herramientas) dio lugar a una **secuencia de trabajos** que ilustra el método, y merece contarse porque **cada paso salió del informe**:

1. **Los 62 avisos de aridad.** Primera pregunta: «¿es real?». Se miraron uno a uno: **eran todos falsos positivos**, por las comas dentro de cadenas, arrays y genéricos. Se arregló la herramienta (capítulo 16) y los avisos pasaron a cero.
2. **Una rutina de 242 líneas.** `Execute`, el hilo de indexado, hacía cuatro cosas. Se partió en un procedimiento por fase, con el mismo comportamiento, y se comprobó reindexando un trabajo real.
3. **Un prototipo sin pruebas.** El protocolo de sobres entre modelos de IA que había entonces no tenía tests. Se escribieron **19**, y en el camino salió que su `EncryptAES256GCM` era en realidad un XOR. Se marcó como prototipo, sin arreglar: era una decisión que no era de la auditoría. (Después se rehízo de verdad, con otro diseño: capítulo 32.)
4. **Un literal repetido 122 veces.** `'text/html; charset=utf-8'`, en 49 archivos: una constante y un reemplazo mecánico.
5. **Las herramientas que no se usaban** (capítulo 33) y **los tests que faltaban** (capítulo 13): cosas que la auditoría de *código* no ve, pero que se vieron al mirar el *uso*.

Fíjate en lo que **no** se hizo: no se intentó arreglar el informe entero. Se **eligió**, y cada elección tuvo su comprobación.

> **Sin:** ¿Y el resto del informe?
>
> **Con:** Sigue ahí. Por eso se guarda.
>
> **Sin:** ¿Y si no lo arreglas nunca?
>
> **Con:** Entonces tienes un informe que dice la verdad. Eso ya es más que lo que tenía yo antes.

## Antes de publicar: `secretos`

Una comprobación que no está en la auditoría y que conviene hacer aparte, el día que vas a enseñar el código a alguien. **`secretos`** busca claves de API y contraseñas escritas en los archivos del trabajo, y dice archivo, línea y tipo, **sin mostrar el valor**. Si aparece alguna, borrarla del archivo no basta: ya está en el historial de git. Hay que cambiarla.

## Recetas: tu propia auditoría

**El problema.** `auditoria_completa` mira siempre lo mismo. Tú, los viernes, quieres otra cosa: lo que se ha movido, las unidades sin pruebas y las decisiones de la semana. Son tres o cuatro herramientas, siempre las mismas y siempre en el mismo orden.

**La página.** **Herramientas → Recetas** (`/recetas`). Encajas bloques, uno por herramienta, los pones en orden con sus títulos, y lo ejecutas sobre un trabajo. Sale un solo informe, que puedes descargar.

No hace falta empezar de cero. Trae once plantillas: *Antes de un commit*, *Repaso de la semana*, *Volver a un proyecto*, *Qué probar primero*, *Código Delphi antiguo*, *Conocer un proyecto*... Ninguna necesita un modelo de IA.

**Lo mejor viene la segunda vez.** Cada informe se guarda y **se compara con el anterior** de la misma receta y el mismo trabajo:

| Sale | Significa |
|---|---|
| **Nuevas** | No estaban en el informe anterior |
| **Ya no salen** | Estaban y no están |
| **Con otras cifras** | La misma línea con otros números: «6 graves → 4 graves» |

La primera vez lees el informe. A partir de la segunda, lees **la diferencia**, que cabe en un café.

**Cuándo sí.** Para lo que miras cada cierto tiempo. En `/mi-dia` (capítulo 23) puedes dejar elegida la receta de cada proyecto y lanzarla de un clic.

**Cuándo no.** No es un programador de tareas: no hay horarios ni condiciones, y solo se ejecuta cuando lo pides. Y solo admite herramientas **que leen**, así que una receta no puede estropearte nada.

**Dónde falla.** Compara textos, no los entiende. «Ya no sale» **no quiere decir «arreglado»**: hay herramientas que solo enseñan las primeras de la lista, y la tuya puede haberse quedado justo detrás. En las que llevan fechas, casi todo parecerá nuevo.

> **Sin:** Esta semana han desaparecido ocho avisos.
>
> **Con:** ¿Los has arreglado?
>
> **Sin:** He borrado el archivo.
>
> **Con:** También es una estrategia.

## La línea base

Una última idea, y es la que le da sentido a hacer la auditoría **más de una vez**. El primer informe de un proyecto **es una línea base**: el estado de partida. No hace falta arreglarlo; hace falta **no empeorarlo**. Guardar el informe (lo hace la herramienta) y repetirlo cada cierto tiempo convierte «el código es un desastre» en «hace tres meses tenía 14 excepciones tragadas y ahora tiene 9». Es la diferencia entre **una queja y una tendencia**, y se combina con `tendencias` (capítulo 8): una mide el tamaño del proyecto, la otra su salud. Y si no quieres comparar los informes a ojo, mete las comprobaciones que te importan en una receta, que lo hace por ti.

## Resumen para llevar

| Quieres… | Usa… |
|---|---|
| Un diagnóstico de punta a punta, guardado | `auditoria_completa` |
| No publicar una contraseña | `secretos` |
| Interpretarlo sin ahogarte | Las cuatro preguntas: ¿real?, ¿barato?, ¿reduce riesgo?, ¿en un sitio que toco? |
| Un informe a tu medida, que diga qué ha cambiado | `/recetas` |
| Saber si mejoras con el tiempo | Repetir la auditoría o la receta y comparar informes |

Con esto **cierra la parte 5**. Has recorrido el ciclo completo de **mantener limpio**: encontrar lo difícil, lo repetido, lo muerto y lo que incumple reglas, y reunirlo en una foto. Hasta aquí has mirado el **código**. En la **parte 6** miras a **quien lo escribe**, que cada vez más a menudo no eres tú: qué le pediste a tu agente, qué hizo, qué falló y si lo que te contó es lo que pasó.
