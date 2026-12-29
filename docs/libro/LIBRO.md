# MiGuguel: el libro

Índice y estado del libro. Lo pendiente y las reglas del libro están en la sección 4.G de `docs\HOJA_DE_RUTA.md`, y el plan original, en `archivo\hojas-de-ruta\HOJA_DE_RUTA_LIBRO_2026-11-10.md`: un solo libro, extenso y por partes, en español y tuteando, con un tono cercano y desenfadado, que explica **para qué sirve** cada herramienta. Cada capítulo es un archivo Markdown de esta carpeta; el PDF se genera desde ellos y la web los enseña en `/manual/libro`.

**Última revisión completa: 2026-12-27.** Se quitó lo retirado de MiGuguel, se fundieron los capítulos de parejas y Docker, y se añadió la parte 6 (seguir a los agentes: hooks, encargos, bitácora, atención, historia y freno).

**Añadido el 2026-12-28:** formularios y recompilación en `/pastree` (5), proyectos de GitHub (7), decisiones desde un encargo (15), sentencias `with` (16), «Mis reglas» (19), recetas (20), la orden `mg` y el MCP de solo lectura (21), los tokens de cada encargo (22) y la copia diaria (25), con sus apéndices.

## Cómo se lee

- **A. Quien quiere buscar código** (usa la web): partes 1, 2 y 3.
- **B. Quien trabaja con un agente de IA** (Claude Code, Codex): partes 1 y 6, y después la 4.
- **C. Quien va a cambiar o limpiar código**: partes 4 y 5.
- **D. Quien usa varias sesiones u ordenadores**: parte 7.
- **E. Quien mantiene o amplía MiGuguel**: partes 1, 8 y los apéndices.

## Estado de las fases

| Fase | Qué es | Estado |
|---|---|---|
| 0 | Inventario herramienta → capítulo → problema → caso | Hecho: `apoyo/inventario.md` |
| 1 | Material de apoyo (demostración, salidas, capturas, casos reales) | Hecho: ver abajo |
| 2 | Partes 1 y 2 (capítulos 1 a 7) | **Escrita**; falta la revisión de lectura |
| 3 | Partes 3, 4 y 5 | Partes 3, 4 y 5 (capítulos 8 a 20) **escritas** |
| 4 | Partes 6, 7 y 8 | **Escritas** (capítulos 21 a 33) y epílogo (34) |
| 5 | Apéndices A a F | **Escritos** |
| 6 | Revisión de detalles (con quien lee) | Pendiente |
| 7 | Producción del PDF | **Hecha**: `python tools\generar-libro.py a4` (o `a5`) → `docs\libro\salida\` (193 páginas en A4, 279 en A5 el 2026-12-28; no se versiona) |

## Capítulos escritos

| Cap. | Archivo | De qué va |
|---|---|---|
| 1 | `01-el-problema.md` | Por qué existe MiGuguel; presenta a Sin y a Con. |
| 2 | `02-diez-minutos.md` | Arrancar, indexar, buscar y abrir un archivo. |
| 3 | `03-como-piensa.md` | Qué guarda el índice, cómo detecta cambios y las 9 herramientas de salud. |
| 4 | `04-buscar-palabras.md` | `search_code`, con la teoría del índice invertido, el ranking y las subpalabras. |
| 5 | `05-usos-y-firmas.md` | `find_usages`, `buscar_firma`, `ejemplos_de_uso`, `rastro_rutina`, `leer_rutina`, `leer_archivo` y `/pastree`. |
| 6 | `06-buscar-por-significado.md` | Embeddings, `buscar_por_intencion` y `ask_code`, y cuándo es peor que buscar por palabras. |
| 7 | `07-explorar.md` | `ficha_unidad`, `catalogo`, `resumen_carpeta`, `atajos_busqueda`, `glosario`, el visor multimedia, `/ayuda-delphi` y `/proyectos-web`. |
| 8 | `08-mapas.md` | `proyecto_resumen`, `carnet_proyecto`, `recorrido`, `puntos_entrada`, `pantallas`, `contexto_inicial`, `tendencias`, `analizar_estructuras`. |
| 9 | `09-dependencias-y-capas.md` | `unit_dependencies`, `camino`, `acoplamiento`, `mapa_capas`, `capas` (y por qué no es `mapa_capas`), `unidades_fuera_de_lugar`. |
| 10 | `10-llamadas-y-herencia.md` | `diagrama_llamadas` y `arbol_clases`, con el árbol real de 4156 clases. |
| 11 | `11-datos.md` | `tablas_sql`, la regla R2, los CSV (`analizar_estructuras`) y las entidades de los documentos. |
| 12 | `12-antes-de-tocar.md` | `antes_de_cambiar`, `impact`, `riesgo_cambio`, `impacto_cambios`, `cambios_juntos` y `capsula_ticket`, con la teoría del radio de la explosión. |
| 13 | `13-pruebas.md` | `sin_prueba`, `cobertura_tests`, `pruebas_de_unidad`, `esqueleto_tests` y `comprobar_proyecto`; la prueba de que la prueba sirve. |
| 14 | `14-despues-de-tocar.md` | Un cambio de firma de principio a fin: `frescura`, `cambios_pendientes`, `comprobar_cambio`, `aridad_llamadas`, `explicar_error`, `puerta_de_commit` e `informe_revision`. |
| 15 | `15-decisiones-y-memoria.md` | `registrar_decision`, `decisiones_de`, `anotar`, `notas_de_codigo`, `cuaderno_sesion`, `resumen_semanal` y exportar/importar conocimiento; la valla de Chesterton. |
| 16 | `16-codigo-dificil.md` | Olores y deuda técnica: `codigo_dificil`, `anidamiento`, `unidades_dios`, `excepciones_vacias`, `bloques_comentados`, `mezcla_indentacion`, `nombres_mejorables`, `cadenas_heredadas`, `aridad_llamadas`, con su historia, y `/sentencias-with`. |
| 17 | `17-duplicados.md` | `unidades_repetidas`, `constantes_repetidas`, `copias_entre_proyectos`, `reutilizable`, `/duplicados` y `/gemelas`; DRY y su trampa. |
| 18 | `18-codigo-muerto.md` | `muertas_confianza` (con sus falsas alarmas), `archivar_archivos` y `desarchivar_archivos`, `/zombis` y `/archivados`. |
| 19 | `19-reglas-y-documentacion.md` | `reglas`, `bom_revisar`, `bom_corregir`, `documentacion_huerfana`, `documentacion_arquitectura`, `/mis-reglas` y las comprobaciones previas al commit. |
| 20 | `20-auditoria.md` | `auditoria_completa`, cómo priorizar un informe, las recetas que dicen qué ha cambiado y la línea base. |
| 21 | `21-conectar-a-tus-agentes.md` | Hooks y MCP (el testigo y la puerta), cómo ponerlos, el asistente `/asistente`, el MCP de solo lectura y la orden `mg`. |
| 22 | `22-encargos-y-bitacora.md` | `/encargos`, `/bitacora`, `registrar_accion` y `bitacora`; declarado frente a observado, y qué gastó cada encargo. |
| 23 | `23-que-necesita-tu-atencion.md` | `/atencion`, «Lo que dijo y lo que se vio», `/mi-dia`, `/fallos-repetidos` y `/archivos-conflictivos`. |
| 24 | `24-por-que-esta-asi.md` | «Cómo se llegó aquí», el motivo de una línea, `/buscar-todo`, los experimentos fallidos, `/dialogos` y la extensión de Delphi. |
| 25 | `25-poner-limites.md` | El freno y lo que no ve, los demás límites, `auditoria_mcp`, `auditar_sesion`, la copia diaria y la privacidad del registro. |
| 26 | `26-varias-sesiones.md` | Buzón, tokens, reclamos, `siguiente_paso`, `traspaso` y `bloqueos`. |
| 27 | `27-otros-ordenadores.md` | Parejas: preguntar a otra máquina, tareas con aprobación y límites de seguridad; MiGuguel en Docker. |
| 28 | `28-procesos-ia.md` | Prompts editables, `consulta_lote`, procedencia y `consulta_vigencia`, proveedores de modelo. |
| 29 | `29-arquitectura.md` | Capas, cerrojo de la base, hilos, grupos opcionales y el camino de una petición. |
| 30 | `30-como-se-prueba.md` | DUnitX, el criterio de aceptación, `comprobar-todo.ps1` y la copia aislada. |
| 31 | `31-ampliar-miguguel.md` | Cinco recetas (herramienta, ruta, clave, migración, tarea) y los fallos silenciosos. |
| 32 | `32-tuguguel-y-gugu.md` | TuGuguel y el cierre de dependencias; GuGu-LLM: del prototipo con un XOR a los sobres firmados y cifrados. |
| 33 | `33-medir-y-elegir.md` | `uso_herramientas`, por qué se retiraron herramientas, las esenciales y lo que se midió, `catalogo`, `perfil_de_trabajo`, `Modulos` y el rendimiento. |
| 34 | `34-el-director.md` | Epílogo: las evidencias valen hasta un punto; la responsabilidad es de quien dirige. |

### Apéndices

| Apéndice | Archivo | Qué es |
|---|---|---|
| A | `A-que-uso-cuando.md` | La chuleta por situaciones. |
| B | `B-referencia.md` | Dónde está la referencia completa de las 171 herramientas. |
| C | `C-configuracion.md` | Las claves de `MiGuguel.ini` por temas. |
| D | `D-glosario.md` | Glosario. |
| E | `E-preguntas.md` | Las preguntas que más ahorran tiempo. |
| F | `F-limitaciones.md` | Lo que MiGuguel todavía no hace bien. |

### Reglas de escritura (las del plan, aplicadas)

- **Tuteo** y tono cercano. De vez en cuando, un diálogo entre **Sin** (que no usa MiGuguel) y **Con** (que sí): se escribe como cita (`> **Sin:** ...`) y no lleva pronombres, para no dar por hecho quiénes son.
- Cada herramienta con su **ficha de cuatro preguntas**: el problema, la herramienta, cuándo sí y cuándo no, y qué devuelve.
- Lo retirado del programa se **quita del libro**; no se deja con una nota.
- Las salidas son **reales**, de `generado\herramientas\` (las del proyecto Tienda). Cuando un ejemplo es ilustrativo, el texto lo dice.
- Cada capítulo cuenta **dónde falla** lo que explica, con el caso real si lo hay (`apoyo/casos-reales.md`).

## Material de apoyo (fase 1)

| Qué | Dónde | Para qué |
|---|---|---|
| Inventario de las 171 herramientas | `apoyo/inventario.md` | Capítulo, problema y caso real de cada una. Se regenera con `tools\inventario-libro.py`. |
| Revisión de las poco usadas | `apoyo/revision-herramientas.md` | Qué se probó, qué fallaba, qué se arregló, por qué no se fusionan las de pareja. |
| Casos reales | `apoyo/casos-reales.md` | Historias del propio proyecto, con cifras y commits, para las fichas y la teoría. |
| Proyecto de demostración «Tienda» | `demo\Tienda\` | Código pequeño con defectos puestos a propósito, para enseñar cada herramienta con una salida real. |
| Salidas de las herramientas | `generado\herramientas\` | La respuesta de 101 llamadas a herramientas sobre la demostración (incluye una edición y una reindexación simuladas para la parte 4). |
| Ilustraciones de los capítulos | `imagenes\cap01.svg` … `cap34.svg` | Un diagrama por capítulo, generado con `tools\generar-imagenes-libro.py` (el del capítulo 33 usa cifras reales de `uso_herramientas`). |
| Capturas de las páginas | `generado\paginas\` | Diez páginas de la web sobre la demostración (también `mapa`, la de capas, y `decisiones`; las capturas llevan la hora real: no son reproducibles bit a bit). Las de la parte 6 (`agentes-*.png`, `asistente.png`) salen de otros scripts: ver abajo. |

### El proyecto de demostración

Una tienda pequeña (`Tienda.dpr`, 11 unidades). No compila: no hace falta, solo se indexa. Cada defecto es el tema de una herramienta:

| Defecto | Dónde | La ve |
|---|---|---|
| Herencia en tres niveles (`TProducto` → `TProductoFisico` → `TProductoFragil`, y `TProductoDigital`) | `Producto.pas` | `arbol_clases`, `/arbol-clases` |
| Ciclo de dependencias `Clientes` ↔ `Pedidos` | `Clientes.pas`, `Pedidos.pas` | `unit_dependencies`, `mapa_capas`, `/dependencias` |
| Una llamada con un argumento de menos (`Redondear(Result)`) | `Pedidos.pas:97` | `aridad_llamadas` |
| Rutina con 6 niveles de sangría | `TPedido.AnadirLinea` | `anidamiento`, `codigo_dificil` |
| Excepción tragada (`except end`) | `TPedido.GastosDeEnvio` | `excepciones_vacias` |
| Bloque de código comentado | `TPedido.Total` | `bloques_comentados` |
| Texto repetido (`'Cantidad no válida'`) | cuatro sitios | `constantes_repetidas` |
| Unidad duplicada (`Formato`) | `src\` y `legado\` | `unidades_repetidas` |
| Código muerto (`Muerto.EnvioAntiguo`, `Datos.*`) | `Muerto.pas`, `Datos.pas` | `muertas_confianza`, `puntos_entrada` |
| SQL armado con `+` | `Datos.pas` | `reglas`, `tablas_sql` |
| Evento sin manejador (`btnCancelarClick`) | `FormaPedido.dfm` | `pantallas` |
| Acentos sin BOM | todos los `.pas` | `bom_revisar`, `reglas` |
| Solo una unidad con pruebas | `PruebasPedidos.pas` | `sin_prueba`, `cobertura_tests` |

Los ficheros llevan el sufijo `.demo` (`Pedidos.pas.demo`) para que el índice del propio MiGuguel no los trate como código suyo. El script los copia sin el sufijo.

### Regenerar las salidas y las capturas

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\generar-material-libro.ps1
```

Compila un MiGuguel aparte, lo arranca en el puerto 8099 con su propia base de datos, indexa la demostración, llama a las herramientas del manifiesto (al principio del script), hace las capturas con Edge y lo borra todo. No toca el `MiGuguel.exe` ni los datos que tengas en marcha. Dos ejecuciones seguidas dan **los mismos ficheros**: las rutas temporales y las fechas se sustituyen por valores fijos, así que un cambio en `generado\` significa que ha cambiado el programa. Opciones: `-Exe` (usar un ejecutable ya compilado), `-SinCapturas`, `-Conservar` (no borrar la carpeta temporal) y `-Puerto`.

**Las capturas de la parte 6** salen de las pruebas en vivo, con un repositorio inventado: `tools\probar-lo-que-paso.ps1 -Capturas <carpeta>` (`agentes-*.png`) y `tools\probar-asistente.ps1 -Capturas <carpeta>` (`asistente.png`, el paso 2). Se copian a mano a `generado\paginas\`, recortadas por abajo. Antes de lanzar la primera, pon `TEMP` y `TMP` en una carpeta neutra (por ejemplo `E:\mg-libro`): la ruta sale en las capturas, y la de tu perfil lleva tu nombre.

Para añadir una herramienta al libro, añade una línea al manifiesto del script y vuelve a ejecutarlo.

## Lo que se aprendió al montarlo

Montar la demostración encontró un fallo real: `aridad_llamadas` no detectaba la llamada descuadrada porque ignoraba toda rutina declarada en la `interface` (ver caso A2 de `apoyo/casos-reales.md`). Está arreglado. Hay cosas que la demostración deja ver y que el libro debe contar con honestidad:

- `bloques_comentados` solo mira `{ }` y `(* *)`, no las líneas `//`, y pide al menos tres líneas de código dentro del bloque.
- Los avisos de las herramientas son pistas: hay que mirarlos antes de actuar.
