# Apéndice A. ¿Qué uso cuando…? La chuleta

*Para cuando no recuerdas el nombre, solo la situación. Cada fila lleva el capítulo donde se explica.*

## Quiero encontrar algo

| Situación | Herramienta | Cap. |
|---|---|---|
| Sé una palabra que aparece en el código | `search_code` (las palabras, en la misma línea) | 4 |
| Sé el nombre, o parte | `search_code` o `buscar_firma` | 4, 5 |
| ¿Dónde se usa esto? | `find_usages`, `ejemplos_de_uso` | 5 |
| Quiero ver una rutina o un archivo | `leer_rutina`, `leer_archivo` | 5 |
| Sé lo que hace, no cómo se llama | `buscar_por_intencion`, `ask_code` (necesitan semántica) | 6 |
| ¿Qué herramienta uso para esto? | `catalogo` | 7, 33 |
| ¿Dónde se habló de esto? | `/buscar-todo` | 24 |
| Voy a empezar una tarea y no sé por dónde | `perfil_de_trabajo` con el contexto (`ajeno`, `legado`, `depurar`, `revisar`, `auditar`, `equipo`) | 33 |
| Sé el nombre de una herramienta, pero no la tengo cargada | `ayuda_herramienta` (sus parámetros) y `usar` (la ejecuta) | 33 |
| ¿Qué es esta unidad / carpeta? | `ficha_unidad`, `resumen_carpeta`, `glosario` | 7 |
| ¿Qué hace esta clase o rutina de Delphi? | `/ayuda-delphi`, o «Ayuda de Delphi» en el visor | 7 |
| ¿Cómo lo resolvieron otros? | `/proyectos-web` | 7 |
| Estoy en una consola, sin MCP | `mg buscar`, `mg usos`, `mg rutina` | 21 |

## Quiero entender un proyecto nuevo

| Situación | Herramienta | Cap. |
|---|---|---|
| La foto general | `proyecto_resumen`, `carnet_proyecto`, `tendencias` | 8 |
| Por dónde empezar a leer | `recorrido`, `puntos_entrada`, `pantallas` | 8 |
| Quién usa a quién | `unit_dependencies`, `camino`, `acoplamiento` | 9 |
| Las capas y los ciclos | `mapa_capas`, `capas`, `/dependencias` | 9 |
| La herencia de clases, y qué objeto guarda a otro | `arbol_clases`, `/relaciones` | 10 |
| Quién llama a quién | `diagrama_llamadas`, `/llamadas` | 10 |
| Qué tablas y datos toca | `tablas_sql`, `analizar_estructuras` | 11 |

## Voy a cambiar algo

| Situación | Herramienta | Cap. |
|---|---|---|
| ¿Qué puede romperse? | `antes_de_cambiar`, `impact`, `riesgo_cambio` | 12 |
| ¿Qué suele cambiar a la vez? | `cambios_juntos`, `capsula_ticket` | 12 |
| ¿Tiene pruebas? ¿Pasan? | `sin_prueba`, `pruebas_de_unidad`, `pruebas_de` | 13 |
| Necesito un esqueleto de tests | `esqueleto_tests` | 13 |
| ¿Alguien más lo está editando? | `quien_edita`, `reclamar` | 26 |

## Acabo de cambiar algo

| Situación | Herramienta | Cap. |
|---|---|---|
| ¿Está el índice al día? | `estado_indice`, `frescura`, `cambios_pendientes` | 3, 14 |
| ¿Compila? | `compilar_unidad` | 14 |
| ¿Qué rutinas he cambiado? | `diff_semantico` | 14 |
| ¿Rompí alguna llamada? | `aridad_llamadas`, `comprobar_cambio` | 14, 16 |
| No entiendo este error | `explicar_error` | 14 |
| ¿Puedo hacer commit? | `puerta_de_commit`, `informe_revision` | 14 |
| Quiero dejar el porqué | `registrar_decision`, `anotar` | 15 |

## Quiero limpiar

| Situación | Herramienta | Cap. |
|---|---|---|
| Código difícil o con olores | `codigo_dificil`, `anidamiento`, `unidades_dios`, `excepciones_vacias`, `bloques_comentados` | 16 |
| Los `with` que no se entienden | `/sentencias-with` | 16 |
| Lo repetido | `unidades_repetidas`, `constantes_repetidas`, `copias_entre_proyectos`, `/duplicados` | 17 |
| Lo muerto | `muertas_confianza`, luego `archivar_archivos` | 18 |
| Las reglas y los acentos | `reglas`, `bom_revisar`, `bom_corregir` | 19 |
| Que una capa no use a otra | `reglas-arquitectura.txt`, `/reglas-arquitectura` | 9, 19 |
| Un evento de formulario que apunta a un método borrado | `/pastree`, «Formulario» | 5 |
| Claves y contraseñas escritas en el código | `secretos` | 20 |
| Todo en una pasada | `auditoria_completa` | 20 |
| Mi propio informe, y qué ha cambiado desde el último | `/recetas` | 20 |

## ¿Qué han hecho mis agentes?

| Situación | Dónde | Cap. |
|---|---|---|
| No sé qué activar | `/asistente` | 21 |
| Poner los hooks en un proyecto | `/registrar-agentes` | 21 |
| Empiezo el día: ¿qué me toca? | `/atencion` | 23 |
| El agente ha terminado y quiero repasar | `/encargos` | 22 |
| ¿Qué lanzó exactamente, y cómo acabó? | `/bitacora` | 22 |
| Dice que las pruebas pasan | El encargo, «Lo que dijo y lo que se vio» | 23 |
| ¿Qué se hizo hoy, o esta semana? | `/mi-dia` | 23 |
| Salió mal: ¿qué pasaría si lo deshago? | El encargo, «Qué pasaría si se deshace» | 22 |
| ¿Cuántos tokens gastó? | El encargo, «Qué gastó» | 22 |
| Avísame si tocan esto | `/mis-reglas` | 19 |
| Este error me suena | `/fallos-repetidos` | 23 |
| ¿Por qué está así este archivo, o esta línea? | «Cómo se llegó aquí», o pulsa el número de línea | 24 |
| Que me avise en Delphi si un agente toca lo que tengo abierto | La extensión de Delphi | 24 |
| Que no publique ni borre sin mí | El freno | 25 |
| Que solo pueda leer | `/mcp?herramientas=lectura` | 21 |
| ¿Qué herramientas ha llamado? | `auditoria_mcp`, `auditar_sesion` | 25 |

## No estoy solo

| Situación | Herramienta | Cap. |
|---|---|---|
| Dos sesiones de IA en el mismo proyecto | `registrar_sesion`, `enviar`, `leer_buzon`, `reclamar` | 26 |
| Retomar o pasar el trabajo | `siguiente_paso`, `traspaso` | 26 |
| Otro ordenador | `parejas`, `estado_pareja`, `tarea_pedir` | 27 |
| Probar en otro entorno | `docker_estado`, tareas `docker-*` | 27 |
| Preguntar lo mismo a muchos archivos | `consulta_lote`, `consulta_vigencia` | 28 |
| Que dos sesiones se pasen mensajes verificables | el panel `/sobres-gugu`, `gugu_enviar_sobre`, `gugu_recibir_sobres`, `gugu_auditoria` (con `GuguLlm=1`) | 32 |

## Algo va mal

| Situación | Herramienta | Cap. |
|---|---|---|
| ¿Qué falla ahora? | `errores_recientes`, `diagnostico` | 3 |
| Va lento | `por_que_lento`, `perfil`, `bloqueos` | 33 |
| «Tiempo agotado» | `resultado_pendiente` | 3 |
| No aparece una herramienta | `catalogo` y `usar`; si tampoco, `modulos_activos` | 33 |
| Codex no anota nada | Aceptar sus hooks: *Settings > Hooks* | 21 |
| Un resultado parece viejo | `estado_indice` y `frescura` | 3 |
| He perdido la base, o temo perderla | `/copias` y la copia diaria | 25 |

Y la regla para todo lo de esta tabla: **si no encuentra algo que acabas de escribir, casi siempre está esperando una reindexación.**
