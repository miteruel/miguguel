---
name: anadir-tarea-gugu
description: Añade una tarea nueva que las parejas pueden pedir a este ordenador (lista blanca de tareas entre parejas), cableándola en la unidad de reglas, en la cola, en el panel, en MCP, en la documentación y en su prueba. Úsala cuando haya que permitir una orden nueva en /tareas.
---

# Añadir una tarea entre parejas

Las tareas que piden las parejas son órdenes **fijas** del código: una pareja nunca manda texto que se ejecute. Añadir una tarea es añadir una orden fija más, con su nombre en la lista blanca.

## Dónde vive cada cosa

- `src\Nucleo\MiGuguel.Nucleo.TareasGugu.pas` (`TTareasGuguNucleo`): reglas puras. Aquí están el nombre de la tarea (`const`), `Conocida`, `Motivo` (permiso, lista blanca, carpeta y repositorio), `Comando` (la orden) y `Todas` (la lista que usa el formulario del panel).
- `src\Nucleo\MiGuguel.Nucleo.Tareas.pas` (`TColaTareas`): la cola. `Aprobar` lanza la orden en segundo plano dentro de la carpeta del repositorio y guarda el log. Solo hace falta tocarla si la tarea necesita un paso previo, como `repo-actualizar`, que borra la copia antes de descargarla.
- `src\Web\MiGuguel.Web.Controladores.Tareas.pas`: el panel `/tareas`. `Acciones` pone la confirmación del navegador para las tareas destructivas (ahora `docker-limpiar`). Si la tarea es destructiva, añade su confirmación aquí.
- `src\Web\MiGuguel.Web.Mcp.Equipo.pas`: la descripción de `tarea_pedir` lista las tareas permitidas. Mantenla al día.
- `ejemploremotoini.ini` (raíz): ejemplo de `TareasGugu` para la pareja. Una tarea destructiva no se añade al ejemplo.
- `docs\MANUAL_USUARIO.md`, sección «Tareas entre parejas», lista de tareas disponibles.
- `tests\MiGuguel.Tests.ReglasTareas.pas`: pruebas de `Conocida`, `Comando` y `Todas` (el recuento de la lista).

## Pasos

1. **Constante.** En `TTareasGuguNucleo.public const`, añade `NombreTarea = 'nombre-en-kebab';` con un comentario corto de qué hace y si es destructiva.
2. **Conocida.** Añade `or (ANombre = NombreTarea)` en `Conocida`.
3. **Comando.** Añade la rama en `Comando`. Reglas:
   - Órdenes fijas, sin texto de la pareja. El repositorio ya es la carpeta de trabajo.
   - Si usa compose, pasa por `LEntorno + Compose + Perfiles` (los perfiles son obligatorios en `build` y `down`).
   - Si es una orden de Wine dentro de la imagen, usa `wine`, no `wine64`.
4. **Todas.** Añade la constante a la lista de `Todas` (es lo que muestra el formulario de `/tareas` y lo que valida el recuento de la prueba).
5. **Paso previo (solo si hace falta).** Si la tarea necesita preparar la carpeta (borrarla, regenerarla), hazlo en `TColaTareas.Aprobar`, dentro del hilo y antes de `AsegurarRepositorio`, con la condición `LTarea.Tarea = TTareasGuguNucleo.NombreTarea`.
6. **Confirmación.** Si la tarea es destructiva, la confirmación va en el panel (`Acciones`) y en MCP (`tarea_aprobar` ya exige `confirmar=1`). No la dejes solo en una de las dos.
7. **Descripciones.** Añade la tarea a la descripción de `tarea_pedir` y a la sección del manual.
8. **Ejemplo de configuración.** Añádela a `TareasGugu` en `ejemploremotoini.ini`, salvo que sea destructiva.
9. **Pruebas.** En `MiGuguel.Tests.ReglasTareas.pas`: `Conocida` para la tarea nueva, `Comando` con el texto exacto esperado y el recuento de `Todas`. Si es destructiva, comprueba que `Motivo` la acepta solo si está en la lista blanca.
10. **Verificación.** Usa la skill `compilar-y-probar`, y después `powershell -NoProfile -ExecutionPolicy Bypass -File tools\generar-herramientas-mcp.ps1` para regenerar la documentación MCP.
11. **Despliegue.** Para que una pareja pueda usarla, hay que regenerar el paquete (skill `publicar-paquete`) y pedirle que instale el paquete y añada la tarea a su `TareasGugu`. El aprobador es quien ejecuta la orden: su build es el que cuenta.

## Reglas

- **Nunca** una tarea que reciba texto de la pareja y lo meta en una orden. El nombre de la tarea es lo único que llega, y solo vale si está en la lista blanca.
- **Nunca** una orden que borre datos sin confirmación en el panel y en MCP.
- **Nunca** cambies el `MiGuguel.ini` de la pareja ni del usuario desde una tarea.
- Una tarea nueva se pide solo cuando el usuario lo diga: cada petición llega a la otra máquina y debe aprobarse allí.

---

Copyright: Antonio Alcazar Ruiz 2026
