# Análisis de las herramientas MCP (2026-11-17)

Cruce de las 201 herramientas con su uso medido, su grupo, su riesgo, su fecha de alta y lo que ocupa su definición. Sirve para decidir qué ve un agente por defecto y qué queda detrás de una carga perezosa. Es un análisis fechado, no un documento generado: las cifras son las del servidor en marcha el 2026-11-17.

## 1. De dónde salen los datos

- **Uso:** `uso_herramientas` (llamadas y fecha de la última). La primera fecha registrada es el 2026-10-24. No se ha comprobado si el contador cubre a todos los clientes ni si se reinició alguna vez.
- **Grupo, riesgo y confirmación:** las fichas de `MiGuguel.Nucleo.Herramientas.pas`.
- **Fecha de alta:** primer commit en que aparece el nombre entre comillas en `src\Web` o `src\Nucleo`. El repositorio empieza el 2026-10-20: las del 22 de octubre pueden ser anteriores.
- **Tamaño:** lo que devuelve `tools/list` por herramienta (nombre, descripción, esquema y `_meta`), en caracteres. Los tokens son una estimación a 4 caracteres por token, no una medida.

## 2. Cifras

| Medida | Valor |
|---|---|
| Herramientas | 201, en 5 páginas de `tools/list` |
| Tamaño de la lista completa | 178 026 caracteres (unos 44 000 tokens estimados) |
| De eso, descripciones | 45 265 caracteres; el resto son esquemas y `_meta` |
| Solo los nombres | 2964 caracteres |
| Llamadas registradas | 1688 |
| Herramientas usadas alguna vez | 119 |
| Nunca usadas | 82: 45 existen desde octubre o primeros de noviembre y 37 se crearon desde el 2026-11-06 |
| Las cuatro más usadas | `unit_dependencies` 497, `leer_archivo` 405, `estado_indice` 136 y `search_code` 57: el 64 % de todas las llamadas |
| Usadas 1 o 2 veces | 50 |

Además, `uso_herramientas` conserva una llamada a `nada_asi`, que ya no existe en el código.

### Por grupo

| Grupo | Herramientas | Usadas | Llamadas | Tamaño |
|---|---|---|---|---|
| `calidad` | 86 | 52 | 207 | 77 464 |
| `revision` | 38 | 24 | 88 | 30 714 |
| `basico` | 25 | 21 | 1183 | 22 084 |
| `equipo` | 21 | 9 | 99 | 14 748 |
| `coordinacion` | 10 | 4 | 67 | 9 102 |
| `gugullm` | 8 | 5 | 33 | 8 501 |
| `ia` | 6 | 2 | 7 | 6 111 |
| `pastree` | 4 | 0 | 0 | 6 228 |
| `documentacion` | 2 | 2 | 3 | 1 237 |
| `atlas` | 1 | 0 | 0 | 1 837 |

`basico` tiene 25 herramientas y el 70 % de las llamadas. `calidad` tiene 86 y el 12 %.

## 3. Lo que se ve

1. **Lo que se usa es leer y situarse**: dependencias, leer un archivo, estado del índice y buscar. Lo demás es ocasional.
2. **Las 37 nuevas no han tenido ocasión**: se crearon cuando el uso ya había caído (casi ninguna llamada posterior al 2026-11-06). Su cero no dice que sobren; dice que nadie las encuentra.
3. **Las 45 antiguas sin uso sí son candidatas a revisión**: llevan disponibles desde las semanas de más actividad.
4. **El coste está en los esquemas, no en los nombres**: la lista entera ocupa 60 veces más que los 201 nombres. Un cliente que la cargue entera gasta del orden de 45 000 tokens antes de empezar; uno que solo reciba los nombres (Claude Code) no sabe para qué sirve cada una.
5. **Fusionar con un parámetro `accion` tiene un coste**: el riesgo y la confirmación van por herramienta. Una herramienta `tarea(accion)` mezclaría `tarea_estado_pareja` (lectura) con `tarea_pedir` (riesgo crítico, confirmación humana). Ocultar es más barato y más seguro que fusionar.

## 4. Familias que se solapan

Herramientas que responden a preguntas parecidas. No se propone fusionarlas (punto 5 de arriba), sino que una sola sea la entrada y las demás queden detrás.

| Familia | Herramientas | Entrada propuesta |
|---|---|---|
| Antes de cambiar | impact, impacto_cambios, riesgo_cambio, antes_de_cambiar, plan_de_cambio, cobertura_de_cambio, perfiles_afectados, donde_va_esto | `antes_de_cambiar` |
| Situarse al empezar | contexto_inicial, contexto_de_sesion, proyecto_resumen, carnet_proyecto, incorporacion, siguiente_paso, traspaso, cuaderno_sesion | `contexto_inicial` |
| ¿Está al día el índice? | estado_indice, frescura, cambios_pendientes, estado_de_cambios, consulta_vigencia, prever_indexacion | `estado_indice` |
| Olores de código | anidamiento, codigo_dificil, excepciones_vacias, bloques_comentados, constantes_repetidas, nombres_mejorables, mezcla_indentacion, cadenas_heredadas, unidades_dios, acoplamiento, usos_sin_usar, aridad_llamadas, secretos, muertas_confianza | `hallazgos` (sin comprobar cuáles de estos detectores alimentan ya el índice de hallazgos) |
| Pruebas | sin_prueba, cobertura_tests, pruebas_de, pruebas_de_unidad, pruebas_solo_aqui, esqueleto_tests, plantilla_test, registrar_pruebas | `pruebas_de` |
| Revisión de un cambio | informe_revision, enlace_revision, preguntas_revision, pedir_revision, consenso_revision, auditar_cambios, resumen_de_cambios, diff_semantico, ver_diff, puerta_de_commit | `puerta_de_commit` |
| Duplicados | unidades_repetidas, unidades_mismos_usos, copias_entre_proyectos, suma_unidades_valorar, reutilizable | `catalogo` |
| Parejas y tareas | las 21 del grupo `equipo` | `catalogo`; solo interesan con otro MiGuguel en la red |
| Buzón | registrar_sesion, enviar, leer_buzon, participantes, reclamar, quien_edita, suscribir, desuscribir, suscripciones, pedir_revision | `catalogo`; solo interesan con varias sesiones a la vez |

## 5. Propuesta: juego esencial y carga perezosa

**Siempre visibles (16 de las actuales, 16 493 caracteres, el 9 % de la lista):**

| Momento | Herramientas |
|---|---|
| No sé qué usar | `catalogo` |
| Situarse | `contexto_inicial`, `estado_indice` |
| Buscar y leer | `search_code`, `find_usages`, `leer_archivo`, `leer_rutina`, `unit_dependencies`, `ficha_unidad` |
| Antes de cambiar | `antes_de_cambiar`, `impact` |
| Después de cambiar | `compilar_unidad`, `pruebas_de`, `puerta_de_commit` |
| Cuando algo falla | `explicar_error`, `hallazgos` |

**Dos nuevas:** `ayuda_herramienta(nombre)`, que devuelve la descripción completa, los parámetros, el riesgo y un ejemplo de una herramienta oculta; y `usar(herramienta, argumentos)`, que la ejecuta pasando por la misma ficha de riesgo, la misma confirmación y la misma auditoría.

**Las otras 185** siguen existiendo y se llega a ellas por `catalogo` → `ayuda_herramienta` → `usar`.

Criterio de la lista: trece de las dieciséis tienen uso o son la entrada de una familia; `compilar_unidad`, `pruebas_de` y `puerta_de_commit` casi no tienen uso todavía, pero son las que cierran el ciclo de un cambio y hoy se sustituyen por scripts lanzados a mano. Es una propuesta para discutir.

**Lo que hay que decidir antes de implementar:**

1. La lista de esenciales (quitar, añadir).
2. Si el perfil esencial es el valor por defecto o se elige con una clave (propuesta: clave nueva, y por defecto todo como hoy hasta medirlo dos semanas).
3. Si el buzón (`registrar_sesion`, `enviar`, `leer_buzon`) entra en las esenciales: las instrucciones del servidor piden registrarse al empezar.
4. Qué se hace con las antiguas sin uso (tabla de abajo, «revisar»).

## 6. Tabla completa

Propuesta: **esencial**, **oculta** (detrás de `usar`), o **revisar** (sin uso desde octubre: decidir si se retira).

| Propuesta | Cuántas |
|---|---|
| oculta | 57 |
| oculta (uso ocasional) | 48 |
| oculta (nueva, sin ocasión de uso) | 35 |
| revisar: sin uso desde octubre | 30 |
| esencial | 16 |
| oculta (operación o emergencia) | 15 |

| Herramienta | Grupo | Riesgo | Alta | Llamadas | Última | Tamaño | Propuesta |
|---|---|---|---|---|---|---|---|
| `unit_dependencies` | basico | low | 2026-10-20 | 497 | 2026-10-28 | 857 | esencial |
| `leer_archivo` | basico | low | 2026-10-22 | 405 | 2026-11-06 | 1024 | esencial |
| `estado_indice` | basico | low | 2026-10-22 | 136 | 2026-11-05 | 948 | esencial |
| `search_code` | basico | low | 2026-10-20 | 57 | 2026-11-05 | 1619 | esencial |
| `find_usages` | basico | low | 2026-10-20 | 11 | 2026-10-31 | 1092 | esencial |
| `hallazgos` | calidad | low | 2026-11-02 | 10 | 2026-11-05 | 1686 | esencial |
| `leer_rutina` | basico | low | 2026-10-22 | 7 | 2026-10-30 | 793 | esencial |
| `ficha_unidad` | basico | low | 2026-10-22 | 5 | 2026-11-05 | 754 | esencial |
| `contexto_inicial` | revision | low | 2026-10-22 | 5 | 2026-11-02 | 670 | esencial |
| `catalogo` | basico | low | 2026-10-26 | 4 | 2026-10-31 | 1346 | esencial |
| `impact` | basico | low | 2026-10-22 | 4 | 2026-10-25 | 715 | esencial |
| `explicar_error` | calidad | low | 2026-10-29 | 3 | 2026-10-31 | 652 | esencial |
| `antes_de_cambiar` | revision | low | 2026-10-22 | 2 | 2026-10-31 | 811 | esencial |
| `puerta_de_commit` | revision | low | 2026-10-26 | 1 | 2026-10-29 | 803 | esencial |
| `compilar_unidad` | calidad | high | 2026-11-13 | 0 | — | 1404 | esencial |
| `pruebas_de` | calidad | high | 2026-11-12 | 0 | — | 1319 | esencial |
| `tarea_estado_pareja` | equipo | low | 2026-10-30 | 39 | 2026-11-03 | 834 | oculta |
| `leer_buzon` | coordinacion | medium | 2026-10-22 | 36 | 2026-11-03 | 977 | oculta |
| `tarea_pedir` | equipo | critical | 2026-10-30 | 33 | 2026-11-03 | 1028 | oculta |
| `marcar_hallazgo` | calidad | medium | 2026-11-02 | 21 | 2026-11-02 | 906 | oculta |
| `archivar_archivos` | calidad | critical | 2026-10-25 | 20 | 2026-10-28 | 1832 | oculta |
| `enviar` | coordinacion | critical | 2026-10-22 | 17 | 2026-11-03 | 1754 | oculta |
| `reindexar_trabajo` | basico | medium | 2026-10-22 | 16 | 2026-11-03 | 850 | oculta |
| `gugu_sesiones` | gugullm | low | 2026-11-02 | 16 | 2026-11-03 | 639 | oculta |
| `camino` | basico | low | 2026-10-22 | 15 | 2026-10-28 | 906 | oculta |
| `carnet_proyecto` | revision | low | 2026-10-22 | 11 | 2026-11-03 | 599 | oculta |
| `gugu_recibir_sobres` | gugullm | medium | 2026-11-02 | 10 | 2026-11-03 | 1186 | oculta |
| `analizar_hallazgos` | calidad | medium | 2026-11-02 | 9 | 2026-11-02 | 2071 | oculta |
| `unidades_dios` | calidad | low | 2026-10-22 | 9 | 2026-10-29 | 728 | oculta |
| `estado_pareja` | equipo | low | 2026-10-22 | 9 | 2026-11-03 | 735 | oculta |
| `buscar_firma` | basico | low | 2026-10-22 | 8 | 2026-11-03 | 1260 | oculta |
| `arbol_clases` | calidad | low | 2026-10-29 | 8 | 2026-10-31 | 715 | oculta |
| `sin_prueba` | calidad | low | 2026-10-22 | 8 | 2026-10-29 | 736 | oculta |
| `uso_herramientas` | calidad | low | 2026-10-22 | 8 | 2026-11-17 | 513 | oculta |
| `participantes` | coordinacion | low | 2026-10-22 | 8 | 2026-11-03 | 588 | oculta |
| `mapa_capas` | revision | low | 2026-10-22 | 8 | 2026-10-28 | 647 | oculta |
| `tuguguel_estado` | basico | low | 2026-10-29 | 7 | 2026-11-05 | 589 | oculta |
| `cambios_pendientes` | revision | low | 2026-10-22 | 7 | 2026-10-29 | 643 | oculta |
| `proyecto_resumen` | revision | low | 2026-10-22 | 7 | 2026-11-03 | 768 | oculta |
| `acoplamiento` | calidad | low | 2026-10-22 | 6 | 2026-10-28 | 923 | oculta |
| `errores_recientes` | calidad | low | 2026-10-23 | 6 | 2026-11-05 | 794 | oculta |
| `muertas_confianza` | calidad | low | 2026-10-22 | 6 | 2026-10-28 | 841 | oculta |
| `registrar_sesion` | coordinacion | medium | 2026-10-26 | 6 | 2026-11-03 | 1550 | oculta |
| `glosario` | revision | low | 2026-10-22 | 6 | 2026-10-25 | 678 | oculta |
| `analizar_estructuras` | calidad | low | 2026-10-30 | 5 | 2026-11-01 | 854 | oculta |
| `frescura` | calidad | low | 2026-10-22 | 5 | 2026-10-28 | 744 | oculta |
| `limpiar_historial_resumenes` | calidad | critical | 2026-10-29 | 5 | 2026-10-28 | 791 | oculta |
| `tareas_pendientes` | equipo | low | 2026-10-30 | 5 | 2026-11-01 | 499 | oculta |
| `recorrido` | revision | low | 2026-10-22 | 5 | 2026-10-29 | 739 | oculta |
| `riesgo_cambio` | revision | low | 2026-10-22 | 5 | 2026-10-25 | 716 | oculta |
| `aridad_llamadas` | calidad | low | 2026-10-22 | 4 | 2026-10-31 | 793 | oculta |
| `bloques_comentados` | calidad | low | 2026-10-22 | 4 | 2026-10-28 | 722 | oculta |
| `cobertura_tests` | calidad | low | 2026-10-22 | 4 | 2026-10-28 | 734 | oculta |
| `codigo_dificil` | calidad | low | 2026-10-22 | 4 | 2026-10-27 | 853 | oculta |
| `estado_comprobacion` | calidad | low | 2026-10-26 | 4 | 2026-10-26 | 689 | oculta |
| `excepciones_vacias` | calidad | low | 2026-10-22 | 4 | 2026-10-27 | 795 | oculta |
| `prompts_listar` | calidad | low | 2026-10-25 | 4 | 2026-11-01 | 565 | oculta |
| `resumen_carpeta` | calidad | low | 2026-10-23 | 4 | 2026-11-03 | 834 | oculta |
| `docker_de_pareja` | equipo | low | 2026-10-30 | 4 | 2026-11-03 | 578 | oculta |
| `buscar_por_intencion` | ia | low | 2026-10-22 | 4 | 2026-10-31 | 1430 | oculta |
| `capas` | revision | low | 2026-10-22 | 4 | 2026-10-26 | 705 | oculta |
| `ejemplos_de_uso` | revision | low | 2026-10-22 | 4 | 2026-10-25 | 765 | oculta |
| `rastro_rutina` | revision | low | 2026-10-22 | 4 | 2026-10-25 | 741 | oculta |
| `reglas` | revision | low | 2026-10-22 | 4 | 2026-10-26 | 733 | oculta |
| `diagnostico` | basico | low | 2026-10-24 | 3 | 2026-10-26 | 598 | oculta |
| `comprobar_proyecto` | calidad | high | 2026-10-26 | 3 | 2026-10-26 | 1133 | oculta |
| `configuracion_trabajo` | calidad | low | 2026-10-29 | 3 | 2026-11-03 | 767 | oculta |
| `modelos_makerai` | calidad | low | 2026-10-25 | 3 | 2026-10-24 | 874 | oculta |
| `docker_estado` | equipo | low | 2026-10-30 | 3 | 2026-10-31 | 582 | oculta |
| `repos_de_pareja` | equipo | low | 2026-10-30 | 3 | 2026-11-03 | 596 | oculta |
| `gugu_auditoria` | gugullm | low | 2026-11-02 | 3 | 2026-11-03 | 1052 | oculta |
| `ask_code` | ia | low | 2026-10-20 | 3 | 2026-10-28 | 982 | oculta |
| `cambios_juntos` | revision | low | 2026-10-22 | 3 | 2026-11-05 | 675 | oculta |
| `tuguguel_proyectos` | basico | low | 2026-10-29 | 2 | 2026-11-05 | 472 | oculta (uso ocasional) |
| `anidamiento` | calidad | low | 2026-10-22 | 2 | 2026-10-26 | 725 | oculta (uso ocasional) |
| `auditoria_completa` | calidad | low | 2026-10-29 | 2 | 2026-11-03 | 959 | oculta (uso ocasional) |
| `comprobar_cambio` | calidad | low | 2026-10-22 | 2 | 2026-10-28 | 824 | oculta (uso ocasional) |
| `constantes_repetidas` | calidad | low | 2026-10-22 | 2 | 2026-10-26 | 827 | oculta (uso ocasional) |
| `consulta_vigencia` | calidad | low | 2026-10-25 | 2 | 2026-11-01 | 762 | oculta (uso ocasional) |
| `esqueleto_tests` | calidad | low | 2026-10-22 | 2 | 2026-10-25 | 683 | oculta (uso ocasional) |
| `impacto_cambios` | calidad | low | 2026-10-25 | 2 | 2026-10-25 | 754 | oculta (uso ocasional) |
| `nombres_mejorables` | calidad | low | 2026-10-22 | 2 | 2026-10-26 | 743 | oculta (uso ocasional) |
| `prever_indexacion` | calidad | low | 2026-10-22 | 2 | 2026-10-28 | 582 | oculta (uso ocasional) |
| `tablas_sql` | calidad | low | 2026-10-22 | 2 | 2026-11-01 | 573 | oculta (uso ocasional) |
| `tendencias` | calidad | low | 2026-10-22 | 2 | 2026-11-01 | 657 | oculta (uso ocasional) |
| `documentacion_huerfana` | documentacion | low | 2026-10-22 | 2 | 2026-10-31 | 628 | oculta (uso ocasional) |
| `parejas` | equipo | low | 2026-10-22 | 2 | 2026-10-30 | 493 | oculta (uso ocasional) |
| `gugu_abrir_sesion` | gugullm | medium | 2026-11-02 | 2 | 2026-11-03 | 1227 | oculta (uso ocasional) |
| `gugu_enviar_sobre` | gugullm | critical | 2026-11-02 | 2 | 2026-11-03 | 1746 | oculta (uso ocasional) |
| `capsula_ticket` | revision | low | 2026-10-22 | 2 | 2026-10-31 | 761 | oculta (uso ocasional) |
| `cuaderno_sesion` | revision | low | 2026-10-22 | 2 | 2026-10-30 | 734 | oculta (uso ocasional) |
| `reutilizable` | revision | low | 2026-10-22 | 2 | 2026-10-31 | 640 | oculta (uso ocasional) |
| `bloqueos` | basico | low | 2026-10-24 | 1 | 2026-10-24 | 670 | oculta (uso ocasional) |
| `modulos_activos` | basico | low | 2026-10-22 | 1 | 2026-10-30 | 559 | oculta (uso ocasional) |
| `notas_de_codigo` | basico | low | 2026-10-22 | 1 | 2026-10-31 | 867 | oculta (uso ocasional) |
| `perfil` | basico | low | 2026-10-24 | 1 | 2026-10-24 | 696 | oculta (uso ocasional) |
| `tuguguel_compilar` | basico | high | 2026-10-29 | 1 | 2026-10-28 | 601 | oculta (uso ocasional) |
| `tuguguel_crear` | basico | medium | 2026-10-29 | 1 | 2026-10-28 | 1233 | oculta (uso ocasional) |
| `atajos_busqueda` | calidad | low | 2026-10-22 | 1 | 2026-10-31 | 616 | oculta (uso ocasional) |
| `bom_revisar` | calidad | low | 2026-10-25 | 1 | 2026-10-24 | 593 | oculta (uso ocasional) |
| `cadenas_heredadas` | calidad | low | 2026-10-22 | 1 | 2026-10-27 | 724 | oculta (uso ocasional) |
| `comparar_trabajos` | calidad | low | 2026-10-22 | 1 | 2026-11-06 | 849 | oculta (uso ocasional) |
| `copias_entre_proyectos` | calidad | low | 2026-10-22 | 1 | 2026-10-31 | 734 | oculta (uso ocasional) |
| `desarchivar_archivos` | calidad | critical | 2026-10-25 | 1 | 2026-10-26 | 1123 | oculta (uso ocasional) |
| `mezcla_indentacion` | calidad | low | 2026-10-22 | 1 | 2026-10-25 | 695 | oculta (uso ocasional) |
| `pantallas` | calidad | low | 2026-10-22 | 1 | 2026-10-25 | 605 | oculta (uso ocasional) |
| `pruebas_de_unidad` | calidad | low | 2026-10-22 | 1 | 2026-10-31 | 669 | oculta (uso ocasional) |
| `puntos_entrada` | calidad | low | 2026-10-22 | 1 | 2026-10-25 | 834 | oculta (uso ocasional) |
| `siguiente_paso` | calidad | low | 2026-10-29 | 1 | 2026-10-29 | 618 | oculta (uso ocasional) |
| `traspaso` | calidad | low | 2026-10-29 | 1 | 2026-10-30 | 617 | oculta (uso ocasional) |
| `unidades_fuera_de_lugar` | calidad | low | 2026-10-29 | 1 | 2026-10-28 | 628 | oculta (uso ocasional) |
| `unidades_repetidas` | calidad | low | 2026-10-25 | 1 | 2026-10-28 | 759 | oculta (uso ocasional) |
| `verificar_esquema` | calidad | low | 2026-10-22 | 1 | 2026-10-31 | 534 | oculta (uso ocasional) |
| `documentacion_arquitectura` | documentacion | low | 2026-10-22 | 1 | 2026-10-31 | 609 | oculta (uso ocasional) |
| `tarea_aprobar` | equipo | critical | 2026-10-30 | 1 | 2026-10-31 | 826 | oculta (uso ocasional) |
| `decisiones_de` | revision | low | 2026-10-22 | 1 | 2026-10-31 | 564 | oculta (uso ocasional) |
| `diagrama_llamadas` | revision | low | 2026-10-22 | 1 | 2026-10-31 | 863 | oculta (uso ocasional) |
| `enlace_revision` | revision | critical | 2026-10-22 | 1 | 2026-10-31 | 813 | oculta (uso ocasional) |
| `informe_revision` | revision | low | 2026-10-22 | 1 | 2026-10-29 | 659 | oculta (uso ocasional) |
| `preguntas_revision` | revision | low | 2026-10-22 | 1 | 2026-10-31 | 776 | oculta (uso ocasional) |
| `resumen_semanal` | revision | low | 2026-10-22 | 1 | 2026-10-31 | 583 | oculta (uso ocasional) |
| `atlas_revisar` | atlas | high | 2026-11-16 | 0 | — | 1837 | oculta (nueva, sin ocasión de uso) |
| `compactar_base` | basico | high | 2026-10-22 | 0 | — | 727 | oculta (operación o emergencia) |
| `controlar_trabajo` | basico | high | 2026-11-02 | 0 | — | 1108 | oculta (operación o emergencia) |
| `particionar` | basico | low | 2026-10-22 | 0 | — | 668 | revisar: sin uso desde octubre |
| `por_que_lento` | basico | low | 2026-11-14 | 0 | — | 1132 | oculta (nueva, sin ocasión de uso) |
| `auditar_sesion` | calidad | low | 2026-11-10 | 0 | — | 1006 | oculta (nueva, sin ocasión de uso) |
| `auditoria_mcp` | calidad | low | 2026-11-03 | 0 | — | 1057 | oculta (operación o emergencia) |
| `bom_corregir` | calidad | critical | 2026-10-25 | 0 | — | 944 | oculta (operación o emergencia) |
| `cancelar_comprobacion` | calidad | medium | 2026-10-26 | 0 | — | 601 | oculta (operación o emergencia) |
| `codificacion_de` | calidad | low | 2026-11-13 | 0 | — | 766 | oculta (nueva, sin ocasión de uso) |
| `consenso_revision` | calidad | low | 2026-11-10 | 0 | — | 850 | oculta (nueva, sin ocasión de uso) |
| `consulta_lote` | calidad | medium | 2026-10-25 | 0 | — | 1160 | revisar: sin uso desde octubre |
| `consulta_lote_grafo` | calidad | medium | 2026-10-25 | 0 | — | 1377 | revisar: sin uso desde octubre |
| `copia_aislada` | calidad | critical | 2026-11-12 | 0 | — | 1445 | oculta (nueva, sin ocasión de uso) |
| `ejecutar_script` | calidad | critical | 2026-11-02 | 0 | — | 1631 | oculta (operación o emergencia) |
| `estado_de_cambios` | calidad | low | 2026-11-12 | 0 | — | 805 | oculta (nueva, sin ocasión de uso) |
| `etiquetas_tecnologia` | calidad | low | 2026-10-22 | 0 | — | 684 | revisar: sin uso desde octubre |
| `evaluar_modelos` | calidad | medium | 2026-11-02 | 0 | — | 2031 | oculta (operación o emergencia) |
| `explicar_rutina` | calidad | low | 2026-11-10 | 0 | — | 787 | oculta (nueva, sin ocasión de uso) |
| `fugas_de` | calidad | high | 2026-11-14 | 0 | — | 1372 | oculta (nueva, sin ocasión de uso) |
| `incorporacion` | calidad | low | 2026-11-10 | 0 | — | 626 | oculta (nueva, sin ocasión de uso) |
| `inventario_migracion` | calidad | low | 2026-11-10 | 0 | — | 664 | oculta (nueva, sin ocasión de uso) |
| `perfiles_afectados` | calidad | low | 2026-11-13 | 0 | — | 1136 | oculta (nueva, sin ocasión de uso) |
| `plantilla_test` | calidad | low | 2026-11-10 | 0 | — | 775 | oculta (nueva, sin ocasión de uso) |
| `prompts_crear` | calidad | medium | 2026-10-30 | 0 | — | 862 | revisar: sin uso desde octubre |
| `prompts_exportar` | calidad | medium | 2026-10-25 | 0 | — | 578 | revisar: sin uso desde octubre |
| `pruebas_solo_aqui` | calidad | low | 2026-10-22 | 0 | — | 623 | revisar: sin uso desde octubre |
| `pureza_rutinas` | calidad | medium | 2026-11-04 | 0 | — | 1799 | revisar: sin uso desde octubre |
| `reanalizar_codigo` | calidad | medium | 2026-10-29 | 0 | — | 761 | oculta (operación o emergencia) |
| `refactor_seguro` | calidad | critical | 2026-11-14 | 0 | — | 2019 | oculta (nueva, sin ocasión de uso) |
| `registrar_pruebas` | calidad | medium | 2026-10-22 | 0 | — | 784 | revisar: sin uso desde octubre |
| `reglas_propias` | calidad | low | 2026-11-10 | 0 | — | 636 | oculta (nueva, sin ocasión de uso) |
| `reproducir_llamada` | calidad | low | 2026-11-14 | 0 | — | 1354 | oculta (nueva, sin ocasión de uso) |
| `secretos` | calidad | low | 2026-11-10 | 0 | — | 657 | oculta (nueva, sin ocasión de uso) |
| `suma_unidades_valorar` | calidad | low | 2026-11-10 | 0 | — | 789 | oculta (nueva, sin ocasión de uso) |
| `unidades_mismos_usos` | calidad | low | 2026-11-10 | 0 | — | 897 | oculta (nueva, sin ocasión de uso) |
| `usos_sin_usar` | calidad | low | 2026-11-04 | 0 | — | 1033 | revisar: sin uso desde octubre |
| `desuscribir` | coordinacion | high | 2026-10-22 | 0 | — | 619 | revisar: sin uso desde octubre |
| `pedir_revision` | coordinacion | medium | 2026-10-29 | 0 | — | 936 | revisar: sin uso desde octubre |
| `quien_edita` | coordinacion | low | 2026-10-22 | 0 | — | 701 | revisar: sin uso desde octubre |
| `reclamar` | coordinacion | medium | 2026-10-22 | 0 | — | 742 | revisar: sin uso desde octubre |
| `suscribir` | coordinacion | medium | 2026-10-22 | 0 | — | 711 | revisar: sin uso desde octubre |
| `suscripciones` | coordinacion | low | 2026-10-22 | 0 | — | 524 | revisar: sin uso desde octubre |
| `avisos_parejas` | equipo | medium | 2026-10-22 | 0 | — | 531 | revisar: sin uso desde octubre |
| `buscar_en_parejas` | equipo | low | 2026-10-22 | 0 | — | 726 | revisar: sin uso desde octubre |
| `comparar_parejas` | equipo | low | 2026-10-22 | 0 | — | 671 | revisar: sin uso desde octubre |
| `donde_indexar` | equipo | low | 2026-10-22 | 0 | — | 585 | revisar: sin uso desde octubre |
| `errores_de_pareja` | equipo | low | 2026-10-23 | 0 | — | 915 | revisar: sin uso desde octubre |
| `frescura_parejas` | equipo | low | 2026-10-22 | 0 | — | 628 | revisar: sin uso desde octubre |
| `recibir_repo` | equipo | critical | 2026-10-30 | 0 | — | 742 | oculta (operación o emergencia) |
| `reindexar_en_pareja` | equipo | critical | 2026-10-22 | 0 | — | 697 | oculta (operación o emergencia) |
| `resumen_en_pareja` | equipo | low | 2026-10-23 | 0 | — | 853 | revisar: sin uso desde octubre |
| `riesgo_en_pareja` | equipo | low | 2026-10-22 | 0 | — | 700 | revisar: sin uso desde octubre |
| `tarea_cancelar` | equipo | high | 2026-10-30 | 0 | — | 975 | oculta (operación o emergencia) |
| `tarea_rechazar` | equipo | medium | 2026-10-30 | 0 | — | 554 | oculta (operación o emergencia) |
| `gugu_cerrar_sesion` | gugullm | medium | 2026-11-02 | 0 | — | 811 | oculta (operación o emergencia) |
| `gugu_entregar_sobre` | gugullm | critical | 2026-11-02 | 0 | — | 919 | oculta (operación o emergencia) |
| `gugu_validar_sobre` | gugullm | low | 2026-11-02 | 0 | — | 921 | oculta (operación o emergencia) |
| `auditar_cambios` | ia | medium | 2026-10-22 | 0 | — | 725 | revisar: sin uso desde octubre |
| `mensaje_de_commit` | ia | low | 2026-11-14 | 0 | — | 859 | oculta (nueva, sin ocasión de uso) |
| `resumen_de_cambios` | ia | low | 2026-11-14 | 0 | — | 901 | oculta (nueva, sin ocasión de uso) |
| `triaje_ia` | ia | low | 2026-11-14 | 0 | — | 1214 | oculta (nueva, sin ocasión de uso) |
| `pastree_consultar` | pastree | high | 2026-11-16 | 0 | — | 1389 | oculta (nueva, sin ocasión de uso) |
| `pastree_impacto` | pastree | high | 2026-11-16 | 0 | — | 1623 | oculta (nueva, sin ocasión de uso) |
| `pastree_referencias` | pastree | high | 2026-11-16 | 0 | — | 1558 | oculta (nueva, sin ocasión de uso) |
| `pastree_renombrar` | pastree | high | 2026-11-16 | 0 | — | 1658 | oculta (nueva, sin ocasión de uso) |
| `anotar` | revision | medium | 2026-10-22 | 0 | — | 960 | revisar: sin uso desde octubre |
| `banco_busqueda` | revision | medium | 2026-11-14 | 0 | — | 1257 | oculta (nueva, sin ocasión de uso) |
| `cobertura_de_cambio` | revision | low | 2026-11-14 | 0 | — | 1222 | oculta (nueva, sin ocasión de uso) |
| `contexto_de_sesion` | revision | low | 2026-11-14 | 0 | — | 929 | oculta (nueva, sin ocasión de uso) |
| `decisiones_abiertas` | revision | low | 2026-11-14 | 0 | — | 956 | oculta (nueva, sin ocasión de uso) |
| `diff_semantico` | revision | low | 2026-11-14 | 0 | — | 1186 | oculta (nueva, sin ocasión de uso) |
| `donde_va_esto` | revision | low | 2026-11-14 | 0 | — | 1106 | oculta (nueva, sin ocasión de uso) |
| `exportar_conocimiento` | revision | low | 2026-10-22 | 0 | — | 603 | revisar: sin uso desde octubre |
| `falsos_positivos_de` | revision | low | 2026-11-13 | 0 | — | 819 | oculta (nueva, sin ocasión de uso) |
| `importar_conocimiento` | revision | medium | 2026-10-22 | 0 | — | 732 | revisar: sin uso desde octubre |
| `plan_de_cambio` | revision | low | 2026-11-14 | 0 | — | 1200 | oculta (nueva, sin ocasión de uso) |
| `registrar_decision` | revision | medium | 2026-10-22 | 0 | — | 1014 | revisar: sin uso desde octubre |
| `ver_diff` | revision | low | 2026-10-22 | 0 | — | 688 | revisar: sin uso desde octubre |
| `verificar_afirmacion` | revision | low | 2026-11-14 | 0 | — | 956 | oculta (nueva, sin ocasión de uso) |

---

Copyright: Antonio Alcazar Ruiz 2026

## 7. Poda hecha el 2026-11-18 (A4)

**Datos.** 204 herramientas; 124 con alguna llamada y 80 sin ninguna desde el 2026-10-24. La mayor parte de las llamadas es anterior al 2026-11-06, así que el cero de las más nuevas no dice que sobren. Por eso no se podó por «cero llamadas» a secas.

**Qué no se hizo y por qué.**
- **No se fusionó nada** con un parámetro `accion`: el riesgo y la confirmación van por herramienta (punto 5 de arriba) y `McpHerramientas=esenciales` ya deja ver solo 22.
- **No se tocaron** las de operación o emergencia aunque no se hayan llamado (`controlar_trabajo`, `compactar_base`, `por_que_lento`, `cancelar_comprobacion`, `tarea_cancelar`, `fugas_de`, `copia_aislada`, `bom_corregir`, `recibir_repo`...), ni las nuevas para agentes (`plan_de_cambio`, `refactor_seguro`, `verificar_afirmacion`, `diff_semantico`, `compilar_unidad`, `pruebas_de`...), ni las de parejas y coordinación: solo valen con otro MiGuguel o con varias sesiones, y su uso es cero porque hoy no hay.

**Qué se retiró (7).** Las que, además de no tener llamadas, repiten lo que cubre otra que sí se usa o solo servían a una función sin uso:

| Retirada | La cubre |
|---|---|
| `ver_diff` | `diff_semantico` (por rutina) y `git diff` |
| `etiquetas_tecnologia` | `unit_dependencies` |
| `consulta_lote_grafo` | `consulta_lote` (mismo resultado, otro orquestador) |
| `pruebas_solo_aqui` y `registrar_pruebas` | nada: comparar fallos entre parejas se hace a mano |
| `usos_sin_usar` | `atlas_revisar` (unused-uses) y `tools\comprobar-uses-compilador.ps1` |
| `plantilla_test` | `esqueleto_tests` |

Su código está en `archivo\herramientas-retiradas\` (un archivo por herramienta y un `LEEME.txt` con cómo recuperarlas). Solo se quitó la capa MCP (lista, despacho, función manejadora, ficha y prueba); la lógica de abajo (`TUsesSinUsar`, `TPlantillaTest`, `TRedPruebas`, etiquetas) sigue en `src\` porque la usan otras cosas (los detectores de hallazgos, la página de GuGu) o quedó para otra ronda. Nada se borra de git.

**Efectos.** 197 herramientas (cifras de `README.md`, `AGENTS.md` y `CLIENTES_MCP.md` al día), 1737 pruebas (se quitó la de `registrar_pruebas`), y en `evaluacion\catalogo.json` se quitaron los nombres retirados de los «valen» de tres tareas (no se tocó ninguna otra cosa del banco).

**Para volver a medir.** Con la skill `usar-miguguel` en uso, mirar `uso_herramientas por=semana` hacia el 2026-12-02 y decidir con dos semanas de datos sobre las que quedan sin llamadas: las 73 restantes.

### 7.1 Segunda poda (2026-11-22)

**Datos.** 198 herramientas y 73 sin ninguna llamada desde el 2026-10-24 (auditoría del servidor real; no cuenta las copias aisladas). La evaluación de conjunto (`EVALUACION_HONESTA_2026-11.md`) concluyó que tener tantas a la vista empeora la elección del agente.

**Criterio.** Cero llamadas **y** además una de estas: otra herramienta o una página web hace lo mismo; la función entera no se usa (suscripciones, consultas de solo lectura entre parejas); o depende de un modelo local pequeño que la evaluación midió como poco fiable. Como en la primera ronda, se quitó solo la capa MCP (entrada, despacho, manejador y ficha); la lógica de abajo y las páginas web se quedan.

**Qué se retiró (30).**

| Bloque | Retiradas | Lo que queda |
|---|---|---|
| Parejas, solo lectura (8) | `comparar_parejas`, `riesgo_en_pareja`, `resumen_en_pareja`, `errores_de_pareja`, `frescura_parejas`, `avisos_parejas`, `donde_indexar`, `buscar_en_parejas` | `parejas`, `estado_pareja`, las `tarea_*`, `repos_de_pareja`, `docker_de_pareja`, `reindexar_en_pareja`, `recibir_repo` y la página `/parejas` |
| Suscripciones (3) | `suscribir`, `desuscribir`, `suscripciones` | (nada) |
| Modelo local (4) | `triaje_ia`, `resumen_de_cambios`, `consenso_revision`, `auditar_cambios` | `mensaje_de_commit`, `ask_code`, `buscar_por_intencion` |
| Duplicadas (7) | `contexto_de_sesion`, `decisiones_abiertas`, `falsos_positivos_de`, `codificacion_de`, `prompts_crear`, `prompts_exportar`, `evaluar_modelos` | `contexto_inicial` y `estado_de_cambios`; `decisiones_de` y `/decisiones`; la tabla de triaje de `/hallazgos`; `bom_revisar`; la carpeta `prompts\` y `prompts_listar`; la página `/evaluar` |
| De nicho (8) | `particionar`, `banco_busqueda`, `suma_unidades_valorar`, `unidades_mismos_usos`, `inventario_migracion`, `reglas_propias`, `exportar_conocimiento`, `importar_conocimiento` | `mapa_capas` y `acoplamiento`; `tools\banco-busqueda.ps1`; `unidades_repetidas`; las páginas `/migracion` y `/reglas-arquitectura` |

**Qué no se tocó aunque no tenga llamadas.** Las de operación y emergencia (`controlar_trabajo`, `compactar_base`, `fugas_de`, `copia_aislada`, `cancelar_comprobacion`, `recibir_repo`...); las de ayuda al agente que los hooks van a empujar (`refactor_seguro`, `compilar_unidad`, `pruebas_de`, `verificar_afirmacion`, las cuatro de `pastree`...); las de GuGu-LLM, que primero hay que usar (punto F1 de la hoja de ruta). Y **`explicar_rutina`**, que estaba en la lista propuesta: la página de paneles la llama por dentro (`MiGuguel.Web.Controladores.Paneles`), así que retirarla rompía esa página.

**Efectos.** 168 herramientas (basico 27, calidad 72, revision 31, equipo 13, gugullm 8, coordinacion 7, pastree 4, ia 3, documentacion 2, atlas 1). La deuda de R19 baja a seis (`desuscribir` era una). Se quitaron seis pruebas que llamaban a las retiradas; los scripts `evaluar-ia-local.ps1`, `generar-material-libro.ps1` y `herramienta-ayuda.ps1` (que anclaba en `contexto_de_sesion`, ahora en `glosario`), el inventario del libro y los «valen» de tres tareas del banco de `catalogo`. Los manuales vigentes dicen que se retiraron; el libro las cita todavía (punto G3 de la hoja de ruta). No se regeneró `docs\libro\apoyo\inventario.md`: su script ya no las tiene, y el inventario se regenera junto con el libro.

**La cifra de unas 80** que proponía la evaluación honesta era demasiado agresiva: llegar ahí obliga a quitar herramientas que sí se usan. La siguiente ronda, cuando se haya medido el efecto de las esenciales por defecto y de los hooks.

## 8. Tamaño de las respuestas (2026-11-18, T7)

Medida para decidir el tope de A6. **Solo se ha medido: no se ha recortado nada.**

**Cómo.** Ejecutable de `14cf9fb` compilado aparte, copia aislada en el 8095 (`tools\copia-en-vivo.ps1`) con un trabajo `miguguel` sobre `src\` (370 archivos) y los detectores estáticos lanzados. `tools\medir-respuestas-mcp.py` llama una vez, con `root` y nada más, a cada herramienta que `tools/list` anuncia como de solo lectura (`readOnlyHint`), de riesgo `low`, sin permisos de escribir, lanzar procesos, buzón o pareja, y sin más argumentos obligatorios que `root`: 86 de 197. Las más usadas piden otro argumento y se midieron aparte, a mano, con valores típicos. Tokens estimados a 4 caracteres por token.

**Límites de la medida.** Una base recién creada: `uso_herramientas`, `auditoria_mcp`, `hallazgos`, `errores_recientes` y `cuaderno_sesion` serán más largas en la base del usuario. Un solo proyecto (370 unidades): en uno grande como `proyecto-a` crecen en proporción las que listan todo el proyecto (`documentacion_arquitectura`, `documentacion_huerfana`, `arbol_clases`, `tablas_sql`). Cuatro respondieron con error porque necesitan git o un modelo (`cobertura_de_cambio`, `resumen_de_cambios`, `mensaje_de_commit`, `triaje_ia`).

**Reparto.** Mediana 361 caracteres. 52 de 86 no pasan de 1000; 74 no pasan de 4000; 6 pasan de 16 000. Las dos mayores suman el 58 % de todo lo medido (277 000 de 480 000 caracteres).

### Las que pasan de 2000 caracteres (de mayor a menor)

| Herramienta | Caracteres | Tokens (est.) | Líneas | Ruta absoluta repetida |
|---|---:|---:|---:|---:|
| `documentacion_arquitectura` | 180.724 | 45.181 | 3.799 | 7 % |
| `documentacion_huerfana` | 96.403 | 24.100 | 1.044 | 38 % |
| `arbol_clases` | 40.465 | 10.116 | 393 | 34 % |
| `auditoria_completa` | 30.174 | 7.543 | 357 | 27 % |
| `reglas` | 19.330 | 4.832 | 106 | 18 % |
| `tablas_sql` | 16.730 | 4.182 | 62 | 38 % |
| `unidades_mismos_usos` | 8.716 | 2.179 | 111 | 22 % |
| `anidamiento` | 7.192 | 1.798 | 62 | 30 % |
| `uso_herramientas` | 5.738 | 1.434 | 201 | — |
| `muertas_confianza` | 5.596 | 1.399 | 50 | — |
| `glosario` | 5.128 | 1.282 | 51 | — |
| `mapa_capas` | 4.498 | 1.124 | 22 | — |
| `sin_prueba` | 3.700 | 925 | 42 | — |
| `unidades_dios` | 3.649 | 912 | 32 | — |
| `auditoria_mcp` | 3.638 | 909 | 32 | — |
| `diagnostico` | 3.422 | 855 | 56 | — |
| `preguntas_revision` | 3.078 | 769 | 22 | — |
| `resumen_semanal` | 2.771 | 692 | 36 | — |
| `cuaderno_sesion` | 2.742 | 685 | 35 | — |
| `codigo_dificil` | 2.646 | 661 | 22 | — |
| `inventario_migracion` | 2.535 | 633 | 71 | — |
| `nombres_mejorables` | 2.345 | 586 | 26 | — |
| `capas` | 2.250 | 562 | 50 | — |
| `puntos_entrada` | 2.102 | 525 | 22 | — |
| `informe_revision` | 2.088 | 522 | 35 | — |

Las otras 61 dan menos de 2000. «Ruta absoluta repetida» es la parte de la respuesta que ocupa el prefijo `E:\claudecode\googleme\MiGuguel\src\` (35 caracteres) repetido en cada línea; solo se midió en las ocho mayores.

### Las más usadas, con argumentos típicos

| Herramienta | Argumentos | Caracteres | Tokens (est.) | Líneas |
|---|---|---:|---:|---:|
| `leer_archivo` | `Web\MiGuguel.Web.Mcp.pas`, 400 líneas (su máximo) | 24.643 | 6.160 | 402 |
| `find_usages` | `TAplicacion`, `limit=20` | 13.077 | 3.269 | 140 |
| `leer_archivo` | el mismo, por defecto (200 líneas) | 11.452 | 2.863 | 202 |
| `find_usages` | `TAplicacion`, por defecto | 6.216 | 1.554 | 73 |
| `search_code` | `BloquearLectura`, `limit=20` | 4.785 | 1.196 | 64 |
| `unit_dependencies` | `MiGuguel.Aplicacion.Aplicacion` | 3.386 | 846 | 72 |
| `search_code` | `BloquearLectura`, por defecto | 2.576 | 644 | 34 |
| `ficha_unidad` | `MiGuguel.Web.Mcp` | 1.864 | 466 | 15 |
| `hallazgos` | tras los detectores estáticos | 1.538 | 384 | 18 |
| `impact` | `TFabricaConexiones.BloquearLectura` | 1.243 | 310 | 19 |
| `unit_dependencies` | `MiGuguel.Nucleo.Configuracion` | 913 | 228 | 24 |
| `leer_rutina` | `TServidorMcp.Procesar` | 752 | 188 | 8 |
| `antes_de_cambiar` | `src\Web\MiGuguel.Web.Mcp.pas` | 604 | 151 | 13 |

Las que de verdad se usan ya tienen su propio límite (`limit`, 400 líneas) y se quedan por debajo de 25 000 caracteres.

### Propuesta (para decidir con el usuario)

**Tope general.** 25 000 caracteres por respuesta (unos 6000 tokens), en `TServidorMcp.Procesar` antes de `RespuestaOk`, cortando por la última línea entera y añadiendo «Respuesta recortada: N caracteres más. …». Con esa cifra no se corta ninguna de las más usadas (la mayor, `leer_archivo` con 400 líneas, da 24 643) y solo cuatro de las medidas. Con 16 000 se cortarían seis, `leer_archivo` con su máximo entre ellas. Lo propio sería una clave (`McpMaxCaracteres`) con 0 = sin tope, para no cambiar nada hasta que se active.

**Las cinco mayores**, mejor arregladas en su propia herramienta que cortadas a ciegas:

| Herramienta | Propuesta |
|---|---|
| `documentacion_arquitectura` (180.724) | Es un documento, no una respuesta: guardarlo en disco, como ya hace `auditoria_completa`, y devolver la ruta y el índice de capas con cuántas unidades tiene cada una. Opcional: `capa=` para pedir solo una. |
| `documentacion_huerfana` (96.403) | Agrupar por unidad con un máximo de 50 líneas y «y N más». Ruido visible: nombres de librerías y parámetros (`SQLite`, `ZIP64`, `WebBroker`, `ARequest`) cuentan como huérfanos. |
| `arbol_clases` (40.465) | Dibujar solo el árbol de las 54 clases con padre indexado y resumir las otras 336 por su ancestro externo (`Exception`, `TObject`…) con cuántas cuelgan de cada uno. Opcional: `desde=TClase`. |
| `auditoria_completa` (30.174) | Ya guarda el informe en disco: devolver solo el resumen (cuántos hallazgos por apartado) y la ruta. |
| `reglas` (19.330) | Ya corta a 100 líneas: bajar a 30 con «y N más» y el recuento por regla, que ya va al principio. |

**De paso, en todas.** Rutas relativas a la raíz del trabajo en vez de absolutas: ahorran del 18 al 38 % en las listas largas sin perder nada, porque la raíz es la misma en todas las líneas.

Para repetir la medida tras el cambio: `python tools\medir-respuestas-mcp.py --puerto <copia> --root miguguel --salida tabla.md`.

### Hecho el 2026-11-18 (A6)

El usuario eligió el tope general y el arreglo de las cinco mayores; las rutas relativas se dejan para más adelante (al agente le hace falta la ruta absoluta para abrir el archivo, y la raíz de un trabajo no tiene por qué ser la del repositorio).

- **Tope general:** clave `McpMaxCaracteres` (0 por defecto, sin tope; recomendado 25000). Se aplica en `TServidorMcp.Procesar` después de auditar la llamada, a cada bloque de texto (`RecortarResultadoMcp`); corta por la última línea entera de la segunda mitad y añade «[Respuesta recortada: se muestran N de M caracteres (tope McpMaxCaracteres)…]». No convierte la respuesta en error.
- **`documentacion_arquitectura`:** guarda el documento entero en `datos\documentacion\` y devuelve la ruta y las unidades de cada capa. Argumento nuevo `capa` para recibir solo una; una capa que no existe es un error que lista las que hay.
- **`auditoria_completa`:** el informe sigue guardándose entero en `datos\auditorias\`; la respuesta es la ruta y la primera línea de cada apartado con cuántas líneas tiene.
- **`arbol_clases`:** dibuja solo las clases con padre o hijos en el índice; las demás se resumen por el padre que declaran, con sus nombres (12 por grupo). La página `/arbol-clases` no cambia.
- **`documentacion_huerfana`:** agrupada por archivo, de más a menos citas, con 10 citas por archivo y argumento nuevo `limit` (40 archivos por defecto).
- **`reglas`:** 30 líneas de detalle en vez de 100; el recuento por regla sigue arriba.

**Medida después** (misma copia aislada y mismo método, con `McpMaxCaracteres=25000`):

| Herramienta | Antes | Después |
|---|---:|---:|
| `documentacion_arquitectura` | 180.724 | 441 |
| `documentacion_huerfana` | 96.403 | 10.023 |
| `arbol_clases` | 40.465 | 1.571 |
| `auditoria_completa` | 30.174 | 1.563 |
| `reglas` | 19.330 | 5.720 |

La mayor de las 86 pasa a ser `tablas_sql` (16.730). Las 86 medidas suman 136.332 caracteres, frente a 479.862 antes. El tope se probó en vivo: `documentacion_huerfana limit=500` (39.823) y `documentacion_arquitectura capa=Web` (88.189) salen recortadas a 25.000 con su aviso; `leer_archivo` con 400 líneas (24.643) no se toca.

**Ruido de `documentacion_huerfana` (arreglado el 2026-11-19).** Contaba como huérfanos el prefijo de las unidades (`MiGuguel`), palabras de SQL (`SELECT`, `ORDER`), parámetros (`AOrden`) y nombres de la RTL o de librerías (`ExtractFileName`). Dos filtros en `TDiagnostico`: un identificador necesita alguna minúscula (fuera SQL y siglas), y un nombre que el código del trabajo usa (tabla `referencias`, que no guarda comentarios) existe aunque se declare fuera del índice; eso tapa parámetros, RTL, librerías y los trozos de los nombres de unidad. Sobre `src\`: de 1045 citas en 277 archivos a 115 en 48 (de 96.403 caracteres a 6.146 con `limit=500`). Lo que queda son sobre todo nombres de productos (`GitHub`, `DUnitX`, `TypeScript`, `AtlasServer`) y nombres de ejemplo en la documentación (`TCliente`, `TFactura`, `TClase`), y aparecen dos huérfanos de verdad que antes se perdían en el ruido: `ATiqueta` en `MiGuguel.Busqueda.Secuencia.pas:279` (el parámetro es `AEtiqueta`) y `CteAmbito` en `MiGuguel.Busqueda.Analisis.pas:131` (hoy `CteAmbitoBase` y `CteAmbitoConLineas`). Sigue sin mirar los comentarios `{ }` y `(* *)`.
