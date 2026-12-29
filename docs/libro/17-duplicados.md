# 17. Duplicados y reutilización

*Copiar y pegar es la forma de reutilizar más antigua y la que peor envejece. Seis maneras de encontrar lo repetido, y cuándo no tocarlo.*

![Duplicados y reutilización](imagenes/cap17.svg)

> **Sin:** Esta rutina ya existe en otro proyecto. La copio.
>
> **Con:** ¿Y cuando alguien corrija un error en una?
>
> **Sin:** Lo corrijo en las dos.
>
> **Con:** ¿Y te acordarás?
>
> **Sin:** ...Hay una pregunta más cómoda en la lista.

## Teoría exprés: el duplicado tiene dos caras

Casi todo el mundo ha oído el principio **DRY** (*Don't Repeat Yourself*, «no te repitas»): cada trozo de conocimiento debería vivir en **un solo sitio**. Cuando está en dos, tarde o temprano **se desincronizan**: arreglas un error en una copia y la otra sigue rota, meses después, en otro cliente.

Pero hay una trampa en el otro lado, y la mayoría de la gente solo la descubre cuando ya se ha quemado: **no todo lo parecido es lo mismo**. Dos trozos de código que se *parecen* hoy pueden ser **dos cosas distintas que casualmente coinciden**, y unirlos en una abstracción compartida los **ata** para siempre: el día que una necesite cambiar, tendrás que romper la otra. Una regla popular lo resume: *«una abstracción equivocada es más cara que la duplicación»*.

La regla práctica, entonces, se divide en dos:

- **Dos veces: tolera.** Quizá sea casualidad.
- **Tres veces: refactoriza.** Ya es un patrón.
- **Una copia *exacta* de algo que ha de cambiar a la vez: sí, unifícala.** Si cambia siempre junta, es una sola cosa.

Las herramientas de este capítulo **encuentran** lo repetido. **Decidir** qué hacer con ello sigue siendo cosa tuya.

## `unidades_repetidas`: la misma unidad en dos sitios

**El problema.** Dos archivos se llaman igual, en carpetas distintas, y no sabes si son la misma unidad (copiada) o dos distintas que se pisan.

**La herramienta.** `unidades_repetidas` lista las **unidades con el mismo nombre en dos o más rutas del mismo trabajo**: copias sueltas, o unidades que se pisan al compilar.

```
Unidades con el mismo nombre en rutas distintas del mismo trabajo:
- Formato · trabajo tienda · 2 rutas:
  · C:\Tienda\legado\Formato.pas
  · C:\Tienda\src\Formato.pas
```

`Formato` vive en `src\` y en `legado\`. Para **Delphi**, eso es un riesgo concreto: si las dos carpetas están en la ruta de búsqueda del compilador, **gana la primera que encuentre**, y puedes estar compilando la copia vieja sin saberlo. La herramienta lo avisa con una cautela: *«es una pista: a veces la copia es intencionada»*. (Aquí no lo es: las dos son iguales, y una sobra. Del código muerto hablamos en el capítulo 18.)

**Cuándo sí.** Al heredar un proyecto, y **siempre antes de archivar** una carpeta «legado» o «antiguo».

## `constantes_repetidas`: la mentira escrita cuatro veces

**El problema.** El mismo texto o el mismo número escritos en varios sitios. Si cambia (el mensaje, el IVA, un límite), hay que acordarse de **todos**.

**La herramienta.** `constantes_repetidas` lista **números y textos que se repiten en varias unidades**, candidatos a convertirse en una **constante con nombre**. Lee los archivos del disco.

```
Valores repetidos en varias unidades: candidatos a constante con nombre:
- 'Cantidad no válida' · 4 apariciones en 3 unidades
- 10 · 3 apariciones en 2 unidades
```

`'Cantidad no válida'` aparece **cuatro veces en tres unidades**: en `Descuentos` (dos veces), en `Pedidos` y en `FormaPedido`. Si mañana alguien quiere traducir el mensaje o cambiar su texto, **hay cuatro sitios**. Con una constante (`MensajeCantidadNoValida`), hay uno.

**El caso real** que la mejor ilustra. El texto `'text/html; charset=utf-8'` estaba escrito **122 veces en unos 49 archivos** de la web de MiGuguel. Se sustituyó por una constante, `TipoHtml`, con un **reemplazo mecánico** y una disciplina que merece nombre propio: **compilar y pasar los tests después de cada cambio mecánico**. Un cambio de 122 sitios no se revisa a ojo: se **delega en el compilador y en la suite**. (Y se dejó fuera, a propósito, un archivo con cambios sin confirmar de otra persona: un reemplazo mecánico nunca debe tocar lo que no es tuyo.)

**Cuándo no.** El `10` del ejemplo aparece en `Descuentos` como umbral de unidades y como porcentaje de descuento, y en `Pedidos` dentro de un bloque comentado: tres sitios, **tres significados**. Convertirlos en la misma constante sería **la abstracción equivocada**: coinciden por casualidad. Mira el contexto antes de unificar.

## `copias_entre_proyectos`: la librería que copiaste

**El problema.** Tienes dos proyectos que **comparten código copiado** (una librería propia que un día copiaste y luego dejó de estar en sincronía). Quieres saber cuántas rutinas son idénticas.

**La herramienta.** `copias_entre_proyectos` lista **pares de archivos de dos trabajos visibles distintos con rutinas idénticas en nombre, firma y longitud**, **de más a menos rutinas iguales**, con las primeras como muestra. (Con `limit` eliges cuántos pares.)

La salida tiene la forma *«N rutinas iguales · archivo A ↔ archivo B (nombres de las primeras...)»*. Un ejemplo real, sobre dos copias del mismo gran proyecto en este MiGuguel: el primer par tiene **275 rutinas idénticas**, el siguiente **183**, el siguiente **155**. (No reproduzco los nombres de los archivos: son de proyectos de cliente.)

**Una historia de esta herramienta.** La primera versión devolvía una lista plana de **40 rutinas ordenadas por nombre**: `Add`, `Abrir`, `AcceptValue`... Cuando una copia entera de un proyecto está en otro sitio, **cada rutina sale repetida**, y una lista plana ordenada alfabéticamente solo te enseña la «A». Se rehízo para **agrupar por pareja de archivos**: ahora lo primero que ves es «estos dos archivos son casi idénticos», que es justo lo que querías saber. La lección: *una lista no es una respuesta; una lista ordenada por lo importante, sí.*

**Un aviso de rendimiento.** Compara los símbolos de todo el índice, y en una base grande tarda decenas de segundos. Usa la conexión de lectura (para no frenar al resto), pero conviene saberlo.

## `reutilizable`: carpetas candidatas a una librería

**El problema.** No son rutinas sueltas lo que se repite: son **carpetas enteras** parecidas entre proyectos, candidatas a convertirse en una **librería común**.

**La herramienta.** `reutilizable` busca **carpetas parecidas entre proyectos distintos**. Compara los **vectores** (la búsqueda por significado del capítulo 6), así que necesita embeddings. Y trae una advertencia en su descripción que hay que leer: *«con índices grandes tarda minutos y puede pasar del límite de tiempo»*.

Por eso no se ejecuta en este libro sobre la demostración (solo tiene un proyecto): **lo que compara es entre trabajos**. Su versión de página web es `/gemelas`.

## `/duplicados` y `/gemelas`: las dos páginas

Dos páginas web hacen, con más control, lo que las herramientas anteriores hacen por MCP:

- **`/duplicados`** busca **rutinas repetidas o casi iguales**. Las **copias exactas** se detectan **por su texto** (no necesitan la búsqueda semántica); las **muy parecidas**, **por sus vectores** (95 % de similitud por defecto; necesitan embeddings). Eliges el ámbito, la similitud mínima y el tamaño mínimo (las rutinas cortas, como los *getters*, quedan fuera). Se comparan como mucho **3000 rutinas**: si hay más, avisa para que acotes.
- **`/gemelas`** busca **parejas de carpetas con archivos del mismo nombre que son iguales o muy parecidos**, con el porcentaje de coincidencia de cada pareja. Se puede filtrar por tamaño (`tam:>1k tam:<100k`).

Para las dos, la regla es la misma: son **candidatos a revisar**, no a borrar.

## Qué hacer cuando lo has encontrado

Un orden práctico, de más a menos barato:

1. **Misma unidad en dos carpetas** (`unidades_repetidas`): quita la copia que sobra (y archívala, capítulo 18, no la borres).
2. **El mismo texto o número repetido** (`constantes_repetidas`): si tienen **el mismo significado**, una constante.
3. **Rutinas idénticas entre proyectos** (`copias_entre_proyectos`): si cambian siempre juntas, una **librería compartida**. Si no, déjalas.
4. **Carpetas parecidas** (`reutilizable`, `/gemelas`): lo más caro de arreglar, y a menudo lo más valioso. Hazlo con calma.

## Resumen para llevar

| Quieres saber… | Pregunta a… |
|---|---|
| Qué unidad existe en dos sitios del mismo proyecto | `unidades_repetidas` |
| Qué números o textos se repiten y merecen constante | `constantes_repetidas` |
| Qué código has copiado entre dos proyectos | `copias_entre_proyectos` |
| Qué carpetas podrían ser una librería común | `reutilizable`, `/gemelas` |
| Rutinas repetidas o casi iguales | `/duplicados` |

Y la frase para el monitor: **lo duplicado es un candidato, no una condena.** En el capítulo siguiente, lo contrario de lo repetido: **lo que sobra del todo.**
