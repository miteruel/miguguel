# 30. Cómo se prueba MiGuguel

*Más de dos mil pruebas, una regla de oro («si no falla sin el arreglo, no prueba nada») y un script que decide si puedes hacer commit.*

![Cómo se prueba MiGuguel](imagenes/cap30.svg)

> **Sin:** Escribí el test después de arreglar el fallo. Pasa.
>
> **Con:** ¿Y antes del arreglo?
>
> **Sin:** No lo probé.
>
> **Con:** Entonces no sabes si el test prueba algo, o si habría pasado igual con el fallo puesto.

## Teoría exprés: un test que no puede fallar no es un test

Una prueba automática sirve por una sola razón: **falla cuando algo se rompe.** Una prueba que siempre pasa es peor que no tener ninguna, porque da una tranquilidad falsa. De ahí la costumbre más útil que hay al arreglar un fallo: **escribe la prueba, comprueba que falla con el fallo puesto, arregla, comprueba que pasa.** Las dos mitades. Si te saltas la primera, no sabes qué has comprobado.

En este libro la has visto varias veces sin que se subrayara: el duplicado de `esqueleto_tests` (capítulo 13) tiene su prueba, y esa prueba **se verificó fallando sin el arreglo y pasando con él**; los falsos avisos de `aridad_llamadas` (capítulo 16) también. No es un detalle de estilo: es la única manera de saber que el test no es decorativo.

## El mapa de las pruebas

- **DUnitX**, el framework de pruebas de Delphi.
- **2215 pruebas** en `tests\` en diciembre de 2026, más 27 de TuGuguel.
- **Cada área tiene su unidad**: asistencia, herramientas MCP de escritura, cuaderno, multimedia, generación de embeddings con fragmentos grandes, migraciones...
- **Una base SQLite temporal** por prueba: no tocan los datos de nadie, y se pueden ejecutar en cualquier orden.
- **Un proveedor falso** para la parte semántica: las pruebas de embeddings y de búsqueda por significado no necesitan Ollama. Solo hay **una** que llama a Ollama de verdad (en `127.0.0.1:11434`), y **solo si responde**: si no, se omite.
- **Pruebas de contrato del MCP**: cada herramienta debe aparecer en la lista, con un esquema válido.

A las pruebas unitarias se suman las que se hacen **en vivo**, con un MiGuguel de verdad en una carpeta aparte. La principal es `comprobar-mcp.ps1`: llama a **todas** las herramientas MCP sobre un proyecto de ejemplo y comprueba que cada respuesta es la que toca. Las hay también para el asistente, para los hooks, para `/atencion`... Las capturas de la parte 6 salen de una de ellas.

## El criterio de aceptación

Un cambio está terminado cuando se cumplen **tres cosas a la vez**:

1. **Todas las pruebas pasan.**
2. **La compilación no tiene avisos ni pistas** (`W` y `H`), en los dos perfiles (completo y básico).
3. **Las comprobaciones del proyecto pasan** (siguiente apartado).

Las tres cosas las revisa un solo script.

## `comprobar-todo.ps1`: la puerta

Lo viste de pasada en el capítulo 19; aquí va completo, porque es el corazón del flujo de trabajo. Se lanza con:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\comprobar-todo.ps1
```

Hace **siete pasos**, en orden:

| # | Paso | Qué evita |
|---|---|---|
| 1 | Pruebas (DUnitX) | Romper lo que ya funcionaba |
| 2 | Compilar sin avisos, perfil completo y básico | Un grupo opcional que no compila solo |
| 3 | `comprobar-bom.ps1` | Textos con acento rotos |
| 4 | `comprobar-rutas.ps1`, `comprobar-capas.ps1` y los catálogos de idioma | Una ruta web a medio cablear, una capa que usa a otra superior, un texto sin traducir |
| 5 | Documentación MCP al día | Un manual que miente sobre las herramientas |
| 6 | `comprobar-ciclos.ps1` | Que dos unidades acaben usándose entre sí |
| 7 | `comprobar-manuales.ps1` | Herramientas sin documentar y cifras desfasadas |

Si todo pasa, escribe una **marca** (`dcu\comprobar-todo.ok`). Un *hook* al terminar cada respuesta consulta esa marca: si hay `.pas` cambiados **desde** la última comprobación completa, te lo recuerda. No bloquea, recuerda. Hay otro que, al terminar, **reindexa** el trabajo `miguguel` y deja un aviso en el buzón: así el índice con el que trabajas no está desfasado respecto al código que acabas de escribir.

También existen comprobaciones sueltas que no entran en las siete: `pruebas-humo.ps1` (pide por GET cada página que define el enrutador y comprueba que ninguna da error del servidor; **requiere MiGuguel en marcha, y solo lee**) y `unidades-sin-prueba.ps1` (lista las unidades que ninguna prueba nombra; pista, no veredicto).

## Reglas de un buen test en este proyecto

Sacadas de lo que se aprendió por el camino:

- **ASCII en el archivo de prueba.** Un `.pas` con acentos necesita BOM; uno solo ASCII, no. Si necesitas un acento en una prueba, genera el texto en la prueba en lugar de escribirlo en el fuente. (Un carácter tipográfico en un comentario hizo saltar la comprobación de BOM: capítulo 19.)
- **Una prueba, una cosa.** Su nombre dice lo que garantiza: `EsqueletoDeTestsNoRepiteLasRutinasDeclaradasEnLaInterface` se lee como una frase.
- **Prueba el fallo, no solo el caso feliz.** La prueba del `except` vacío de `documentacion_huerfana` nació de un `List index out of bounds (0)` real.
- **No pruebes con datos de otros.** Los ejemplos de este libro usan una tienda inventada precisamente por eso.
- **Si compila sin avisos, mantenlo así.** Los avisos viejos se vuelven ruido y esconden los nuevos.

## Probar a mano: la copia aislada

Los tests no lo cubren todo, y a veces hay que **ver** la web. La regla es siempre la misma: **nunca contra el servidor del usuario**. Para probar una página o una herramienta en vivo:

1. Compila a una **carpeta aparte** (`construir.cmd <carpeta>`).
2. Dale su **propio `.ini`** (otro puerto, otra base de datos) para que no choque con el de nadie.
3. Lánzalo con `Bandeja=0` y la entrada abierta (con `Bandeja=1` no hay `Readln` y el servidor espera al menú del icono; con `Bandeja=0`, si la entrada llega a su fin, el servidor se para solo).

Es exactamente lo que hace el script que generó todo el material de este libro (`tools\generar-material-libro.ps1`): compila una copia, la arranca en el puerto 8099 con una base propia, ejecuta las llamadas, hace las capturas con un Edge sin ventana y lo recoge. Y se puede repetir: el mismo script produce **las mismas salidas** (se normalizan rutas, fechas y duraciones para que sean comparables).

> **Sin:** ¿Y por qué tanto cuidado con el servidor del usuario?
>
> **Con:** Porque es donde tiene sus datos de verdad. Se prueba en una copia; el original no se toca.

## Resumen para llevar

| Quieres… | Haz… |
|---|---|
| Saber si un cambio está terminado | `comprobar-todo.ps1` y que salga correcto |
| Que un test valga algo | Que falle sin el arreglo y pase con él |
| Probar sin tocar al usuario | Copia aislada: otra carpeta, otro puerto, otra base |
| Ver qué no tiene prueba | `sin_prueba`, `unidades-sin-prueba.ps1` |
| Comprobar que la web no da error | `pruebas-humo.ps1` (con MiGuguel en marcha) |

Con esto sabes cómo se mantiene sano. En el siguiente capítulo, cómo se **ensancha**.
