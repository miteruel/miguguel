# 29. Por dentro: cómo está hecho MiGuguel

*Hasta aquí has usado MiGuguel. Desde aquí lo desmontas: capas, hilos, una base de datos con un cerrojo y unas cuantas decisiones que merece la pena entender antes de tocar nada.*

![Por dentro: cómo está hecho MiGuguel](imagenes/cap29.svg)

Empieza la **parte 8: por dentro y por fuera**. Es para quien mantiene MiGuguel, lo amplía o tiene curiosidad. Si solo lo usas, puedes ir directamente al capítulo 33 y al epílogo.

> **Sin:** ¿Dónde está el código que hace la búsqueda?
>
> **Con:** En `Busqueda`.
>
> **Sin:** ¿Y por qué no me hace falta preguntar dónde está el de la web?
>
> **Con:** Porque está en `Web`. Es que las carpetas se llaman como las cosas.

## Teoría exprés: capas

Una **arquitectura en capas** es una promesa: cada capa solo conoce a las que tiene **debajo**. La web sabe pedir búsquedas; la búsqueda sabe pedir datos; los datos no saben que existe una web. La promesa tiene un premio (puedes cambiar lo de arriba sin romper lo de abajo, y probar lo de abajo sin lo de arriba) y un precio (hay que **vigilar** que nadie la rompa con un atajo). Ya viste en el capítulo 9 que MiGuguel te enseña sus propias capas y comprueba los **ciclos**; este capítulo te cuenta cuáles son.

## El mapa

Estas son las carpetas de `src\`, con cuántos `.pas` tenía cada una en diciembre de 2026 (431 en total):

| Capa | Unidades | Qué hace |
|---|---|---|
| `Web` | 136 | Servidor, enrutador, controladores, el servidor MCP, las páginas |
| `Aplicacion` | 4 | La raíz: monta las piezas al arrancar |
| `Busqueda` | 119 | Buscador (FTS5 y LIKE), fusión de resultados, casi todas las herramientas de análisis y lo que sigue a los agentes |
| `Estructuras` | 4 | Cabeceras de los CSV, TSV y XLSX, y agrupación de los que tienen la misma forma |
| `Semantica` | 27 | Proveedores de modelos, generador de embeddings, prompts, buscador semántico |
| `Indexador` | 6 | El motor de indexado y el gestor de trabajos |
| `Parsers` | 14 | Analizadores: Pascal, formularios, Python, JavaScript, C#, texto plano... |
| `Adaptadores` | 6 | Lectores de formatos: SQLite, XML, ZIP y otros |
| `Datos` | 47 | Conexiones, esquema, migraciones, repositorios |
| `Nucleo` | 68 | Configuración, idioma, listas, rutas, constantes: lo que usa todo el mundo |

La tabla va de arriba abajo, y cada capa usa solo las de su nivel o inferiores. El segundo segmento del nombre de la unidad (`MiGuguel.Busqueda.Buscador`) **es** la capa. Dos reglas más se comprueban antes de cada commit: que no haya dependencias hacia arriba y que **la web no lleve SQL escrito**. Lo que ya incumplía la regla cuando se puso el guardián se apuntó en una lista que **solo puede ir a menos**: es una buena forma de poner orden en un proyecto vivo sin pararlo.

Para ver el dibujo oficial, el manual para programadores (`docs\MANUAL_PROGRAMADOR.md`) lo tiene a la vista: navegador con htmx arriba, servidor WebBroker, tres grupos (gestor, búsqueda, semántica), indexador y parsers, y la base de datos al fondo.

## Las decisiones que lo explican todo

Entender estas cinco cosas es entender el 80 % de MiGuguel.

**1. Es un solo programa, sin servicios.** WebBroker *standalone* (el servidor viene dentro), WebStencils para la estructura de las páginas, htmx para que no recarguen enteras. Nada que instalar aparte, salvo una `sqlite3.dll`. Un programa que se copia a una carpeta y funciona es un programa que se puede **probar en otro sitio** (capítulo 27).

**2. La base de datos es SQLite con FTS5.** Un archivo. La búsqueda de texto completo (`lineas_fts`), la búsqueda por nombre con trigramas (`nombres_fts`), los símbolos, las referencias, las dependencias, los fragmentos y los vectores están en ese archivo. La razón de que cada línea sea un documento de FTS (y por tanto de que tus palabras tengan que estar en la misma línea, capítulo 4) es una decisión de **precisión sobre comodidad**: prefiere no darte lo que no encaja del todo.

**3. Una conexión para escribir, otras para leer, y un cerrojo.** SQLite tolera mal a varios que escriben a la vez. Varias conexiones de escritura dieron errores de bloqueo, así que hay **una compartida**, protegida por un cerrojo recursivo que toman los repositorios por su cuenta. Para **solo leer** hay una segunda conexión con `query_only` y su propio cerrojo: con WAL lee lo último confirmado **sin esperar al indexador**. La regla del orden (lectura antes que compartido, nunca al revés) existe porque si no se produce un interbloqueo. Y de ahí salen dos reglas que ya has visto en acción: **no se hace trabajo de red con el cerrojo tomado** (si Ollama tarda dos minutos, todo el mundo espera), y **cada consulta con parámetros distintos usa su propio objeto de consulta** (reutilizar uno para dos consultas dio listas vacías sin ningún error: la causa real de más de un fallo de este libro). La herramienta `bloqueos` (capítulo 26) es el vigilante de ese cerrojo.

**4. Tres tipos de hilo.** El principal (la consola o la bandeja), los de Indy (uno por petición HTTP) y uno por **trabajo** en ejecución. Todos comparten la base. Por eso el indexador prepara cada archivo (disco, hash, análisis) **sin el cerrojo** y escribe **por lotes**: una transacción por lote y una anidada por archivo, de modo que un archivo que falla se deshace solo sin tirar al resto.

**5. Los grupos opcionales se compilan o no.** El servidor MCP tiene 171 herramientas repartidas en grupos (`revision`, `calidad`, `equipo`, `coordinacion`, `ia`, `documentacion`, `gugullm`, los plugins `pastree`, `atlas` y `makerai`, y `api`, más el básico). Cada grupo va dentro de su `{$IFNDEF SIN_<GRUPO>}`: el **perfil básico** compila sin ninguno y el programa resultante es más pequeño. En ejecución, la clave `Modulos` del `.ini` decide cuáles se muestran (capítulo 33).

## El camino de una petición

Si quieres seguir una pregunta desde que la haces hasta que ves el resultado, esto es lo que ocurre cuando buscas una palabra:

1. El navegador envía `GET /buscar?...` (htmx lo marca con la cabecera `HX-Request`).
2. `TEnrutadorWeb` la reconoce: cada ruta existe en **tres sitios** (capítulo 31), y esta mira su enum, su definición y su despacho.
3. El controlador de búsqueda lee los parámetros (nunca una ruta de archivo que venga del cliente), llama al **buscador** y construye el HTML **escapando** todo lo que venga de la base o del usuario.
4. El buscador usa la **conexión de lectura**: no frena al indexador.
5. Con `HX-Request`, se devuelve solo el fragmento; sin ella, la página entera.

El servidor MCP (`POST /mcp`) es otra puerta al mismo edificio: JSON-RPC que rechaza `Host` y `Origin` que no sean locales, y cuyo límite de tiempo por herramienta (`McpTiempoMaximoSeg`, 60 s por defecto) corta la espera; el cálculo sigue en segundo plano y su resultado se recoge con `resultado_pendiente` (capítulo 3).

## Seguridad: lo que se decidió no hacer

- **Solo escucha en `127.0.0.1`.** Salvo el listener de parejas (capítulo 27), que es otro puerto y solo atiende `/gugu/*`.
- **CSRF:** los métodos que no son GET/HEAD con un `Origin` que no coincide con `Host` reciben 403.
- **Todo lo que entra por MCP queda auditado**, y ninguna herramienta puede apagarlo (capítulo 25).
- **Lo que guardan los hooks no sale por MCP**: tus encargos los lees tú (capítulo 25).
- **SQL con parámetros**, siempre. El texto del usuario nunca se concatena (la regla R2 del capítulo 19 vigila el resto).
- **Las acciones destructivas llevan vista previa y confirmación**, y los archivos van a `_Archivados` o a la Papelera, **nunca borrado directo**.

## Resumen para llevar

| Si quieres saber… | Mira… |
|---|---|
| Dónde está algo | Su capa: se llama como la cosa |
| Por qué una consulta no ve lo que acabas de indexar | El cerrojo y la conexión de lectura |
| Por qué hay tres sitios por ruta | El enrutador (capítulo 31) |
| Por qué una instalación tiene menos herramientas | Los grupos y `Modulos` |
| Cómo se protege | Solo local, CSRF, parámetros, confirmación |

En el capítulo siguiente: cómo se asegura uno de que todo esto sigue funcionando después de cada cambio.
