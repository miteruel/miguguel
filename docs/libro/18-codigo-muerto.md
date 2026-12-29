# 18. Código muerto y archivado

*Lo que nadie llama cuesta lo mismo que lo que todos llaman: hay que leerlo, compilarlo y esquivarlo. Cómo encontrarlo con confianza graduada y cómo quitarlo sin miedo.*

![Código muerto y archivado](imagenes/cap18.svg)

> **Sin:** Esta rutina no la usa nadie. La borro.
>
> **Con:** ¿Seguro que no la usa nadie?
>
> **Sin:** El IDE no me la marca en ningún sitio.
>
> **Con:** ¿Y por RTTI? ¿Y por nombre, desde un texto? ¿Y desde otro proyecto?
>
> **Sin:** ...Voy a dejar de borrar cosas hoy.
>
> **Con:** Mejor: vamos a *archivar*. Con red.

## Teoría exprés: el código muerto cuesta dinero

El **código muerto** es el que **ya no se ejecuta**: una rutina que nadie llama, una unidad que ningún proyecto usa, una rama de un `if` que no se cumple nunca. Parece inofensivo («no hace daño, está ahí») pero se cobra de tres maneras:

1. **Cuesta leerlo.** Cada vez que alguien busca algo, encuentra los restos de lo antiguo, y tiene que adivinar si importa.
2. **Cuesta mantenerlo.** Alguien lo arregla «por si acaso», lo adapta a un cambio de firma, o le escribe un test. Trabajo hecho sobre algo que no sirve.
3. **Engaña.** Si un bloque de código viejo *sigue pareciendo vivo*, alguien lo copiará como ejemplo.

Pero **borrar a ciegas** es peor. El problema es que, en un lenguaje como Delphi, **no ver a nadie que llame a algo no prueba que nadie lo llame**: existen formas de llamar que no dejan rastro en el texto (la reflexión RTTI, un evento enlazado desde un formulario, un nombre dentro de una cadena, otro proyecto que usa tu librería). Por eso el enfoque correcto no es «borra lo que parece muerto», sino **dos pasos**: primero **medir la confianza**, después **apartar con posibilidad de volver atrás**.

## `muertas_confianza`: lo que parece muerto, con nota

**El problema.** Quieres saber qué rutinas **no usa nadie aparentemente**, pero sabiendo **cuánto fiarte** de cada una.

**La herramienta.** `muertas_confianza` lista las **rutinas sin usos aparentes**, ordenadas de más a menos fiable, con **tres niveles de confianza**:

- **Alta:** una **rutina suelta** (no es método de una clase). Si nadie la nombra, es difícil que se llame desde fuera.
- **Media:** un **método** (un método puede llamarse a través de una variable de otro tipo, o por una interfaz).
- **Baja:** un **método de evento** o un **nombre común** (`Create`, `Execute`...), que muy posiblemente se llama desde fuera del índice.

```
5 rutinas sin usos aparentes (se muestran de la confianza más alta a la más baja):
- [alta] PedidosDeCliente · C:\Tienda\src\Datos.pas:21
- [alta] EnvioAntiguo · C:\Tienda\src\Muerto.pas:12
- [alta] GuardarLinea · C:\Tienda\src\Datos.pas:34
- [baja] TPruebasPedidos.AnadirLaMismaLineaSumaLasUnidades · C:\Tienda\tests\PruebasPedidos.pas:37
- [baja] TPruebasPedidos.UnPedidoSinLineasNoSePuedeTotalizar · C:\Tienda\tests\PruebasPedidos.pas:25
```

Léela con el criterio que dan los niveles:

- **Las tres «altas»** son verdad: están muertas y las puse a propósito.
- **Las dos «bajas»** son **falsas alarmas** de libro: son tests, y a los tests los llama el framework de pruebas, no el código. Por eso salen al final.
- **Y falta una.** `legado\Formato.pas` es una copia muerta de `src\Formato.pas`, con una rutina que se llama igual, `FormatoPrecio`. Como la herramienta compara **nombres**, los usos de la copia viva tapan a la muerta. A esa la caza `unidades_repetidas`, del capítulo anterior.

**Una historia de esta lista.** Hasta hace poco tenía ocho: daba por muertas, con confianza alta, rutinas que solo llamaba el `.dpr`, porque de los programas no se guardaban referencias, y no miraba los eventos de los formularios. Al arreglarlo desaparecieron tres falsas alarmas. Moraleja: antes de archivar, `find_usages`, también con las «altas».

La **página web** (`/muertas`) tiene al principio un párrafo que es, probablemente, el mejor resumen de la herramienta, y que merece citarse casi entero: *«Es una pista, no una prueba: no ve los usos por RTTI o por nombre en una cadena, los manejadores de eventos de formularios que no estén indexados (añade `dfm` a las extensiones), ni las rutinas llamadas desde fuera del código indexado (bibliotecas, pruebas). Los nombres que comparten varias rutinas (`Create`, `Execute`...) no se detectan.»*

![Rutinas sin usos](generado/paginas/muertas.png)

**Cuándo sí.** Para **hacer la lista** de lo que revisar. Empieza **siempre** por las de confianza alta, y cruza con `puntos_entrada` (capítulo 8): lo que aparece en las dos es la pista más fuerte.

**Cuándo no.** Si tu código **lo usan otros proyectos** que no están en el índice (una librería que publicas), «sin usos» solo significa «sin usos **aquí**».

## `archivar_archivos`: apartar con red

Cuando has decidido que algo sobra, **no lo borres: archívalo**. Es una diferencia que parece pequeña y es enorme.

**El problema.** Quieres quitar una unidad del proyecto, pero te da miedo equivocarte.

**La herramienta.** `archivar_archivos` **mueve** unidades `.pas`, proyectos `.dpr`/`.dpk` y grupos `.groupproj` **que nadie usa** a una carpeta **`_Archivados\`** dentro de la raíz del trabajo, **conservando su estructura**, y lo anota en `movimientos.txt`. **Nunca borra y nunca sobrescribe.** Y es una de las herramientas con **más salvaguardas** de todo MiGuguel:

- **Sin `confirmar=1`, solo enseña el plan.** Nada se mueve.
- **Rechaza** las unidades que **otra usa**, y las que un proyecto que se queda registra.
- Rechaza los proyectos que un `.groupproj` o `.dpk` que se queda nombra, los **compilados hace menos de 90 días** y los que dejarían unidades suyas **sin proyecto**.
- Rechaza `vendor\` y lo no indexado.
- **Se lleva consigo los archivos asociados**: un `.dfm` va con su `.pas`; con un proyecto, sus `.dproj`, `.res`, `.dsk`...

Así se ve el ciclo completo sobre la demostración. **Primer paso: la vista previa**.

```
> archivar_archivos  archivos: C:\Tienda\src\Muerto.pas

Vista previa, no se ha movido nada. Se moverían 1 archivo(s) a C:\Tienda\_Archivados:
- mover C:\Tienda\src\Muerto.pas -> C:\Tienda\_Archivados\src\Muerto.pas
Para aplicarlo, repite con confirmar=1.
```

**Segundo paso: confirmar.**

```
> archivar_archivos  archivos: C:\Tienda\src\Muerto.pas  confirmar: 1

Archivados 1 archivo(s) en C:\Tienda\_Archivados (registro: movimientos.txt). Para deshacerlo: desarchivar_archivos con las rutas originales. Reindexa el trabajo para quitarlos del índice.
- mover C:\Tienda\src\Muerto.pas -> C:\Tienda\_Archivados\src\Muerto.pas
```

La última frase importa: el índice **no se entera solo**. Tras archivar, **reindexa** para que desaparezcan de las búsquedas (el indexador ignora la carpeta `_Archivados`).

**Y el seguro de vida: deshacer.**

```
> desarchivar_archivos  ultima: true

Vista previa, no se ha movido nada. Se restaurarían 1 archivo(s):
- mover C:\Tienda\_Archivados\src\Muerto.pas -> C:\Tienda\src\Muerto.pas
Para aplicarlo, repite con confirmar=1.

> desarchivar_archivos  ultima: true  confirmar: 1

Restaurados 1 archivo(s).
- mover C:\Tienda\_Archivados\src\Muerto.pas -> C:\Tienda\src\Muerto.pas
```

`desarchivar_archivos` devuelve a su sitio las unidades archivadas, según el registro, **con las rutas originales** o con `ultima=true`, que **deshace entera la última operación** (todos sus archivos y complementos). También con vista previa y confirmación.

> **Sin:** O sea, que no hay forma de perder nada.
>
> **Con:** Hay formas. Pero hay que ponerse a ello.

**Cuándo sí.** Siempre que vayas a quitar una unidad: es el sustituto de `Delete`. Se ha llamado **20 veces** en la historia de este proyecto: es la séptima herramienta más usada de toda la lista y, con diferencia, la más pedida de las de limpieza.

## Desde la web: zombis, archivados y dependencias

Además de las herramientas MCP, hay tres páginas:

- **`/zombis`** muestra **archivos sin cambios desde hace más de 180 días** (el plazo se puede cambiar): los `.pas` que **ningún test usa** y tienen rutinas que nadie llama, y los proyectos `.dpr` y `.dpk` solo **por su antigüedad**. Marcas los que quieras apartar y pulsas *Revisar archivos marcados*: **te enseña el plan** (origen, destino y estado de cada uno) y **nada se mueve hasta que confirmes** con *Archivar*. En la demostración sale vacía, porque todo es de hoy.
- **`/archivados`** tiene el botón *Deshacer la última operación*, con vista previa y confirmación.
- **En `/dependencias`**, el botón *Archivar este archivo* solo se habilita **si ninguna otra unidad la usa**; si forma un **ciclo** con otra (capítulo 9), aparece *Archivar los N archivos del ciclo*, que las lleva **todas a la vez** y solo se habilita si nadie de fuera las usa. Es la forma de quitar un ciclo muerto sin que cada mitad bloquee a la otra.

## Cómo hacerlo con cabeza

Un procedimiento que funciona:

1. **`muertas_confianza`** y mira las de confianza **alta**.
2. Para cada candidata, **`find_usages`** (capítulo 5): confirma que nadie la nombra, ni en cadenas.
3. Si es una unidad entera, **`unit_dependencies`** (capítulo 9): quién la usa y si hay ciclos.
4. **`archivar_archivos`** sin confirmar, y **lees el plan**.
5. Confirmas, **compilas y pasas los tests**. Si algo se rompe, **`desarchivar_archivos` con `ultima=true`**.
6. **Reindexa** para que el índice deje de verlo.
7. Si todo va bien una temporada, ya puedes borrar `_Archivados\` de verdad (y para eso, git es tu red).

## Resumen para llevar

| Quieres… | Usa… |
|---|---|
| Una lista de lo que parece muerto, con nota | `muertas_confianza` (y `/muertas`) |
| Apartar una unidad sin borrarla | `archivar_archivos` (vista previa y `confirmar=1`) |
| Deshacerlo | `desarchivar_archivos` (con `ultima=true`) |
| Revisar ficheros viejos que nadie toca | `/zombis` |
| Quitar un ciclo muerto entero | `/dependencias` → *Archivar los N archivos del ciclo* |

Y la regla de oro: **no borres lo que puedes archivar.** En el capítulo siguiente, las reglas que evitan que el código vuelva a ensuciarse: **las que se comprueban solas**.
