# 33. Medir: qué se usa, qué sobra y qué instalar

*Ciento setenta y una herramientas son muchas. Cómo saber cuáles te hacen falta, cuáles nadie toca y por qué a tu agente le conviene una carta corta.*

![Medir: qué se usa, qué sobra y qué instalar](imagenes/cap33.svg)

> **Sin:** Tengo ciento setenta herramientas y uso tres.
>
> **Con:** ¿Cuáles?
>
> **Sin:** Las que me sé.
>
> **Con:** Eso no es un problema de herramientas. Es un problema de catálogo.

## Teoría exprés: lo que no se mide, se opina

Un producto con muchas funciones tiene un problema que sus autores no ven: **no saben cuáles se usan.** Opinan. Y se equivocan en las dos direcciones: promocionan lo que nadie toca y esconden lo que todo el mundo usa. Medir cuesta poco y desmonta las opiniones en una tarde. Es el argumento de la línea base (capítulo 20), aplicado a las propias herramientas.

## `uso_herramientas`: el contador

**El problema.** ¿Qué herramientas se usan de verdad, y cuáles no se han llamado nunca?

**La herramienta.** `uso_herramientas` las lista **de más a menos usadas**, con la fecha de la última llamada, y al final las que **no se han usado desde que se mide**. Esto decía en la instalación donde se escribe este libro el 27 de diciembre de 2026:

- **`unit_dependencies`: 498 llamadas**, `leer_archivo` 405, `estado_indice` 155 y `search_code` 94. Entre las cuatro, **casi seis de cada diez** de las 1956 llamadas.
- Después, una **cola larga**: más de cincuenta herramientas con una, dos o tres llamadas en dos meses.
- Y **46 que nadie ha llamado nunca**.

Tres lecturas, porque ninguna es obvia:

1. **El uso refleja el trabajo, no el valor.** Una herramienta con una sola llamada puede ser justo la que necesitabas ese día. El contador no lo sabe.
2. **«Sin usar» no quiere decir «sobra».** Unas necesitan dos ordenadores (`recibir_repo`), otras varias sesiones (`reclamar`) y otras se usan una vez al año (`bom_corregir`). Pero algunas son, sencillamente, ideas que parecían buenas.
3. **Mira la fecha, no solo la cuenta.** Las 498 de `unit_dependencies` son casi todas de octubre. Un total enorme puede ser un hábito que ya se perdió.

Y una moraleja que salió al probar dieciséis de las olvidadas: ocho tenían un defecto claro. **Una herramienta que nadie usa es una herramienta que nadie ha visto fallar.**

### Lo que se hizo con el dato: quitar

Llegó a haber **204 herramientas**. Se fueron retirando las que repetían a otra, las que necesitaban condiciones que nadie tenía y las que no habían encontrado su momento. Quedan 171, y la lista sigue abierta.

Cuesta, porque cada una fue una buena idea de alguien. Pero cada herramienta de más se mantiene, se prueba, se documenta y **estorba a la que buscabas**. Si en tu proyecto hay un menú que nadie abre, mídelo y ten la misma conversación.

## La carta corta: 23 en lugar de 171

> **Sin:** He conectado la IA a MiGuguel y le enseño todas las herramientas. Para que elija.
>
> **Con:** Dale a alguien una carta de ciento setenta platos y pedirá lo de siempre.

**Anunciar una herramienta cuesta, aunque nadie la llame.** Cada una viaja con su descripción y sus parámetros, y ocupa sitio en el contexto del agente **antes de tu primera pregunta**: las 171 son unos **184 000 caracteres**; las 23 esenciales, unos **34 000**.

Por eso, de fábrica, MiGuguel solo anuncia **las esenciales** (`McpHerramientas=esenciales`): las de buscar y leer, las de antes y después de un cambio, el buzón, la bitácora y las que abren la puerta al resto. Las demás siguen ahí, a tres pasos:

1. **`catalogo`** dice cuáles sirven para lo que vas a hacer.
2. **`ayuda_herramienta`** da las instrucciones de una: para qué sirve, su riesgo, sus parámetros y un ejemplo.
3. **`usar`** la ejecuta.

**`usar` no es una puerta de atrás.** Todo ocurre a nombre de la herramienta de verdad: si su grupo está apagado, se rechaza; si pide `confirmar`, lo pide igual; y en la auditoría queda su nombre, no `usar`.

Si prefieres verlas todas, `McpHerramientas=todas`, o `?herramientas=todas` en la dirección de un solo cliente.

### ¿Y sirve de algo? La respuesta incómoda

Se midió. Diez tareas sobre código real, cada una dos veces, con tres formas de trabajar: sin MiGuguel, con todas las herramientas (entonces 169) y con las esenciales. Esto salió, el 23 de noviembre de 2026:

| Modo | Aciertos | Tokens de entrada (media) |
|---|---|---|
| Sin MiGuguel | 20 de 20 | 58 209 |
| Con todas | 20 de 20 | 69 612 (un 20 % más) |
| Con las esenciales | 20 de 20 | 59 675 (un 2,5 % más) |

Dos conclusiones. La primera es la que se buscaba: **la carta corta sale mucho más barata**. La segunda no la buscaba nadie: en las cuarenta sesiones que tenían MiGuguel delante, el agente **no lo llamó ni una sola vez**. Las tareas eran fáciles y las resolvió con `grep`.

¿Significa que no sirve? Significa que **para preguntas fáciles en un proyecto ordenado, a un agente bueno no le hace falta**. Donde se espera que ayude (formularios binarios, nombres repetidos, proyectos enormes) todavía no está medido así, y hasta que lo esté, este libro no te lo va a prometer. Lo que no depende de que el agente quiera usarlo es la parte 6: el registro para ti.

## `catalogo` y `perfil_de_trabajo`: ¿cuál uso para esto?

**`catalogo`** funciona al revés que una lista: le **describes lo que vas a hacer** («voy a borrar una unidad que creo que no se usa») y te devuelve las herramientas que sirven. Es una coincidencia de palabras, no de significado; si le hablas con palabras que no están en las descripciones, no te encuentra nada. En un banco de 30 tareas escritas como las diría una persona acertaba a la primera en 26, aunque ese banco lo escribió quien ajustaba la herramienta.

**`perfil_de_trabajo`** contesta a otra pregunta: no *cuál*, sino **en qué orden**. Le dices en qué andas y te da la receta. Hay seis: `ajeno` (un proyecto nuevo o de terceros), `legado` (limpiar código heredado), `depurar`, `revisar` (cerrar un cambio antes del commit), `auditar` y `equipo`. Este es el comienzo de `depurar`, en una copia de pruebas:

```
Perfil «depurar»: Perseguir un error
Cuándo: Algo falla (un error del compilador, una excepción, una prueba en rojo) y quieres llegar a la causa.
Pasos, en orden (salta los que no apliquen):
1. explicar_error: de la línea de error o la traza saca la rutina donde ocurre y si hay casos parecidos. [esencial]
2. errores_recientes: los últimos errores que ha registrado MiGuguel: indexado, modelo y web.
3. leer_rutina: lee la rutina señalada. [esencial]
4. find_usages: desde dónde se llama. [esencial]
```

Un perfil es **una opinión sobre el orden**, no una medida. Si tu forma de depurar es otra, salta pasos.

Y si prefieres papel, tienes `docs\GUIA_PERFILES.md` y el apéndice A.

## Quedarse solo con lo que quieres: `Modulos`

La carta corta **esconde**; la clave `Modulos` **quita**. Decide qué grupos están activos: `todos` (por defecto), `basico`, o una lista como `revision,calidad`.

- `modulos_activos` te dice cuáles tienes. Es lo primero que se mira cuando una herramienta «no aparece».
- Un grupo solo se usa **si el programa se compiló con él**. Uno desconocido o no compilado **impide arrancar**, y es a propósito: mejor un error claro que una herramienta que falta en silencio.
- Las páginas de un grupo inactivo no se muestran.

## Medir el rendimiento

Para la otra pregunta, «¿por qué va lento?», de menos a más profundo:

1. **`estado_indice`** y **`diagnostico`**: ¿está indexando, hay errores, está sano?
2. **`por_que_lento`**: qué coincidió con una petición lenta.
3. **`perfil`** (y `/perfil` en la web): los tiempos de cada operación.
4. **`bloqueos`** (capítulo 26): quién retiene el cerrojo de la base, y cuánto.

Dos recordatorios que ahorran un buen rato:

- **«Tiempo agotado» no significa roto.** El cálculo sigue en segundo plano, y su resultado se recoge con `resultado_pendiente`. Si lanzas varias pesadas a la vez, se estorban.
- **Bajo el depurador del IDE el servidor va unos 100 ms más lento por petición.** Sin depurar, la misma tarda unos 2 ms.

¿Y con un proyecto enorme? En uno inventado de **20 000 unidades**, indexar costó 13 minutos; después, una búsqueda tardaba 0,35 s, los usos de un nombre 0,14 s y los informes pesados entre 7 y 8 s.

## Resumen para llevar

| Quieres… | Usa… |
|---|---|
| Saber qué herramientas se usan y cuáles no | `uso_herramientas` |
| Encontrar la herramienta para lo que vas a hacer | `catalogo` |
| La receta, en orden | `perfil_de_trabajo` |
| Llegar a una que tu agente no ve | `ayuda_herramienta` y `usar` |
| Cargar solo algunos grupos | `Modulos`, y `modulos_activos` para comprobarlo |
| Entender por qué algo va lento | `por_que_lento`, `perfil`, `bloqueos`, `diagnostico` |

Aquí termina el cuerpo técnico del libro. Queda un **último capítulo**, corto y distinto, sobre quién dirige todo esto; y los **apéndices**, con la chuleta de «qué uso cuando…» y, porque un libro honesto lo necesita, la lista de **lo que MiGuguel todavía no hace bien**.
