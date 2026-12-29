---
name: commit-miguguel
description: Prepara y hace un commit del proyecto MiGuguel: comprobación completa, selección de ficheros (sin la configuración personal, los generados ni la carpeta gugu), mensaje en español y la línea de atribución. Úsala solo cuando el usuario pida el commit.
---

# Commit de MiGuguel

Solo se hace commit si el usuario lo pide. Un commit sin pedirlo no se hace nunca, aunque los tests pasen.

## 1. Comprobación

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools\comprobar-todo.ps1
```

Debe terminar con «Todo correcto: se puede hacer commit». Si falla, no se commitea: se corrige y se vuelve a empezar. Si falla una comprobación de BOM, `comprobar-bom.ps1` dice qué fichero es.

## 2. Qué entra

Mira el estado:

```
git status --short
```

**Se commitea:**
- Todo lo modificado de ficheros ya tracked: `git add -u`.
- Los ficheros nuevos de código y de pruebas: `src`, `tests\MiGuguel.Tests.*.pas`, `docker`, `.dockerignore`, `docs\*.md` nuevos.
- Los ficheros nuevos de `.claude\` (skills, agentes, hooks) cuando los haya.

**No se commitea, sin que el usuario lo decida:**
- `MiGuguel.ini`: configuración personal. `AGENTS.md` prohíbe cambiarla sin preguntar.
- `MiGuguel.map`: fichero generado por el compilador.
- `ejemploremotoini.ini`: pendiente de decidir si entra en el repositorio.
- `tests\datos\`: generado por los tests.
- `dist\`, `paquete\`, `salida*`, `dcu\`, `datos\`: ya están fuera por `.gitignore`; si aparecen, revisa el `.gitignore` antes de seguir.

Si aparece un fichero nuevo que no está en ninguna de las listas, pregunta antes de añadirlo.

## 3. Staging explícito

Añade los ficheros por nombre o por carpeta; no uses `git add .` ni `git add -A`:

```
git add -u
git add src tests/MiGuguel.Tests.*.pas docker .dockerignore docs/GUIA_PERFILES.md
git reset -q -- MiGuguel.ini
```

Ajusta la lista a lo que de verdad cambió. Comprueba con `git diff --cached --stat` antes de commitear.

## 4. Mensaje

Primera línea en español, en imperativo o como título corto, sin punto final. Después, un párrafo con qué cambia y por qué, y una línea por bloque grande (tareas, árbol de clases, MCP, Docker, documentación…). Termina con la línea de atribución que indique el sistema en esa sesión (`Co-Authored-By: <modelo> <noreply@anthropic.com>`): copia la que dé, no la de este ejemplo, porque el modelo cambia.

Usa un here-doc para el mensaje:

```
git commit -q -F - <<'EOF'
Título corto

Qué cambia y por qué.

Co-Authored-By: <la línea que indique el sistema>
EOF
```

## 5. Después del commit

- `git log --oneline -2` y `git status --short` para confirmar.
- Dile al usuario qué quedó fuera y por qué (la lista del paso 2).
- No hagas push: el proyecto no tiene remoto que se use desde aquí, y el push es otra decisión.

## Reglas

- Nunca `--no-verify`, ni `--amend` de un commit ya publicado.
- Nunca cambies `user.name` ni `user.email` del repositorio.
- Si el commit falla por un hook, se investiga la causa; no se salta.

---

Copyright: Antonio Alcazar Ruiz 2026
