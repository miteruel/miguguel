# Auditoría MCP-first del servidor MCP de MiGuguel

Fecha: 2026-11-20 (repetida sobre el commit 27de77a; la primera es del 2026-11-03). Especificación: MCP-first 1.0.0 (`specs-main/manifest/specification.md`, 40 reglas R1 a R40). Auditado: el servidor MCP de MiGuguel (`POST /mcp`, 197 herramientas; 162 el 2026-11-03). Primera pasada sobre el commit 2e8062f; el resultado de abajo incluye las mejoras 1 y 2 del plan, hechas después (sin commitear cuando se escribió esto). Auditora: Claude (Sonnet 5.5), leyendo el código; no se ha atacado un servidor en marcha.

Los datos en el formato de la sección 7 de la especificación están en `docs/auditoria-mcp-first.json`. Los dos ficheros salen de la misma tabla.

## Veredicto

**Nivel 0 (no conforme).** Fallan 8 reglas MUST o MUST NOT (bloqueantes): R4, R7, R8, R15, R20, R24, R29, R32. Otras 11 MUST se cumplen solo en parte: R1, R2, R3, R6, R21, R22, R26, R27, R30, R31, R34.

| Veredicto | Reglas |
|---|---|
| cumple | 12: R9, R10, R11, R12, R13, R14, R16, R23, R35, R36, R37, R40 |
| en parte | 16: R1, R2, R3, R5, R6, R19, R21, R22, R25, R26, R27, R30, R31, R33, R34, R38 |
| falla | 9: R4, R7, R8, R15, R20, R24, R29, R32, R39 |
| no aplica | 3: R17, R18, R28 |

Puntuación (cumplen / aplicables): **12/37 = 0.32**. Entre las SHOULD (recomendaciones), falla R39.

**Historial.** Primera pasada: 5/37 (0.14), 14 reglas bloqueantes. Tras las mejoras 1 y 2: 12/37 (0.32), 8 bloqueantes. Repetida el 2026-11-20: 12/37 (0.32), las mismas 8 bloqueantes (detalle en «Cambios desde el 2026-11-03»). Pasan a «cumple» R9, R10, R11, R12, R16, R23 y R35; R34 pasa de «falla» a «en parte»; R19 y R33 mejoran pero siguen en parte.

Cómo leer la nota: MiGuguel es una herramienta local de un solo usuario, que solo escucha en `127.0.0.1`. Muchas reglas (OAuth, inquilinos, doble aprobación) están pensadas para servicios con varios usuarios, y la puntuación sale baja por eso. No se ha rebajado nada por ello: la especificación no tiene un perfil local, y esos fallos están en la lista. Lo que sí importa en este contexto son la declaración de riesgo y permisos, la auditoría de cada llamada y la confirmación humana, porque aquí el agente puede ejecutar scripts, escribir archivos y actuar sobre otra máquina.

## Resultado por regla

| Regla | Nivel | Veredicto | Razón y evidencia |
|---|---|---|---|
| R1 | MUST | en parte | Las herramientas MCP cubren casi todo lo que el panel lee y el índice, pero hay acciones solo en la web: crear, editar y eliminar trabajos, editar la configuración, copias de seguridad, ramas excluidas, edición de tablas, mover carpetas y activar plugins (96 rutas POST en la web frente a 56 herramientas que no son de solo lectura). |
| R2 | MUST | en parte | La lógica está en Busqueda, Datos y Semantica, no en el MCP, pero los manejadores de Mcp.*.pas también orquestan y validan (p. ej. HerramientaEvaluarModelos y HerramientaAnalizarHallazgos): el MCP es más que un adaptador delgado. |
| R3 | MUST | en parte | La web y el MCP llaman a los mismos repositorios y servicios, pero no hay una capa de acciones única: cada adaptador repite las comprobaciones previas (lanzar el análisis con modelo está en LanzarModelo del controlador web y otra vez en HerramientaAnalizarHallazgos). |
| R4 | MUST | falla | No existe una función única can(principal, acción, recurso, contexto). El control está repartido: Modulos y ?modulos=, SoloLectura, ApiToken (solo /api), Host/Origin locales y BuzonTokens. |
| R5 | SHOULD | en parte | Se prefiere archivar a borrar (archivar_archivos mueve a _Archivados) y casi nada se borra, pero las entidades no ofrecen el conjunto list/search/get/create/update/archive/audit/permissions/related/recommended_next_actions. |
| R6 | MUST | en parte | Las 197 herramientas declaran inputSchema con sus campos obligatorios, pero todos los argumentos son de tipo string (también números y booleanos): el tipado es débil. |
| R7 | MUST | falla | Ninguna herramienta declara outputSchema: devuelven un bloque de texto (content[0].text) con isError. |
| R8 | MUST | falla | No hay un conjunto declarado de fallos por herramienta: los errores son frases libres con isError=true, sin códigos. |
| R9 | MUST | cumple | Cada ficha declara los ámbitos que usa (indice:leer, indice:escribir, disco:escribir, proceso:ejecutar, modelo:usar, red:pareja...) y salen en _meta de tools/list; una prueba exige que ninguno esté vacío. Se declaran, no se aplican por cliente. |
| R10 | MUST | cumple | Cada ficha declara su riesgo, que sale como miguguel/riesgo en _meta además de las anotaciones MCP; una prueba exige que lo que escribe sea al menos medio y lo que ejecuta código, al menos alto. |
| R11 | MUST | cumple | Cada ficha declara si puede ir autónoma (riesgo low o medium) y qué confirmación pide (ninguna, parametro o humana). Es una declaración: la confirmación por parámetro la manda el propio agente (ver R30). |
| R12 | SHOULD | cumple | Los efectos están en la descripción y en las anotaciones (readOnlyHint, destructiveHint, openWorldHint) y el evento de auditoría que deja cada llamada, mcp.tool_call, sale declarado en _meta (miguguel/evento_auditoria). |
| R13 | SHOULD | cumple | Las herramientas son idempotentes salvo las marcadas rhNoIdempotente, que salen como idempotentHint=false. |
| R14 | SHOULD | cumple | Las acciones de alto impacto o en bloque tienen vista previa y piden confirmar=1: bom_corregir, archivar y desarchivar, comprobar_proyecto, ejecutar_script, compactar_base, limpiar_historial_resumenes, analizar_hallazgos y evaluar_modelos. |
| R15 | MUST NOT | falla | Las respuestas son texto libre sin esquema declarado, así que se devuelve un bloque sin tipar en lugar de un esquema (ver R7). |
| R16 | MUST | cumple | Los riesgos de las fichas son los seis niveles (low, medium, high, critical, restricted, forbidden); una prueba comprueba que ninguna herramienta usa restricted ni forbidden, que se reservan para lo que no se expone. |
| R17 | MAY | no aplica | Permiso, no requisito: no verificable. |
| R18 | MAY | no aplica | Permiso, no requisito: no verificable. |
| R19 | SHOULD | en parte | De las 29 herramientas de riesgo alto o crítico, 21 piden confirmar=1 o confirmación humana; las otras ocho siguen como deuda en la prueba de contrato, las mismas que el 2026-11-03: tuguguel_compilar, enlace_revision, reindexar_en_pareja, recibir_repo, enviar, desuscribir, gugu_enviar_sobre y gugu_entregar_sobre. El 2026-11-21 tuguguel_compilar pasó a pedir confirmar=1 y el 2026-11-22 se retiró desuscribir: quedan seis. |
| R20 | MUST | falla | No hay autenticación reforzada (step-up) para ninguna acción: ni siquiera para las que ejecutan scripts o escriben en otra máquina. |
| R21 | MUST | en parte | No existe la clase restricted: el código indexado se devuelve tal cual (puede contener secretos) y no hay redacción de campos. |
| R22 | MUST NOT | en parte | No se leen por MCP las claves de GuGu-LLM (salvo GuguLlmClaveEnMcp=1, opt-in), ni ApiToken, ni hay herramienta que apague la auditoría; pero registrar_sesion devuelve el token del buzón y enlace_revision un enlace firmado, y leer_archivo devuelve cualquier archivo indexado. |
| R23 | MUST | cumple | Están clasificadas como críticas la comunicación hacia fuera (enviar, tarea_pedir, gugu_enviar_sobre, gugu_entregar_sobre), dar acceso (enlace_revision), ejecutar código (ejecutar_script, tarea_aprobar), actuar sobre otra máquina (reindexar_en_pareja, recibir_repo) y las operaciones en bloque (bom_corregir, archivar y desarchivar, limpiar_historial_resumenes). No hay pagos ni cambios de permisos. Varias siguen sin confirmación (deuda de R19). |
| R24 | MUST | falla | El MCP no autentica clientes: solo escucha en 127.0.0.1 y rechaza Host u Origin no locales (403) y cuerpos grandes (413). No hay OAuth 2.1 con PKCE ni tokens de acceso; ApiToken protege solo /api. |
| R25 | SHOULD | en parte | La comprobación de Host y Origin locales hace de lista de permitidos contra DNS rebinding, pero no hay lista de clientes ni redirecciones (no hay OAuth). |
| R26 | MUST | en parte | Hay un único contexto local sin identidad delegada: el agente recibe todas las herramientas de los grupos activos (se pueden recortar con ?modulos=), sin privilegios del sistema más allá de ellas. La herramienta usar, que ejecuta las que no se anuncian, no añade privilegios: aplica a la herramienta real los mismos módulos, solo lectura, tiempo máximo y auditoría, con pruebas que lo comprueban. |
| R27 | MUST | en parte | tools/list se filtra por Modulos y por ?modulos= (solo recortando), y con McpHerramientas=esenciales se anuncian unas veinte; pero ningún filtro es por principal, rol, ámbito o inquilino, y con SoloLectura las herramientas que escriben siguen apareciendo y se rechazan al llamarlas. |
| R28 | MUST | no aplica | No es multiinquilino: un único usuario local; el trabajo es el único ámbito. |
| R29 | MUST | falla | No hay una función de acceso efectivo: lo que el usuario ve (todo el índice) lo ve el agente, que es justo lo que la regla prohíbe como único criterio. |
| R30 | MUST | en parte | Las acciones arriesgadas piden confirmar=1, pero lo envía el propio agente, no una persona; la confirmación humana real existe solo en la aprobación de tareas remotas (/tareas) y en los avisos del cliente MCP. |
| R31 | MUST | en parte | Las vistas previas dicen qué se haría y cuánto (y avisan de que gasta modelo o de que escribe), pero no dicen por qué, a quién afecta ni si es reversible. |
| R32 | MUST | falla | No hay autenticación reforzada, aprobación de segundo operador ni paso de reautenticación para acciones críticas. |
| R33 | SHOULD | en parte | Las tareas entre parejas guardan su aprobación y GuGu-LLM tiene su auditoría; las confirmaciones por MCP quedan en la auditoría como parte de la llamada (confirmar=1 en el resumen), pero no en un libro de consentimiento con caducidad. |
| R34 | MUST | en parte | Cada tools/call deja una fila en mcp_auditoria (siempre activa) con herramienta, riesgo, resultado, tiempo, fecha, cliente (dirección y agente) y trabajo; desde el 2026-11-18 se resume por agente y semana (uso_herramientas por=semana|cliente y /uso-mcp). Falta un principal real: no hay identidades, y el cliente es la dirección y el agente que declara. |
| R35 | MUST | cumple | La auditoría guarda un hash SHA-256 de los argumentos y un resumen sin los campos secretos; el registro opcional McpRegistro quita los tokens, claves y firmas que reconoce (red de seguridad por nombres y formas conocidas, no una garantía). |
| R36 | MUST | cumple | Las herramientas devuelven lo mínimo y con topes (líneas por defecto, 8 hallazgos por unidad, límites de listados y de caracteres). Desde el 2026-11-18 las cinco respuestas mayores devuelven un resumen y dejan el detalle en disco o lo paginan, y la clave McpMaxCaracteres pone un tope común a cualquier respuesta (apagada por defecto; recomendado 25000). |
| R37 | SHOULD | cumple | Los archivos se leen por rangos (leer_archivo) y a los modelos se manda por tramos con tope de caracteres y de unidades. |
| R38 | SHOULD | en parte | Hay tiempo máximo por herramienta (McpTiempoMaximoSeg), tope de cuerpo de entrada y, opcional, de respuesta (McpMaxCaracteres), filtro anti DNS rebinding, y el servidor avisa de que los mensajes del buzón son datos y no órdenes; no hay límite de tasa. |
| R39 | SHOULD | falla | Los metadatos de las herramientas no se firman ni se validan: no hay protección contra su manipulación. |
| R40 | MUST | cumple | Ninguna herramienta MCP cambia la configuración ni apaga el registro; SoloLectura y McpRegistro solo se cambian en MiGuguel.ini o en el panel, y ejecutar_script solo lanza scripts de una lista cerrada. |

## Cambios desde el 2026-11-03

Ningún veredicto cambia: la nota sigue en 12/37 y las ocho reglas bloqueantes son las mismas. Lo que se ha hecho en estas semanas iba dirigido a que los agentes usen el MCP (fase A de la hoja de ruta de integraciones, hoy en `archivo\hojas-de-ruta\`), no a la conformidad.

- **Refuerzan reglas que ya se cumplían o en parte:** el tope de tamaño de las respuestas y las cinco respuestas mayores resumidas (R36, R38); el uso por agente y semana en `uso_herramientas` y `/uso-mcp` (R34).
- **Nuevo y revisado por si rompía algo:** la carga perezosa (`McpHerramientas=esenciales`, `ayuda_herramienta` y `usar`). `usar` podría haber sido una puerta trasera, pero el despacho la desenvuelve antes de nada y aplica a la herramienta real los módulos del cliente, `SoloLectura`, el tiempo máximo y la auditoría a su nombre (`MiGuguel.Tests.McpEsenciales`). R26, R27 y R40 se mantienen.
- **Poda:** siete herramientas retiradas (204 a 197); las fichas que quedan siguen pasando la prueba de contrato (R9, R10, R11, R16).
- **Sin cambios:** R4, R7, R8, R15, R20, R24, R29 y R32 siguen fallando por las mismas razones (no hay `outputSchema`, ni códigos de error, ni una política de acceso única, ni confirmación humana, ni autenticación del MCP). La deuda de R19 son las mismas ocho herramientas.

## Lo que ya está bien

- **Gobierno declarado en cada ficha** (mejora 1): riesgo con los seis niveles, si puede ir autónoma, qué confirmación pide (`ninguna`, `confirmar=1` o `humana`) y sus permisos, en `_meta` de `tools/list` y en `docs/HERRAMIENTAS_MCP.md`. Una prueba de contrato comprueba que son coherentes (lo que escribe no es de riesgo bajo, la confirmación de la ficha coincide con el argumento `confirmar` del esquema) y lista como deuda a la vista las ocho herramientas de riesgo alto o crítico que no piden confirmación.
- **Auditoría de cada llamada, siempre activa** (mejora 2): tabla `mcp_auditoria` con herramienta, riesgo, resultado, tiempo, cliente, trabajo, hash y resumen redactado de los argumentos, consultable con `auditoria_mcp`; el registro opcional de mensajes quita los secretos que reconoce.
- **Anotaciones MCP derivadas de una ficha por herramienta** (`MiGuguel.Nucleo.Herramientas`): `readOnlyHint`, `destructiveHint`, `idempotentHint` y `openWorldHint` salen de un solo sitio, y `SoloLectura` usa la misma ficha, así que no pueden discrepar. Una prueba comprueba que no hay herramienta sin ficha ni ficha sin herramienta.
- **Vista previa y `confirmar=1`** en las acciones de más impacto (R14).
- **Mínimo necesario** en las respuestas: líneas por defecto, rangos, topes de listados y de caracteres, tramos para los modelos (R36, R37).
- **Nada de rutas del cliente**: las herramientas reciben nombres o ids y la ruta sale de la base; `ejecutar_script` solo lanza scripts de una lista cerrada; no hay ninguna herramienta que cambie la configuración ni el registro (R40).
- **Protección de red razonable para un servicio local**: solo `127.0.0.1`, Host y Origin locales (403), cuerpo limitado (413), tiempo máximo por herramienta, y el servidor avisa de que los mensajes del buzón son datos y no órdenes. El puerto de parejas (`GuguPuerto`, apagado por defecto) filtra las rutas en el propio listener y no llega al MCP.
- **Preferir archivar a borrar**, y claves de GuGu-LLM fuera de MCP salvo que se active `GuguLlmClaveEnMcp`.

## Plan de mejora, por orden de rentabilidad

Esfuerzo: pequeño (horas), medio (unos días), grande (semanas).

1. **Hecho. Declarar riesgo, autonomía y permisos en las fichas** (R9, R10, R11, R12, R16, R23; R19 mejora). La ficha lleva riesgo (seis niveles), confirmación y permisos, salen en `_meta` y en `HERRAMIENTAS_MCP.md`, y una prueba de contrato los vigila. Queda la deuda: ocho herramientas de riesgo alto o crítico sin confirmación (ver R19).
2. **Hecho. Auditar cada llamada, siempre** (R34 en parte, R35; R33 mejora). Tabla `mcp_auditoria` con retención (`McpAuditoriaDias`) y la herramienta `auditoria_mcp`; `McpRegistro` quita los secretos que reconoce. Queda sin resolver el principal real de R34 (no hay identidades) y que el estado «confirmación pendiente» no existe porque la confirmación sigue siendo un parámetro.
3. **Errores y salida tipados** (R6, R7, R8, R15). Códigos de error comunes (`confirmacion_requerida`, `solo_lectura`, `no_encontrado`, `argumento_invalido`, `ocupado`, `modulo_apagado`), declarados por herramienta, y `structuredContent` con `outputSchema` empezando por las 20 más usadas (`uso_herramientas` dice cuáles); tipos reales (`integer`, `boolean`) en `inputSchema`. Esfuerzo: medio, ampliable.
4. **Una sola política de acceso y una sola capa de acciones** (R3, R4, R26, R27, R29). Una función `Politica.Permite(herramienta, contexto)` que usen el despacho MCP y el enrutador web; mover la orquestación repetida (`LanzarModelo` y `HerramientaAnalizarHallazgos`) a servicios de `Semantica` y `Busqueda`; que `tools/list` también oculte lo que `SoloLectura` rechazaría. Esfuerzo: medio.
5. **Confirmación humana de verdad** (R20, R30, R31, R32). Para riesgo alto y crítico, que el servidor deje la acción pendiente y la apruebe una persona en el panel (como ya hace `tarea_aprobar`), en vez de un `confirmar=1` que pone el propio agente; y que la vista previa diga por qué, a quién afecta y si es reversible. Esfuerzo: medio a grande.
6. **Autenticación del MCP** (R24, R25). Un `McpToken` opcional (cabecera Bearer) con tokens por cliente y sus módulos; OAuth 2.1 con PKCE solo tendría sentido si alguna vez se expone fuera de `127.0.0.1`, y no se recomienda. Esfuerzo: pequeño el token, grande OAuth.
7. **Clasificar y redactar datos** (R21, R22). Patrones de claves, tokens y contraseñas que se redacten en `leer_archivo` y `search_code`, con aviso. Esfuerzo: medio.
8. **Decidir qué no debe poder hacer un agente** (R1, R5, R22). R1 pide poder *describirlo* todo, no exponerlo todo: documentar editar la configuración, las copias, borrar trabajos y apagar el registro como `forbidden` o `restricted`, en lugar de crear herramientas. Esfuerzo: pequeño.
9. **Límite de tasa y firma de metadatos** (R38, R39). Un límite simple por cliente; la firma solo tendría sentido con más de un usuario. Esfuerzo: pequeño y no recomendada por ahora.

Siguiente: el 5 (confirmación humana) es el cambio que más reduce el riesgo real y cierra de paso la deuda de R19; después el 3 (errores y salida tipados) y el 4 (política y capa de acciones únicas).

## Alcance y límites de esta auditoría

- Hecha leyendo el código y las fichas: el catálogo (`MiGuguel.Nucleo.Herramientas`), el despacho y el listado (`MiGuguel.Web.Mcp`, `MiGuguel.Web.Mcp.Comun`), el filtro de peticiones (`MiGuguel.Web.Controladores.Mcp`), la configuración (`ClavesIni`) y los manejadores de las herramientas que escriben. No se ha probado una instancia en marcha ni se ha intentado saltarse ningún control.
- El detalle por herramienta sale de un recuento automático sobre las fichas y los esquemas (45 herramientas escriben; 12 piden `confirmar=1`); puede haber alguna confirmación que no detectara, y no se han auditado una a una las 161.
- Las reglas R17, R18 y R28 se marcan «no aplica»: las dos primeras son permisos (MAY) que no se pueden verificar, y MiGuguel no es multiinquilino.
- La especificación publicada en mcp-first.ai/es se presenta como «v0.1 borrador» y su manifiesto máquina como 1.0.0, y sus páginas se contradicen en algunos puntos (cinco o seis niveles de riesgo). Se ha usado el `specification.md` 1.0.0 local como texto normativo.
- La repetición del 2026-11-20 se hizo igual, leyendo el código: el catálogo generado (`docs/HERRAMIENTAS_MCP.md`) para las cifras de riesgo y confirmación, búsquedas en `src\` de cada mecanismo que faltaba (`outputSchema`, códigos de error, política, token, límite de tasa, redacción) y el despacho de `usar`.
- Repetir la auditoría tras los cambios: dar `specs-main/manifest/specification.md` y el servidor a un modelo con el prompt del manifiesto, o actualizar la tabla de este informe.
