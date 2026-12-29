# Apéndice B. Referencia de herramientas

La lista completa de las 171 herramientas MCP, con su descripción exacta, **no se copia en el libro**: está en `docs\HERRAMIENTAS_MCP.md`, que se **genera desde el código** (`tools\generar-herramientas-mcp.ps1`) y que la comprobación previa al commit obliga a mantener al día. Una tabla copiada aquí se quedaría vieja el primer día.

Qué hay y dónde:

| Quieres… | Mira… |
|---|---|
| La descripción oficial de cada herramienta | `docs\HERRAMIENTAS_MCP.md` |
| En qué capítulo se explica cada una, para qué problema y con qué caso real | `docs\libro\apoyo\inventario.md` (se regenera con `tools\inventario-libro.py`) |
| Las salidas reales de 101 llamadas sobre la demostración | `docs\libro\generado\herramientas\` |
| Qué herramienta usar según quién eres | `docs\GUIA_PERFILES.md` |
| Los parámetros y ejemplos en JSON | `docs\MANUAL_IA_AVANZADO.md` |
| Los hooks de Claude Code y Codex, evento por evento | `docs\MANUAL_HOOKS.md` |
| Cómo conectar Claude Desktop, Claude Code o Codex | `docs\CLIENTES_MCP.md` |

## Las páginas para seguir a tus agentes

Estas **no** son herramientas MCP: son para ti y se abren en el navegador, así que no salen en la lista anterior. Además, el agente tiene dos de verdad, `registrar_accion` y `bitacora` (capítulo 22).

| Página | Para qué | Cap. |
|---|---|---|
| `/asistente` | Elegir qué activar, paso a paso | 21 |
| `/registrar-agentes` | Poner los hooks en un proyecto | 21 |
| `/encargos` | Lo que pediste, lo que contestó y lo que cambió | 22 |
| `/bitacora` | Cada paso del agente, con su resultado | 22 |
| `/atencion` | Lo que pide algo de ti hoy | 23 |
| `/mi-dia` | El resumen del día o de la semana | 23 |
| `/fallos-repetidos` | Los errores que vuelven, y qué vino después | 23 |
| `/archivos-conflictivos` | El código que se toca y se rompe una y otra vez | 23 |
| `/buscar-todo` | Buscar a la vez en encargos, decisiones, commits, bitácora, diálogos y código | 24 |
| `/dialogos` | Las conversaciones que archivaste | 24 |

## Otras páginas que solo están en la web

| Página | Para qué | Cap. |
|---|---|---|
| `/pastree` | Usos exactos, formularios con eventos rotos y qué se recompila | 5 |
| `/ayuda-delphi` | La ayuda de Delphi instalada, sin conexión | 7 |
| `/proyectos-web` | Buscar proyectos Pascal en GitHub y traerlos | 7 |
| `/sentencias-with` | Los `with`, primero los más difíciles de leer | 16 |
| `/mis-reglas` | Avisos propios, montados con bloques | 19 |
| `/recetas` | Informes propios que dicen qué ha cambiado | 20 |
| `/copias` | La copia diaria y la completa | 25 |

## Lo que tienen en común las que escriben

Hay un rasgo común de todas que merece recordarse aquí: **las que escriben piden `confirmar=1` y sin él enseñan la vista previa**, y **las que cambian archivos del usuario los mueven a `_Archivados` o a la Papelera, nunca los borran**.
