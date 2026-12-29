# 14. Después de tocar

*Has editado, compila (más o menos) y falta decidir si lo puedes dar por bueno. Un cambio de firma, de principio a fin, y las herramientas de la última milla.*

![Después de tocar](imagenes/cap14.svg)

Ya has medido el riesgo (capítulo 12) y sabes qué tests te protegen (capítulo 13). Has tocado. Este capítulo trata del momento incómodo: **entre «ya lo he cambiado» y «ya lo puedo subir»**.

> **Sin:** Ya está cambiado.
>
> **Con:** ¿Y funciona?
>
> **Sin:** Compila.
>
> **Con:** Eso no es lo que he preguntado.
>
> **Sin:** ...Compila *casi*.

Para que no sea teoría, vamos a seguir **un cambio real de principio a fin**, con el proyecto de demostración. El cambio es el del diálogo de dos capítulos atrás: **añadir un parámetro a `Redondear`**. De

```pascal
function Redondear(AValor: Double; ADecimales: Integer): Double;
```

a

```pascal
function Redondear(AValor: Double; ADecimales, AModo: Integer): Double;
```

Cuatro sitios llaman a `Redondear`. Veamos qué te dice MiGuguel a cada paso.

## Paso 1: «¿ha cambiado el archivo?»: `frescura` y `cambios_pendientes`

Acabas de editar `Redondeo.pas`. Lo primero que debes saber es que **el índice no lo sabe**: sigue siendo la foto de antes. Lo dicen dos herramientas.

**`frescura`** compara el archivo en disco con el índice, para **un archivo**:

```
Archivo: C:\Tienda\src\Redondeo.pas
Trabajo: tienda (indexado 2026-01-01 00:00)
Estado: ha cambiado desde la última indexación.
Las demás herramientas usan el índice: reindexa el trabajo «tienda» antes de confiar en ellas.
```

**`cambios_pendientes`** lo hace para **todo el trabajo**:

```
Archivos que cambiaron desde la última indexación de «tienda»: 1 (de 13 revisados).
- C:\Tienda\src\Redondeo.pas (unidad Redondeo)
Se compara el contenido con el índice; no se ejecuta git. Reindexa el trabajo para actualizarlo.
```

Dos cosas para fijarte. Primera: **no usa git**, compara el *contenido* con el índice (lo que cambió desde la última indexación, no desde el último commit). Y segunda: la frase final, que va a repetirse en este capítulo: **«reindexa antes de confiar en las demás herramientas».** Hasta que reindexes, `find_usages`, `aridad_llamadas` y compañía hablan de la versión **antigua**.

## Paso 2: «¿he roto una regla?»: `comprobar_cambio`

**El problema.** Antes de nada, quieres una revisión rápida del archivo que acabas de editar, con las **reglas del proyecto**.

**La herramienta.** `comprobar_cambio` revisa el **contenido actual** de un archivo (lo lee del disco, no del índice) con las reglas del proyecto: BOM y acentos, SQL armado con `+`, capas, dependencias circulares directas y registro en el `.dpr` o `.dproj`.

```
Archivo: C:\Tienda\src\Redondeo.pas
Trabajo: tienda (indexado 2026-01-01 00:00)
Estado: ha cambiado desde la última indexación.
Las demás herramientas usan el índice: reindexa el trabajo «tienda» antes de confiar en ellas.
Sin hallazgos en el contenido actual del archivo.
```

**«Sin hallazgos».** Y es la respuesta correcta, y a la vez **una trampa**: el cambio que acabas de hacer rompe **cuatro llamadas**, y `comprobar_cambio` no se entera, porque **no mira quién llama**; mira **reglas del archivo**. Es un buen ejemplo de algo que debes interiorizar con todas las herramientas: **«sin hallazgos» significa «sin hallazgos *de lo que esta herramienta mira*»**, no «todo bien».

## Paso 3: «¿quién se ha roto?»: reindexar y `aridad_llamadas`

Aquí está la jugada. En lugar de compilar y ver los errores de uno en uno, **reindexa** (`reindexar_trabajo`, capítulo 3) y pregunta a `aridad_llamadas`, que revisa **todas las llamadas del proyecto contra su firma actual**:

```
Llamadas con distinto número de argumentos que la firma actual (posible cambio sin propagar):
- C:\Tienda\src\Descuentos.pas:36 · redondear: espera 3, recibe 2
- C:\Tienda\src\Pedidos.pas:98 · redondear: espera 3, recibe 1
- C:\Tienda\src\Producto.pas:54 · redondear: espera 3, recibe 2
- C:\Tienda\src\Producto.pas:65 · redondear: espera 3, recibe 2
```

**Las cuatro, de golpe**, con archivo, línea, cuántos argumentos espera y cuántos recibe. Fíjate en la línea de `Pedidos.pas:98`: *espera 3, recibe 1*. Esa es la que ya estaba mal **antes** de tu cambio (la del defecto de la demostración): ahora, además, le faltan dos. Tienes la lista completa **antes de haber compilado una sola vez**.

> **Con:** El compilador te da la primera. Esta te da todas.
>
> **Sin:** El compilador me las da todas, si compilo cuatro veces.
>
> **Con:** Exacto. Cuatro veces.

Esta herramienta, por cierto, **tuvo que aprender a hacer esto**. Durante un tiempo no detectaba casi ninguna llamada a rutinas declaradas en la `interface` (que son casi todas). Se descubrió justo al preparar este ejemplo; la historia, con sus cifras, está en la parte 5.

## Paso 4: el compilador protesta: `explicar_error`

Imagina que no has hecho caso, y has compilado. Delphi te dice:

```
Pedidos.pas(98): E2035 Not enough actual parameters
```

**El problema.** Te dan un archivo y una línea, pero la línea 98 está en mitad de una rutina de la que no recuerdas el nombre.

**La herramienta.** `explicar_error` toma una **línea de error del compilador o de una traza** (con `ruta.pas(línea)`) y te dice **la rutina donde ocurre** y **si ya hay casos parecidos registrados**.

```
Error en C:\Tienda\src\Pedidos.pas:98.
Rutina: TPedido.Total
No hay casos parecidos registrados.
```

Poco, pero preciso: **`TPedido.Total`**. Y si el mismo error ya se vio antes en este proyecto, te lo enseña. Pégale la traza entera de un fallo en producción y te dirá en qué rutina cae.

**Un dato curioso de su historia.** `explicar_error` fallaba con *«List index out of bounds (0)»* en cuanto el archivo del error estaba en el índice: reutilizaba un mismo objeto de consulta para dos consultas. Es el fallo del capítulo 11. Se descubrió **probando todas las herramientas que nadie había llamado nunca**.

Hermana suya: **`errores_recientes`** lista los **errores que ha registrado MiGuguel** (timeouts de Ollama, archivos ilegibles, fallos de la web), con filtros por origen y por trabajo. Útil cuando algo va raro **en MiGuguel**, no en tu código.

## Paso 5: «¿puedo hacer commit?»: `puerta_de_commit`

**El problema.** Antes de un commit hay una lista de cosas que mirar, y siempre se olvida alguna.

**La herramienta.** `puerta_de_commit` reúne **en una sola llamada** lo que hay que mirar antes de un commit y responde **PASA** o **NO PASA** con los motivos:

1. los archivos **sin confirmar en git** y, si no hay repositorio, los cambiados desde la última indexación,
2. **errores y avisos** de `comprobar_cambio` sobre cada uno,
3. **archivos `.pas` con acentos mal codificados** (sin BOM),
4. y una pregunta: **¿hay una decisión registrada hoy en este trabajo?**

```
NO PASA · puerta de commit de «tienda»

1. Sin repositorio git en la raíz del trabajo: solo se mira lo cambiado desde la última indexación, 1 archivo(s) (las relaciones de uso y el riesgo siguen el índice, reindexa para afinarlas).
2. Hallazgos en los 1 archivo(s) revisados: 0 error(es), 0 aviso(s).
3. .pas con acentos que Delphi no lee bien: 10.
- C:\Tienda\legado\Formato.pas · UTF-8 sin BOM
- C:\Tienda\src\Clientes.pas · UTF-8 sin BOM
...
4. Decisiones: ya hay una registrada hoy en este trabajo.

No se ha compilado ni corrido ninguna prueba: esta puerta solo mira el código y el índice. Compila y prueba antes de hacer commit.
```

Léela bien: **NO PASA**, y **no por tu cambio** (0 errores, 0 avisos en el archivo editado), sino por los **diez archivos sin BOM**, un defecto puesto a propósito en la demostración. Muestra algo útil: la puerta no se fija solo en lo que has tocado.

Y la última línea es la más importante de todas: *«No se ha compilado ni corrido ninguna prueba»*. **Esta herramienta mira el código; no lo ejecuta.** Un PASA no es «puedes subirlo»: es «lo que yo miro está bien». Compilar y probar sigue siendo cosa tuya (o de `comprobar_proyecto`, capítulo 13).

**Dos cosas de su historia.** El **punto 4** se añadió después de ver que **nadie registraba decisiones** (capítulo siguiente): ahora la puerta te lo recuerda cuando hace falta. Y durante un tiempo, ante un trabajo que no existía, respondía con texto normal en lugar de un error; se arregló para que sea error, como las demás.

## Paso 6: «¿lo ve alguien más?»: informe y revisión

Si trabajas en equipo, o con varias sesiones de IA, falta un paso: **que otro mire**.

**`informe_revision`** genera un **informe de revisión en Markdown**: mapa de capas y ciclos, cambios de la última indexación, cambios juntos sin `uses`, decisiones y rutinas sin usos con su confianza.

```
# Informe de revisión: tienda

## Mapa
- 16 unidades, 22 dependencias, 1 grupos en ciclo.
- Unidades en ciclo: Clientes, Pedidos

## Cambios en la última indexación
- modificado: 1 (2026-01-01 00:00)

## Decisiones recientes
- ... C:\Tienda\src\Redondeo.pas: Se redondea a dos decimales por una norma contable: no cambiar sin hablarlo con administración.

## Rutinas sin usos
- 5 en total. Confianza alta: 3, media: 0, baja: 2.
...
```

Es un **resumen de una hoja** para quien revisa: la forma del proyecto, qué se ha tocado, qué decisiones hay y qué sobra.

Y para pasarlo:

- **`enlace_revision`** genera un **enlace de solo lectura** al informe, **firmado y con caducidad** (de 1 a 168 horas, 24 por defecto). El enlace **caduca también si el trabajo se reindexa después**. Sirve para que alguien revise sin tener acceso al panel.
- **`pedir_revision`** se la **pide a otra sesión por el buzón** (otra IA, otro compañero): ella responde con OK o con los problemas. Se acompaña de los cambios pendientes. (Esta herramienta tuvo un fallo: pasaba la *ruta* de la carpeta donde se esperaba el *nombre* del trabajo, y siempre decía «no hay un trabajo llamado…». Se arregló.)
- **`preguntas_revision`** propone **preguntas concretas que conviene responder antes de dar por bueno lo cambiado**, según **la forma de cada rutina**: si puede devolver `nil`, si tiene parámetros `out`, si es larga… En nuestro cambio la respuesta fue: *«ninguna rutina cambiada tiene una forma que pida pregunta»*: `Redondear` es corta y simple.

### En la web: `/antes-del-commit`

Si trabajas con un agente, el que revisa eres tú, y no quieres hacerlo leyendo mil líneas de diff. **`/antes-del-commit`** junta en una página lo que conviene mirar de lo que hay sin confirmar. Se apoya en tres herramientas que también tiene el agente:

- **`diff_semantico`** cuenta el cambio **por rutinas y no por líneas**: cuáles son nuevas, cuáles desaparecen, a cuáles les ha cambiado la firma y cuáles solo se han mudado de unidad. Un archivo reordenado son trescientas líneas de diff y cero cambios de verdad.
- **`cobertura_de_cambio`** dice, de esas rutinas tocadas, **cuáles no nombra ninguna prueba**. Es una aproximación por nombre, pero es la pregunta correcta.
- **`mensaje_de_commit`** propone un mensaje con un modelo local, imitando el tono de tus últimos commits. Es un borrador y no hace ningún commit.

## La secuencia completa

Para quedarte con algo que puedas imprimir:

| # | Herramienta | Responde a… |
|---|---|---|
| 1 | `frescura` / `cambios_pendientes` | ¿Qué ha cambiado y el índice aún no lo sabe? |
| 2 | `comprobar_cambio` | ¿He roto una regla *de ese archivo*? |
| 3 | `reindexar_trabajo` + `aridad_llamadas` | ¿Qué llamadas se han quedado atrás? |
| 4 | *(compilar y probar)* + `explicar_error` | ¿En qué rutina cae este error? |
| 5 | `puerta_de_commit` | ¿Está todo lo que se puede mirar sin ejecutar? |
| 5 bis | `diff_semantico`, `cobertura_de_cambio` (y `/antes-del-commit`) | ¿Qué rutinas he tocado, y cuáles sin prueba? |
| 6 | `informe_revision`, `pedir_revision` | ¿Lo ha mirado otro? |

Y la advertencia que las cierra todas: **ninguna de ellas compila ni ejecuta tus pruebas.** Son los ojos, no el motor. El PASA de MiGuguel y el verde de tu suite son dos cosas distintas, y las dos hacen falta.

## Resumen para llevar

- Entre editar y confiar en el índice hay un hueco: **reindexa antes de fiarte**.
- **«Sin hallazgos» = sin hallazgos de lo que esa herramienta mira.** Conoce lo que mira cada una.
- Para un cambio de firma: **reindexar + `aridad_llamadas`** te da todas las llamadas rotas de golpe.
- **`puerta_de_commit` mira, no ejecuta.** Compilar y probar sigue siendo cosa tuya.

En el último capítulo de esta parte, la pieza que hace que todo lo anterior merezca la pena a largo plazo: **dejar escrito por qué**.
