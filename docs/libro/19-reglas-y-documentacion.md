# 19. Reglas, acentos y documentación que no se pudre

*Las reglas que dependen de que alguien se acuerde se rompen. Las que se comprueban solas, no. Un capítulo sobre lo segundo.*

![Reglas, acentos y documentación que no se pudre](imagenes/cap19.svg)

> **Sin:** Tenemos una regla: los archivos van en UTF-8 con BOM.
>
> **Con:** ¿Quién la comprueba?
>
> **Sin:** Todos.
>
> **Con:** ¿Y cuántos archivos la incumplen?
>
> **Sin:** ...Todos no, desde luego.
>
> **Con:** Eso es lo que quería saber.

## Teoría exprés: una regla sin comprobación es un deseo

Todo equipo tiene reglas: cómo se guardan los archivos, qué unidades se registran, cómo se escribe el SQL. Y todo equipo descubre pronto lo mismo: **una regla que solo vive en un documento se incumple**. No por mala fe: porque somos humanos y a las seis de la tarde nadie relee `CLAUDE.md`.

La idea que lo arregla es vieja y se llama **mover la comprobación hacia la izquierda** (*shift left*): en lugar de descubrir la infracción en la revisión, o peor, en producción, descubrirla **en cuanto se comete**, a ser posible por una máquina y sin que nadie tenga que acordarse. Eso es lo que hacen los *linters*, los hooks y las comprobaciones previas al commit.

MiGuguel hace esto a dos niveles, y este capítulo recorre los dos:

1. **Herramientas que revisan las reglas** (`reglas`, `bom_revisar`, `bom_corregir`, `documentacion_huerfana`, `documentacion_arquitectura`).
2. **Comprobaciones que se ejecutan solas**, en el propio proyecto, antes de cada commit.

## `reglas`: tres reglas, tres letras

**El problema.** Tu proyecto tiene normas (de las que escribió alguien en un documento de arquitectura) y quieres saber **cuántas se incumplen y dónde**, con archivo y línea.

**La herramienta.** `reglas` revisa el índice con las **reglas del proyecto** y lista las infracciones. Hoy son **tres**:

| Regla | Qué comprueba | Gravedad |
|---|---|---|
| **R1** | **Unidad sin registrar** en el `.dpr` o `.dproj`: el IDE no la compila hasta que la añadas | error |
| **R2** | **SQL armado con `+`** (capítulo 11) | aviso |
| **R3** | **Acentos sin BOM UTF-8**: los textos salen rotos | error |

Sobre la demostración, esto es lo que dice:

```
Infracciones de las reglas de CLAUDE.md: 15. R2 es una heurística: puede dar falsos positivos.
- R1 (unidad sin registrar en el .dpr o .dproj): 3
- R2 (SQL armado con +): 2
- R3 (acentos sin BOM UTF-8): 10
[R1] error C:\Tienda\legado\Formato.pas: La unidad Formato no está en ningún proyecto del trabajo. El IDE no la compila hasta que la añadas al .dpr.
[R1] error C:\Tienda\src\Muerto.pas: La unidad Muerto no está en ningún proyecto del trabajo. ...
[R2] aviso C:\Tienda\src\Datos.pas:28: LConsulta.Open('SELECT id, fecha, total FROM pedidos WHERE cliente_id = ' + IntToStr(AClienteId));
[R3] error C:\Tienda\legado\Formato.pas: Guárdalo en UTF-8 con BOM; sin BOM los textos con acentos salen rotos (Ã­ndice).
...
```

Cuatro cosas que merece la pena mirar:

- **Cada línea tiene letra, gravedad, archivo, y (cuando aplica) la línea de código.** Es una lista de tareas, no un informe.
- **R1 marca `Muerto.pas`**, la unidad muerta del capítulo anterior, y `legado\Formato.pas`, la copia repetida del capítulo 17. Las tres herramientas **se confirman entre sí**: `Muerto` no está en ningún proyecto *porque nadie la usa*.
- **R2 es un aviso, no un error**, porque lo que se concatena son enteros (`IntToStr`), que no se pueden inyectar. La propia cabecera lo avisa: *«R2 es una heurística: puede dar falsos positivos»*.
- **El mensaje de R3 enseña el síntoma**: `Ã­ndice`. Eso es lo que verías en pantalla si «índice» se leyera como ANSI.

## Tus propias reglas: `reglas-arquitectura.txt`

`reglas` comprueba tres reglas de MiGuguel. Las de tu proyecto van en `reglas-arquitectura.txt`, en la raíz del trabajo: una por línea, «Desde -> Hacia». `Datos -> Web`, por ejemplo, prohíbe que la capa Datos use Web. La página `/reglas-arquitectura` dice qué unidad incumple cuál (capítulo 9).

## Mis reglas: lo que quieres que te avisen a ti

**El problema.** Hay cosas que no son una norma del equipo ni merecen un script. Son manías con fundamento: «si una pantalla habla directamente con la base de datos, quiero saberlo», «si un agente toca la carpeta de facturación, dímelo».

**La página.** **Herramientas → Mis reglas** (`/mis-reglas`). Una regla es una lista de condiciones que montas **con bloques**, sin escribir código. Si algo las cumple **todas**, sale en `/atencion` (capítulo 23). Hay dos clases:

| La regla mira | Puedes pedir |
|---|---|
| **Tu código** | Qué contiene la ruta, qué unidad usa, qué identificador nombra, si tiene una rutina de más de N líneas |
| **Lo que hacen los agentes** | Si acabó fallando, si cambió más de N archivos, cuántos tokens gastó, qué ruta tocó |

Y cada condición tiene su contraria. «Su ruta contiene `\ui\`» y «usa la unidad `FireDAC.*`» es la primera manía de arriba, entera.

Al guardar ves **qué la cumple ahora mismo**. Aprovéchalo: si salen trescientas cosas, la regla es demasiado ancha; si no sale ninguna, quizá esté mal escrita. Es la misma lección del capítulo 16: una alarma se prueba con algo que deba sonar.

**Lo que no hace.** Avisa; **no frena** a ningún agente ni cambia tu código. Y en Atención solo entra lo cambiado en los últimos 14 días: lo que ya estaba así cuando escribiste la regla se queda en su lista, para que estrenar una regla no te arruine la mañana.

Tienes, entonces, tres clases de reglas, y conviene no mezclarlas:

| | De quién es | Qué mira |
|---|---|---|
| `reglas` | De MiGuguel | Tres comprobaciones fijas (R1, R2 y R3) |
| `reglas-arquitectura.txt` | Del proyecto; se guarda con el código | Qué capa no puede usar a cuál |
| `/mis-reglas` | Tuya; se guarda en tu MiGuguel | Lo que tú quieras ver, también de los agentes |

## Los acentos: `bom_revisar` y `bom_corregir`

Este es, de lejos, el problema que más guerra da en un proyecto Delphi en español, y merece una explicación.

**El problema.** Un archivo `.pas` con una `í` o una `ñ`, guardado en UTF-8 **sin BOM** (sin la marca de 3 bytes que dice «esto es UTF-8»), **lo lee Delphi como ANSI**: cada carácter acentuado se convierte en dos símbolos raros. «índice» pasa a `Ã­ndice` en los textos, y a veces en los nombres. Es un defecto **silencioso**: compila, corre, y alguien te manda una captura el martes.

**`bom_revisar`** lista los **`.pas` con acentos o `ñ` que Delphi no lee bien** (sin BOM UTF-8 o en ANSI). Solo lee el disco.

```
10 .pas con acentos que Delphi no lee bien en «tienda»:
- C:\Tienda\legado\Formato.pas · UTF-8 sin BOM
- C:\Tienda\src\Clientes.pas · UTF-8 sin BOM
...
Para corregirlos: bom_corregir con archivos (rutas separadas por «;»), modo «utf8» (BOM) o «ansi», y confirmar=1. Antes de escribir, la herramienta copia cada original.
```

**`bom_corregir`** los arregla. Pasa los archivos a **UTF-8 con BOM** (o a ANSI), **copiando antes cada original**, y como casi todas las que escriben, **sin `confirmar=1` solo enseña la vista previa**:

```
Vista previa, no se ha escrito nada. Pasaría a «utf8» 1 archivo(s):
- C:\Tienda\src\Clientes.pas
Con modo «ansi», los que tengan caracteres que ANSI no tiene se quedan como están. Para aplicarlo, repite con confirmar=1.
```

**Una historia pequeña y real.** Al escribir las pruebas de las herramientas MCP, una prueba nueva llevó, en un comentario, un carácter tipográfico («») en un archivo que debía ser solo ASCII. La comprobación previa al commit **saltó sola**: *«hay `.pas` con acentos sin BOM»*. Fue un cambio de un segundo. Sin la comprobación, esa prueba habría roto la lectura del archivo en el IDE de alguien. Es exactamente el tipo de fallo que **no merece una discusión**: lo ve una máquina.

## `documentacion_huerfana`: comentarios que citan lo que ya no existe

**El problema.** El código cambia y los comentarios no. Un comentario que dice *«llama a `CalcularIva`»* cuando `CalcularIva` ya no existe es **peor que ninguno**: te manda a buscar algo que no está.

**La herramienta.** `documentacion_huerfana` busca **comentarios que citan algo que ya no está en el código** (puede ser una clase de otra librería).

```
Ningún comentario cita identificadores que ya no existan.
```

En la demostración no hay ninguno, y así debe ser. Pero este hueco del libro tuvo antes otra salida: la herramienta señalaba dos huérfanos en `Redondeo.pas`, `AValor` y `ADecimales`. Eran los **parámetros** de la rutina, citados en su propio comentario. Existían; simplemente no eran *símbolos* sueltos. Escribirlo aquí como ejemplo de falso positivo fue lo que llevó a arreglarlo. Sigue siendo una herramienta de **pistas**: un comentario puede citar una clase de otra librería.

## `documentacion_arquitectura`: un borrador de documento

**El problema.** Nadie escribe la documentación de arquitectura, y la que existe está desfasada.

**La herramienta.** `documentacion_arquitectura` genera un **documento de arquitectura en Markdown desde el índice**: las unidades agrupadas, con sus clases y rutinas públicas.

```
# Arquitectura de tienda

Documento completo (11 unidades, 2019 caracteres) guardado en: C:\MiGuguel-demo\bin\datos\documentacion\arquitectura-1-20260101-000000.md
Léelo por partes, o pide una capa con capa=<nombre>.

- Otras: 11 unidades
```

El documento va a un archivo y la respuesta solo dice dónde está: en un proyecto grande son cientos de páginas, y volcarlas en la conversación de un agente sería la mejor forma de que no hiciera nada más ese día.

**Lee el resultado como lo que es: un borrador.** Las unidades caen todas en un grupo `Otras`, porque la agrupación sigue las capas de MiGuguel (capítulo 9). Pero tiene una virtud enorme: **está generado desde el código, así que no se desfasa**. Regenerarlo cuesta una llamada.

## Las comprobaciones que se ejecutan solas

La otra mitad del capítulo no son herramientas MCP, sino **scripts del propio proyecto** que se ejecutan **antes de cada commit**. Los reúne uno, `comprobar-todo.ps1`, en siete pasos:

1. **Las pruebas** (2215, con DUnitX).
2. **La compilación sin avisos**, en los dos perfiles (completo y básico).
3. **El BOM** de los `.pas` con acentos.
4. **El cableado**: que cada ruta web tenga sus *tres* sitios (olvidar uno la deja sin respuesta y **sin error de compilación**), que ninguna capa use a una superior y que a la traducción al inglés no le falte ningún texto.
5. **La documentación MCP al día**, generada desde el código.
6. **Los ciclos de dependencias** entre unidades.
7. **Los manuales al día**: toda herramienta nombrada en alguno, y las cifras correctas.

Y si todo pasa, deja una **marca** que otro mecanismo (un *hook* al terminar cada respuesta) consulta: si hay `.pas` cambiados **desde la última comprobación completa**, te recuerda hacerla.

### La historia de la séptima

El último paso nació de un descubrimiento incómodo. Al repasar los manuales del proyecto:

- **23 de las 147 herramientas que había entonces no aparecían nombradas en ningún manual.**
- Las cifras del README y de `AGENTS.md` estaban **desfasadas**: «unas 120 herramientas», «107 tests», cuando había 147 y más de mil. `AGENTS.md` ni siquiera era coherente consigo mismo («unas 120» arriba y «unas 100» más abajo).

Una documentación que miente no es una documentación; y escribir «actualizar los manuales» en una lista de tareas **no funciona**. Lo que funciona es esto: un script que **falla** si una herramienta no está en ningún manual o si una cifra no coincide con el total real, y que **forma parte de la comprobación completa**. Se probó con un caso que debía fallar (se quitó una herramienta de los manuales en una copia): **falló**, y se probó con el real: **pasó**.

Ese es el patrón del capítulo entero: **la regla no es «mantén los manuales al día»; es «el commit no pasa si no lo están»**.

## Resumen para llevar

| Quieres… | Usa… |
|---|---|
| Ver qué reglas del proyecto se incumplen y dónde | `reglas` |
| Prohibir que una capa use otra | `reglas-arquitectura.txt` y `/reglas-arquitectura` |
| Que te avise de lo que a ti te importa | `/mis-reglas` |
| Encontrar archivos con acentos mal guardados | `bom_revisar` |
| Corregirlos (con copia y vista previa) | `bom_corregir` |
| Encontrar comentarios que citan lo que ya no existe | `documentacion_huerfana` (con cuidado: pistas) |
| Un borrador de la arquitectura, desde el código | `documentacion_arquitectura` |
| Que nada de lo anterior dependa de acordarse | `comprobar-todo.ps1` |

Y la frase para el monitor: **una regla que no se comprueba sola se rompe el día que más prisa tienes.** En el último capítulo de esta parte, la herramienta que junta casi todo lo anterior en una sola pasada.
