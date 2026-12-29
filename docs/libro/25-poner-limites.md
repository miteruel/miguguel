# 25. Poner límites: el freno, la auditoría y la privacidad

*Un registro te cuenta el destrozo con todo detalle. Un freno lo evita. Cuándo hace falta cada uno, y por qué ninguno de los dos es una caja fuerte.*

![Poner límites: el freno, la auditoría y la privacidad](imagenes/cap25.svg)

> **Sin:** El agente ha hecho `git reset --hard`.
>
> **Con:** ¿Y qué tenías sin confirmar?
>
> **Sin:** La tarde.
>
> **Con:** ¿Está en la bitácora?
>
> **Sin:** Perfectamente anotado. Con la hora exacta.

## Teoría exprés: antes y después

Hay dos clases de control, y se confunden mucho:

- **Después:** saber qué pasó. Sirve para casi todo, porque casi todo se puede deshacer.
- **Antes:** impedir que pase. Hace falta para lo poco que **no** se puede deshacer.

Frenar cuesta: cada parada te interrumpe, y si paras por todo acabarás diciendo que sí sin leer (la fatiga de alarmas del capítulo 23). Por eso la lista de lo que se frena debe ser **corta**. La pregunta para entrar en ella no es «¿es peligroso?», sino **«si sale mal, ¿se puede volver atrás?»**.

Tres cosas de cada día la contestan mal: **publicar** (lo que se ha visto, visto está), **tirar cambios sin guardar** y **borrar archivos que git no conoce**.

## El freno

**El problema.** Tienes escrito en las instrucciones «no hagas push sin preguntar». Y ya sabes, desde el capítulo 21, lo que vale un «siempre» escrito en unas instrucciones.

**La herramienta.** `hook-freno.ps1` es un hook que salta **antes** de cada comando. Si es uno de la lista, no lo deja pasar y le dice al agente por qué. Impide:

- `git push`,
- `git reset --hard`,
- `git clean` (salvo en modo de prueba, que solo enseña),
- y parar el servidor de MiGuguel, que es donde están tus datos.

Esto es lo que recibe el agente cuando lo intenta. Es la salida real:

```
Frenado por tools\hook-freno.ps1: git push publica los commits. Eso lo decide la persona: dile que hace falta y por que, y que lo lance desde su terminal si quiere. No busques otra forma de hacerlo.
```

Lee las dos últimas frases. La primera le dice **qué hacer en su lugar**: contártelo. La segunda está porque un agente es, ante todo, alguien que resuelve problemas, y un comando que no funciona le parece un problema. Sin ella, lo natural sería probar otro camino. Un «no» sin explicación invita a rodearlo; un «no, y esto es lo que toca» se respeta mucho mejor.

**Cómo se pone.** En Codex, al instalar los hooks:

```
tools\instalar-hooks-codex.ps1 -Carpeta <tu proyecto> -Freno
```

En el repositorio de MiGuguel, Claude Code ya lo trae. El instalador de Claude Code para **otros** proyectos todavía no lo ofrece.

> **Sin:** ¿Y si de verdad quiero hacer push?
>
> **Con:** Lo haces. En tu terminal, con tus manos. El freno no es para ti.

## Lo que el freno no ve

Aquí toca ser muy claro, porque un freno en el que confías de más es peor que ninguno.

- **No mira dentro de los scripts.** Si el agente ejecuta `publicar.cmd` y ahí dentro hay un `git push`, pasa.
- **No resuelve alias ni variables.** Un comando construido a trozos se le escapa.
- **Solo conoce su lista.** Un `DELETE` sin `WHERE` en tu base de datos le parece un comando como otro cualquiera.
- **En Codex se ha probado con eventos de ejemplo**, no con un accidente de verdad.

Es una ayuda contra **descuidos**, no una defensa contra alguien que quiera saltárselo. Lo que de verdad no debe pasar se protege donde ocurre: permisos en el servidor de git, copias de seguridad, una cuenta de base de datos que no pueda borrar.

## Los otros límites que ya tenías

El freno es el más vistoso, pero no el único. Por todo MiGuguel hay límites con la misma idea:

| Límite | Qué impide | Dónde |
|---|---|---|
| **Vista previa y `confirmar=1`** | Que una herramienta escriba sin enseñar antes qué va a hacer | Capítulos 18 y 19 |
| **`ComprobacionTrabajos`** | Que se ejecuten pruebas o scripts en proyectos que no has autorizado | Capítulo 13 |
| **`SoloLectura`** | Todo lo que escribe, de golpe | Apéndice C |
| **`/mcp?herramientas=lectura`** | Que un agente concreto llame a una herramienta que escriba o ejecute | Capítulo 21 |
| **La aprobación en `/tareas`** | Que otra máquina ejecute algo en la tuya sin tu visto bueno | Capítulo 27 |
| **Lo que no va por MCP** | Que un agente lea tus encargos o se instale sus propios hooks | Este capítulo |

## `auditoria_mcp` y `auditar_sesion`: quién llamó a qué

La puerta también tiene su registro. Cada llamada al servidor MCP deja una línea: qué herramienta, con qué riesgo, cómo acabó y quién la hizo. **Está siempre encendido, y ninguna herramienta puede borrarlo ni apagarlo.** Se consulta con `auditoria_mcp`.

`auditar_sesion` lo resume por ti: qué hizo un agente en las últimas horas y, sobre todo, **qué cambió sin haber consultado antes** o sin comprobar después. Solo ve lo que pasó por la puerta; lo que hizo por su cuenta está en la bitácora.

## La red de debajo: la copia diaria

El freno evita el accidente. La copia sirve para cuando ocurre igual, y no siempre es culpa de un agente: los discos también se cansan.

**El problema.** Si pierdes el índice de MiGuguel no pierdes nada: se rehace reindexando. Pero en la misma base están tus encargos, la bitácora, las decisiones, las notas, las recetas y las reglas. **Eso no se rehace.** Nadie puede volver a generar por qué se tomó una decisión en marzo.

**La herramienta.** Escribe una carpeta en `CopiaDiariaCarpeta` y reinicia. La primera vez que MiGuguel esté en marcha cada día guarda ahí un zip pequeño con lo que no se puede rehacer. No te hace esperar, **vuelve a leer el zip para comprobarlo** antes de borrar los antiguos, y conserva las de los últimos 14 días y una de cada mes. Si falla o lleva días sin hacerse, sale en `/atencion`.

Para recuperarla, `/copias` enseña qué trae y cuánto hay ahora, y la restaura **en una base nueva**, sin tocar la que usas. Prueba a hacerlo un día en que no haga falta: una copia que nunca se ha recuperado es una esperanza, no una copia.

**Cuándo ojo.**

- **No va cifrada**, y lleva tus conversaciones con los agentes. Nada de carpetas compartidas ni de la nube.
- **Que sea otro disco de verdad.** Dos letras de unidad pueden ser el mismo disco; si pasa, `/copias` te lo dice.
- **No lleva todo:** ni el índice, ni el `MiGuguel.ini`, ni tu código. Para el código está git, y para git está subirlo.

> **Sin:** Tengo copia. En la carpeta de al lado.
>
> **Con:** ¿Del mismo disco?
>
> **Sin:** Así va más rápida.

## Privacidad: el registro también es un riesgo

Has montado un sistema que apunta conversaciones enteras. Conviene pensarlo dos veces:

- **Todo está en tu disco**, en la base de MiGuguel, y la web solo escucha en tu equipo. Pero quien pueda leer ese archivo puede leer tus encargos.
- **Los secretos con forma conocida se quitan** antes de guardar. Los que no la tienen, no.
- **Ninguna herramienta MCP entrega tus encargos a un agente.** Es a propósito: ahí dentro hay textos de otras sesiones, y un texto que un agente lee puede acabar pareciéndole una orden. La bitácora sí se puede consultar por MCP, y por eso guarda acciones y no conversaciones.
- **Si trabajas con más gente**, diles que está encendido. Un registro que se descubre después nunca parece un registro: parece vigilancia.

Lo que quieras olvidar: cada encargo tiene su botón de borrar, y todo caduca solo (`EncargosDias`, `EncargosFotosDias`, `BitacoraDias`). La excepción son las copias que archivaste a propósito en GuGu.

## Resumen para llevar

| Quieres… | Usa… |
|---|---|
| Que no se publique ni se tire nada sin ti | El freno (`-Freno`) |
| Que nada escriba durante un rato | `SoloLectura` |
| Saber qué herramientas llamó un agente | `auditoria_mcp`, `auditar_sesion` |
| Que lo guardado no se eternice | `EncargosDias`, `BitacoraDias` |
| No perder lo que no se puede rehacer | `CopiaDiariaCarpeta` y `/copias` |
| Seguridad de verdad ante lo irreversible | Permisos y copias, fuera de MiGuguel |

Con esto **cierra la parte 6**. Tienes un agente conectado, un testigo que apunta, unas páginas que leen por ti, el rastro de cada línea y un freno para lo que no tiene vuelta atrás. En la **parte 7** el escenario se complica: hay **más de uno**. Varias sesiones a la vez, varios ordenadores y un modelo trabajando por lotes.
