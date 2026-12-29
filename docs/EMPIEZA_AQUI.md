# Empieza aquí

Una página para orientarte. Los manuales grandes son de consulta: no hace falta leerlos de principio a fin.

## Si vas a usar MiGuguel

1. **Qué es:** un indexador y buscador local de código Object Pascal (y Python, JavaScript/TypeScript, C# y ActionScript 3) con panel web en `http://127.0.0.1:8080` y un servidor MCP para agentes. Lo cuenta el `README.md`, apartados «Por qué existe» y «Partes principales».
2. **Ponerlo en marcha:** «Requisitos», «Compilar» y «Ejecutar y usar el panel» del `README.md`.
3. **Tu primer trabajo:** en el panel, **Trabajos → Nuevo**, una carpeta con código y **Indexar**. Después, **Buscar**.
4. **Encender lo demás sin conocer las claves:** el asistente, en `/asistente`. Explica cada opción y no escribe nada hasta que confirmas.
5. **Cuando quieras más:** `MANUAL_USUARIO.md` (cada página del panel y cada clave del `.ini`). Búsqueda semántica y resúmenes con Ollama: `BUSQUEDA_Y_SEMANTICA.md`.
6. **Para entender el porqué de las cosas:** el libro, en el panel (`/manual/libro`) o en `docs\libro\` (en PDF en `docs\libro\salida\` si lo has generado con `tools\generar-libro.py`).

## Si quieres seguir lo que hacen tus agentes

1. **Actívalo:** los hooks (Trabajos → **Registrar agentes**), los proyectos en `EncargosTrabajos`, y reinicia. Paso a paso: `MANUAL_USUARIO.md`, «Qué se ha hecho». Los hooks, a fondo: `MANUAL_HOOKS.md`.
2. **Cada día:** `/atencion` al empezar, el encargo al terminar el agente y `/mi-dia` al acabar.
3. **Ponle límites:** el freno, para que `git push` y lo difícil de deshacer lo decidas tú; `/mis-reglas`, para que te avise de lo que tú digas.
4. **Dentro de Delphi:** la extensión enseña lo mismo del archivo que tienes abierto. `MANUAL_USUARIO.md`, «Extensión de Delphi».
5. **Guárdalo:** `CopiaDiariaCarpeta`, un zip al día con lo que no se puede rehacer.

## Si vas a conectar un agente (Claude Code, Codex, Claude Desktop)

1. **Conectar:** `CLIENTES_MCP.md`. En este repositorio, `.mcp.json` ya apunta al 8080.
2. **Qué herramienta usar:** pregúntaselo a `catalogo` con la tarea en palabras, o pide la receta de tu contexto con `perfil_de_trabajo` (`ajeno`, `legado`, `depurar`, `revisar`, `auditar`, `equipo`). Las recetas, explicadas: `GUIA_PERFILES.md`.
3. **Las imprescindibles:** `search_code`, `find_usages`, `leer_archivo` (con `modo=interfaz` para ver la API sin los cuerpos), `leer_rutina`, `antes_de_cambiar`, `riesgo_cambio`, `puerta_de_commit`.
4. **La lista entera** (171): `HERRAMIENTAS_MCP.md`, generada; no la leas entera, búscala.
5. **Sin MCP:** la orden `mg.exe`, en `CLIENTES_MCP.md`.
6. **Lo que el MCP hace bien y lo que no:** `EVALUACION_HONESTA_2026-11.md`.

## Si vas a tocar el código de MiGuguel

1. **Reglas:** `AGENTS.md` en la raíz (capas, BOM, cerrojos de la base, rutas web, no tocar el servidor en marcha). En Claude Code, además `CLAUDE.md`.
2. **Compilar y probar:** `construir.cmd <carpeta>`, `probar.cmd` y, antes de un commit, `tools\comprobar-todo.ps1`.
3. **Cómo está hecho:** `MANUAL_PROGRAMADOR.md` (unidades, hilos, base de datos) y `DISENO_Y_DATOS.md` (esquema).
4. **Qué falta y en qué orden:** `HOJA_DE_RUTA.md`. Lo que se intentó y no funcionó: `EXPERIMENTOS_FALLIDOS.md` (míralo antes de repetir un experimento).

## Mapa del resto de `docs\`

| Tema | Documentos |
|---|---|
| Uso | `MANUAL_USUARIO.md`, `MANUAL_PANTALLA.md`, `BUSQUEDA_Y_SEMANTICA.md` |
| Agentes y MCP | `CLIENTES_MCP.md`, `GUIA_PERFILES.md`, `HERRAMIENTAS_MCP.md`, `MANUAL_CLAUDE_CODE.md`, `MANUAL_HOOKS.md`, `MANUAL_IA_AVANZADO.md`, `MANUAL_MODELOS_DECISION.md` |
| Hacia dónde va | `PROPUESTA_CONTROL_PARA_PERSONAS.md`: que la persona sepa qué se ha hecho y por qué |
| Qué han hecho los agentes | `BITACORA_DE_ACCIONES.md`: qué cuenta la bitácora, dónde engaña y qué mejorar |
| Medidas y auditorías | `CONCLUSIONES_AGENTES_Y_MCP.md` (qué puede aportar MiGuguel a un agente y qué no), `EVALUACION_HONESTA_2026-11.md`, `EVALUACION_HERRAMIENTAS_MCP.md`, `ANALISIS_HERRAMIENTAS_MCP.md`, `AUDITORIA_MCP_FIRST.md` |
| Diseño y estudios | `DISENO_Y_DATOS.md`, `DISENO_COMPROBACION_MCP.md`, `ESTUDIO_FORMATOS.md`, `ESTUDIO_UTILIDADES_MCP.md`, `EXPLICA_OTROS_LENGUAJES.md` |
| Plan | `HOJA_DE_RUTA.md`, `EXPERIMENTOS_FALLIDOS.md`. Los planes ya cerrados, en `archivo\planes\`. Lo que cambió cada día está en `git log`; el antiguo diario de cambios, en `archivo\manuales\` |
| Otros | `GUGU_PROTOCOLO.md` (sobres entre modelos), `TUGUGUEL_BASICO.md` y `TUGUGUEL_AVANZADO.md`, `MANUAL_CREAR_Y_COMPILAR.md` |

---

Copyright: Antonio Alcazar Ruiz 2026
