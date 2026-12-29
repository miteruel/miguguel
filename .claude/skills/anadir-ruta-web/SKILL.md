---
name: anadir-ruta-web
description: Añade una ruta o página nueva a la web de MiGuguel (WebBroker + WebStencils + htmx) cableándola en sus tres sitios, con las reglas de seguridad del proyecto. Úsala al crear cualquier URL nueva, GET o POST.
---

# Añadir una ruta web

Una ruta necesita **tres sitios**. Si falta uno, la ruta no responde y no da ningún error al compilar.

1. **Enum:** añade `rwNombre` a `TRutaWeb` en `src\Web\MiGuguel.Web.Rutas.pas`.
2. **Definición:** `Definir('GET', '/camino', rwNombre),` en la lista de la ruta que corresponda:
   - **Rutas del núcleo** (inicio, búsqueda, estado, trabajos): en `src\Web\MiGuguel.Web.Enrutador.pas`, en su lista de `Definir`.
   - **Rutas de un grupo** (revisión, calidad, equipo, coordinación, IA, documentación): en su `src\Web\MiGuguel.Web.Rutas.<Grupo>.pas`, en la función `Definiciones<Grupo>` (por ejemplo `DefinicionesCalidad` en `MiGuguel.Web.Rutas.Calidad.pas`). Esos grupos van dentro de su `{$IFNDEF SIN_<GRUPO>}`.
3. **Despacho:** un caso `rwNombre: TControladorX.Metodo(ARequest, AResponse);` en el `case` del enrutador (rutas del núcleo) o en la función `Despachar<Grupo>` de su `Rutas.<Grupo>.pas`.

Una ruta de grupo nueva necesita además que la unidad del grupo esté registrada (`TRegistroRutas.Registrar` en su `initialization`); si el grupo ya existe, no hace falta.

Comprueba el cableado con `powershell -NoProfile -ExecutionPolicy Bypass -File tools\comprobar-rutas.ps1`. Compara el enum con las definiciones y los despachos.

## Ejemplo reciente

`/estado/configuracion` (POST) está en el enrutador del núcleo: `rwEstadoConfiguracion` en `Rutas.pas`, `Definir('POST', '/estado/configuracion', rwEstadoConfiguracion)` y el caso `rwEstadoConfiguracion: TControladorEstado.Configuracion(ARequest, AResponse);` en `Enrutador.pas`.

## Reglas

- **Nunca aceptes una ruta de fichero del cliente.** Recibe un id y saca la ruta de la base.
- **Parámetros del cuerpo en POST:** `ContentFields` es nil con este servidor; usa `ParametroCuerpo` (`MiGuguel.Web.Parametros.pas`).
- **Escapado:** WebStencils escapa las variables; el HTML de resultados se construye en Pascal escapando lo que venga de la base o del usuario con `Escapar` / `TPlantillas.Escapar`.
- **htmx:** con cabecera `HX-Request` se devuelve solo el fragmento, sin el layout.
- **Acciones destructivas:** vista previa + confirmación (`confirmar=1` en MCP, `hx-confirm` en la web), y los ficheros van a la Papelera o a `_Archivados`, nunca borrado directo.
- **CSRF:** los POST con `Origin` distinto de `Host` reciben 403; no cambies esa regla.
- **Base de datos:** un `TFDQuery` por consulta con parámetros distintos; el texto del usuario siempre como parámetro `?`; nada de red ni lectura de ficheros grandes con el lock de la conexión tomado.
- **Enlace en el menú:** si la página debe verse en el menú, añade el enlace en las plantillas (la cabecera se repite en cada `plantillas\*.html`) o en Herramientas. Si no, la página queda sin enlace.
- `.pas` con acentos: UTF-8 **con BOM** (`comprobar-bom.ps1` lo verifica).

Termina con la skill `compilar-y-probar`: una ruta de grupo debe desaparecer limpiamente en el perfil básico.

---

Copyright: Antonio Alcazar Ruiz 2026
