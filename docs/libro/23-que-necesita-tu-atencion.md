# 23. Qué necesita tu atención: portada, «Mi día» y fallos repetidos

*Dos minutos por la mañana y dos por la tarde. Las páginas que leen el registro por ti y solo te enseñan lo que te toca.*

![Qué necesita tu atención: portada, «Mi día» y fallos repetidos](imagenes/cap23.svg)

> **Sin:** Tengo un registro completísimo de todo lo que hacen los agentes.
>
> **Con:** ¿Y qué dice?
>
> **Sin:** No lo sé. Es larguísimo.

## Teoría exprés: una alarma que siempre suena

En los hospitales tienen un nombre para esto: **fatiga de alarmas**. Si un monitor pita todo el día, el personal deja de oírlo, y el día que pita de verdad nadie levanta la cabeza. No es descuido: es que un aviso permanente no lleva información.

De ahí sale la regla con la que está hecha esta página: **aquí solo entra lo que pide algo de ti hoy.** Lo que es así siempre va como nota al pie. Y cuando no hay nada, lo dice en una línea y te deja en paz.

## `/atencion`: la portada del día

**El problema.** Tienes tres proyectos, ayer trabajaron dos agentes, y no sabes por dónde empezar.

**La página.** `/atencion` mira **todos** tus repositorios a la vez. El enlace está en el menú, con el número de encargos por revisar.

![La portada de atención](generado/paginas/agentes-atencion.png)

| Sale | Cuándo |
|---|---|
| **Encargos por revisar** | Terminaron en los últimos 14 días y cambiaron archivos, acabaron con algo fallando o te preguntan algo que no has contestado. Van por días, el más reciente primero |
| **Lo que cumple tus reglas** | Archivos cambiados en los últimos 14 días que cumplen una de `/mis-reglas` (capítulo 19) |
| **Código cambiado después de las últimas pruebas** | El archivo es más nuevo que las últimas pruebas que se vieron pasar |
| **Cambios sin commit** | Con la fecha del más antiguo y los encargos que los tocaron |
| **Commits que solo están en este disco** | Hay remoto, pero algo no se ha subido |

El del código cambiado después de las pruebas merece una parada. *«Las pruebas pasan»* es una frase con fecha de caducidad: vale hasta que alguien toca el código. Es muy fácil probar, retocar «una cosita» y cerrar con el verde de antes. La página compara fechas y te lo dice.

**Revisado** quita un encargo de la lista. Si el agente sigue trabajando en él después, **vuelve a salir**: lo que diste por bueno ya no es lo que hay.

¿Y si trabajaste con un agente esta mañana y su encargo no sale? Debajo de la lista hay una línea que lo explica: cuántos encargos hubo hoy y por qué no están los demás. Lo normal es que ya los revisaras, que sigan en marcha o que solo contestaran sin cambiar nada.

También avisa aquí la **copia diaria** de tus datos, si falla o lleva días sin hacerse (capítulo 25).

## ¿Me lo creo?

Es lo primero que sale en un encargo terminado: una frase y sus motivos.

- **Lo que se puede comprobar cuadra.** Las pruebas pasaron después de la última edición que se vio.
- **Queda algo sin comprobar.** No se vieron pruebas, o se lanzaron en segundo plano. También sale si creó pruebas y se ejecutaron las mismas que antes, o si tocó algo que no esperabas: archivos borrados, otros trabajos o los ajustes de los agentes.
- **Míralo antes de darlo por bueno.** Las últimas pruebas fallaron, o cambió código después.

La nota **no dice que el código esté bien**. Dice si hay con qué creerlo.

## Lo que dijo y lo que se vio

Dentro de cada encargo hay un apartado con ese nombre. Si en su respuesta el agente afirma que las pruebas pasan, que compila o que hizo el commit, se compara con lo que vieron los hooks. Aunque no lo haya declarado por MCP: basta con que lo **diga**.

| Sale | Qué quiere decir |
|---|---|
| Se vio acabar bien | Coincide |
| Se vio acabar bien, pero después cambió código | Lo que se probó no es lo que hay |
| Lo último que se vio de esto falló | Mira la acción antes de darlo por bueno |
| No se vio | Pudo hacerlo donde los hooks no miran |
| Se vio lanzar, pero no cómo acabó | Fue en segundo plano |
| No se puede comprobar | De esa sesión no llega nada |

En la captura de arriba, el agente dijo «las pruebas pasan» y no se vio ninguna. **La página no dice que mienta**, porque no lo sabe. Está hecha para preferir **callar a acusar en falso**: solo reconoce afirmaciones claras, y una condición («si las pruebas pasan…»), una pregunta o una negación no cuentan. El precio es que alguna se le escapa.

> **Con:** Un aviso falso sobre código te hace perder un minuto.
>
> **Sin:** ¿Y uno falso sobre el agente?
>
> **Con:** Te hace dejar de mirar la página.

## `/mi-dia`: qué se hizo hoy

**El problema.** Alguien te pregunta qué has hecho esta semana. Sabes que ha sido mucho. No sabes qué.

**La página.** `/mi-dia` reúne los encargos de un día o de una semana, por proyecto: qué pediste, qué commits salieron y **qué quedó a medias**.

![Mi día](generado/paginas/agentes-dia.png)

No lo redacta ningún modelo: son tus palabras y lo que se vio. Se descarga en Markdown, entero o en la versión **«solo lo hecho»**, sin fallos ni cabos sueltos. Un consejo: léelo antes de mandárselo a nadie. Lleva tus peticiones **tal como las escribiste**, también las de última hora.

Si tienes recetas (capítulo 20), la página de hoy lleva además **Tus informes**: eliges la de cada proyecto, la lanzas con un clic y ves qué ha cambiado desde la última vez.

Lo que haces tú a mano no sale. Es el diario de los agentes, no el tuyo.

## `/fallos-repetidos`: lo que siempre falla

**El problema.** Ese error te suena. Lo arreglasteis hace dos semanas, en otra sesión. ¿Cómo?

**La página.** Junta los errores que los agentes han visto **más de una vez**, sin contar rutas ni números de línea, y al lado enseña **qué vino después**: lo que se hizo entre el fallo y la siguiente vez que salió bien.

![Lo que siempre falla](generado/paginas/agentes-fallos.png)

La nota al pie es importante: *«lo que se hizo antes de que saliera bien no tiene por qué ser lo que lo arregló»*. Es una coincidencia en el tiempo, no una causa. Pero suele ser la primera pista que querrías.

Si un error está el primero de esa lista en cinco sesiones distintas, lo que falla no es el agente: **falta algo en el proyecto**. Una comprobación, una línea en las instrucciones, un script que lo haga bien a la primera.

## `/archivos-conflictivos`: dónde se tropieza

Lista el código que han cambiado tres encargos o más y el que **volvió a fallar** después de haber quedado bien. Tampoco acusa: una lista de rutas que hay que tocar con cada novedad sale arriba sin tener nada malo. Crúzala con `codigo_dificil` (capítulo 16): lo que es difícil **y** se toca sin parar es lo primero que merece una limpieza.

## Una rutina que cabe en el día

| Momento | Qué haces |
|---|---|
| Al empezar | `/atencion`: qué falló, qué espera tu respuesta, qué está sin probar |
| Al terminar el agente | Abre su encargo, mira qué cambió y pulsa **Revisado** |
| Si algo no cuadra | Baja a `/bitacora` |
| Al acabar | `/mi-dia` |
| De vez en cuando | `/fallos-repetidos` y `/archivos-conflictivos` |

## Dónde falla

- **Sin `EncargosTrabajos`** solo sale lo que se ve en git. Lo demás de este capítulo queda vacío.
- **«Sin subir» se calcula con lo último que tu git sabe del remoto.** MiGuguel no se conecta a él.
- **Las pruebas cuentan aunque fueran solo una parte.** Que pasaran tres no quiere decir que pasen todas.
- **Todo son coincidencias, no causas.** Las páginas lo dicen, y conviene creerlas.

## Resumen para llevar

| Quieres saber… | Mira… |
|---|---|
| Qué te toca hoy | `/atencion` |
| Si es verdad que las pruebas pasan | El encargo, «Lo que dijo y lo que se vio» |
| Qué se hizo en el día o la semana | `/mi-dia` |
| Qué ha cambiado en el proyecto desde el último informe | «Tus informes», en `/mi-dia` |
| Si ese error ya salió, y qué vino después | `/fallos-repetidos` |
| Qué archivos dan guerra una y otra vez | `/archivos-conflictivos` |

Hasta aquí, lo reciente. En el siguiente capítulo, la pregunta de dentro de seis meses: **¿y esto por qué está así?**
