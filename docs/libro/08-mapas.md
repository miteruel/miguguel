# 8. Mapas del proyecto

*Cómo entrar a un proyecto que no conoces sin leerlo entero. Siete herramientas de orientación y una advertencia: son pistas, no veredictos.*

![Mapas del proyecto](imagenes/cap08.svg)

Empieza la **parte 3: entender**. En la parte 2 aprendiste a *encontrar*: sabías qué buscabas. Ahora toca lo contrario: llegas a un proyecto y no sabes **ni qué preguntar**.

> **Sin:** Me ha tocado un proyecto que no es mío. Lo he abierto y tiene cuatrocientos archivos.
>
> **Con:** ¿Y qué has hecho?
>
> **Sin:** He abierto el primero. Luego el segundo. A las once he llegado al tercero. Luego he mirado el móvil.
>
> **Con:** Yo habría hecho una cosa antes de abrir ninguno: pedir el mapa.

Un mapa no te lleva a ningún sitio, pero te dice **dónde están las cosas**: qué es el proyecto, por dónde arranca, qué piezas son centrales, qué está roto y quién decidió qué. Eso es lo que dan estas herramientas. Todas las salidas de este capítulo son del proyecto de demostración *Tienda*, salvo donde diga lo contrario.

## `proyecto_resumen`: la ficha de entrada

**El problema.** Entras a una carpeta y quieres saber lo más básico: ¿es una aplicación, una librería, un servicio? ¿Cómo se compila? ¿Qué licencia tiene?

**La herramienta.** `proyecto_resumen` te da la **ficha de una carpeta indexada**: tipo de proyecto, comandos de instalación y arranque (**sin ejecutarlos**), requisitos, licencia, avisos de salud y las unidades más acopladas.

```
Carpeta: C:\Tienda (trabajo «tienda»)
Tipo: Aplicación Delphi
Comandos declarados (no se ejecutan desde aquí):
- ninguno.
Requisitos: ninguno detectado.
Licencia: Sin licencia detectada.
Salud:
- Info: sin git. Última modificación de la carpeta: 2026-01-01
Unidades más acopladas del trabajo:
- Pedidos (la usan 3, usa 6)
- Descuentos (la usan 1, usa 3)
- Producto (la usan 3, usa 1)
```

Observa lo que **no** dice: «ninguno», «sin licencia», «sin git». Es información, y a veces la más útil: te avisa de que a este proyecto *le falta* algo que normalmente tendría.

**Cuándo sí.** Es, literalmente, para empezar: la descripción de la herramienta dice «úsalo al empezar a trabajar en un proyecto».

## `carnet_proyecto`: el DNI del código

**El problema.** Quieres saber cuántos años tiene el código, qué archivos son los más viejos y quién tiene la última palabra.

**La herramienta.** `carnet_proyecto` devuelve un resumen en Markdown: **tamaño, edad del código, los archivos más antiguos, lo más discutido y quién decide más**. Los dos últimos salen de las decisiones y notas que se hayan registrado (capítulo 15).

```
# Carnet: tienda

- Unidades Pascal: 11
- Tamaño: 0,0 MB
- Código más antiguo: 2026-01-01 (0 días)
- Última modificación: 2026-01-01

## Lo más discutido
- Ninguna decisión registrada todavía.

## Quién decide más
- Nadie ha firmado una decisión todavía.
```

En un proyecto vivo, «lo más discutido» te dice qué archivos han acumulado más decisiones: **donde hubo debate, hay historia**. Aquí está vacío, porque nadie ha anotado nada; recuérdalo para el capítulo 15.

## `recorrido`: la visita guiada

**El problema.** No sabes por dónde empezar y un resumen es demasiado pasivo.

**La herramienta.** `recorrido` es una **visita guiada de cinco pasos**: forma general, puntos de entrada, núcleo, deuda estructural y decisiones previas. Cada paso termina con **una pregunta que debes responder antes de seguir**. No te cuenta el proyecto: te obliga a mirarlo.

```
## Paso 1 de 5: Forma general
16 unidades, 22 dependencias y 6 capas.

**Pregunta:** Antes de leer nada: ¿qué unidad crees que arranca la aplicación?

Siguiente: recorrido con step=2.
```

Los pasos siguientes, en el proyecto Tienda:

- **Paso 2 · Puntos de entrada:** *«Nadie las usa, así que son el punto de partida: Datos, FormaPedido, Formato.»* Pregunta: *¿cuál de estas unidades llama al resto, y cómo lo has deducido?*
- **Paso 3 · Núcleo:** los tipos más usados (`TPedido` con 13 usos, `TProducto` con 12...). Pregunta: *¿qué hace el tipo más usado, y qué diría de él su nombre?*
- **Paso 4 · Deuda estructural:** *«1 grupos en ciclo, entre ellos: Clientes, Pedidos.»* Pregunta: *¿qué ciclo romperías primero, y qué dependencia moverías para hacerlo?*
- **Paso 5 · Decisiones previas:** *«Todavía no hay decisiones registradas.»* Pregunta: *¿hay alguna decisión que no entiendas? Pregúntala antes de tocar ese código.*

**Y una advertencia sobre el paso 2**, que es muy instructiva. Mira la lista: `Datos`, `FormaPedido`, `Formato`. ¿Son los puntos de entrada de la tienda? No exactamente. La herramienta ha buscado **unidades que nadie usa**. `FormaPedido` es de verdad una pantalla (una entrada); pero `Datos` está ahí porque **es código muerto** (nadie la llama), y `Formato` porque ninguna otra *unidad* la usa (solo la usa el programa principal). El **verdadero** punto de entrada, `Tienda.dpr`, no aparece porque el programa principal no es una unidad.

No es un fallo; es un recordatorio: **las herramientas de este capítulo te dan pistas, no certezas.** La pregunta del paso 2 («¿cómo lo has deducido?») existe precisamente para eso.

> **Con:** Un mapa que te hace preguntas.
>
> **Sin:** Eso es muy raro para un programa.
>
> **Con:** Es que lo hizo alguien que había estudiado cómo se aprende un proyecto ajeno. Que no es leyéndolo.

## `puntos_entrada`: la API que de verdad se usa

**El problema.** Una unidad tiene cuarenta rutinas públicas. ¿Cuáles consume alguien de verdad y cuáles son decoración?

**La herramienta.** `puntos_entrada` lista las **rutinas públicas (declaradas en la `interface`) que ningún otro archivo usa**. Sirve en las dos direcciones: para ver **la API que realmente se consume** (lo que *no* sale en la lista) y para detectar **API sobrante** (lo que sí sale).

```
Rutinas públicas que ningún otro archivo usa (candidatas a punto de entrada o a API sobrante):
- PedidosDeCliente · C:\Tienda\src\Datos.pas:11
- GuardarLinea · C:\Tienda\src\Datos.pas:14
- PorcentajeDescuento · C:\Tienda\src\Descuentos.pas:9
- EnvioAntiguo · C:\Tienda\src\Muerto.pas:8
- Destroy · C:\Tienda\src\Pedidos.pas:24
- UnPedidoSinLineasNoSePuedeTotalizar · C:\Tienda\tests\PruebasPedidos.pas:14
- AnadirLaMismaLineaSumaLasUnidades · C:\Tienda\tests\PruebasPedidos.pas:15
```

Léela con ojo crítico: `Destroy` está porque lo llama el compilador, no una unidad; los dos tests, porque los llama el framework de pruebas por reflexión; y `PorcentajeDescuento` **sí se usa**, pero dentro de su propia unidad (no cuenta como «uso desde otro archivo»). Lo que queda de verdad sin usar: `PedidosDeCliente`, `GuardarLinea` y `EnvioAntiguo`, que son justo el código muerto que puse a propósito. La herramienta lo avisa en su descripción: *«son pistas: una rutina usada por una ruta web o un evento puede aparecer aunque sí se use»*.

## `pantallas`: el mapa de formularios

**El problema.** Un programa de escritorio es una colección de ventanas, y cada ventana tiene botones que hacen cosas. ¿Dónde está el código de cada botón?

**La herramienta.** `pantallas` lista **cada formulario con sus eventos** (`OnClick` y compañía) y la **unidad donde está el manejador**. Y avisa de los **eventos sin código**.

```
## C:\Tienda\src\FormaPedido.dfm
- btnAceptarClick → C:\Tienda\src\FormaPedido.pas:16
- btnCancelarClick → (sin manejador: el evento apunta a código que no existe)
```

Ese segundo evento es un defecto real y frecuente: alguien borró el procedimiento pero el `.dfm` sigue apuntándole. No lo ves al revisar el código, y el compilador no se queja: te enteras cuando alguien carga el formulario. Con `pantallas` lo ves de golpe en toda la aplicación.

## `incorporacion`: el documento de llegada

Cuando abres un proyecto que no conoces, lo primero es saber cuánto hay y por dónde se entra. `incorporacion` te lo da en una sola respuesta: el tamaño (archivos `.pas`, unidades, clases y rutinas), los puntos de entrada (las rutinas públicas que nadie usa fuera de su unidad, que casi siempre son la API de verdad), el orden de las capas y los pasos siguientes.

Sin lo usa como primera llamada al abrir `tienda`: en unos segundos sabe qué archivos mirar primero. Con es el mismo documento, pero en la web: `/incorporacion`, con el selector de trabajo. Es de solo lectura.

No sustituye a `contexto_inicial`. `incorporacion` te dice **dónde** está lo importante; `contexto_inicial` te cuenta **cómo se habla** en el equipo: vocabulario y decisiones. Lo normal es usar las dos.

## `contexto_inicial`: el resumen para pegar

**El problema.** Vas a empezar una conversación con un asistente de IA sobre este proyecto y no quieres explicárselo desde cero.

**La herramienta.** `contexto_inicial` genera un **resumen para pegar al principio de una conversación**: arquitectura, vocabulario más usado, decisiones recientes y qué suele cambiar junto.

```
# Contexto inicial: tienda

## Arquitectura
16 unidades en el grafo (con las externas que usa), 22 dependencias, 1 grupos en ciclo.
Consulta capas, dependencias y cambios juntos para el detalle.

## Vocabulario (lo más usado en este trabajo)
- TPedido · src\Pedidos.pas · usos: 15
- TProducto · src\Producto.pas · usos: 12
...
```

Es, en esencia, el `recorrido` hecho para una máquina: sin preguntas, con datos. Una sesión de IA que empieza con esto sabe de qué va el proyecto sin haber abierto un solo archivo.

**Cuándo sí.** Al abrir una sesión nueva con un agente. Y mejor si no depende de que alguien se acuerde: durante semanas nadie la llamó, así que en el repositorio de MiGuguel la entrega un **hook**, un pequeño programa que Claude Code ejecuta solo al empezar la sesión (capítulo 21). La herramienta es la misma; la diferencia entre no usarla nunca y usarla siempre fue quitarle el «acordarse».

## `tendencias`: ¿va a mejor o a peor?

**El problema.** Quieres saber si el proyecto **crece, se simplifica o se fragmenta**. «¿Hemos empeorado desde Navidad?»

**La herramienta.** MiGuguel guarda una **fotografía** (archivos, unidades, rutinas) al terminar cada indexación completa. `tendencias` las compara.

```
Fotografías de «tienda»: 1, de 2026-01-01 00:00 a 2026-01-01 00:00.
Cambio desde la primera: archivos 0, unidades 0, rutinas 0.
```

La demostración tiene una sola fotografía y no enseña nada; el propio MiGuguel sí. Ahí, la herramienta devuelve (muestra de las últimas fotografías, de más reciente a más antigua):

```
- 2026-11-01 02:56:51 · 478 · 379 · 6538
- 2026-10-31 05:05:56 · 413 · 372 · 6310
- 2026-10-30 18:30:16 · 405 · 368 · 6209
```

Cada línea es *fecha · archivos · unidades · rutinas*. Se ve crecer: de 405 a 478 archivos y de 6209 a 6538 rutinas en día y medio. (La cabecera de esa misma salida decía «cambio desde la primera: archivos −3800». Era un número engañoso: el alcance del trabajo había cambiado entre la primera fotografía y las últimas. **Fíjate siempre en la serie, no solo en el total.**)

## `analizar_estructuras`: cuando los datos también son código

No todos los proyectos son de código. Uno de los trabajos de este MiGuguel indexa 110 archivos CSV, TSV y XLSX, y la pregunta es otra: *¿qué tipos de archivo distintos hay, aunque sus nombres no digan nada?*

`analizar_estructuras` **agrupa los archivos de datos por la forma de sus columnas**. Lee solo la cabecera de cada uno y no cambia nada. Sobre esos 110 archivos, la respuesta es: **9 estructuras distintas**, la mayor con 42 archivos que comparten las mismas catorce columnas, la siguiente con 40... Es la forma más barata de descubrir que de 110 archivos «distintos» en realidad hay nueve plantillas, y de pillar al que tiene una columna de más.

## Resumen para llevar

| Quieres saber… | Pregunta a… |
|---|---|
| Qué clase de proyecto es | `proyecto_resumen` |
| Cuántos años tiene y quién decide | `carnet_proyecto` |
| Por dónde empezar a entenderlo | `recorrido` |
| Qué API se usa de verdad | `puntos_entrada` |
| Dónde está el código de cada botón | `pantallas` |
| Contexto para una IA, en un bloque | `contexto_inicial` |
| Si va a mejor o a peor | `tendencias` |
| Qué plantillas de datos hay | `analizar_estructuras` |

Y la regla de este capítulo: **un mapa te orienta, no te garantiza.** El siguiente capítulo baja un nivel: las **dependencias** entre unidades, que es donde un proyecto se vuelve de verdad fácil o imposible de cambiar.
