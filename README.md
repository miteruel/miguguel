# MiGuguel

> Documentación: [manual de usuario](docs/MANUAL_USUARIO.md) · [manual para programadores](docs/MANUAL_PROGRAMADOR.md) · [manual de Claude Code](docs/MANUAL_CLAUDE_CODE.md) · [manual de hooks](docs/MANUAL_HOOKS.md) · [el libro](docs/libro/LIBRO.md) · [modelos de decisión](docs/MANUAL_MODELOS_DECISION.md) · [TuGuguel básico](docs/TUGUGUEL_BASICO.md) · [TuGuguel avanzado](docs/TUGUGUEL_AVANZADO.md) · [reglas para Claude Code](CLAUDE.md)
>
> In English: [README.en.md](README.en.md) · [user manual](docs/en/MANUAL_USUARIO.md) · [MCP clients](docs/en/CLIENTES_MCP.md)

![MiGuGuEl](miguguel-lupa-512px.png)

**MiGuguel ayuda al programador a seguir y controlar los proyectos que desarrolla con agentes de IA:** qué pidió, qué hizo el agente, qué cambió, qué falló y por qué el código está como está.

Es un programa local para Windows, pensado sobre todo para Object Pascal. Indexa y busca código, registra lo que hacen los agentes y lo enseña en un panel web. También tiene un servidor MCP para que Claude Code, Codex o Claude Desktop consulten tu código. Está hecho en Delphi 13 (WebBroker, WebStencils y htmx) y guarda todo en SQLite con FTS5. Escucha solo en `127.0.0.1`: funciona en tu equipo y no sale de él.

La interfaz y las respuestas del MCP pueden salir en español o en inglés: la clave `Idioma` de `MiGuguel.ini` (`es`, `en` o `auto`, que sigue la cabecera `Accept-Language` de cada petición).

<!-- distribucion:inicio (lo escribe tools/actualizar-descargas-readme.ps1) -->
## Descargar

| Descarga | Tamaño | SHA-256 |
|---|---|---|
| Instalador para Windows: [MiGuguel-instalador-1.3.0.exe](../../releases/download/v1.3.0/MiGuguel-instalador-1.3.0.exe) | 14,8 MB | `7fcddc34fa9c146512a284c977b4446f0d13dbe8ce8060be063a283fef0a09d3` |
| Versión portable (zip): [MiGuguel-1.3.0.zip](../../releases/download/v1.3.0/MiGuguel-1.3.0.zip) | 14,0 MB | `27cfdd64eea8ec3217beff0e75c61db3fc47c68becda144b5264ad640ff2f07c` |

Las mismas sumas, en [MiGuguel-1.3.0.sha256.txt](../../releases/download/v1.3.0/MiGuguel-1.3.0.sha256.txt). Para comprobar lo descargado, en PowerShell: `Get-FileHash .\MiGuguel-instalador-1.3.0.exe`. El instalador no está firmado: Windows puede avisar al abrirlo.
<!-- distribucion:fin -->

## El problema: seguir el ritmo de un agente

Con un agente de IA, escribir código ha dejado de ser lo lento. Lo difícil es saber qué se ha hecho. En una tarde puede tocar decenas de archivos, lanzar cientos de comandos y dejar varios commits. El programador sigue siendo el responsable, pero ya no ha escrito cada línea.

| Dificultad | Qué pasa en la práctica |
|---|---|
| **Se pierde el porqué** | El código queda en git, pero el motivo se quedó en una conversación que nadie vuelve a leer |
| **El agente cuenta su versión** | Dice «las pruebas pasan», y puede ser cierto, incompleto o un error. Hace falta algo que lo contraste |
| **Se revisa menos de lo que se produce** | Leer con calma lleva más tiempo que generar, y se acaba aceptando sin mirar |
| **Cada sesión empieza de cero** | Lo que se probó y se descartó vuelve a proponerse semanas después |
| **Hay más de un agente** | Claude en una ventana, Codex en otra, y los dos sobre los mismos archivos |
| **Volver cuesta** | Tras unos días sin abrir el proyecto, no sabes en qué quedó ni qué falta |

Pedirle al agente que lo apunte no basta. En este mismo proyecto, las instrucciones le pedían anotar cada paso, y en una sesión entera no lo hizo ni una vez. El registro automático, en cambio, fue anotando los comandos sin que nadie se acordara. De ahí sale la idea principal de MiGuguel: **lo que importa para el control no puede depender de la memoria del agente.**

## Las herramientas cambian, y la forma de trabajar también

Trabajar con agentes es algo reciente y no hay un método asentado. Cambian los modelos, los programas y lo que cada uno permite. MiGuguel ha tenido que cambiar con ellos:

| Se empezó pensando | Se comprobó | Ahora |
|---|---|---|
| Un buen buscador hará mejor al agente | En un repositorio pequeño, el agente ya encuentra lo que necesita con sus propias herramientas | El fin principal es informar a la persona |
| Cuantas más herramientas MCP, mejor | Anunciarlas todas gasta más y no acierta más | Se anuncian 23 y el resto está a mano |
| El agente anotará lo que hace | Se le olvida | Lo anotan los hooks, en silencio |
| Lo que vale para un agente vale para otro | Claude Code y Codex no ofrecen los mismos hooks ni los mismos datos | Un mismo registro, con un instalador para cada uno |

Lo que hoy es MCP o hooks mañana puede ser otra cosa. Por eso lo valioso (el índice, los encargos, la bitácora) vive en el núcleo y en tu base de datos, y las conexiones con cada agente se mantienen lo más finas posible.

## Una base para ampliar, no un producto terminado

MiGuguel no es la única forma de hacer esto, y seguramente tampoco la mejor. Es un punto de partida que funciona, hecho por una persona y varias IA, para que quien empiece un proyecto nuevo pueda seguirlo desde el primer día.

Ese carácter recursivo ha permitido a MiGuguel participar en su propia creación. Programador, modelos y resultado forman una especie de simbiosis, y sus propias herramientas MCP se han usado para analizar y mejorar el código del proyecto.

**Lo que ya da:** cada petición con su respuesta y sus cambios, cada comando con su resultado, y un buscador que lo cruza todo con el código, los commits y las decisiones.

**Lo que se puede hacer mejor:**

- El análisis de Pascal trabaja por nombres y no resuelve tipos, así que a veces confunde dos métodos que se llaman igual.
- Con Codex se ha probado menos que con Claude Code.
- El contraste entre lo que el agente dice y lo que se vio solo reconoce frases claras sobre pruebas, compilación y commits.
- Se ha usado sobre todo en su propio desarrollo. Falta rodarlo en proyectos ajenos y equipos de varias personas.

Lo que se intenta y no sale bien también se guarda, con sus cifras, en [EXPERIMENTOS_FALLIDOS.md](docs/EXPERIMENTOS_FALLIDOS.md). Lo que falta, en la [hoja de ruta](docs/HOJA_DE_RUTA.md).

## El control es de la persona

**MiGuguel existe para que la persona pueda saber y decidir**, sin depender de lo que el agente cuente de sí mismo. Para eso usa dos conexiones distintas, que se complementan:

| | MCP | Hooks |
|---|---|---|
| Qué es | Una puerta: el agente pregunta a MiGuguel y le pide cosas | Un testigo: Claude Code o Codex avisan a MiGuguel de lo que ocurre |
| Quién lo lanza | El modelo, cuando le parece oportuno | El programa, cada vez que ocurre el evento |
| ¿Se le puede olvidar? | Sí | No, si está puesto y aceptado |
| A quién sirve sobre todo | Al agente, para trabajar con mejor información | A la persona, para saber qué pasó y poner límites |
| Ejemplo | `search_code`, `antes_de_cambiar` | `hook-bitacora.ps1`, `hook-encargo.ps1` |

Con los dos, lo que el agente **dice** se contrasta con lo que se **vio**: si declara que las pruebas pasan y el hook las vio fallar, la bitácora lo marca como «contradicha».

**Qué puedes consultar**

| Tu pregunta | Dónde |
|---|---|
| ¿Qué necesita mi atención hoy? | `/atencion` |
| ¿Qué se hizo hoy o esta semana? | `/mi-dia` |
| ¿Qué pedí, qué me contestó y qué archivos cambiaron? | `/encargos` |
| ¿Qué comandos lanzó y cuáles fallaron? | `/bitacora` |
| ¿Por qué este archivo está así? ¿Y esta línea? | «Cómo se llegó aquí», al ver el archivo, o pulsa el número de la línea |
| Si deshago lo que hizo, ¿qué pasaría con cada archivo? | El encargo, con `EncargosFotosDias` puesto. De momento solo lo enseña |
| ¿Qué errores se repiten? ¿Qué archivos dan más guerra? | `/fallos-repetidos`, `/archivos-conflictivos` |
| ¿Dónde se habló de esto? ¿Ya se hizo o se probó? | `/buscar-todo` |
| ¿Qué se dijeron? | `/dialogos` |
| ¿Qué le pidió el agente a MiGuguel? | `/uso-mcp` |

**Atención: lo primero que conviene abrir.** Cuando los agentes trabajan en varios proyectos, lo difícil no es encontrar la información, sino saber qué mirar primero. `/atencion` mira a la vez todos los repositorios de las carpetas indexadas y enseña solo lo que pide algo de ti:

| Sale | Por qué te importa |
|---|---|
| **Encargos por revisar** | Terminaron en los últimos 14 días y cambiaron archivos, acabaron fallando o esperan una respuesta tuya. Primero, los que fallan. Si el agente dijo que las pruebas pasan y no se vio, también te lo dice |
| **Código cambiado después de las últimas pruebas** | Lo que se probó no es lo que hay ahora |
| **Cambios sin commit** | Trabajo que se puede perder, con los encargos que lo tocaron |
| **Commits que solo están en este disco** | Si falla el disco, se pierden |

Cuando revises un encargo, pulsa **Revisado** y sale de la lista; si el agente sigue trabajando en él después, vuelve a salir. Si no hay nada pendiente, la página lo dice en una línea. El enlace «Atención» está en el inicio y en casi todos los menús, con el número de encargos por revisar.

Los encargos solo salen en los proyectos que pongas en `EncargosTrabajos`; sin eso verás solo lo que sabe git. La página avisa, no juzga: que un encargo no salga no significa que esté bien.

**Encargos y bitácora no son lo mismo.** Un **encargo** es lo que tú pediste, con la respuesta, los archivos y los commits que salieron de ahí. La **bitácora** es lo que hizo el agente para lograrlo: cada edición y cada comando, y si dio error. Empieza por el encargo para saber *qué salió*, y baja a la bitácora cuando algo no cuadre y quieras saber *cómo*.

**Buscar en todo, cuando no sabes dónde mirar.** El motivo de un cambio casi nunca está en el código: está en una conversación, un commit o un experimento que salió mal. `/buscar-todo` busca a la vez en encargos, decisiones, commits, bitácora, diálogos y código. Úsalo **antes de pedir algo**, por si ya se hizo o se descartó; **al volver a un proyecto** después de un tiempo; y cuando recuerdas haberlo hablado, pero no dónde. Solo encuentra lo que se guardó.

La comparación completa está en el [manual de usuario](docs/MANUAL_USUARIO.md), «Qué se ha hecho».

**Qué decides tú:** qué proyectos guardan tus peticiones (`EncargosTrabajos`; de fábrica, ninguno), cuánto tiempo, qué se borra, qué se archiva y qué herramientas ve cada agente. También puedes poner un **freno** a Codex en cualquier proyecto (`-Freno`) para que `git push`, `git reset --hard` y `git clean` los decidas tú; con Claude Code, de momento, solo viene puesto en el repositorio de MiGuguel ([manual de hooks](docs/MANUAL_HOOKS.md)). Tus peticiones y las respuestas no se entregan a ningún agente por MCP.

**Qué no puede hacer:** los hooks solo ven los momentos que cada programa ofrece, y con MiGuguel parado no se registra nada. Es información para que decidas, no un sustituto de revisar el código.

**Cómo integrarlos**

1. Pon MiGuguel en marcha e indexa tu proyecto.
2. Conecta el MCP: `claude mcp add --transport http miguguel http://127.0.0.1:8080/mcp`. Para Codex, en [CLIENTES_MCP.md](docs/CLIENTES_MCP.md).
3. Pon los hooks. En la carpeta de MiGuguel, Claude Code ya los tiene. Para otro proyecto y para Codex, en el [manual de hooks](docs/MANUAL_HOOKS.md).
4. Elige qué se guarda: `EncargosTrabajos` en `MiGuguel.ini`, y reinicia.
5. Pide un cambio pequeño y comprueba que sale en `/encargos` y en `/bitacora`.
6. Abre `/atencion`: ahí estará, por revisar.

Si prefieres que te guíe, abre **Herramientas > Asistente de configuración** (`/asistente`): explica cada opción de IA, MCP y registro, deja marcado lo recomendable y no escribe nada hasta que lo confirmas.

Cada uno funciona sin el otro: con solo los hooks tienes el registro, y con solo el MCP el agente tiene las herramientas, pero tú solo sabes lo que él declare.

## Partes principales

| Parte | Qué hace | Dónde |
|---|---|---|
| Índice y búsqueda | Indexa carpetas de código y busca por palabras, frases, símbolos, usos y fechas. Reindexar solo vuelve a leer lo que cambió. | `/trabajos`, `/buscar` |
| Análisis de Pascal | Símbolos, usos, dependencias, herencia, código difícil, duplicados y rutinas sin usos. | `/dependencias`, `/arbol-clases`, `/duplicados`, `/muertas` |
| Búsqueda semántica | Busca por significado con embeddings de Ollama, y en modo híbrido mezcla palabras clave y significado. | `/buscar` (pestañas Semántica e Híbrida) |
| Preguntar al código | Responde en lenguaje natural y cita los fragmentos en los que se apoya. | pestaña Preguntar |
| Hallazgos | Pistas por unidad para revisar y marcar: detectores estáticos y, opcionalmente, un modelo. | `/hallazgos` |
| Servidor MCP | 171 herramientas para Claude Code, Codex y Claude Desktop. | endpoint `/mcp` |
| Uso del MCP | Cada llamada auditada; por herramienta, su tendencia en las cuatro últimas semanas, errores y tiempos, y las que nunca se usan agrupadas con su motivo. | `/uso-mcp` |
| Análisis de CSV | Perfil de cada columna y preguntas en lenguaje natural con Ollama. El cálculo lo hace Delphi, no el modelo. | `/csv` |
| Esquema de datos | Registros, campos y relaciones de cada tabla de la base. | `/esquema` |
| Parcelas | Carpetas duplicadas en repositorios muy grandes, por hash de cada archivo (también de más de 2 GB), con filtro por archivos por carpeta. | `/parcelas` |
| Mis reglas | Dile qué quieres que te señale, en el código o en lo que hacen los agentes, montando condiciones con bloques. Sale en Atención; solo avisa. | `/mis-reglas` |
| Recetas | Tus propios informes: encadena con bloques herramientas que solo leen, ejecútalas juntas sobre un trabajo y ve qué ha cambiado desde la última vez. | `/recetas` |
| Extensión de Delphi | Una ventana dentro de Delphi 13 con lo que se sabe del archivo abierto: qué pediste, quién lo cambió, usos, llamadas y pruebas. Tú eliges qué funciones se ven. Apagada de fábrica (`ExtensionIde`). | menú **MiGuguel** de Delphi |
| Ayuda de Delphi | Abre la ayuda instalada en tu equipo desde el código que estás mirando. | `/ayuda-delphi` y el visor |
| Buscar proyectos Pascal | Busca en GitHub y trae el que elijas como un trabajo más. Apagado sin `ProyectosWebCarpeta`. | `/proyectos-web` |
| Copia diaria | Un zip al día con lo que no se puede rehacer: encargos, decisiones, notas, recetas y reglas. Apagada sin `CopiaDiariaCarpeta`. | `/copias` |
| Otros ordenadores | Enlaza varios MiGuguel de tu red y, si quieres, abre su Escritorio remoto o una consola SSH. | `/parejas` |
| Sin MCP | La orden `mg.exe`, para buscar y consultar desde una terminal o un script. | [CLIENTES_MCP.md](docs/CLIENTES_MCP.md) |
| TuGuguel | Crea proyectos mínimos (consola, web o custom) con las unidades de MiGuguel que necesitan, los compila y muestra el resultado. | `/tuguguel` |
| Publicar repositorio | Crea un repositorio nuevo y limpio con las partes que elijas, sin datos ni configuración personal. | `/publicar` |

## Por qué hay 171 herramientas y solo se anuncian 23

El servidor MCP tiene 171 herramientas, pero un agente que se conecta ve **23**. No es un límite técnico: es a propósito.

**Anunciar cuesta.** Cada herramienta anunciada va con su descripción y sus parámetros, y eso ocupa sitio en la conversación antes de la primera pregunta:

| Qué se anuncia | Caracteres |
|---|---|
| Las 171 | unos 184 000 |
| Las 23 esenciales | unos 34 000 |

**Y no mejora el resultado.** En una prueba con tareas sobre este repositorio, anunciarlas todas (entonces 169) gastó un 20 % más de tokens de entrada, sin más aciertos; con las esenciales, el sobrecoste fue del 2,5 %. Eran tareas fáciles y el agente las resolvió sin llamar a ninguna: pagó por una lista que no usó. Además, entre muchas herramientas parecidas el modelo puede dudar y volver a las que ya conoce. El detalle está en la [evaluación](docs/EVALUACION_HONESTA_2026-11.md).

**Entonces, ¿para qué tantas?** Porque la mayoría son para momentos concretos: buscar código muerto o duplicado, preparar una revisión, localizar cadenas antiguas antes de migrar un proyecto. Hacen falta pocas veces, y entonces ahorran mucho trabajo. También hay que decir que se usan de forma muy desigual: hasta el 22 de diciembre de 2026, cuatro sumaban el 62 % de las llamadas y 47 no se habían usado nunca. Las que sobran se van retirando; llegó a haber 204.

**Ninguna queda fuera de alcance.** Entre las 23 están las que abren la puerta al resto: `catalogo` dice cuáles sirven para una tarea, `ayuda_herramienta` da los parámetros de una y `usar` la ejecuta, con el mismo riesgo, la misma confirmación y la misma auditoría que una llamada directa. Las demás esenciales sirven para buscar y leer, para antes y después de un cambio, para el buzón entre agentes y para la bitácora.

Si prefieres verlas todas, pon `McpHerramientas=todas` en `MiGuguel.ini`, o `?herramientas=todas` en la URL de un solo cliente.

### Quién decide qué se ve

Qué herramientas hay, cuáles ve un cliente y cuáles conviene usar se decide en cuatro niveles, del más fijo al más flexible:

| Nivel | Qué decide | Cómo se elige | Cuándo |
|---|---|---|---|
| 1. Compilación | Qué grupos **existen** en el ejecutable | `construir.cmd <carpeta> basico` compila sin grupos opcionales; sin `basico`, con todos. Cada grupo va dentro de su directiva `SIN_<GRUPO>` | Al compilar |
| 2. Configuración | Qué grupos de los compilados están **activos** | Clave `Modulos` de `MiGuguel.ini`: `todos`, `basico` o una lista (`revision,calidad`) | Al arrancar |
| 3. Cliente | Qué se le **anuncia** a cada asistente | En la URL del servidor: `?modulos=calidad,revision` recorta grupos y `?herramientas=todas` anuncia la lista completa en vez de las 23 esenciales, que es lo que se anuncia por defecto (clave `McpHerramientas`) | Al conectar |
| 4. Tarea | Qué conviene **usar ahora** | El asistente pide `perfil_de_trabajo` con el contexto y recibe la receta en orden | Durante la sesión |

Cada nivel solo puede quitar respecto al anterior, nunca añadir: un cliente no puede activar un grupo que `Modulos` tiene apagado, ni `Modulos` uno que no se compiló.

**Los grupos.** `basico` está siempre; los demás son opcionales.

| Grupo | Herramientas | Para qué |
|---|---|---|
| `basico` | 28 | Buscar, leer, dependencias, estado del índice, las cuatro de entrada (`catalogo`, `ayuda_herramienta`, `usar`, `perfil_de_trabajo`) y `resultado_pendiente` |
| `calidad` | 74 | Hallazgos, código difícil o muerto, duplicados, pruebas, compilar y comprobar |
| `revision` | 31 | Antes y después de un cambio: riesgo, plan, decisiones, informes de revisión |
| `equipo` | 13 | Otros MiGuguel de la red: parejas y tareas con aprobación |
| `coordinacion` | 7 | Buzón entre sesiones de IA y reclamos de archivos |
| `gugullm` | 8 | Sobres firmados entre modelos |
| `ia` | 3 | Búsqueda por intención, preguntas al código y mensajes de commit con un modelo local |
| `pastree` | 4 | Plugin: referencias y renombrados exactos de Delphi (ejecutable aparte) |
| `documentacion` | 2 | Documentación de arquitectura |
| `atlas` | 1 | Plugin: linter de Delphi (ejecutable aparte) |

`makerai` es otro grupo opcional, sin herramientas propias: añade proveedores de chat. Los plugins `pastree` y `atlas` van además apagados hasta que se activan en su tarjeta de la página Estado.

**Tope de respuesta.** Las respuestas más grandes (arquitectura, auditoría completa, árbol de clases, reglas, documentación huérfana) devuelven un resumen y guardan el detalle en `datos\`. Además, la clave `McpMaxCaracteres` pone un tope a cualquier respuesta: lo que pasa se recorta por la última línea entera y se avisa de cuánto se ha quitado. Por defecto no hay tope; el recomendado es `25000`.

**Perfiles de trabajo.** `perfil_de_trabajo` da la receta de herramientas para seis contextos: `ajeno` (inspeccionar un proyecto nuevo o de terceros), `legado` (refactorizar o limpiar código heredado), `depurar`, `revisar` (cerrar un cambio antes del commit), `auditar` y `equipo`. Solo propone las herramientas que existen y están activas para ese cliente. Son una guía, no una restricción.

Detalle en la sección 1 del [manual de IA avanzado](docs/MANUAL_IA_AVANZADO.md) y en [CLIENTES_MCP.md](docs/CLIENTES_MCP.md); el uso medido de cada herramienta, en [ANALISIS_HERRAMIENTAS_MCP.md](docs/ANALISIS_HERRAMIENTAS_MCP.md).

## El MCP, una pieza base

Un consejo de este proyecto para quien empiece otro: hoy, cualquier software debe pensarse para que lo usen personas y también IA. Hay dos formas habituales de llegar a eso, y las dos dan problemas:

- **Primero la app y luego un MCP.** Puede ser necesario rehacer parte de la aplicación porque no se pensó en esa puerta.
- **Una app aparte que solo sea un MCP.** Se duplica mucho código, y la misma operación puede acabar implementada en dos sitios que se desvían.

Es mejor que el MCP esté desde el principio, al mismo nivel que los logs, la base de datos o la interfaz de usuario, con las medidas de seguridad que pida su uso. Así el agente puede probar la aplicación recién compilada, y los errores aparecen antes.

## Partes avanzadas

- **Índice incremental.** Cada archivo se escribe en su propia transacción y el cerrojo de la base se suelta entre lotes, así que la web no espera a que termine un indexado. Reindexar compara tamaño, fecha y hash. Los trabajos corren en hilos con límite, se pueden pausar y cancelar, y la casilla de vigilancia reindexa sola cuando cambian los archivos.
- **Búsqueda semántica e híbrida.** Con Ollama y `SemanticaActiva=1`, cada fragmento tiene un vector. La pestaña Híbrida fusiona el ranking de palabras clave con el semántico (Reciprocal Rank Fusion). Detalle en [docs/BUSQUEDA_Y_SEMANTICA.md](docs/BUSQUEDA_Y_SEMANTICA.md).
- **La IA nunca tiene la última palabra sobre los datos.** Al preguntar al código, el modelo responde solo con los fragmentos recuperados y cita sus fuentes. Al preguntar sobre un CSV, el modelo propone una consulta en JSON, Delphi la valida contra el perfil de las columnas y la ejecuta con código fijo, y después el modelo comenta el resultado. Ningún modelo ejecuta código.
- **Texto no fiable.** Todo texto de datos que llega al modelo (fragmentos, filas de un CSV, preguntas) se envuelve como contenido no fiable. En el perfil completo pasa por el sanitizador de MakerAI, que quita caracteres invisibles, neutraliza marcadores falsos y registra patrones sospechosos sin bloquear nada.
- **Hallazgos y modelo de decisión.** Los hallazgos son pistas por unidad (excepciones vacías, código comentado, usos sin usar, aridad de llamadas...) que no necesitan modelo ni red. Opcionalmente, un modelo de decisión pequeño los clasifica por tipo. Son orientación, no veredictos.
- **Prompts de IA.** Los prompts se escriben en español y piden al modelo que responda en el idioma de la petición (`{idioma}` en el texto de los prompts); lo que se genera al indexar (resúmenes, hallazgos) sale en el idioma de `MiGuguel.ini`.
- **Servidor MCP.** Atiende en `http://127.0.0.1:8080/mcp` (puerto por defecto). Para Claude Code:

  ```bat
  claude mcp add --transport http miguguel http://127.0.0.1:8080/mcp
  ```

  Claude Desktop y Codex, en `docs\CLIENTES_MCP.md`. Cada llamada queda auditada. Las herramientas están en `docs\HERRAMIENTAS_MCP.md`, y cómo se reparten y se recortan, en «Por qué hay 171 herramientas y solo se anuncian 23», más arriba. Los nombres de las herramientas y de sus parámetros son los mismos en todos los idiomas.
- **TuGuguel** (`/tuguguel`). Crea un proyecto nuevo con las unidades que necesita, en tres tipos: *consola* (con grupos opcionales), *web* (servidor mínimo en el puerto 6969) y *custom* (indexador, búsqueda, visor de archivos, dependencias, API JSON y un MCP de cuatro herramientas propios). Compila con dcc64 y muestra el resultado. Ver [TUGUGUEL_BASICO.md](docs/TUGUGUEL_BASICO.md) y [TUGUGUEL_AVANZADO.md](docs/TUGUGUEL_AVANZADO.md).
- **Publicar repositorio** (`/publicar`). Copia el árbol de trabajo con las partes que elijas (núcleo, pruebas, documentación, web, ejemplos, docker, instalador e IA). No copia datos, compilación, binarios, `MiGuguel.ini`, la revista (`docs\revista`) ni `vendor` (MakerAI). Revisa los archivos copiados por si llevan claves, sin mostrar sus valores, y deja un `iniciar-repo.cmd` que crea el repositorio git con su primer commit. No hace push.

El resto de funciones (CSV, esquema de datos, duplicados, dependencias, formularios `.dfm`, notas, calibración…) está en [docs/DISENO_Y_DATOS.md](docs/DISENO_Y_DATOS.md).



![herramientas1](imagen/herramientas1.png)

![herramientas2](imagen/herramientas2.png)


## Requisitos

- RAD Studio 13 (Delphi 13, `Studio\37.0`), plataforma **Win64**.
- Una `sqlite3.dll` con **FTS5 y el tokenizador trigram** (SQLite 3.34 o superior). Ver [DISENO_Y_DATOS.md](docs/DISENO_Y_DATOS.md#sqlite-por-qué-una-dll-externa).
- Para el perfil completo (el de por defecto) y los tests: el código fuente de **MakerAI 4.1** en `vendor\MakerAi-13`. El perfil básico no lo necesita.
- Opcionales: **Ollama** (búsqueda semántica, preguntas y análisis de CSV con IA) e **Inno Setup 6** (instalador).

## Compilar

Desde la raíz del proyecto:

```bat
construir.cmd                 rem compila MiGuguel.exe aquí
construir.cmd salida          rem lo compila en otra carpeta (útil si MiGuguel.exe está en marcha)
construir.cmd salida basico   rem perfil sin los grupos opcionales ni MakerAI
probar.cmd                    rem compila y ejecuta los tests
```

Si RAD Studio no está en la ruta habitual, define la variable `BDS` con su carpeta. Los comandos `dcc64` exactos están en `construir.cmd` y `probar.cmd`.

Antes de un commit, `tools\comprobar-todo.ps1` lo comprueba todo de una vez: tests, los dos perfiles sin avisos, BOM, rutas, documentación MCP y manuales. `tools\prueba-basico.ps1` arranca el ejecutable del perfil básico en una copia aislada (puerto 8099) y comprueba que no anuncia herramientas que no tiene. Las pruebas en vivo se hacen siempre en copias aisladas (`tools\copia-en-vivo.ps1`), nunca en el servidor del 8080.

### MakerAI (solo perfil completo)

El proveedor de chat MakerAI y sus tests compilan contra el código fuente de [MakerAI](https://makerai.cimamaker.com) **4.1** (licencia MIT), que no se versiona en este repositorio (`vendor/MakerAi-13/` está en `.gitignore`). Descárgalo y copia su carpeta de forma que exista `vendor\MakerAi-13\Source\Agents\uMakerAi.Agents.pas`. Si falta, `construir.cmd` y `probar.cmd` se detienen con un aviso. Desde la 4.1, varias unidades incluyen `uMakerAi.Version.inc`, que está en `Source\Core`: los scripts del proyecto pasan esa carpeta con `-I`, y una compilación a mano también tiene que pasarla.

## Ejecutar y usar el panel

1. Arranca `MiGuguel.exe`. Muestra `MiGuguel escuchando en http://127.0.0.1:8080`.
2. **Indexar**: abre <http://127.0.0.1:8080/trabajos> y pulsa **Nuevo trabajo**. Pon un nombre, la carpeta raíz (por ejemplo `C:\proyectos\tienda`), las extensiones (`pas`), las exclusiones y el tamaño máximo, y pulsa **Guardar**. En la fila del trabajo, pulsa **Indexar**. La barra de progreso se actualiza cada segundo hasta **Terminado**. Indexar no arranca solo: siempre lo lanzas tú desde el panel.
3. **Buscar**: abre <http://127.0.0.1:8080/buscar>. La sintaxis (`ext:`, `sym:`, `desde:`, comillas, `-` para excluir...) está en [docs/BUSQUEDA_Y_SEMANTICA.md](docs/BUSQUEDA_Y_SEMANTICA.md).
4. Para parar el servidor, haz clic derecho en el icono de MiGuguel de la bandeja y elige **Salir**. Si prefieres el modo consola, pon `Bandeja=0` en `MiGuguel.ini` y se detiene pulsando Intro.

Al reiniciar, los trabajos que quedaron activos aparecen como **Interrumpido** y se pueden reindexar.

## Configuración

Todas las claves de `MiGuguel.ini` se pueden cambiar desde la página **Estado**, con validación y copia de seguridad. La lista completa, con sus valores por defecto, está en la [sección 3 del manual de usuario](docs/MANUAL_USUARIO.md#3-configuración-miguguelini). La búsqueda semántica y la IA están **desactivadas por defecto** (`SemanticaActiva=0`). El idioma de la interfaz es la clave `Idioma`.

## Limitaciones principales

- **Sin autenticación.** Cualquier programa del equipo puede llamar al servidor. Para evitar que una página abierta en el navegador haga peticiones de escritura, el enrutador rechaza con 403 los métodos distintos de GET y HEAD cuyo `Origin` no coincide con `Host` o cuyo `Host` no es local (las rutas `/gugu/` y `/revision` tienen su propia comprobación). Las peticiones GET no pasan por esa comprobación. Es aceptado para uso personal.
- La búsqueda por contenido carga todos los ids que coinciden antes de paginar: vale para índices de uso personal, no para millones de líneas.
- La publicación de repositorios crea un repositorio que no compila por sí mismo: falta copiar aparte `vendor\MakerAi-13` y `sqlite3.dll`, lo que indica `PUBLICADO.md`.
- El instalador (`MiGuguel-instalador-<versión>.exe`; enlace y SHA-256 en [Descargar](#descargar)) no está firmado: Windows puede avisar al abrirlo. Para generarlo hace falta Inno Setup 6.

Lista completa en [docs/DISENO_Y_DATOS.md](docs/DISENO_Y_DATOS.md#limitaciones-detalladas).

## Documentación de este README

| Archivo | Contenido |
|---|---|
| [docs/EMPIEZA_AQUI.md](docs/EMPIEZA_AQUI.md) | Por dónde empezar según vayas a usar MiGuguel, conectar un agente o tocar su código, y un mapa del resto de `docs`. |
| [docs/libro/LIBRO.md](docs/libro/LIBRO.md) | El libro: para qué sirve cada cosa y cuándo no usarla. También en el panel, en `/manual/libro`. |
| [docs/BUSQUEDA_Y_SEMANTICA.md](docs/BUSQUEDA_Y_SEMANTICA.md) | Sintaxis de búsqueda, búsqueda semántica, híbrida y preguntas al código. |
| [docs/DISENO_Y_DATOS.md](docs/DISENO_Y_DATOS.md) | SQLite, diseño, CSV, funciones de detalle, añadir un analizador, tests, rendimiento y limitaciones. |
| [docs/HOJA_DE_RUTA.md](docs/HOJA_DE_RUTA.md) | La hoja de ruta, única: estado, qué está hecho, qué falta, decisiones abiertas y orden. |
| [docs/EXPERIMENTOS_FALLIDOS.md](docs/EXPERIMENTOS_FALLIDOS.md) | Cambios que se midieron y se deshicieron, con sus cifras, para no repetirlos. |
| [docs/EVALUACION_HONESTA_2026-11.md](docs/EVALUACION_HONESTA_2026-11.md) | Evaluación de conjunto: qué funciona, qué no, las herramientas externas y por qué muchas herramientas MCP pueden ser un problema. |

---


![herramientas3](imagen/herramientas3.png)

![herramientas4](imagen/herramientas4.png)

## Licencia

MiGuguel es de Antonio Alcazar Ruiz, que conserva todos los derechos de autor. Se publica con la licencia [PolyForm Noncommercial 1.0.0](LICENSE): puedes usarlo, cambiarlo y compartirlo **sin fines comerciales**, manteniendo la licencia y el aviso de autoría. Para cualquier uso comercial hace falta un permiso aparte del autor. El código está a la vista, pero no es «código abierto» en el sentido de la OSI. Este párrafo es un resumen: lo que vale es el texto de `LICENSE`.

Lleva piezas de otros autores, cada una con su licencia: están en [LICENCIAS-TERCEROS.md](LICENCIAS-TERCEROS.md).

Copyright: Antonio Alcazar Ruiz 2026
