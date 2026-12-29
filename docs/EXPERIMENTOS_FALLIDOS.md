# Experimentos fallidos

Cambios que se probaron, se midieron, no mejoraron y se deshicieron. El código no los conserva: quedan aquí para que nadie vuelva a gastar el mismo intento sin saberlo, y para que el siguiente parta de lo que ya se sabe.

Cada entrada dice qué se quería mejorar, cómo se midió, qué se probó, qué salió, por qué se deshizo y qué se aprendió. Las cifras son las que dio la medida, sin redondear a favor.

## Reglas para añadir una entrada

- Medir **antes y después** con la misma herramienta y las mismas muestras.
- Ajustar solo con las muestras de **diagnóstico**. La **reserva** se mide una vez por cambio, al final, y no se usa para elegir entre variantes.
- Si un cambio empeora el diagnóstico, no hace falta medir la reserva: se deshace.
- Si mejora el diagnóstico pero empeora la reserva, también se deshace: es ajuste a las muestras, no una mejora.
- No retocar ni quitar muestras para que la medida suba. Si hacen falta más, se añaden en un conjunto nuevo, con su autor.

## `donde_va_esto`: acertar la capa del código nuevo

**Qué hace.** Dada una frase («guardar en la base el estado de triaje de cada hallazgo»), propone en qué capa va el código y junto a qué unidades. Puntúa cada unidad por las palabras de la frase que coinciden con su nombre, sus símbolos, su resumen y su contenido; la capa es la que más puntúa con sus tres mejores unidades (`UnidadesPorCapa = 3`), sumadas a partes iguales. Código: `src\Busqueda\MiGuguel.Busqueda.DondeVaEsto.pas`.

**Cómo se mide.** `tools\evaluar-donde-va-esto.ps1` indexa `src\` en una copia aislada y, para cada muestra de `evaluacion\donde-va-esto.json` (una unidad real descrita en una frase), mira si la capa propuesta es la suya y si la unidad sale entre las parecidas. Para ajustar sin ver la reserva se le pasa con `-Muestras` un archivo con solo las de diagnóstico.

**Punto de partida** (código de `aea18c6`, medido el 2026-11-19 y el 2026-11-20):

| Conjunto | Capa acertada | Unidad entre las parecidas |
|---|---:|---:|
| diagnóstico | 9 de 12 | 11 de 12 |
| reserva | 4 de 8 | 6 de 8 |
| reserva2 | 4 de 10 | 7 de 10 |
| reserva3-claude | 7 de 10 | 6 de 10 |

**Lo que se vio en los fallos de diagnóstico.** Los tres fallos de partida (`Indexador.Motor`, `Parsers.Formulario`, `Datos.Hallazgos`) proponían Web, y en los tres la unidad buena salía primera, o empatada en el primer puesto, entre las parecidas. Web gana porque unidades enormes (`Web.Mcp`, `Web.Mcp.Comun`, `Web.Mcp.Calidad`, `Web.Controladores.Estado`) y también `Nucleo.Configuracion` casan por contenido con casi cualquier palabra, y la capa suma tres de ellas.

### Intento 1: la capa de la mejor unidad (2026-11-19, tarea T8)

- **Cambio.** `UnidadesPorCapa` de 3 a 1: la capa es la de la unidad que más puntúa.
- **Resultado.** Diagnóstico 9 de 12, igual que la partida: arregla `Indexador.Motor` y `Datos.Hallazgos` y rompe `Semantica.Resumenes` y `Web.Controladores.Trabajos`. La reserva no se midió.
- **Por qué falla.** En los dos casos que rompe, la unidad buena no sale primera (en `Resumenes` gana `Nucleo.Configuracion`; en `Controladores.Trabajos`, `Indexador.Gestor`), y la suma de las tres mejores era justo lo que los salvaba. Las dos señales cuentan: la mejor unidad y cuánto acumula la capa.

### Intento 2: las tres mejores con peso decreciente (2026-11-19, tarea T8)

- **Cambio.** La capa suma sus tres mejores unidades con pesos 1, 1/2 y 1/3 (`Puntos div (LVeces + 1)`), a medio camino entre la partida y el intento 1.
- **Resultado.** Diagnóstico 10 de 12 (arregla `Datos.Hallazgos` sin romper nada). Reserva, medida una vez: reserva 4 de 8 (igual), **reserva2 de 4 a 3 de 10**.
- **Por qué se deshizo.** Mejora el diagnóstico y empeora la reserva: es ajuste a esas doce muestras, no una mejora general.

### Intento 3: quitar peso al contenido de los archivos grandes (2026-11-20)

- **Cambio.** En la puntuación por contenido, el número de líneas que casan con cada palabra se cuenta en proporción al tamaño del archivo por encima de 16 KB (algo más que el 75 % de los `.pas` de `src\`; la mediana es 8,5 KB). Un archivo de 120 KB pasa a contar unas ocho veces menos. Nombre, símbolos y resumen no cambian.
- **Muestras nuevas, antes de medir.** Como la reserva ya se había usado en el intento 2, se añadió el conjunto `reserva3-claude`: 10 unidades de `src\` que no estaban en el banco, elegidas al azar con semilla 20261120, descritas en una frase por Claude y congeladas antes de pasarlas por la herramienta. Tienen el sesgo de quien conoce el algoritmo; de ahí su nombre.
- **Resultado.** Diagnóstico **de 9 a 8 de 12**: sigue fallando `Indexador.Motor` y `Parsers.Formulario`, y ahora también `Datos.Hallazgos` (propone Semantica) y `Web.Controladores.Trabajos` (propone Indexador). Al empeorar el diagnóstico, la reserva no se midió.
- **Por qué falla.** Las unidades grandes de Web casan con todo, pero también son a menudo la capa buena de lo que tiene que ver con pantallas: quitarles peso por tamaño hace perder esos casos sin ganar los otros.

### Intento 4: vocabulario de capa (2026-11-20) — **se queda**

No es un experimento fallido, pero cierra esta entrada.

- **Cambio.** Raíces propias de cada capa, sacadas de la definición de las capas en `AGENTS.md` (Web: pantalla, página, botón, pestaña, web, htmx, mcp, html, navegador; Datos: base, tabla, sql, sqlite, migración, esquema, columna; Semantica: modelo, chat, embedding, ollama, vector, prompt, llm, semántica; Indexador: indexar, reindexar, recorrer, vigilar, lotes; Parsers: parser, lexer, dfm, token, sintaxis, gramática; Busqueda: buscar, búsqueda, encontrar, ranking; Nucleo: configuración, ini, utilidad; Aplicacion: arranque). Cada palabra de la frase que esté en la lista suma 30 puntos a su capa, no a sus unidades: la lista de parecidas no cambia. Se dejaron fuera las palabras que valen para varias capas (guardar, resumen, registro, formulario). El valor 30 se fijó antes de medir y no se tocó.
- **Resultado.** Capa acertada: diagnóstico de 9 a **12 de 12**; reserva 4 de 8, igual; reserva2 de 4 a **5 de 10**; reserva3-claude de 7 a **9 de 10**. Unidad entre las parecidas, igual en todos.
- **Cuidado al leerlo.** El diagnóstico lo conocía quien escribió el vocabulario, y reserva3-claude también la escribió él: esas cifras tienen sesgo. La mejora limpia es la de las dos reservas escritas por una persona: **de 8 a 9 de 18**. Pequeña, pero sin empeorar nada.

### Lo que queda claro

- Con tres intentos sobre la misma puntuación por palabras (cuántas unidades cuentan, con qué peso, cuánto pesa el contenido), ninguno mejora de verdad. La puntuación por palabras parece tocar techo para elegir la capa.
- La lista de unidades parecidas es mejor que la capa: la unidad buena sale entre ellas en 11 de 12 en diagnóstico. La propia herramienta ya lo dice en su respuesta.
- **El vocabulario de capa (intento 4) sí ayuda, poco.** Para medir mejoras de verdad hacen falta muestras nuevas escritas por una persona que no conozca el algoritmo: con 18 limpias, un acierto más es todo lo que se puede afirmar.

### Para repetir la medida

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\evaluar-donde-va-esto.ps1 -Ejecutable <MiGuguel.exe compilado aparte> -Puerto 8104
```

Sin `-Muestras` mide los cuatro conjuntos. Para ajustar, pasa un archivo con solo las muestras de diagnóstico y deja la reserva para el final.

## `/sentencias-with`: decir si un `with` se puede quitar

**Qué se quería.** Una columna «¿Se puede quitar?» en `/sentencias-with` (fácil, con cuidado o no se sabe) que enseñara de qué objeto es cada nombre de dentro. La idea vino de `remove-with`, de MaxLogic/delphi-aikit; el 2026-12-28 ese proyecto no declara licencia, así que su código no se puede copiar.

**Cómo se midió (2026-12-28).** Antes de tocar MiGuguel, con un guion aparte que solo lee: saca los tipos, campos, variables y `uses`, averigua el tipo del objeto de cada `with` y busca cada nombre en él, en sus antepasados, en la rutina, en la clase y en las unidades. El guion no está en el repositorio.

| Código | `with` | Fácil | Con cuidado | No se sabe |
|---|---:|---:|---:|---:|
| Un proyecto Delphi de verdad, con el código de Delphi instalado a mano | 317 | 2 | 0 | 315 |
| La VCL de Delphi 13, como control | 1589 | 203 | 209 | 1177 |

**Por qué no se hizo.** En el proyecto, 288 de los 317 abren un objeto de una librería cuyo código no está en su carpeta: sin ella no se sabe de quién es ningún nombre. La columna diría casi siempre «no se sabe».

**Lo que no demuestra.** El control sale mal (26 % clasificado) aunque la VCL tiene casi todos sus tipos a mano: parte de esos fallos son del guion, que no llega a analizador. La medida no dice cuál sería el techo con uno bueno, y es de un solo proyecto.

**Lo que queda claro.**

- Lo que más limita es tener el código de las librerías, no el algoritmo. Para volver a intentarlo, primero hay que indexarlas o leerlas de las rutas del proyecto.
- Que compile después de quitar un `with` no demuestra que haga lo mismo: un nombre mal atribuido puede compilar.

---

Copyright: Antonio Alcazar Ruiz 2026
