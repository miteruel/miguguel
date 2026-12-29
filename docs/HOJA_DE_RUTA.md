# Hoja de ruta de MiGuguel

La única hoja de ruta del proyecto desde el 2026-11-22. Une las cuatro que había: la general (`HOJA_DE_RUTA.md`, 2026-11-14), la de uso real e integraciones (`HOJA_DE_RUTA_INTEGRACIONES.md`, 2026-11-22), la de GuGu-LLM (`HOJA_DE_RUTA_GUGU.md`, 2026-11-10) y la del libro (`HOJA_DE_RUTA_LIBRO.md`, 2026-11-10). Las cuatro están archivadas tal como estaban en `archivo\hojas-de-ruta\`, con su historia de git; ahí sigue el detalle de lo ya hecho (el diagnóstico del cuelgue de `proyecto-a`, las fases de GuGu-LLM, la estructura del libro, las medidas de `donde_va_esto`). Aquí queda lo que vale hoy: el estado, lo pendiente, las decisiones abiertas y el orden.

Cada punto pendiente se ha comprobado contra el código a la fecha; lo que no se ha podido comprobar lo dice. Esfuerzo orientativo: **S** = menos de un día, **M** = 1 a 3 días, **L** = más de 3.

## 1. Estado (2026-12-29)

| Medida | Valor |
|---|---|
| Herramientas MCP | 171, en `basico` y nueve grupos opcionales; se anuncian 23 |
| Esquema de la base | versión 65 |
| Pruebas | 2318, más 27 de TuGuguel |
| Hacia dónde va | Informar a la persona de lo que hacen los agentes y darle el control (`PROPUESTA_CONTROL_PARA_PERSONAS.md`); ya no, mejorar al agente |
| Último trabajo | Extensión de Delphi con funciones a elegir, conexión con las parejas y qué pasaría si se deshace un encargo |

### Cómo estaba el 2026-11-22

| Medida | Valor |
|---|---|
| Herramientas MCP | 168 tras la poda del 2026-11-22 (30 retiradas), en `basico` y nueve grupos opcionales; 22 esenciales |
| Esquema de la base | versión 51 |
| Unidades en `src\` | 371 |
| Pruebas | 1784, más 27 de TuGuguel; todas pasan; los dos perfiles sin avisos |
| Uso del MCP | 125 herramientas llamadas alguna vez, 73 nunca; unas 186 llamadas de Claude Code en las tres semanas desde el 2026-11-03 |
| Último trabajo | evaluación de las herramientas y sus diez fallos arreglados; importador SARIF; `leer_archivo modo=interfaz`; código muerto sin homónimas de otros trabajos |

## 2. Hecho

Resumen por frentes; el detalle está en los manuales y en las hojas archivadas.

- **Índice y búsqueda:** Object Pascal, Python, JavaScript/TypeScript, C# y ActionScript 3 (con MXML); texto, subpalabras y, opcional, semántica e híbrida (Ollama o MakerAI); archivado de código muerto con simulación y deshacer; parcelas de carpetas duplicadas en repositorios grandes.
- **MCP:** grupos opcionales (`Modulos`), carga perezosa (`McpHerramientas`, `catalogo`, `ayuda_herramienta`, `usar`), perfiles de trabajo, ficha de riesgo, confirmación y permisos por herramienta, auditoría de cada llamada (`/uso-mcp`, `uso_herramientas por=semana|cliente`), tope de tamaño de respuesta (`McpMaxCaracteres`), prompts MCP. Poda del 2026-11-18: siete retiradas (`archivo\herramientas-retiradas\`).
- **Robustez:** el cuelgue de `proyecto-a` (hallazgos estáticos en su hilo y por archivo); lectores en paralelo y espera con plazo (`LectoresParalelos`, `LecturaPlazoSeg`, apagados por defecto); `/estado` mide cada tarjeta y sus recuentos no retienen la lectura; el indexador no pierde carpetas si otra escritura bloquea la base; el recuento de progreso no cuenta lo que hay tras una unión de carpeta; el código muerto (`/muertas`, `/zombis`, `muertas_confianza`) se calcula por trabajo y por tandas, con la conexión de lectura y con caché hasta la siguiente indexación (de 503 s a unos 30 s la primera vez en el trabajo más grande y décimas después); los informes de `TInformes` y el recuento de líneas de la portada dejan de retener la base.
- **Agentes y coordinación:** bitácora de lo que hacen los agentes (2026-12-21: `registrar_accion`, `bitacora`, `/bitacora` y el hook `hook-bitacora.ps1`, con el contraste entre lo declarado y lo observado); encargos, «Cómo se llegó aquí» en cada archivo, buscador para todo, diálogos archivados en GuGu y hooks para Codex (2026-12-22; comprobados con una sesión real de Codex el 2026-12-27, también el resultado de los comandos, que sale del archivo de la sesión); portada de atención de todos los repositorios (`/atencion`, 2026-12-27); mi día, lo dicho frente a lo visto, fallos repetidos, archivos conflictivos y el motivo de una línea (2026-12-27); buzón con tokens, reclamos de archivos, traspaso, puerta de commit, tareas entre parejas con aprobación, `estado_de_cambios` y el hook de arranque con el estado real.
- **Configuración:** asistente por pasos para la IA local, el MCP y el registro de los agentes (2026-12-27: `/asistente`, desde Herramientas y Estado; los valores de fábrica no cambian).
- **Tokens por encargo:** lo que gastó cada encargo de Claude Code, por modelo y con sus subagentes, y un coste estimado si se rellena `PreciosTokens` (2026-12-27: `/encargo`, `/mi-dia`, esquema v62). Falta Codex: no se ha comprobado qué deja en su archivo de sesión.
- **Ayuda de Delphi:** la instalada en el equipo, desde el visor y en `/ayuda-delphi`, y el libro en `/manual/libro` (2026-12-28). También lo que va detrás de un punto, con el tipo que declara el archivo y los que dice la ayuda; quedan fuera los `with`, las funciones propias y lo declarado en otra unidad propia.
- **Copia diaria:** un zip al día con lo que no se puede rehacer, que se recupera en una base nueva (2026-12-27: `CopiaDiariaCarpeta`, `/copias`). Sin cifrar y solo de la base activa.
- **Recetas:** informes propios encadenando herramientas de solo lectura con bloques (2026-12-27: `/recetas`, esquema v60, Blockly en local), y `/mcp?herramientas=lectura` para conectar programas que no deben escribir. Sin horarios, condiciones ni bucles. El mismo día: cada informe se guarda y dice qué cambió desde el anterior, «Mi día» lanza la receta de cada trabajo y un encargo se puede guardar como decisión (esquema v61).
- **Mis reglas:** avisos propios sobre el código o los encargos, montados con bloques, que salen en `/atencion` (2026-12-27: `/mis-reglas`, esquema v63). Ocho condiciones, todas a la vez; sin «o», sin frenar a nadie y sin mirar lo que aún no está indexado.
- **Conectar con las parejas:** botones en `/parejas` para abrir el Escritorio remoto o una consola SSH, y la lista de todas para RDCManagerX (2026-12-28: `ParejasConexion` y `RdcManagerXExe`, apagadas de fábrica, esquema v64). Una consola dentro de la web queda fuera: daría el control del otro equipo a quien entrara en el panel.
- **¿Me lo creo?:** hecho (2026-12-29). Una nota en cada encargo con lo que se vio que lo respalda o lo desmiente. Medido con 28 encargos inventados (`tools\medir-me-lo-creo.ps1`): avisa sin motivo en 4 de 13 bien hechos y se le escapan 4 de 13 con algo mal. Entre los que se le escapan hay dos que parecen fáciles: cero pruebas ejecutadas y un «N failed» de pytest tapado con `|| true`. Falta saber qué pasa con encargos de verdad.
- **Deshacer un encargo:** hecho lo que solo mira (2026-12-29: `EncargosFotosDias`, apagada de fábrica, y `/encargo/deshacer`). Falta el botón que deshace: solo lo que no choca, guardando antes otra foto para poder volver, y con la persona delante. No irá por MCP.
- **Extensión de Delphi:** ventana acoplable con lo que se sabe de la unidad abierta, y «Abrir en Delphi» en la línea exacta (2026-12-28: `ide\`, `ExtensionIde`, apagada de fábrica). El mismo día: aviso de que un agente ha cambiado el archivo o de que ha cambiado en el disco con cambios sin guardar, líneas cambiadas desde el último commit, usos de lo que hay bajo el cursor, búsqueda, resumen del día, notas, decisiones y triaje de hallazgos. Después: marcas en el margen, por qué está así una línea, revisar antes del commit, llamadas, errores de compilación, pruebas de la unidad, plantillas, ejemplos de otros proyectos, preparar un encargo y explicar una rutina, cada una con su casilla en «Funciones…». Fuera a propósito: autocompletar con IA y cambiar código por su cuenta. Que un agente maneje el IDE queda fuera: ya lo hacen Kai y Atlas.
- **Buscar proyectos Pascal:** `/proyectos-web` busca en GitHub y trae el elegido como un trabajo más (2026-12-27; apagado sin `ProyectosWebCarpeta`). Solo GitHub, sin cuenta: buscar dentro del código de GitHub pide un token. Sin hacer: poner al día un proyecto traído y mirar en GitLab.
- **Sin MCP:** orden de consola `mg.exe` para buscar, usos, dependencias, rutina y ficha de unidad (2026-12-27: `docs\CLIENTES_MCP.md`). Ideas sin hacer: un plugin de Claude Code que instale hooks y skills en otro proyecto, y un servidor de lenguaje (LSP).
- **Hallazgos:** índice por unidad con cita literal y triaje que sobrevive a los reanálisis; detectores estáticos, análisis con modelo y clasificación por tipo; **SARIF** de cualquier analizador (StaticCodeAnalyser, Atlas) en una familia propia por herramienta (`importar_hallazgos`).
- **Plugins:** pastree (referencias y renombrados exactos) y Atlas (linter), apagados por defecto; limpieza de los 329 `uses` sobrantes que marcó Atlas.
- **Fricción de trabajo:** `editar-fuente.py`, fin de línea uniforme, `comprobar-capas.ps1` por forma de consulta, `copia-en-vivo.ps1` sin esperas, errores del indexador con su ruta.
- **GuGu-LLM nivel 1:** sobres firmados (no cifrados) entre modelos, sesiones, auditoría encadenada por hashes, panel `/sobres-gugu`, entrega entre ordenadores. Apagado por defecto. Protocolo en `GUGU_PROTOCOLO.md`.
- **Libro:** 34 capítulos y apéndices A a F en `docs\libro\`, con PDF en A4 y A5.

## 3. Lo que dicen los datos

- **Se usa una parte pequeña de lo que hay.** El uso se concentra en `unit_dependencies` (497 llamadas), `leer_archivo` (405), `estado_indice` (143) y `search_code` (63). Entre las 73 sin usar están las hechas para ayudar a un agente: `refactor_seguro`, `compilar_unidad`, `pruebas_de`, `verificar_afirmacion`, `diff_semantico`, `donde_va_esto` y las de `pastree`.
- **Los agentes vuelven a `grep`.** En las sesiones del 2026-11-17 y del 2026-11-21/22, Claude navegó casi siempre con búsqueda de texto y lecturas directas. Causas vistas: las herramientas llegan al agente solo por su nombre y cada una pide cargar su esquema; mientras se edita, el índice va por detrás del disco; en el repositorio propio `grep` ya es exacto. En proyectos ajenos o grandes **no se ha medido**.
- **Límites medidos:** la búsqueda acierta en el puesto 1 el 33 % (MRR 0,44); `donde_va_esto` acierta la capa 9 de 18 veces en las reservas escritas a mano; `plan_de_cambio` incluye el 75 % de las unidades tocadas; el analizador trabaja por nombres, sin tipos.
- **Conclusión:** el cuello de botella no es qué falta, sino que lo que hay no se usa. La evaluación de conjunto está en `EVALUACION_HONESTA_2026-11.md`.

## 4. Pendiente

### A. Que los agentes usen lo que hay (primero)

| # | Qué | Esfuerzo |
|---|---|---|
| A1 | **Hecha una primera parte el 2026-11-22:** 30 retiradas (198 a 168), criterio y lista en `ANALISIS_HERRAMIENTAS_MCP.md` §7.1. Queda volver a mirar con `uso_herramientas por=semana` cuando se haya medido A3 y A5; la cifra de unas 80 era demasiado agresiva | S |
| A2 | **Fusionar las parecidas en una con `modo`**, como `analizar_hallazgos`, solo entre herramientas del mismo riesgo (la confirmación va por herramienta): las consultas de parejas que quedan y las de GuGu-LLM (8 a 2) | M |
| A3 | **Hecha el 2026-12-21:** `McpHerramientas=esenciales` por defecto (antes `todas`), tras la poda. Medido el 2026-11-23 con el banco de A6: las 169 anunciadas cuestan un 20 % más de tokens de entrada por sesión sin que el agente las use; las esenciales, un 2,5 %. El usuario decidió cambiar el valor por defecto; `McpHerramientas=todas` o `?herramientas=todas` devuelven la lista completa | S |
| A4 | **Un dueño por tarea entre servidores MCP**: compilar (mcpcore, delphi-ide-remote o `compilar_unidad`), referencias (pastree). Escrito en `CLIENTES_MCP.md`; fuera de MiGuguel lo que duplica | S |
| A5 | **Hecha el 2026-11-22:** `tools\hook-sugerencias.ps1` (PostToolUse `Read|Edit`) sugiere `leer_archivo modo=interfaz` tras leer entero un `.pas` de más de 400 líneas y `pastree_renombrar` tras un `replace_all` de un identificador. **Medido el 2026-12-22** con `hook-contexto` y `hook-grep`: 2 de 20 sesiones llamaron a MiGuguel, frente a 0 de 20 sin hooks, con los mismos aciertos. Detalle en `EVALUACION_HONESTA_2026-11.md` §8. Falta medirlo donde Grep falla | S |
| A6 | **Hecho el 2026-11-23 (primera tanda):** `tools\banco-tareas-agente.py` y `evaluacion\tareas-agente.json`. 20 de 20 en los tres modos (sin MCP, con las 169, con las esenciales), mismos turnos; con las 169 un 20 % más de tokens de entrada, con las esenciales un 2,5 %; **los agentes no llamaron a MiGuguel ni una vez**. Detalle en `EVALUACION_HONESTA_2026-11.md` §6. **Segunda tanda, 2026-11-30:** `evaluacion\tareas-agente-2.json`, nueve tareas donde Grep debería equivocarse (homónimos, muertos con homónimos vivos, un uso solo en el `.dpr`, `.dfm` binarios fuera del directorio de trabajo). Resultado: 8 de 9 sin MCP, 8 de 9 con las 169, 9 de 9 con las esenciales. Sonnet resuelve los homónimos con Grep (busca la clase y lee) y, dentro del repositorio, sigue sin llamar a MiGuguel. Solo lo usó fuera del directorio de trabajo, y el único fallo fue un `.dfm` binario que Grep no ve. Detalle en §7. El script admite `--banco`, tareas con `carpeta` (`--add-dir`) y `no_esperado` | M |
| A7 | Medir si los agentes siguen `perfil_de_trabajo` (hecho el 2026-11-17, sin medir) | S |

### B. Robustez del servidor

| # | Qué | Esfuerzo |
|---|---|---|
| B1 | **Hecho el 2026-11-23:** una herramienta que pasa de `McpTiempoMaximoSeg` responde con un id; su resultado se guarda una hora (`MiGuguel.Nucleo.ResultadosPendientes`) y se pide con la herramienta nueva `resultado_pendiente` (grupo básico). Probado en vivo con `codigo_dificil` sobre proyecto-d. Falta: que sobreviva a un reinicio | — |
| B2 | **Reanudar desde el punto de control**: reanudar `proyecto-a` repite la fase de archivos aunque no haya cambiado nada. Revisado el 2026-11-22: los archivos sin cambios ya se saltan por fecha y tamaño; hace falta medir en `proyecto-a` qué parte se repite (recorrido, consulta por archivo) antes de tocar nada. **Hecho el 2026-11-29**, medido en una copia aislada de `proyecto-a` (2 898 archivos en `P:`, una carpeta de red): una pasada sin cambios tardaba 113 s, y ahora 36 s. Se iban 33 s en una consulta por archivo (la marca «unidad Pascal v3»; en SQLite son 0,03 ms, con FireDAC, 11,6 ms por archivo), otros 4 s en las otras tres, unos 21 s en pedir a la red si cada carpeta es una unión (dos veces por carpeta; el dato ya venía en `FindFirst`) y 5,5 s en releer los 171 .dpr y .dpk. Ahora las filas del trabajo se leen de una vez al empezar (`CargarFilas`), la unión sale de la enumeración y solo se completan referencias de .pas, .dfm y .fmx. Releer un .dpr «sin referencias» además **duplicaba sus dependencias** en cada pasada (en la base del 8080, 97 090 filas para 4 243 en `proyecto-a`; unas 200 000 de 340 000 en total): arreglado, y la v52 del esquema quita los repetidos. Queda: 23 s de listar la carpeta de red. Los 222 .dfm binarios, que se quitaban del índice y la vez siguiente parecían nuevos (7 s), se indexan desde el 2026-11-29 pasados a texto (`TDetectorCodificacion.DetectarParaLeer`, con `ObjectResourceToText`): en `Programa`, 22 formularios más en el índice y la segunda pasada sin releer ninguno. Medidas nuevas en `perfil`: `indexar.bloque.leer_disco`, `indexar.bloque.cargar_filas`, `indexar.preparar.*`, `indexar.carpeta.registrar` | S |
| B3 | **Hecha el 2026-11-23:** con una retención del cerrojo compartido o de una lectura de más de 60 s, la vigilancia de `TBloqueos` vuelca la pila del hilo que retiene (`MiGuguel.Nucleo.PilaHilo`: suspende el hilo, desenrolla con `RtlVirtualUnwind` y nombra con el `.map` de `-GD`) a `datos\caja-negra\cuelgue-<fecha>.txt`, una vez por retención, y lo dice en el registro y en el aviso de la bandeja. Probada la captura con nombre; el volcado completo no se ha visto aún con un cuelgue real | — |
| B4 | **Hecho el 2026-11-22:** `MiGuguel.Datos.CentinelaSql` engancha `sqlite3_trace_v2` (perfil) en cada conexión y anota en `/perfil` y en el registro toda sentencia de 2 s o más, con el texto preparado (con `?`, sin valores). Primer caso visto en la copia grande: una tanda de `TUsosVisibles` de 2,2 s en proyecto-d. Falta: el plan (`EXPLAIN QUERY PLAN`) y una clave para el umbral | — |
| B5 | **Hecho el 2026-11-23:** `tools\banco-escala.ps1` (con `generar-proyecto-sintetico.py`) genera un proyecto de N unidades, lo indexa en una copia aislada y mide el indexado y las consultas pesadas; opcional, fuera de `comprobar-todo`. Cifras en `EVALUACION_HONESTA_2026-11.md` | — |
| B6 | **Hecho el 2026-11-22:** `MiGuguel.Nucleo.RegistroVuelo`: marca `datos\en-marcha.txt` al arrancar, se borra al cerrar bien; si al arrancar sigue ahí, `/estado` (fila «Cierre anterior») y el registro dicen el proceso, la hora de inicio y la última escritura del registro. Probado en vivo matando una copia | — |
| B7 | `proyecto-a`: medir la reindexación de archivos con y sin depurador; medir aparte `TAridad.Descuadradas` (pasada única con el cerrojo compartido) | S |
| B8 | **Hecha el 2026-12-21:** el total del progreso ya no cuenta las subcarpetas que son de otro trabajo (`TMotorIndexador.FCarpetasAjenas`; el recorrido ya las saltaba) | S |

### C. Índice y análisis

| # | Qué | Esfuerzo |
|---|---|---|
| C1 | **Tipos de verdad: apartado hasta medir (2026-11-22).** Ver «C1 en detalle» debajo de esta tabla. Resumen: pastree ya resuelve tipos, usos y código muerto con el compilador; antes de integrar nada se mide en el repositorio aparte `E:\claudecode\googleme\medir-analizadores` | M para medir; M o L para integrar |
| C2 | **Hecho el 2026-12-08, sin compilador.** `MiGuguel.Parsers.Pascal.Tipos` resuelve el tipo de lo que va delante del punto (campos, propiedades, parámetros, locales, globales, variables en línea, `Self`, nombres de tipo) y lo guarda en `referencias.tipo` (esquema v53); los nombres de unidad llevan `:unidad`. El código muerto y `TUsosVisibles` cuentan para un método solo las llamadas sin tipo, de tipos de fuera del trabajo o de su familia (ancestros y descendientes). En MiGuguel, frente a antes: 15 rutinas más sin usos y ninguna menos; verificadas a mano, 8 muertas de verdad (entre ellas `TConocimiento.Exportar` y `TEtiquetas.DeTrabajo`, los dos casos de la evaluación de noviembre), 4 implementaciones de interfaz que nadie llama por la interfaz y 3 métodos de prueba (RTTI). Queda: cadenas `A.B.C`, `with`, rutinas anónimas, campos heredados de otra unidad | — |
| C3 | Vectores por contenido: no volver a vectorizar el mismo texto en otro trabajo | M |
| C4 | `donde_va_esto`, `plan_de_cambio` y `catalogo`: cualquier mejora, medida con su banco (`tools\evaluar-*.ps1`); tres intentos de `donde_va_esto` fallaron (`EXPERIMENTOS_FALLIDOS.md`) | M |
| C5 | **Hecho el 2026-12-09:** C# y JavaScript/TypeScript con dependencias (los `using`; los `import`, `export ... from`, `require` e `import()` resueltos contra el disco, cada archivo JS un módulo con `IAnalizadorConModulo`) y referencias con el tipo del calificador (`TLexicoCodigo.AgregarReferenciasConTipo`: `this`, `new T`, declaraciones con tipo en C#). `THerencia` lee la herencia de C# (`:`) y de JS/TS (`extends`, `implements`). Probado con `gugu-estudio-web` (TypeScript): `unit_dependencies`, `camino` y `diagrama_llamadas` funcionan. Queda: TypeScript con anotaciones de tipo (`x: T`), y C# con varios namespaces que se ven sin `using` | — |
| C7 | **Hecho el 2026-11-22:** usos visibles por trabajo (`TUsosVisibles`, `MiGuguel.Datos.UsosVisibles`) en `codigo_dificil` y `nombres_mejorables`, con la conexión de lectura y por tandas: mismas cifras que la subconsulta por símbolo (repo, 0 diferencias), 66 s → 1,3 s en repo y 417 s → 0,5 s en proyecto-c; proyecto-d (4,2 M referencias) 36 s y 27 s. **2026-11-28:** la consulta por tandas leía en cada tanda las referencias de todo el trabajo (plan de `IN (SELECT …)`) y el reparto era cuadrático con nombres repetidos; corregidos los dos, a 20 000 unidades sintéticas pasan de más de 60 s a 7 s, con resultados idénticos (`EVALUACION_HONESTA_2026-11.md`) | — |
| C6 | Detectores estáticos nuevos a partir del catálogo `delphi-code-smells` (`E:\IATODO\delphi-ai-skills-main`) | M |

#### C1 en detalle: tipos de verdad (apartado hasta medir)

**El problema.** El analizador de MiGuguel trabaja por nombres, sin tipos. De ahí salen los homónimos en `find_usages` y en el código muerto, los `override` que parecían muertos, la composición que `/relaciones` no podía separar de una simple referencia (resuelto el 2026-12-21 sin pastree: el analizador guarda los campos con su tipo en `campos_clase`, esquema v55) y el 75 % de `plan_de_cambio`.

**Lo que se vio el 2026-11-22.** pastree, que ya está integrado como plugin, ofrece mucho más que las 4 herramientas que MiGuguel usa de él: `members` (miembros con su tipo, también los heredados), `references` y `callers` (usos resueltos por el compilador, con sobrecargas, `override`, interfaces y los enlaces de los `.dfm`), `lint` con `unused-symbol` (código muerto que ya sabe de `published`, `virtual` y formularios), e `impact` y `change_plan` (alcance de un cambio).

| Opción | A favor | En contra |
|---|---|---|
| **pastree, más usado** (la propuesta) | Ya integrado; 147 ediciones exactas en 1 a 3 s; no hay que escribir un analizador | Trabaja sobre un `.dproj`, no sobre una carpeta; lee la RTL de la instalación de RAD Studio; código muy antiguo (`proyecto-a`) sin medir |
| DelphiLSP | El compilador mismo | RAD Studio con licencia en cada máquina, arranque lento, rarezas documentadas en `delphi-ide-remote-mcp\docs\DELPHILSP-NOTES.md` |
| Analizador propio (DelphiAST, tree-sitter) | Tolera código a medio escribir | L; repetiría lo que pastree ya hace |

**Plan, en este orden:**

1. **Medido el 2026-11-22** (primer resultado en el README de ese repositorio: pastree 100 % de precisión y exhaustividad por archivo y 4 de 4 muertos; `find_usages` 14 % y 91 %, 0 de 4, por homónimos y por no ver el `.dpr`). Era: **medir** en `E:\claudecode\googleme\medir-analizadores` (repositorio aparte): un banco de símbolos de MiGuguel con homónimos, `override`, sobrecargas y campos con tipo; la verdad de cada uno sale del compilador; se comparan el análisis actual de MiGuguel, pastree y, si se quiere, DelphiLSP por `delphi-ide-remote-mcp`. Cifras: precisión y exhaustividad de los usos, aciertos de código muerto y tipos de campo correctos.
2. **Si pastree gana:** al reindexar un trabajo con `.dproj`, guardar en el índice lo que da pastree (miembros con tipo, usos resueltos, símbolos sin usar), con una migración del esquema; las herramientas lo usan cuando existe y, si no, vuelven al análisis por nombres, que se queda para carpetas sin proyecto y otros lenguajes.
3. **DelphiLSP** solo como opción para quien tenga RAD Studio y quiera exactitud en el momento, no para indexar.

Nada de esto se empieza sin las cifras del paso 1 y la decisión 2.

**Repetido el 2026-11-30, sobre `569edd9`** (`EVALUACION_HONESTA_2026-11.md` §7).

- **pastree**, sobre una copia limpia del commit: 100 % por línea y por archivo, 4 de 4 muertos, 11 s para los 27 símbolos.
- **`find_usages`**, ya con `offset`: 12 % de precisión y 96 % de exhaustividad. Lo único que pierde son 3 usos en `MiGuguel.dpr`, porque los `.dpr` no guardan referencias.
- **Filtro por clase**, calculado aparte: con un nombre calificado, quedarse solo con los archivos que nombran la clase. Da un 89 % de precisión sin perder nada.

Propuesta en lugar del paso 2:

- (a) `find_usages` con `TClase.Metodo` filtra por la clase y lo dice. **Hecho el 2026-11-30.** `TBuscador.Usos` y `ContarUsos` usan `ClaseDeUso`, el penúltimo componente del nombre. La respuesta dice cuántos archivos daría el nombre suelto, con `filtro_clase` y `total_sin_filtro` en `structuredContent`.
- (b) Referencias de los `.dpr`. **Hecho el 2026-11-30.** `TAnalizadorProyecto` las da para `.dpr` y `.dpk`, nunca para el XML. `ProduceReferencias` incluye `dpr` y `dpk`, así que los programas indexados antes se releen una vez.
- (c) `find_usages` puede preguntar a pastree. **Hecho el 2026-12-08**, sin depender de él: el parámetro `motor` elige entre `nativo` (por defecto, el índice) y `pastree`. Con `pastree` pide `root` y `confirmar=1` (sin él, vista previa), y que el plugin esté encendido, su ejecutable exista y el trabajo esté autorizado; si falta algo, el error dice qué. Si pastree no puede responder, devuelve su error y no cae al índice. La ficha declara `proceso:ejecutar` y `cfParametro`, con una excepción en la prueba de contrato (es de riesgo bajo porque no escribe). La respuesta dice `motor`. Con pastree lleva además `declaracion` y `sin_resolver`, la palabra en archivos que el proyecto no compila (en MiGuguel, las pruebas, que van en otro `.dproj`).

- (d) pastree ve el trabajo entero y sigue abierto. **Hecho el 2026-12-08.** Sin `proyecto`, un `.groupproj` de la raíz o uno generado en `datos\pastree` con los `.dproj` del trabajo (pruebas incluidas); `TBuzon.Leer`: de 1 archivo resuelto y 4 sin resolver a 5 resueltos. Con `PastreeVivoMin` (10 por defecto), pastree sigue abierto como servidor MCP por stdio (`MiGuguel.Nucleo.PastreeVivo`, hasta 3 procesos, *job object* por proceso): la primera llamada 5 s, las siguientes unos 140 ms.

Con (a) y (b), en vivo y sin contar el archivo que declara el método: 90 % de precisión, 100 % de exhaustividad, 4 de 4 muertos y ningún vivo dado por muerto (`EVALUACION_HONESTA_2026-11.md` §7).

No se guarda lo de pastree en el índice: en vivo es exacto y tarda menos de 1 s por símbolo. Pero A6 dice que los agentes no llaman a `find_usages` dentro del repositorio, así que mejora el panel y la web más que al agente.

### D. Protocolo MCP

Auditoría MCP-first: 12 de 37, con ocho reglas bloqueantes (R4, R7, R8, R15, R20, R24, R29, R32; detalle en `AUDITORIA_MCP_FIRST.md`).

| # | Qué | Esfuerzo |
|---|---|---|
| D1 | **Empezado el 2026-11-23:** `outputSchema` en `tools/list` y `structuredContent` en cada resultado sin error para `find_usages` y `unit_dependencies` (`EsquemaSalida` y `ConEstructura` en `MiGuguel.Web.Mcp.Comun`; la prueba de contrato comprueba los esquemas). Fuera a propósito: `leer_archivo` (repetiría el archivo entero en tokens) y `estado_indice` (sale de un texto ya montado en `TVision`). **2026-11-28:** también `search_code` (los cinco modos, con `modo`, `total`, `mostrados` y `resultados`), `camino`, `buscar_firma` y `riesgo_cambio` (`TAsistencia.RiesgoCambio` con `TDatosRiesgo`); las respuestas vacías también llevan estructura. Siguientes candidatas: `impact`, `ficha_unidad` | M |
| D2 | **Hecho el 2026-11-22:** códigos comunes (`MiGuguel.Nucleo.ErroresMcp`: `argumento_invalido`, `no_encontrado`, `confirmacion_requerida`, `solo_lectura`, `modulo_apagado`, `ocupado`, `tiempo_agotado`, `interno`, `fallo`); cada herramienta declara los suyos en `_meta.miguguel/errores` de `tools/list` según su ficha, y cada resultado con `isError` lleva el suyo en `_meta.miguguel/error`. La clasificación es por el texto; lo que no encaja sale como `fallo` | — |
| D3 | Avisar al cliente cuando cambia la lista o el estado de las herramientas (`listChanged`, al activar un plugin). Antes estaba bloqueado por el transporte. **2026-11-28:** hay un prototipo de SSE opcional (`/mcp?sse=1` más `Accept: text/event-stream`; `MiGuguel.Web.Mcp.Flujo`, `docs\CLIENTES_MCP.md`). El GET abre un flujo con latido y `TFlujoMcp.Publicar` llega a todos los abiertos. **2026-11-29:** `initialize` por SSE anuncia `listChanged`; encender o apagar pastree o Atlas en `/estado` cambia la descripción de sus herramientas («AHORA ESTÁ APAGADO») y publica `notifications/tools/list_changed`. Probado en vivo, también la parada con un GET abierto (se cierra en menos de un segundo). Queda: que el cliente lo use, y otros cambios de estado que merezcan aviso | M |
| D4 | Avance de las herramientas largas por las notificaciones de progreso. **2026-11-28, prototipo:** con `?sse=1` y `progressToken`, el POST manda `notifications/progress` cada 5 s mientras dura la llamada (probado en vivo con `tools\probar-mcp-sse.ps1`). Era tiempo transcurrido. **2026-12-08, avance real y cancelación:** `MiGuguel.Nucleo.Avance` (un avance por hilo, con tramos anidados que no retroceden), fijado por `Procesar` en cada `tools/call` y pasado al hilo de `McpTiempoMaximoSeg`; el POST por SSE manda el avance real cuando cambia. Informan `auditoria_completa` (un tramo por apartado) y `TUsosVisibles.DeTrabajo` (por tandas de archivos). `notifications/cancelled` cancela por cliente e id (`TAvance.CancelarPeticion`). En vivo: la auditoría de MiGuguel llega 30 %, 70 %, 84 % y respuesta en 3,4 s; cancelada al segundo, responde en 1,4 s. Falta: que informe el indexador (hoy `reindexar_trabajo` encola y vuelve) | M |
| D5 | **Hecho el 2026-11-28:** `find_usages` admite `offset`; la respuesta dice con qué `offset` seguir y lo lleva en `structuredContent`, y pasado el último archivo dice «No quedan usos» con el total real. Era: cortaba en 20 archivos sin `offset` (visto al medir el 2026-11-22: en 10 de 27 símbolos del banco una llamada llegaba al tope y el agente no veía el resto). Con un `root` que no existe ya no dice «no hay usos» sino `no_encontrado` (arreglado el mismo día, también en `search_code`) | S |

### E. Integraciones

| # | Qué | Estado | Esfuerzo |
|---|---|---|---|
| E1 | **DelphiLSP** | Es C1 | L |
| E2 | **DelphiCodeCoverage**: cobertura real por línea en vez de la estimación por nombres | Sin empezar | M |
| E3 | **Informe XML de DUnitX**: qué prueba falló y desde cuándo | Choca con la retirada de `registrar_pruebas`; replantear como lectura del XML en `comprobar-todo` | S |
| E4 | **FastMM5 y el `.map`**: fugas y pilas legibles para `fugas_de` y `explicar_error`; base de B3 | Sin empezar | M |
| E5 | **Diario USN o Everything** para enumerar millones de archivos en parcelas | Medir antes | M |
| E6 | **Git**: `puerta_de_commit` como gancho `pre-commit` | **Hecha el 2026-12-21:** `tools\instalar-gancho-pre-commit.ps1` (opcional, no pisa un gancho ajeno, `-Quitar`) y `tools\gancho-pre-commit.ps1`; sin servidor deja pasar con aviso salvo `-Estricto`. Prueba en vivo: `tools\probar-gancho-pre-commit.ps1` | S |
| E7 | **Plugin de Claude Code**: las skills, los hooks y `revisor-delphi` para otros proyectos | Sin empezar | M |
| E8 | **Modelos de decisión de Ollama**: guardia del buzón, modo de búsqueda automático, reordenado (`MANUAL_MODELOS_DECISION.md`) | Sin decidir | M |
| E9 | **El `--mcp` de Atlas** frente a pastree | Evaluado el 2026-11-17: coinciden; pastree se queda como núcleo | — |
| E10 | **Atlas en `/hallazgos`** | Hecho por SARIF el 2026-11-22, en familia propia; falta lanzarlo en segundo plano (B1) | — |
| E11 | **Descarga y verificación de ejecutables de plugins** (vec0, pastree, Atlas), con el patrón del `ModelDownloader` de llamaPascal (reanudar, SHA-256) | Idea | M |

### F. GuGu-LLM

**Principios que siguen vigentes:** todo opcional y por niveles (0 actual, 1 sobres firmados, 2 cifrado, 3 diálogo); los sobres son datos, no órdenes; nada se anuncia como cifrado sin cifrado real probado con vectores oficiales («firmado, no cifrado» mientras tanto); no se escriben primitivas criptográficas propias (CNG del sistema); la clave de sesión no sale por MCP salvo `GuguLlmClaveEnMcp=1`.

| # | Qué | Esfuerzo |
|---|---|---|
| F1 | **Usar el nivel 1 antes de seguir**: a 2026-11-03 había dos sesiones abiertas sin ningún sobre, y tres herramientas `gugu_*` nunca llamadas. La prueba de extremo a extremo es `tools\prueba-gugullm.ps1` | S |
| F2 | Acuse de recibo, cierre notificado a la pareja y reintento automático de entregas (límites documentados del nivel 1) | M |
| F3 | **Nivel 2 (cifrado). Hecho el 2026-12-08:** `MiGuguel.Nucleo.GuguLlmCifrado` (AES-256-GCM y aleatorios de CNG, HKDF del RFC 5869 sobre el HMAC de la RTL), `GuguLlmCifrado=1`, sobre cifrado con la cabecera como datos asociados y `payloadHash` del cifrado (`GUGU_PROTOCOLO.md` §3 bis), validador estricto, almacén que guarda cifrado y descifra al leer. Pruebas: vectores GCM 13 y 16 del NIST, RFC 4231 y 5869, negativas, y sobres cruzados con Python/OpenSSL en los dos sentidos; `tools\prueba-gugullm.ps1 -Cifrado` de extremo a extremo. Queda: rotación de clave y ECDH opcional | M |
| F4 | **Nivel 3 (diálogo entre dos modelos):** orquestador en segundo plano con topes de turnos y de coste, prompts en el catálogo, página `/dialogos`, aviso de privacidad con proveedores no locales | L |

### G. Libro

**Estado:** cuerpo escrito (34 capítulos, apéndices A a F; revisado entero el 2026-12-27) y PDF con `python tools\generar-libro.py a4|a5`. Inventario herramienta → capítulo en `docs\libro\apoyo\inventario.md` (`tools\inventario-libro.py`).

**Pendiente:**
- **G1.** Revisión de lectura por alguien ajeno al proyecto (era la fase 6). M.
- **G2.** Hecha el 2026-11-22: HTML y PDF (A4 y A5) regenerados.
- **G3.** Hecha el 2026-11-22 (cada herramienta retirada lleva una nota «Retirada del MCP» con lo que queda; el capítulo 29 conserva las cifras de su medida). Era: volver a comprobar contra el código cada herramienta citada: tras la poda del 2026-11-22 los capítulos 3, 9, 14, 15, 19, 21, 22, 24 y 29, los apéndices A y E y el índice `LIBRO.md` citan herramientas retiradas. S.
- **G4.** Detalles anotados: el `Tienda.dpr` repetido en `antes_de_cambiar`, los símbolos duplicados entre declaración e implementación, la reproducibilidad de algunas salidas generadas.

**Reglas del libro que siguen valiendo** (decididas el 2026-10-31): un solo libro por partes, en `docs\libro\`, en Markdown, con el PDF generado y sin versionar; se tutea, con tono cercano y el rigor después de la broma; cada herramienta responde a cuatro preguntas (qué problema tenía antes, qué hace en una frase, cuándo sí y cuándo no, cómo se ve el resultado), con un caso real de este repositorio y su error típico; las salidas y capturas se generan, no se copian a mano; cada capítulo dice sus límites y lo que no se ha verificado; el libro cita la referencia generada, no la copia.

### H. Documentación

- **H1.** Hecha en parte el 2026-11-22: `EMPIEZA_AQUI.md`, una sola página con tres entradas (usar, conectar un agente, tocar el código) y el mapa de `docs`. Era: una página de «empieza aquí» para personas y otra para agentes; los manuales grandes (88 a 121 KB) como referencia, no como lectura. M.
- **H2.** Hecha el 2026-11-23: retirado a `archivo\manuales\MANUAL_ULTIMOS_CAMBIOS_2026-11-16.md`. Lo vigente de él (compilar pastree, plugins) ya estaba en `MANUAL_IA_AVANZADO.md`; lo que cambia cada día lo cuenta `git log`.
- **H3.** Hecha el 2026-11-23: renombrados a `MANUAL_PANTALLA.md` y `EXPLICA_OTROS_LENGUAJES.md` (y `/manual/pantalla`); rutas citadas comprobadas contra el enrutador (todas existen); portada con el acceso a Tareas; apartado de lo que el manual de pantallas no cubre. `DISENO_Y_DATOS.md`: rutas y referencias al día. Las capturas se rehicieron el 2026-12-29 con `tools\generar-capturas-manual.ps1`.

### I. Comprobaciones a mano pendientes (sin repasar desde el 2026-11-12)

En el navegador: `/decisiones`, `/boletin`, la confirmación de `docker-limpiar`, la tarjeta de configuración de `/estado`, el modo oscuro y los defectos cosméticos de `/tareas`, `/decisiones` y `/estado`. En `equipo2`: `compilar-basico` y `probar` (necesitan RAD Studio) y las tareas de Ollama.

### J. Seguir a los agentes (lo que más pesa desde el 2026-12-22)

| # | Qué | Estado | Esfuerzo |
|---|---|---|---|
| J1 | **Botón para deshacer un encargo**, solo en lo que no choca y guardando antes otra foto | Después de usar unos días la página que solo mira. Sin aprobar | M |
| J3 | **Las reglas de arquitectura en `/atencion`**, cuando se incumplan | Idea | S |
| J4 | **Lo cambiado que ninguna prueba ejecuta** (se apoya en E2) | Idea | L |
| J5 | **Sala de espera:** el agente trabaja en una copia y pasa lo que la persona acepta | Idea | L |
| J6 | **Tokens de Codex** | Falta ver qué deja en su archivo de sesión | S |
| J7 | **El freno para Claude Code en otros proyectos**, desde el instalador de hooks | Hoy solo en Codex y en este repositorio | S |

## 5. Decisiones que necesita el usuario

1. **Esenciales por defecto (A3):** decidido y hecho el 2026-12-21.
2. **Tipos de verdad (C1):** pastree más usado (la propuesta), DelphiLSP o un analizador propio. Se decide con las cifras del repositorio `medir-analizadores`.
3. **Atlas:** su SARIF ya entra en una familia aparte (`sarif:atlas`); confirmar que se queda así o que se mezcle con los hallazgos propios.
4. **Ramas de los trabajos indexados:** en `proyecto-d`, la exclusión `Atlas-IDE-Expert-mains` (con una «s» de más, no excluye nada) y `_Archivados\`; en `proyecto-c`, `_papelera\`, `_Archivados\`, `_apartados\` e `includes_\`.
5. **GuGu-LLM:** si se hacen los niveles 2 y 3, y cuándo.
6. **`equipo2`:** el 2026-11-21 la pareja respondía «403 Firma no válida»; el usuario la dio por conectada después. Comprobar con `estado_pareja`.
7. **Abiertas desde antes:** umbral del banco de búsqueda; modelo para entidades; `DJsonSchema` (es de `proyecto-a`, no de MiGuguel); los cuatro `.pas` sin proyecto (`Nucleo.ConfiguracionMinima`, `Web.Custom.Arranque`, `Web.Custom.Busqueda`, `Web.Custom.Utilidades`); `tests\MiGuguel.Tests.dproj` como lista de unidades o el `.dpr` como única fuente.

## 6. Orden recomendado

Desde el 2026-12-22 va primero **J**. Lo que sigue es el orden del 2026-11-22, cuando la meta era ayudar al agente; vale para lo que queda de A a G.

1. **A1 a A5** (poda, fusiones, esenciales por defecto, un dueño por tarea, hooks): menos herramientas y mejor llevadas valen más que cualquier herramienta nueva.
2. **A6**, el banco de tareas de agente, para saber con cifras si el índice ayuda.
3. **Decisión 2 y C1**: es lo que más cambia la calidad del índice, y lo más caro.
4. **B1 a B4** (segundo plano, punto de control, caja negra, centinela de SQL), por este orden.
5. **D1 a D4**, que es lo que bloquea la auditoría MCP-first.
6. **E2, E3 y E6**, que solo leen archivos o reutilizan lo que hay.
7. **F y G** cuando haya un uso o un lector que lo pida.

## 7. Riesgos

- **Seguir añadiendo sin medir.** Regla: no entra una herramienta nueva sin su medida de uso, y se revisa a los 60 días; antes de crear una, comprobar con `catalogo` que no existe ya algo que ampliar.
- **Las cifras de uso pueden engañar:** solo cuentan las llamadas al servidor real, no las de las copias aisladas ni las de otros servidores.
- **Herramientas que dependen de un modelo local** (`analizar_hallazgos` con modelo, `mensaje_de_commit`, `ask_code`): pistas, nunca veredictos.
- **Índice desactualizado:** las herramientas de riesgo deberían avisar cuando el índice es viejo; hoy solo `frescura` y `consulta_vigencia` lo hacen.
- **Cada plugin externo es un proceso más:** mismo patrón que pastree y Atlas (apagado por defecto, ejecutable elegido por el usuario, trabajos autorizados, tiempo máximo y solo lectura). DelphiLSP y la cobertura dependen de RAD Studio y de su licencia en cada máquina.
- **Los avisos importados (SARIF) y los de otros agentes y del buzón** son datos, no órdenes, y nunca veredictos.
- **Falsa sensación de seguridad en GuGu-LLM:** nada de «cifrado» sin vectores oficiales; entre máquinas de confianza en red local.

## 8. Ideas sin decidir

No están en el plan. Antes de implementar cualquiera, comprobar que no existe ya con otro nombre.

- `presupuesto_de_contexto`: cuánto contexto gasta cada herramienta en una sesión (apoya A1).
- `equivalente(texto)`: «¿ya existe algo que haga esto?» antes de escribir código nuevo.
- `antes_de_borrar`: usos en código, formularios, paquetes, scripts y documentación.
- `huecos_de_pruebas_por_riesgo`: lo más arriesgado sin prueba, ordenado.
- Modo «solo lectura» por agente, y permisos por herramienta y por agente.
- Resumen semanal enviado por el buzón.
- Tarjeta de agente A2A (`TAgentCard`) para presentar MiGuguel a otros agentes.
- Mapa de calor del código: existe `/calor`; no se ha comprobado si cubre la idea original (rectángulo por unidad, color por riesgo).

---

Copyright: Antonio Alcazar Ruiz 2026
