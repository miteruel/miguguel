# Inventario de herramientas para el libro (fase 0)

Generado cruzando `docs/HERRAMIENTAS_MCP.md` (171 herramientas), el uso medido con `uso_herramientas` y el mapa de capítulos de `archivo/hojas-de-ruta/HOJA_DE_RUTA_LIBRO_2026-11-10.md`. La columna «Problema» es el material de partida de la primera pregunta de cada ficha; «Caso real» está vacía donde todavía hay que ejecutar la herramienta y encontrar uno.

## Resumen

- Herramientas: **171**; asignadas a capítulo: **171**.
- Con uso medido: **125**; sin ningún uso: **46**.
- Con caso real ya conocido: **39**; sin caso real todavía: **132**.

| Cap. | Herramientas | Con uso | Sin uso |
|---|---|---|---|
| 3 | 11 | 7 | 4 |
| 4 | 1 | 1 | 0 |
| 5 | 7 | 6 | 1 |
| 6 | 2 | 2 | 0 |
| 7 | 8 | 5 | 3 |
| 8 | 10 | 9 | 1 |
| 9 | 6 | 6 | 0 |
| 10 | 3 | 2 | 1 |
| 11 | 1 | 1 | 0 |
| 12 | 13 | 8 | 5 |
| 13 | 11 | 6 | 5 |
| 14 | 13 | 8 | 5 |
| 15 | 6 | 4 | 2 |
| 16 | 13 | 12 | 1 |
| 17 | 4 | 4 | 0 |
| 18 | 4 | 4 | 0 |
| 19 | 5 | 4 | 1 |
| 20 | 2 | 1 | 1 |
| 22 | 2 | 1 | 1 |
| 25 | 2 | 1 | 1 |
| 26 | 9 | 7 | 2 |
| 27 | 14 | 10 | 4 |
| 28 | 5 | 3 | 2 |
| 29 | 1 | 1 | 0 |
| 30 | 2 | 0 | 2 |
| 32 | 12 | 9 | 3 |
| 33 | 4 | 3 | 1 |

## Tabla por capítulo

### Capítulo 3

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `compactar_base` | Recuperar el espacio que deja borrar trabajos | 0 |  |
| `configuracion_trabajo` | Saber por qué una carpeta o extensión no aparece en el índice | 12 |  |
| `controlar_trabajo` | Pausar, reanudar o cancelar una indexación sin abrir la web | 0 | Probada con dos indexaciones reales, una en cola |
| `estado_de_cambios` | Saber si el servidor en marcha está al día con el disco antes de fiarte de él | 23 |  |
| `estado_indice` | Saber si el índice está al día antes de fiarte de cualquier respuesta | 155 | De las más usadas |
| `frescura` | Un archivo cambió en disco y el índice no lo sabe | 5 |  |
| `modulos_activos` | Saber qué grupos de herramientas están compilados y activos | 1 |  |
| `prever_indexacion` | Saber cuánto tardará una reindexación antes de lanzarla | 2 |  |
| `reanalizar_codigo` | Rehacer solo el análisis del código sin regenerar resúmenes caros | 0 |  |
| `reindexar_trabajo` | Refrescar el índice tras cambiar código, sin entrar a la web | 41 | Reindexar python1 tras partir Gestor.Execute |
| `resultado_pendiente` | Recoger el resultado de una herramienta que se pasó de tiempo | 0 |  |

### Capítulo 4

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `search_code` | Encontrar dónde está algo sin abrir archivos a ciegas | 94 |  |

### Capítulo 5

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `buscar_firma` | Localizar una rutina por la forma de su firma | 9 |  |
| `ejemplos_de_uso` | Aprender cómo se llama una rutina viendo sus tests | 5 |  |
| `find_usages` | Ver quién usa un identificador antes de cambiarlo | 21 |  |
| `leer_archivo` | Leer un archivo indexado respetando rutas y límites | 405 | Segunda más usada |
| `leer_rutina` | Leer solo una rutina en lugar del archivo entero | 7 | Gasta una fracción del contexto |
| `pastree_referencias` | Ver los usos reales de un símbolo cuando el nombre es ambiguo | 0 | TFabricaConexiones.BloquearLectura: 145 referencias, las mismas que Atlas |
| `rastro_rutina` | Ver cómo ha cambiado la firma de una rutina entre indexaciones | 4 |  |

### Capítulo 6

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `ask_code` | Preguntar en lenguaje natural y recibir una respuesta con los fragmentos que la apoyan | 3 |  |
| `buscar_por_intencion` | Buscar por lo que quieres hacer cuando no sabes cómo se llama | 4 |  |

### Capítulo 7

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `atajos_busqueda` | Reutilizar las búsquedas que ya llevaron a un archivo | 1 |  |
| `ayuda_herramienta` | Saber los parámetros y el riesgo de una herramienta que no tienes cargada | 3 |  |
| `catalogo` | Descubrir qué herramienta sirve para la tarea que vas a hacer | 8 | Respuesta al problema de las 66 sin usar |
| `explicar_rutina` | Entender una rutina ajena en lenguaje llano, sin leer todo el archivo | 0 | Requiere SemanticaActiva y un modelo de chat |
| `ficha_unidad` | Ver de golpe qué es una unidad, qué usa y quién la usa | 5 |  |
| `perfil_de_trabajo` | Saber qué herramientas usar, y en qué orden, para la tarea de ahora | 0 |  |
| `resumen_carpeta` | Entender qué contiene una carpeta sin recorrerla | 10 |  |
| `usar` | Llamar a cualquier herramienta aunque el cliente solo vea las esenciales | 0 |  |

### Capítulo 8

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `analizar_estructuras` | Agrupar CSV, TSV y XLSX por la forma de sus columnas | 5 |  |
| `carnet_proyecto` | Tener la ficha de identidad del proyecto: qué es, tamaño, tecnologías | 11 |  |
| `contexto_inicial` | Empezar una sesión con arquitectura, vocabulario y decisiones recientes | 24 |  |
| `glosario` | Aprender el vocabulario propio del proyecto | 6 |  |
| `incorporacion` | Entrar en un proyecto que no conoces: tamaño, por dónde empezar y capas | 0 | Primera llamada al abrir un proyecto ajeno |
| `pantallas` | Saber qué pantalla maneja cada evento y qué eventos no tienen código | 1 |  |
| `proyecto_resumen` | Entrar a un proyecto ajeno y saber su forma en una llamada | 20 |  |
| `puntos_entrada` | Ver qué API se consume de verdad y cuál queda sin usar | 1 |  |
| `recorrido` | Visita guiada de cinco pasos con una pregunta al final de cada uno | 5 |  |
| `tendencias` | Contestar si el código crece, se simplifica o se fragmenta | 2 |  |

### Capítulo 9

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `acoplamiento` | Encontrar dónde un cambio se propaga más | 6 |  |
| `camino` | Explicar por qué una unidad acaba dependiendo de otra | 15 |  |
| `capas` | Comprobar que una capa baja no usa una alta | 4 |  |
| `mapa_capas` | Ver las capas ordenadas y los ciclos de dependencias | 8 |  |
| `unidades_fuera_de_lugar` | Detectar una unidad que no se parece a las de su carpeta | 1 |  |
| `unit_dependencies` | Saber qué usa una unidad y quién la usa | 498 | La más llamada |

### Capítulo 10

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `arbol_clases` | Entender la herencia de las clases | 8 | 4156 clases de proyecto-a; TRemotable con 427 hijos |
| `diagrama_llamadas` | Dibujar quién llama a quién desde una rutina | 1 | Página /llamadas |
| `pastree_consultar` | Ver llamadores, llamados, miembros o el esquema de una unidad con el analizador de pastree | 0 |  |

### Capítulo 11

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `tablas_sql` | Saber qué tablas toca el código y con qué sentencias | 2 |  |

### Capítulo 12

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `antes_de_cambiar` | Reunir riesgo, usos, decisiones previas y archivos acoplados antes de editar | 3 |  |
| `cambios_juntos` | Descubrir qué archivos suelen cambiar a la vez | 3 |  |
| `capsula_ticket` | Obtener los archivos probables para una tarea descrita en texto | 2 |  |
| `consulta_vigencia` | Saber si una respuesta guardada sigue valiendo | 2 |  |
| `donde_va_esto` | Decidir en qué capa y junto a qué unidades va el código nuevo | 0 | Acierta la capa 9 de 18 en las reservas escritas por una persona (8 antes del vocabulario de capa) |
| `impact` | Medir el impacto de cambiar un identificador | 4 |  |
| `impacto_cambios` | Medir el impacto de lo editado y todavía sin indexar | 2 |  |
| `pastree_impacto` | Ver qué alcanza un cambio por llamadores reales, antes de editar o con el diff | 0 |  |
| `pastree_renombrar` | Planear un renombrado exacto, posición a posición, sin escribir nada | 0 | En seco: 147 ediciones en 53 archivos, igual que Atlas |
| `perfiles_afectados` | Saber si un cambio rompe el perfil básico además del completo | 0 |  |
| `plan_de_cambio` | Convertir una tarea en texto en las unidades a tocar, en orden, con sus pruebas y riesgos | 1 | Sobre 8 commits reales incluye de media el 75 % de las unidades tocadas |
| `riesgo_cambio` | Poner un nivel de riesgo a un cambio | 5 |  |
| `verificar_afirmacion` | Comprobar con citas una frase sobre el código antes de fiarte de ella | 0 |  |

### Capítulo 13

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `cancelar_comprobacion` | Parar una comprobación que se alarga | 0 |  |
| `cobertura_tests` | Ver qué parte del código nombran los tests | 4 |  |
| `comprobar_proyecto` | Compilar y ejecutar las pruebas desde el agente | 3 |  |
| `ejecutar_script` | Montar el libro, el inventario o la documentación desde el agente, con una lista cerrada de scripts | 0 | Probada de verdad: el PDF de 158 páginas, regenerado en 5 s |
| `esqueleto_tests` | Partir de un test escrito a medias en lugar de una hoja en blanco | 2 |  |
| `estado_comprobacion` | Consultar una comprobación en marcha sin esperar | 5 |  |
| `fugas_de` | Encontrar qué prueba deja memoria sin liberar | 0 |  |
| `pruebas_de` | Ejecutar solo las pruebas de una unidad en segundos | 0 |  |
| `pruebas_de_unidad` | Saber qué tests ejercitan una unidad | 1 |  |
| `pureza_rutinas` | Saber qué rutinas se pueden probar o reutilizar sin efectos | 0 |  |
| `sin_prueba` | Listar lo que ningún test nombra | 8 |  |

### Capítulo 14

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `cambios_pendientes` | Ver lo cambiado y aún sin confirmar | 7 |  |
| `cobertura_de_cambio` | Saber qué rutinas tocadas no nombra ninguna prueba | 0 |  |
| `compilar_unidad` | Compilar una sola unidad y ver sus avisos sin tocar el ejecutable en marcha | 0 |  |
| `comprobar_cambio` | Comprobar los efectos de un cambio concreto | 2 |  |
| `diff_semantico` | Ver el cambio por rutinas (nuevas, quitadas, renombradas) y no por líneas | 0 |  |
| `enlace_revision` | Compartir una revisión con un enlace | 1 |  |
| `errores_recientes` | Ver los errores que MiGuguel ha registrado | 9 |  |
| `explicar_error` | Convertir un error del compilador en la rutina responsable | 3 |  |
| `informe_revision` | Resumir una revisión para quien la lee | 1 |  |
| `pedir_revision` | Pedir una revisión a otra sesión o pareja | 0 |  |
| `preguntas_revision` | Saber qué preguntar antes de dar por bueno un cambio | 1 |  |
| `puerta_de_commit` | Comprobar si se puede hacer commit | 1 | Inconsistencia: isError:false si no hay trabajo |
| `refactor_seguro` | Renombrar un símbolo privado de una unidad y verificar que compila y pasa las pruebas | 0 |  |

### Capítulo 15

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `anotar` | Dejar una nota anclada a un archivo o rutina | 0 |  |
| `cuaderno_sesion` | Resumir lo hecho en una sesión | 2 |  |
| `decisiones_de` | Recuperar el porqué antes de deshacer algo | 1 |  |
| `notas_de_codigo` | Leer las notas antes de tocar código | 1 |  |
| `registrar_decision` | Dejar escrito por qué cambió algo o por qué se dejó como está | 0 |  |
| `resumen_semanal` | Resumir la semana de un trabajo | 1 |  |

### Capítulo 16

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `analizar_hallazgos` | Rellenar el índice de hallazgos, sin modelo o con él | 9 | Estático probado; con modelo, solo con un modelo falso |
| `anidamiento` | Encontrar rutinas con demasiada sangría | 2 |  |
| `aridad_llamadas` | Detectar un cambio de firma que no se propagó | 4 | 62 avisos, todos falsos positivos; corregido |
| `bloques_comentados` | Encontrar código apartado que nadie borró | 4 |  |
| `cadenas_heredadas` | Encontrar tipos de cadena heredados (AnsiString, WideString, AnsiChar) | 1 |  |
| `codigo_dificil` | Encontrar las rutinas más difíciles de mantener | 4 |  |
| `excepciones_vacias` | Encontrar errores que se tragan en silencio | 4 |  |
| `hallazgos` | Ver por qué unidad empezar a revisar y qué avisos ya miraste | 28 | Probada con una carpeta de código de terceros: 18 hallazgos en 350 ms |
| `importar_hallazgos` | Traer al índice los avisos de otra herramienta (SARIF) | 0 |  |
| `marcar_hallazgo` | Que un falso positivo no vuelva a salir mientras el código no cambie | 21 | Comprobado reanalizando después de marcar |
| `mezcla_indentacion` | Encontrar archivos con tabuladores y espacios mezclados | 1 |  |
| `nombres_mejorables` | Señalar nombres vacíos como Valor, Id o Procesar | 2 |  |
| `unidades_dios` | Encontrar unidades con demasiadas responsabilidades | 9 | 9 usos; origen del trabajo sobre Gestor.Execute |

### Capítulo 17

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `constantes_repetidas` | Encontrar literales repetidos que piden una constante | 2 | Constante TipoHtml: 122 apariciones |
| `copias_entre_proyectos` | Encontrar rutinas copiadas entre proyectos | 3 |  |
| `reutilizable` | Encontrar carpetas candidatas a una librería común | 2 |  |
| `unidades_repetidas` | Encontrar la misma unidad en dos sitios | 1 |  |

### Capítulo 18

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `archivar_archivos` | Apartar código muerto con simulación y deshacer | 20 | 20 usos |
| `atlas_revisar` | Encontrar usos sobrantes en los uses en segundos, en vez de compilar unidad a unidad | 1 | unused-uses: 43 de 43 confirmados por el compilador; 329 quitados en MiGuguel |
| `desarchivar_archivos` | Deshacer un archivado | 3 |  |
| `muertas_confianza` | Encontrar rutinas que nadie usa, con nivel de confianza | 6 |  |

### Capítulo 19

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `bom_corregir` | Corregir BOM con vista previa | 0 |  |
| `bom_revisar` | Encontrar .pas que Delphi leerá mal por falta de BOM | 1 |  |
| `documentacion_arquitectura` | Comparar lo que dice la documentación con la arquitectura real | 1 |  |
| `documentacion_huerfana` | Encontrar documentación que habla de algo que ya no existe | 2 | Reveló un fallo real en su segunda consulta |
| `reglas` | Comprobar lo que dice CLAUDE.md sobre el código | 4 |  |

### Capítulo 20

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `auditoria_completa` | Pasar todas las comprobaciones de calidad de una vez | 2 | Auditoría del repositorio |
| `secretos` | Encontrar claves y contraseñas escritas en el código antes de compartirlo | 0 |  |

### Capítulo 22

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `bitacora` | Ver qué hicieron los agentes y qué respaldan los hooks | 0 |  |
| `registrar_accion` | Dejar constancia de un paso con su resultado real | 12 | En una sesión entera no se usó ni una vez: por eso están los hooks |

### Capítulo 25

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `auditar_sesion` | Revisar al cerrar qué cambió un agente sin consultar antes o sin comprobar después | 0 |  |
| `auditoria_mcp` | Ver qué herramientas se llamaron, cuándo, con qué resultado y cuánto tardaron | 7 |  |

### Capítulo 26

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `bloqueos` | Ver si la base está bloqueada y por quién | 2 |  |
| `enviar` | Mandar un mensaje a otra sesión | 38 |  |
| `leer_buzon` | Leer lo que te han mandado | 39 |  |
| `participantes` | Saber quién más trabaja en el proyecto | 9 |  |
| `quien_edita` | Saber si otro está editando lo que vas a tocar | 0 |  |
| `reclamar` | Avisar de que vas a editar un archivo | 0 |  |
| `registrar_sesion` | Darle a cada agente un nombre y un token propios | 7 |  |
| `siguiente_paso` | Que el estado diga qué conviene hacer ahora | 2 |  |
| `traspaso` | Dejar a otra sesión todo lo necesario para retomar | 1 |  |

### Capítulo 27

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `comparar_trabajos` | Comparar dos trabajos del mismo ordenador | 1 |  |
| `docker_de_pareja` | Ver el Docker de la pareja | 4 | Prueba completa en otra máquina de la red |
| `docker_estado` | Ver si el contenedor está arriba | 3 |  |
| `estado_pareja` | Saber si la pareja responde y qué tiene | 11 |  |
| `parejas` | Ver qué ordenadores están emparejados | 3 |  |
| `recibir_repo` | Traerte un repositorio de la pareja | 0 |  |
| `reindexar_en_pareja` | Reindexar en el otro ordenador | 0 |  |
| `repos_de_pareja` | Ver qué repositorios tiene la pareja | 3 |  |
| `tarea_aprobar` | Aprobar una tarea que te piden | 1 |  |
| `tarea_cancelar` | Cancelar una tarea: en curso, pendiente o una que pediste a una pareja | 0 | Probada con dos MiGuguel reales |
| `tarea_estado_pareja` | Seguir una tarea pedida | 39 | Usada 33 veces en la prueba de Docker |
| `tarea_pedir` | Pedir una tarea a la pareja con su aprobación | 33 | Tareas 13-22 de la prueba de Docker |
| `tarea_rechazar` | Rechazar una tarea que te piden | 0 |  |
| `tareas_pendientes` | Ver las tareas que esperan tu aprobación | 5 |  |

### Capítulo 28

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `consulta_lote` | Lanzar una consulta larga al modelo sin bloquear nada | 0 |  |
| `limpiar_historial_resumenes` | Quitar versiones repetidas de resúmenes | 5 |  |
| `mensaje_de_commit` | Un borrador del mensaje de commit a partir de los cambios | 0 | Requiere SemanticaActiva y un modelo de chat |
| `modelos_makerai` | Ver qué modelos de chat hay disponibles | 3 |  |
| `prompts_listar` | Ver los prompts que usa MiGuguel | 4 |  |

### Capítulo 29

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `verificar_esquema` | Detectar que la base real no coincide con la que crean las migraciones | 1 |  |

### Capítulo 30

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `copia_aislada` | Probar en vivo con un MiGuguel propio sin tocar el servidor del usuario | 0 |  |
| `reproducir_llamada` | Repetir una llamada MCP guardada y ver si la respuesta cambió | 0 |  |

### Capítulo 32

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `gugu_abrir_sesion` | Crear una sesión de sobres firmados entre dos partes (la clave la ve una persona, no el modelo) | 2 | Prueba con dos MiGuguel reales |
| `gugu_auditoria` | Ver lo ocurrido y comprobar que la cadena de hashes sigue íntegra | 3 | Prueba con dos MiGuguel reales |
| `gugu_cerrar_sesion` | Cerrar una sesión conservando sus sobres | 0 |  |
| `gugu_entregar_sobre` | Reintentar una entrega fallida (renueva la fecha del sobre) | 0 | Se encontró al repasar: pasados 5 minutos fallaba |
| `gugu_enviar_sobre` | Mandar un mensaje firmado a la otra parte, y entregarlo a una pareja | 2 | Prueba con dos MiGuguel reales |
| `gugu_recibir_sobres` | Leer los sobres nuevos y válidos, en el orden en que se dijeron | 11 | Prueba con dos MiGuguel reales |
| `gugu_sesiones` | Ver las sesiones, sus partes y cuántos sobres faltan por llegar | 17 |  |
| `gugu_validar_sobre` | Comprobar un sobre (hash y firma) sin guardarlo | 0 |  |
| `tuguguel_compilar` | Compilar ese proyecto | 1 |  |
| `tuguguel_crear` | Crear un proyecto mínimo con solo las unidades que necesita | 1 |  |
| `tuguguel_estado` | Consultar la compilación | 7 |  |
| `tuguguel_proyectos` | Listar los proyectos creados | 2 |  |

### Capítulo 33

| Herramienta | Problema que resuelve | Usos | Caso real |
|---|---|---|---|
| `diagnostico` | Diagnosticar MiGuguel en una sola llamada | 6 |  |
| `perfil` | Ver dónde se va el tiempo | 2 |  |
| `por_que_lento` | Saber qué coincidió con una petición lenta: bloqueos, consultas o pasos | 0 |  |
| `uso_herramientas` | Ver qué herramientas se usan de verdad | 21 | Origen de esta tabla |

## Herramientas sin ningún uso medido

Candidatas a explicarse con cuidado en el libro, o a retirarse si no se les encuentra un caso.

`compactar_base`, `controlar_trabajo`, `reanalizar_codigo`, `resultado_pendiente`, `pastree_referencias`, `explicar_rutina`, `perfil_de_trabajo`, `usar`, `incorporacion`, `pastree_consultar`, `donde_va_esto`, `pastree_impacto`, `pastree_renombrar`, `perfiles_afectados`, `verificar_afirmacion`, `cancelar_comprobacion`, `ejecutar_script`, `fugas_de`, `pruebas_de`, `pureza_rutinas`, `cobertura_de_cambio`, `compilar_unidad`, `diff_semantico`, `pedir_revision`, `refactor_seguro`, `anotar`, `registrar_decision`, `importar_hallazgos`, `bom_corregir`, `secretos`, `bitacora`, `auditar_sesion`, `quien_edita`, `reclamar`, `recibir_repo`, `reindexar_en_pareja`, `tarea_cancelar`, `tarea_rechazar`, `consulta_lote`, `mensaje_de_commit`, `copia_aislada`, `reproducir_llamada`, `gugu_cerrar_sesion`, `gugu_entregar_sobre`, `gugu_validar_sobre`, `por_que_lento`
