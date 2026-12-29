# 15. Decisiones y memoria

*El código dice qué hace. El porqué vive en la cabeza de alguien, y la cabeza se va de vacaciones.*

![Decisiones y memoria](imagenes/cap15.svg)

Cierras la parte 4 con la herramienta que a largo plazo **más vale** y que, curiosamente, **menos se usa**. Cuando se midió por primera vez, casi ninguna de las herramientas de este capítulo se había llamado **ni una sola vez**. Este capítulo va de por qué eso es un problema, y de cómo arreglarlo.

> **Sin:** ¿Quién escribió esto así?
>
> **Con:** ¿Qué parte?
>
> **Sin:** Redondea a dos decimales. Podría ser a cuatro, que es más preciso.
>
> **Con:** ¿Y por qué lo dejó así?
>
> **Sin:** No lo sé. Voy a cambiarlo.
>
> **Con:** Mira primero si está escrito.
>
> **Sin:** ¿Y si no lo está?
>
> **Con:** Entonces ya sabes por qué este capítulo existe.

## Teoría exprés: la valla de Chesterton

Hay una idea famosa en ingeniería, que viene de un escritor del siglo pasado: **la valla de Chesterton**. Imagínate que vas por un camino y encuentras una valla atravesada, que no lleva a ningún sitio. Tu instinto dice: «esto no sirve para nada, voy a quitarla». La respuesta del sabio es: **«si no sabes para qué sirve, no la quites. Averigua por qué se puso, y entonces decide.»**

Un programa está lleno de vallas: un redondeo raro, una comprobación que parece sobrar, un retraso de medio segundo que nadie entiende. Casi todas tienen un motivo (una norma contable, un fallo de un sistema ajeno, un cliente que protestó), y **casi ninguna lo lleva escrito**. El código te dice **qué** hace; el **porqué** se queda en la cabeza de quien lo escribió, que un día cambia de proyecto, de empresa o... de opinión.

La solución es antigua y aburrida: **escribirlo**. Pero escribirlo *dónde* importa:

- En un **comentario** del código se queda pegado a esa línea, y se pudre cuando alguien la mueve.
- En un **ticket** vive en otro sitio, y nadie lo mira cuando edita el archivo.
- En el **mensaje de commit** se pierde entre otros doscientos.

MiGuguel propone otro sitio: **un diario de decisiones, anclado al archivo**, que **te sale al paso justo cuando vas a tocarlo** (`antes_de_cambiar`, capítulo 12).

## Dos cosas distintas: decisión y nota

MiGuguel guarda dos tipos de memoria, y no son lo mismo:

| | **Decisión** | **Nota** |
|---|---|---|
| Qué es | **Por qué** algo está como está, o por qué se cambió | Una **observación** sobre un archivo o una rutina |
| Ejemplo | «Se redondea a dos decimales por una norma contable» | «Demasiada sangría: dividir cuando se toque» |
| Se anota sobre | Un **archivo** | Un archivo o una **rutina** concreta, con etiquetas |
| Sirve para | Evitar que alguien deshaga algo con motivo | Dejar un aviso, una tarea pendiente, una advertencia |

Y comparten tres propiedades que las hacen de fiar:

1. **Se guardan en la base de datos, ancladas a la ruta del archivo, no a un número.** Por eso **sobreviven a reindexar, e incluso a vaciar un trabajo**.
2. **Solo guardan lo que alguien escribe.** MiGuguel nunca extrae decisiones de tus conversaciones ni las inventa.
3. **Son tuyas:** viajan con el trabajo y puedes exportarlas (más abajo).

## `registrar_decision` y `decisiones_de`: el diario

**El problema.** Has tomado una decisión con motivo, y quieres que sobreviva a ti.

**La herramienta.** `registrar_decision` guarda **una decisión sobre un archivo indexado**: por qué cambió, o por qué se deja como está. Pides la **ruta absoluta** del archivo y el **texto**. Opcionalmente, un autor (y, si tu sesión tiene token en el buzón, el token).

```
> registrar_decision  path: C:\Tienda\src\Redondeo.pas
                      text: Se redondea a dos decimales por una norma contable: no cambiar sin hablarlo con administración.

Decisión 1 guardada sobre «C:\Tienda\src\Redondeo.pas».
```

**`decisiones_de`** las recupera, **de la más reciente a la más antigua**:

```
> decisiones_de  path: C:\Tienda\src\Redondeo.pas

- 2026-01-01 00:00 · : Se redondea a dos decimales por una norma contable: no cambiar sin hablarlo con administración.
```

(Fíjate en el ` · :` del medio: ahí iría el nombre del autor, y aquí está vacío porque no lo indicamos. Poner autor es una buena costumbre; la herramienta, de momento, no lo exige.)

Pero la verdadera gracia no es consultarla. Es que **la consulta se hace sola**. Cuando, un capítulo atrás, Sin pidió `antes_de_cambiar` sobre `Redondeo.pas`, lo que vio fue esto:

```
Decisiones previas: 1. La última: Se redondea a dos decimales por una norma contable: no cambiar sin hablarlo con administración.
```

Y lo mismo en `puerta_de_commit` (que te recuerda registrar una si hoy no hay ninguna) y en el informe de revisión. **La decisión no está en un cajón: te interrumpe cuando hace falta.**

![El diario de decisiones](generado/paginas/decisiones.png)

**La versión web** es `/decisiones`: la lista de las últimas decisiones de todo el índice, un botón para abrir las de un archivo concreto, y un botón para borrar una (solo si te equivocaste). Para *escribir* una, se abre el archivo desde su ficha.

### Qué hace buena una decisión

Un consejo práctico, porque la mayoría de las decisiones inútiles lo son por cómo están escritas:

| Mala | Buena |
|---|---|
| «Arreglado» | «Se redondea a dos decimales por una norma contable.» |
| «Cambio pedido por el cliente» | «El cliente X cobra por línea, no por pedido: por eso el total se redondea línea a línea.» |
| «Mejor así» | «Se probó con caché y fue más lento en listados de más de 1000 filas; se descartó.» |

La buena lleva el **porqué**, y a menudo **la alternativa descartada**: es lo que más ahorra cuando alguien propone «lo mismo de siempre». Una frase basta.

## `anotar` y `notas_de_codigo`: los avisos pegados al código

**El problema.** No es una decisión, es un aviso para quien venga («esto hay que dividirlo», «no tocar hasta que migremos»).

**La herramienta.** `anotar` guarda una **nota sobre un archivo o una rutina**, con **etiquetas** opcionales. Escribe en la base de datos del usuario, así que una sesión de IA debe **pedirte confirmación** antes de usarla. `notas_de_codigo` las devuelve.

```
> anotar  ruta: src\Pedidos.pas  simbolo: AnadirLinea
          texto: Demasiada sangría: dividir en dos rutinas cuando se toque.
          etiquetas: refactor, pendiente

Nota 1 guardada en src\Pedidos.pas.

> notas_de_codigo

- C:\Tienda\src\Pedidos.pas · AnadirLinea: Demasiada sangría: dividir en dos rutinas cuando se toque. [refactor, pendiente]
```

Enlaza con la parte 5: `AnadirLinea` es justo la rutina con seis niveles de sangría que detectará `anidamiento` en el capítulo 16. Una herramienta *encuentra* el problema; la nota **dice qué hacer con él**.

**Una historia de esta herramienta.** `notas_de_codigo`, sin indicar archivo, devolvía **las notas de todos los trabajos**, aunque le pidieras las de uno. Las notas están ancladas a la ruta del archivo (no al trabajo), y la consulta no filtraba. Salieron tres notas de otro proyecto al preguntar por MiGuguel. Se arregló filtrando por la raíz del trabajo.

## `cuaderno_sesion` y `resumen_semanal`: el diario de a bordo

**El problema.** Cierras la sesión (o la semana) y quieres un resumen de **qué se hizo**, para ti, para tu equipo o para que otra sesión retome.

**La herramienta.** `cuaderno_sesion` resume **desde una fecha** (por defecto, las últimas 24 horas): **archivos cambiados, decisiones tomadas y preguntas abiertas**. `resumen_semanal` es lo mismo con los últimos siete días.

```
# Cuaderno de sesión: tienda
Desde 2026-01-01 00:00

## Archivos cambiados (13)
- C:\Tienda\Tienda.dpr
- C:\Tienda\legado\Formato.pas
...

## Decisiones
- 2026-01-01 00:00 · C:\Tienda\src\Redondeo.pas: Se redondea a dos decimales por una norma contable: ...

## Preguntas abiertas (de la última indexación)
- Ninguna.
```

Dos observaciones:

- **«Archivos cambiados (13)»**: son los 13 archivos de la demostración, porque la **primera indexación cuenta como «cambio»** de todos. En un trabajo con historia, la lista es la de lo que cambió *desde la fecha que digas*.
- **Cuando hay más de 40 archivos, el cuaderno no los lista uno a uno**: los **agrupa por carpeta** y enseña las 15 con más cambios. No siempre fue así: el resumen semanal de este proyecto devolvía **una lista plana de 200 archivos** (cortada ahí, aunque el título dijera 200) y nada más. Con el cambio, se lee en diez segundos.

**Cuándo sí.** Al **cerrar una sesión**: sobre todo si la siguiente la va a continuar **otra persona o otra IA**. Es el complemento de `traspaso` (capítulo 26).

## El círculo vicioso (y cómo se rompe)

Ahora, el problema de verdad, el que da nombre a este capítulo. **Las herramientas de memoria no se usaban.** Y por una razón que tiene sentido y es un círculo vicioso:

1. Nadie registra decisiones porque **no ve el beneficio inmediato** (escribir cuesta ahora, sirve dentro de seis meses).
2. Como no hay decisiones, `decisiones_de`, `antes_de_cambiar` y el cuaderno **salen vacíos**: «*Ninguna decisión registrada todavía*».
3. Como salen vacíos, **parece que no sirven para nada**, y nadie las llama.
4. Vuelta al punto 1.

Para romper el círculo hay que **hacer que el beneficio sea inmediato y la escritura barata**. Cuatro cosas se han hecho en MiGuguel:

- **`puerta_de_commit` ahora lo recuerda:** si no hay ninguna decisión de hoy en el trabajo, te sugiere `registrar_decision` justo en el momento en que estás haciendo commit (cuando tienes el porqué fresco).
- **`antes_de_cambiar` la enseña** si existe, para que se *note* que sirve.
- **Lo que pediste se guarda solo**, si trabajas con agentes. Tu petición *es* el porqué de un cambio, y un hook la apunta junto con los archivos que cambiaron, sin que nadie tenga que acordarse. De eso va la parte 6. No sustituye a una decisión escrita (dice qué se pidió, no qué se descartó), pero deja de haber un hueco.
- **Y convertirla en decisión cuesta un botón.** En un encargo terminado, **Guardar como decisión** abre el formulario ya escrito con tu petición, los commits y los archivos. Tú añades lo que falta: qué descartaste. Lo que contestó el agente no se copia, a propósito, porque es su versión. Relee el texto antes de guardar: **los agentes leen las decisiones**.

Y una quinta, que no es de código: **escribe la decisión cuando el porqué es incómodo.** Si no la escribes cuando te acuerdas, no la escribirás.

## Resumen para llevar

| Quieres… | Usa… |
|---|---|
| Dejar escrito **por qué** algo está así | `registrar_decision` |
| Partir de lo que le pediste a un agente | **Guardar como decisión**, en el encargo |
| Ver lo que se decidió sobre un archivo | `decisiones_de` (y sale solo en `antes_de_cambiar`) |
| Dejar un **aviso** sobre una rutina | `anotar` |
| Leer los avisos | `notas_de_codigo` |
| Resumir una sesión o una semana | `cuaderno_sesion`, `resumen_semanal` |

**Cierra la parte 4.** Has aprendido el ciclo completo de **cambiar con seguridad**: medir el riesgo **antes** (capítulo 12), saber qué tests te protegen (13), comprobar **después** (14) y dejar escrito el **porqué** (15). En la **parte 5** damos la vuelta: en lugar de cambiar algo concreto, vas a **limpiar un proyecto entero**, con las herramientas que encuentran lo que sobra, lo que se repite y lo que nadie quiere tocar.

> **Con:** ¿Qué tal con la valla de Chesterton?
>
> **Sin:** He mirado por qué estaba. Había una decisión escrita.
>
> **Con:** ¿Y qué has hecho?
>
> **Sin:** Dejar la valla. Y escribir otra decisión: que la valla está bien.
>
> **Con:** Ahora sí que eres de la casa.
