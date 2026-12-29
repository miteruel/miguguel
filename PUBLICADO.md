# Repositorio publicado desde MiGuguel

Partes incluidas:
- nucleo: Código fuente, herramientas, proyectos y scripts de compilación. Obligatoria.
- pruebas: Pruebas DUnitX (carpeta tests).
- documentacion: Manuales de docs, README, AGENTS.md y CLAUDE.md.
- web: Páginas y estáticos de la web: estaticos y plantillas.
- ejemplos: Ejemplos de uso y material de evaluación de modelos.
- docker: Docker (carpeta docker y .dockerignore).
- ia: Configuración de Claude Code y del puente (.claude, .mcp.json, puente).

No se incluyen: datos del usuario, compilación (dcu, dist, paquete), binarios, la configuración personal (MiGuguel.ini), la revista (docs\revista), la carpeta vendor (MakerAI, de terceros) ni sqlite3.dll.

Para compilar hace falta copiar aparte vendor\MakerAi-13 y sqlite3.dll. Después, ejecuta iniciar-repo.cmd para crear el repositorio git con su primer commit.

Los enlaces de descarga del README van a la entrega (release) de GitHub con la etiqueta v<versión>: créala y sube a ella el instalador, el zip y el .sha256.txt de salida-instalador.
