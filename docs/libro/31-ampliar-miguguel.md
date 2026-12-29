# 31. Ampliar MiGuguel: herramientas, rutas, claves y tablas

*Cinco recetas para añadir algo sin romper nada, y la idea de fondo: cuando olvidar un paso no da error, el paso se convierte en una comprobación.*

![Ampliar MiGuguel: herramientas, rutas, claves y tablas](imagenes/cap31.svg)

> **Sin:** Añadí una página nueva. Compila, pero da 404.
>
> **Con:** ¿La cableaste en los tres sitios?
>
> **Sin:** ¿Qué tres sitios?
>
> **Con:** Ahora te cuento. Y luego te cuento por qué ya no vuelve a pasar.

## Teoría exprés: los fallos silenciosos

Los errores buenos son los que **gritan**: no compila, falla una prueba, se cae el servidor. Los malos son los **silenciosos**: la ruta nueva existe y nadie la llama; la herramienta está escrita y el cliente no la ve; la clave está en el `.ini` y nadie la lee. Compila, corre, y no pasa nada, que es lo peor que puede pasar.

MiGuguel tiene varios sitios donde una pieza necesita estar **registrada en más de un lugar**. La solución que usa es siempre la misma, y es la lección del capítulo: **para cada paso que se puede olvidar sin que nada falle, hay una comprobación que sí falla.** Y para no depender de la memoria, cada receta está escrita como una *skill* en `.claude\skills\`, que una IA (o tú) puede seguir paso a paso.

## Receta 1: una herramienta MCP

La más frecuente. Skill: `anadir-herramienta-mcp`.

1. **Esqueleto.** `tools\nueva-herramienta-mcp.ps1 -Nombre mi_herramienta -Descripcion "..."` genera el manejador, el registro y el despacho. El nombre, en minúsculas con guion bajo. La descripción, de **al menos 30 caracteres**: debe decirle al cliente **cuándo** usarla, no solo qué hace. (Es la razón por la que las descripciones de este libro son tan parecidas: es de donde sale la frase «cuándo sí».)
2. **Ficha.** El script añade una `Ficha(...)` en `MiGuguel.Nucleo.Herramientas.pas`, con el grupo y unos rasgos: `rhEscribe` si cambia algo (y entonces la bloquea el modo de solo lectura), `rhDestructiva` si borra datos del usuario, `rhNoIdempotente` si repetirla añade algo otra vez, `rhRed` si llama a Ollama o a otra máquina.
3. **Esquema.** Cada argumento en `properties`, los obligatorios en `required`.
4. **Lógica.** Con cinco reglas que ya conoces: nunca aceptes rutas de archivo del cliente; respeta `SemanticaActiva=0`; no hagas red con el cerrojo tomado; **limita el tamaño de la respuesta** («el cliente paga cada token»); y no añadas otro límite de tiempo, porque el servidor ya mide y corta cada herramienta.
5. **Prueba** y registro del fixture.
6. **Documentación.** `tools\generar-herramientas-mcp.ps1` regenera `docs\HERRAMIENTAS_MCP.md`; no se edita a mano.

Lo bonito está en lo que **falla solo**: una herramienta sin ficha, o una ficha sin herramienta, rompe la prueba de contrato; un obligatorio que no esté en `properties` también; una sin su caso en `comprobar-mcp.py` sale como «SIN CASO»; y si no regeneras la documentación, `comprobar-todo.ps1` se queja.

**Y una pregunta antes de empezar: ¿hace falta?** Llegó a haber 204, y un día se retiraron las que nadie había llamado nunca (capítulo 33). Una herramienta más es algo más que mantener, que documentar y que el agente puede confundir con otra. Si basta con un parámetro nuevo en una que ya existe, mejor.

## Receta 2: una ruta o página web

Skill: `anadir-ruta-web`. Una ruta necesita **tres sitios**:

1. El **enum** `rwNombre` en `TRutaWeb` (`MiGuguel.Web.Rutas.pas`).
2. Su **definición** `Definir('GET', '/camino', rwNombre)`: en el enrutador, si es del núcleo, o en el archivo del grupo (`Rutas.<Grupo>.pas`, dentro de su `{$IFNDEF}`).
3. Su **despacho**: un caso del `case`, que llama al controlador.

Falta uno cualquiera y la ruta no responde y **el compilador no dice nada**. Por eso existe `tools\comprobar-rutas.ps1`, que compara el enum con las definiciones y los despachos (es el paso 4 de la comprobación completa).

Reglas que acompañan a cualquier ruta nueva (todas de las que ya viste en la arquitectura): **nunca aceptes una ruta de archivo del cliente** (recibe un id y la ruta sale de la base); los parámetros de un POST se leen con `ParametroCuerpo` (`ContentFields` viene vacío con este servidor); el HTML se construye en Pascal **escapando todo lo que venga de la base o del usuario**; con `HX-Request` se devuelve solo el fragmento; una acción destructiva lleva vista previa y confirmación. Y un detalle práctico que se olvida: **si la página debe verse, hay que enlazarla** en el menú; si no, existe pero nadie la encuentra.

## Receta 3: una clave de configuración

Skill: `anadir-clave-config`. Cuando una función nueva necesita un ajuste que el usuario pueda cambiar, la clave se añade a **una tabla** (`MiGuguel.Nucleo.ClavesIni`), con su tipo, rango, valor por defecto y validación. Dos efectos agradables: **aparece sola en la página de Estado**, y es el único sitio donde se define, así que no puede haber dos opiniones sobre su valor por defecto. Si es de IA, de MCP o de registro, conviene explicarla también en el **asistente** (`/asistente`): qué hace, por qué y qué cuesta. Se documenta en el README y en el manual, y la comprobación de manuales te recuerda si no lo haces.

Una regla que sí está escrita: `SemanticaActiva` **nace en 0** y ningún código nuevo debe hacer peticiones a Ollama con ella desactivada. Es buena costumbre aplicar lo mismo a cualquier clave que active algo costoso o que sale del equipo.

## Receta 4: un cambio de esquema

Skill: `anadir-migracion`. Cada cambio de la base es una **versión nueva**: sentencias en `MiGuguel.Datos.Esquema.pas`, bloque `if LVersion < n` en `MiGuguel.Datos.Migraciones.pas`, se sube `VersionEsquemaActual` y se añade un test de migración. Y una regla de oro: **no edites una versión ya publicada.** Alguien (tú, hace tres meses, en otro ordenador) ya la aplicó; cambiarla en el código no la cambia en su base.

Dos trampas propias de SQLite que están anotadas porque costaron:

- El `CHECK` de `trabajos.estado` **no se puede cambiar con `ALTER`**. Por eso el estado de los embeddings es una columna `fase` y no un estado nuevo. Cambiar una clave primaria obliga a **reconstruir la tabla**.
- Las tablas de búsqueda de texto no reciben el borrado en cascada: lo hacen unos **triggers**, que no se deben quitar.

## Receta 5: una tarea para las parejas

Skill: `anadir-tarea-gugu`. Cuando hay que permitir una orden nueva en `/tareas` (capítulo 27), se cablea en la **lista blanca** (la unidad de reglas), en la cola, en el panel, en MCP, en la documentación y en su prueba. Aquí la prudencia es máxima: **cada tarea es un permiso**, y la lista blanca es lo que impide que «ejecutar algo en otra máquina» se convierta en «ejecutar cualquier cosa».

## Tres más de propina

- **Un texto nuevo** que vaya a ver alguien va dentro de `Tr('...')`, con la frase entera: MiGuguel se puede leer en español y en inglés, y un script avisa si a la traducción le falta alguno.
- **Una unidad nueva** se registra en `MiGuguel.dpr` (con su ruta `in`) y en `MiGuguel.dproj`. El IDE compila desde el `.dpr` y **no busca por su cuenta** en `src\`. Es la regla R1 del capítulo 19, y la comprobación se hace compilando el `.dpr` sin rutas extra. Además, un `.dproj` escrito a mano no se compila con MSBuild: la compilación verificada es la de `dcc64`.
- **El commit** también tiene receta (`commit-miguguel`): comprobación completa, selección de archivos (sin la configuración personal ni lo generado), mensaje en español y atribución. Y una regla de convivencia: **solo se hace cuando el usuario lo pide.**

## Resumen para llevar

| Quieres añadir… | Receta | Qué te avisa si olvidas algo |
|---|---|---|
| Una herramienta MCP | `anadir-herramienta-mcp` | Prueba de contrato, documentación generada |
| Una página | `anadir-ruta-web` | `comprobar-rutas.ps1` |
| Un ajuste en el `.ini` | `anadir-clave-config` | Aparece en Estado; comprobación de manuales |
| Una tabla o columna | `anadir-migracion` | Test de migración |
| Una tarea entre máquinas | `anadir-tarea-gugu` | Su prueba y la lista blanca |

La moraleja es la del capítulo 19, vista desde el otro lado: **hacer fácil lo correcto es más barato que pedir que nadie se equivoque.** En el siguiente, una herramienta que se creó con esa idea y que tiene una advertencia grande pegada.
