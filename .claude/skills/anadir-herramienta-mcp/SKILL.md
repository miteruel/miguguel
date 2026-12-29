---
name: anadir-herramienta-mcp
description: Añade una herramienta nueva al servidor MCP de MiGuguel (POST /mcp), con su esquema, su prueba de contrato y la documentación generada. Úsala cuando haya que exponer una función de MiGuguel a Claude, Codex u otro cliente MCP.
---

# Añadir una herramienta MCP

1. **Esqueleto:** genera el manejador, el registro y el despacho con
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tools\nueva-herramienta-mcp.ps1 -Nombre mi_herramienta -Descripcion "Qué hace y cuándo usarla"
   ```
   Nombre en minúsculas con guion bajo. Descripción de al menos 30 caracteres, sin comillas simples: debe decir al cliente **cuándo** usarla. Las herramientas de un grupo opcional van en `src\Web\MiGuguel.Web.Mcp.<Grupo>.pas` dentro de su `{$IFNDEF SIN_<GRUPO>}`. Una del grupo básico se anuncia en `ListaHerramientas` y se despacha en `LlamarHerramienta` (`MiGuguel.Web.Mcp.pas`), pero su lógica va en `MiGuguel.Web.Mcp.Basico` (o en `Mcp.Catalogo` si describe a las demás herramientas).
2. **Ficha:** el script añade `Ficha('mi_herramienta', 'calidad', [], rrLow, cfNinguna, 'indice:leer')` en `src\Nucleo\MiGuguel.Nucleo.Herramientas.pas` (grupo, rasgos, riesgo, confirmación y permisos). Ajusta el riesgo (`rrLow` lee; `rrMedium` escribe en el índice o en los datos de MiGuguel; `rrHigh` cambia cosas difíciles de deshacer; `rrCritical` ejecuta código, actúa sobre otra máquina, comunica hacia fuera, da acceso o actúa en bloque sobre archivos), la confirmación (`cfParametro` si el esquema tiene el argumento `confirmar`, y solo entonces; `cfHumana` si una persona aprueba en otro sitio) y los permisos (`indice:leer`, `indice:escribir`, `disco:escribir`, `proceso:ejecutar`, `modelo:usar`, `red:pareja`...). Una herramienta de riesgo alto o crítico sin confirmación hace fallar la prueba de contrato salvo que se apunte en su lista de deuda. Ajusta el grupo y los rasgos: `rhEscribe` si cambia algo (la bloquea `SoloLectura` y da `readOnlyHint=false`), `rhDestructiva` si borra datos del usuario, `rhNoIdempotente` si repetirla añade algo otra vez, `rhRed` si llama a Ollama o a otra máquina. Una herramienta sin ficha, o una ficha sin herramienta, hace fallar `tests\MiGuguel.Tests.McpContrato.pas`.
3. **Esquema:** declara cada argumento en `properties` y los obligatorios en `required`. Las pruebas de `tests\MiGuguel.Tests.McpContrato.pas` fallan si un obligatorio no está en `properties`.
4. **Lógica:** reutiliza los repositorios y servicios existentes (`TBuscador`, `TDependencias`, etc.). Reglas:
   - Nunca aceptes rutas de fichero del cliente: ids o nombres de unidad, y la ruta sale de la base.
   - Respeta `SemanticaActiva=0`: sin petición a Ollama si está desactivada.
   - No hagas red con el lock de la conexión tomado.
   - Limita el tamaño de la respuesta (tope de filas o caracteres): el cliente paga cada token.
   - El servidor ya mide cada herramienta (`mcp.<nombre>` en el perfil) y la corta a los `McpTiempoMaximoSeg`: no añadas otro límite.
5. **Prueba:** al menos una prueba DUnitX de la lógica (base temporal) y registra el fixture en `tests\MiGuguel.Tests.dpr`.
6. **Documentación:** regenera la tabla con
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tools\generar-herramientas-mcp.ps1
   ```
   (`comprobar-todo.ps1` falla si `docs\HERRAMIENTAS_MCP.md` no coincide con el código).
7. **Verificación en vivo** (opcional, contra el servidor del usuario solo si está en marcha y la herramienta es de lectura): un `tools/call` por `POST http://127.0.0.1:8080/mcp`.

Termina con la skill `compilar-y-probar`.

---

Copyright: Antonio Alcazar Ruiz 2026
